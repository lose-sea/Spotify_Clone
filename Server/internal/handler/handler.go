package handler

import (
	"crypto/rand"
	"database/sql"
	"encoding/json"
	"fmt"
	"math/big"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"spotify-clone-server/internal/config"
	"spotify-clone-server/internal/model"
	"spotify-clone-server/internal/realtime"
)

type Handler struct {
	DB  *sql.DB
	Hub *realtime.Hub
	Cfg *config.Config
}

func New(database *sql.DB, hub *realtime.Hub, cfg *config.Config) *Handler {
	return &Handler{DB: database, Hub: hub, Cfg: cfg}
}

func parseIDParam(c *gin.Context, name string) (int64, bool) {
	id, err := strconv.ParseInt(strings.TrimSpace(c.Param(name)), 10, 64)
	if err != nil || id <= 0 {
		return 0, false
	}
	return id, true
}

func (h *Handler) fetchUserDTO(targetID, viewerID int64, includeEmail bool) (model.UserDTO, error) {
	var u model.UserDTO
	var email, emoji, statusText string
	var statusBusy int
	var statusUpdated int64
	err := h.DB.QueryRow(`
		SELECT id, username, nickname, email, bio, status_emoji, status_text, status_busy, status_updated_at, last_seen_at
		FROM users WHERE id = ?`, targetID,
	).Scan(&u.UserID, &u.Username, &u.Nickname, &email, &u.Bio, &emoji, &statusText, &statusBusy, &statusUpdated, &u.LastSeenMs)
	if err != nil {
		return u, err
	}
	if includeEmail {
		u.Email = email
	}
	u.IsOnline = h.Hub.IsOnline(targetID)
	if emoji != "" || statusText != "" || statusBusy == 1 {
		u.Status = &model.UserStatus{
			Emoji:     emoji,
			Text:      statusText,
			IsBusy:    statusBusy == 1,
			UpdatedAt: statusUpdated,
		}
	}

	_ = h.DB.QueryRow(`SELECT COUNT(*) FROM follows WHERE followee_id = ?`, targetID).Scan(&u.FollowerCnt)
	_ = h.DB.QueryRow(`SELECT COUNT(*) FROM follows WHERE follower_id = ?`, targetID).Scan(&u.FollowingCnt)
	_ = h.DB.QueryRow(`
		SELECT COUNT(*) FROM follows f1
		JOIN follows f2 ON f1.follower_id = f2.followee_id AND f1.followee_id = f2.follower_id
		WHERE f1.follower_id = ?`, targetID).Scan(&u.FriendCnt)

	if viewerID > 0 && viewerID != targetID {
		var tmp int
		if h.DB.QueryRow(`SELECT 1 FROM follows WHERE follower_id = ? AND followee_id = ?`, viewerID, targetID).Scan(&tmp) == nil {
			u.IsFollowing = true
		}
		if h.DB.QueryRow(`SELECT 1 FROM follows WHERE follower_id = ? AND followee_id = ?`, targetID, viewerID).Scan(&tmp) == nil {
			u.IsFollowedBy = true
		}
		u.IsFriend = u.IsFollowing && u.IsFollowedBy
		if h.DB.QueryRow(`SELECT 1 FROM blocks WHERE blocker_id = ? AND blocked_id = ?`, viewerID, targetID).Scan(&tmp) == nil {
			u.IsBlocked = true
		}
	}

	// 读取正在听（尊重隐私与隐身开关）
	var trackJSON, visibility string
	var isPlaying, incognito int
	var posMs, npUpdated int64
	if err := h.DB.QueryRow(`
		SELECT track_json, is_playing, position_ms, visibility, incognito, updated_at
		FROM now_playing WHERE user_id = ?`, targetID,
	).Scan(&trackJSON, &isPlaying, &posMs, &visibility, &incognito, &npUpdated); err == nil {
		canSee := viewerID == targetID || (incognito == 0 && (visibility == "public" || (visibility == "friends" && u.IsFriend)))
		if canSee {
			np := &model.NowPlaying{
				IsPlaying:   isPlaying == 1,
				PositionMs:  posMs,
				Visibility:  visibility,
				Incognito:   incognito == 1,
				UpdatedAtMs: npUpdated,
			}
			if trackJSON != "" {
				var tr model.Track
				if json.Unmarshal([]byte(trackJSON), &tr) == nil && tr.SongID != "" {
					np.Track = &tr
				}
			}
			u.NowPlaying = np
		}
	}
	return u, nil
}

func (h *Handler) friendIDsOf(userID int64) []int64 {
	rows, err := h.DB.Query(`
		SELECT f1.followee_id FROM follows f1
		JOIN follows f2 ON f1.follower_id = f2.followee_id AND f1.followee_id = f2.follower_id
		WHERE f1.follower_id = ?`, userID)
	if err != nil {
		return nil
	}
	defer rows.Close()
	var ids []int64
	for rows.Next() {
		var id int64
		if err := rows.Scan(&id); err == nil {
			ids = append(ids, id)
		}
	}
	return ids
}

func (h *Handler) fetchMessageByID(msgID int64) (model.MessageDTO, error) {
	var m model.MessageDTO
	var convID, roomID sql.NullInt64
	var payloadJSON string
	err := h.DB.QueryRow(`
		SELECT m.id, m.conversation_id, m.room_id, m.client_msg_id, m.sender_id, u.nickname, u.username, m.type, m.body, m.payload_json, m.created_at
		FROM messages m
		JOIN users u ON u.id = m.sender_id
		WHERE m.id = ?`, msgID,
	).Scan(&m.MessageID, &convID, &roomID, &m.ClientMsgID, &m.SenderID, &m.SenderName, &m.SenderUsername, &m.Type, &m.Body, &payloadJSON, &m.CreatedAtMs)
	if err != nil {
		return m, err
	}
	if convID.Valid {
		m.ConversationID = convID.Int64
	}
	if roomID.Valid {
		m.RoomID = roomID.Int64
	}
	if payloadJSON != "" {
		var p map[string]interface{}
		if json.Unmarshal([]byte(payloadJSON), &p) == nil {
			m.Payload = p
		}
	}
	return m, nil
}

func (h *Handler) ensureConversation(userA, userB int64) (int64, error) {
	minID, maxID := userA, userB
	if minID > maxID {
		minID, maxID = maxID, minID
	}
	dmKey := fmt.Sprintf("%d_%d", minID, maxID)
	var convID int64
	err := h.DB.QueryRow(`SELECT id FROM conversations WHERE dm_key = ?`, dmKey).Scan(&convID)
	if err == nil && convID > 0 {
		return convID, nil
	}
	now := time.Now().UnixMilli()
	res, err := h.DB.Exec(`INSERT INTO conversations (dm_key, last_message_id, created_at, updated_at) VALUES (?, 0, ?, ?)`, dmKey, now, now)
	if err != nil {
		if qErr := h.DB.QueryRow(`SELECT id FROM conversations WHERE dm_key = ?`, dmKey).Scan(&convID); qErr == nil {
			return convID, nil
		}
		return 0, err
	}
	convID, err = res.LastInsertId()
	if err != nil {
		return 0, err
	}
	_, _ = h.DB.Exec(`INSERT OR IGNORE INTO conversation_members (conversation_id, user_id, last_read_message_id, joined_at) VALUES (?, ?, 0, ?)`, convID, userA, now)
	_, _ = h.DB.Exec(`INSERT OR IGNORE INTO conversation_members (conversation_id, user_id, last_read_message_id, joined_at) VALUES (?, ?, 0, ?)`, convID, userB, now)
	return convID, nil
}

func generateInviteCode() string {
	const chars = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	b := make([]byte, 6)
	for i := range b {
		n, err := rand.Int(rand.Reader, big.NewInt(int64(len(chars))))
		if err != nil {
			b[i] = chars[i%len(chars)]
		} else {
			b[i] = chars[n.Int64()]
		}
	}
	return string(b)
}
