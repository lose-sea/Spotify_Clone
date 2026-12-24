package handler

import (
	"encoding/json"
	"net/http"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"spotify-clone-server/internal/auth"
	"spotify-clone-server/internal/model"
)

func (h *Handler) GetMe(c *gin.Context) {
	uid := auth.GetUserID(c)
	u, err := h.fetchUserDTO(uid, uid, true)
	if err != nil {
		c.JSON(http.StatusNotFound, gin.H{"error": "用户不存在"})
		return
	}
	c.JSON(http.StatusOK, u)
}

func (h *Handler) UpdateMe(c *gin.Context) {
	uid := auth.GetUserID(c)
	var req struct {
		Nickname *string `json:"nickname"`
		Bio      *string `json:"bio"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "参数错误"})
		return
	}
	now := time.Now().UnixMilli()
	if req.Nickname != nil {
		nick := strings.TrimSpace(*req.Nickname)
		if nick == "" || len([]rune(nick)) > 32 {
			c.JSON(http.StatusBadRequest, gin.H{"error": "昵称长度需在 1-32 字之间"})
			return
		}
		_, _ = h.DB.Exec(`UPDATE users SET nickname = ?, updated_at = ? WHERE id = ?`, nick, now, uid)
	}
	if req.Bio != nil {
		bio := strings.TrimSpace(*req.Bio)
		if len([]rune(bio)) > 160 {
			bio = string([]rune(bio)[:160])
		}
		_, _ = h.DB.Exec(`UPDATE users SET bio = ?, updated_at = ? WHERE id = ?`, bio, now, uid)
	}
	u, err := h.fetchUserDTO(uid, uid, true)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "更新失败"})
		return
	}
	c.JSON(http.StatusOK, u)
}

func (h *Handler) SearchUsers(c *gin.Context) {
	uid := auth.GetUserID(c)
	q := strings.ToLower(strings.TrimSpace(c.Query("q")))
	var rQuery string
	var args []interface{}
	if q == "" {
		rQuery = `SELECT id FROM users WHERE id != ? ORDER BY last_seen_at DESC LIMIT 30`
		args = []interface{}{uid}
	} else {
		like := "%" + q + "%"
		rQuery = `
			SELECT id FROM users
			WHERE id != ? AND (username_lower LIKE ? OR LOWER(nickname) LIKE ?)
			ORDER BY last_seen_at DESC LIMIT 30`
		args = []interface{}{uid, like, like}
	}
	rows, err := h.DB.Query(rQuery, args...)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
		return
	}
	var ids []int64
	for rows.Next() {
		var id int64
		if rows.Scan(&id) == nil {
			ids = append(ids, id)
		}
	}
	_ = rows.Close()

	users := make([]model.UserDTO, 0, len(ids))
	for _, id := range ids {
		if u, ue := h.fetchUserDTO(id, uid, false); ue == nil {
			users = append(users, u)
		}
	}
	c.JSON(http.StatusOK, gin.H{"users": users})
}

func (h *Handler) GetUserProfile(c *gin.Context) {
	viewerID := auth.GetUserID(c)
	targetID, ok := parseIDParam(c, "id")
	if !ok {
		c.JSON(http.StatusBadRequest, gin.H{"error": "无效的用户 ID"})
		return
	}
	u, err := h.fetchUserDTO(targetID, viewerID, viewerID == targetID)
	if err != nil {
		c.JSON(http.StatusNotFound, gin.H{"error": "用户不存在"})
		return
	}
	c.JSON(http.StatusOK, u)
}

func (h *Handler) FollowUser(c *gin.Context) {
	uid := auth.GetUserID(c)
	targetID, ok := parseIDParam(c, "userId")
	if !ok || targetID == uid {
		c.JSON(http.StatusBadRequest, gin.H{"error": "无效的关注对象"})
		return
	}
	var exists int
	if err := h.DB.QueryRow(`SELECT 1 FROM users WHERE id = ?`, targetID).Scan(&exists); err != nil {
		c.JSON(http.StatusNotFound, gin.H{"error": "用户不存在"})
		return
	}
	now := time.Now().UnixMilli()
	_, _ = h.DB.Exec(`INSERT OR IGNORE INTO follows (follower_id, followee_id, created_at) VALUES (?, ?, ?)`, uid, targetID, now)

	var mutual int
	isFriend := h.DB.QueryRow(`SELECT 1 FROM follows WHERE follower_id = ? AND followee_id = ?`, targetID, uid).Scan(&mutual) == nil
	msg := "已关注"
	if isFriend {
		msg = "已互相关注，成为好友"
	}
	h.Hub.SendToUser(targetID, "social.follow", map[string]interface{}{
		"fromUserId": uid,
		"isFriend":   isFriend,
	})
	c.JSON(http.StatusOK, gin.H{"isFollowing": true, "isFriend": isFriend, "message": msg})
}

func (h *Handler) UnfollowUser(c *gin.Context) {
	uid := auth.GetUserID(c)
	targetID, ok := parseIDParam(c, "userId")
	if !ok {
		c.JSON(http.StatusBadRequest, gin.H{"error": "无效的用户 ID"})
		return
	}
	_, _ = h.DB.Exec(`DELETE FROM follows WHERE follower_id = ? AND followee_id = ?`, uid, targetID)
	c.JSON(http.StatusOK, gin.H{"isFollowing": false, "isFriend": false})
}

func (h *Handler) listUsersByQuery(c *gin.Context, uid int64, query string, args ...interface{}) {
	rows, err := h.DB.Query(query, args...)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "查询失败"})
		return
	}
	var ids []int64
	for rows.Next() {
		var id int64
		if rows.Scan(&id) == nil {
			ids = append(ids, id)
		}
	}
	_ = rows.Close()

	users := make([]model.UserDTO, 0, len(ids))
	for _, id := range ids {
		if u, ue := h.fetchUserDTO(id, uid, false); ue == nil && !u.IsBlocked {
			users = append(users, u)
		}
	}
	c.JSON(http.StatusOK, gin.H{"users": users})
}

func (h *Handler) GetFriends(c *gin.Context) {
	uid := auth.GetUserID(c)
	h.listUsersByQuery(c, uid, `
		SELECT f1.followee_id FROM follows f1
		JOIN follows f2 ON f1.follower_id = f2.followee_id AND f1.followee_id = f2.follower_id
		WHERE f1.follower_id = ?
		ORDER BY f1.created_at DESC`, uid)
}

func (h *Handler) GetFollowing(c *gin.Context) {
	uid := auth.GetUserID(c)
	h.listUsersByQuery(c, uid, `SELECT followee_id FROM follows WHERE follower_id = ? ORDER BY created_at DESC`, uid)
}

func (h *Handler) GetFollowers(c *gin.Context) {
	uid := auth.GetUserID(c)
	h.listUsersByQuery(c, uid, `SELECT follower_id FROM follows WHERE followee_id = ? ORDER BY created_at DESC`, uid)
}

func (h *Handler) GetActivity(c *gin.Context) {
	uid := auth.GetUserID(c)
	h.listUsersByQuery(c, uid, `
		SELECT DISTINCT u.id FROM users u
		JOIN follows f ON f.followee_id = u.id AND f.follower_id = ?
		LEFT JOIN now_playing np ON np.user_id = u.id
		ORDER BY COALESCE(np.updated_at, u.last_seen_at) DESC
		LIMIT 30`, uid)
}

func (h *Handler) BlockUser(c *gin.Context) {
	uid := auth.GetUserID(c)
	targetID, ok := parseIDParam(c, "userId")
	if !ok || targetID == uid {
		c.JSON(http.StatusBadRequest, gin.H{"error": "无效的用户 ID"})
		return
	}
	now := time.Now().UnixMilli()
	_, _ = h.DB.Exec(`INSERT OR IGNORE INTO blocks (blocker_id, blocked_id, created_at) VALUES (?, ?, ?)`, uid, targetID, now)
	_, _ = h.DB.Exec(`DELETE FROM follows WHERE (follower_id = ? AND followee_id = ?) OR (follower_id = ? AND followee_id = ?)`, uid, targetID, targetID, uid)
	c.JSON(http.StatusOK, gin.H{"ok": true})
}

func (h *Handler) UnblockUser(c *gin.Context) {
	uid := auth.GetUserID(c)
	targetID, ok := parseIDParam(c, "userId")
	if !ok {
		c.JSON(http.StatusBadRequest, gin.H{"error": "无效的用户 ID"})
		return
	}
	_, _ = h.DB.Exec(`DELETE FROM blocks WHERE blocker_id = ? AND blocked_id = ?`, uid, targetID)
	c.JSON(http.StatusOK, gin.H{"ok": true})
}

func (h *Handler) UpdateStatus(c *gin.Context) {
	uid := auth.GetUserID(c)
	var req struct {
		Emoji  string `json:"emoji"`
		Text   string `json:"text"`
		IsBusy bool   `json:"isBusy"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "参数错误"})
		return
	}
	emoji := strings.TrimSpace(req.Emoji)
	text := strings.TrimSpace(req.Text)
	if len([]rune(text)) > 40 {
		text = string([]rune(text)[:40])
	}
	busy := 0
	if req.IsBusy {
		busy = 1
	}
	now := time.Now().UnixMilli()
	_, _ = h.DB.Exec(`
		UPDATE users SET status_emoji = ?, status_text = ?, status_busy = ?, status_updated_at = ?, updated_at = ?
		WHERE id = ?`, emoji, text, busy, now, now, uid)

	status := &model.UserStatus{Emoji: emoji, Text: text, IsBusy: req.IsBusy, UpdatedAt: now}
	h.Hub.SendToUsers(h.friendIDsOf(uid), "social.status", map[string]interface{}{
		"userId": uid,
		"status": status,
	})
	c.JSON(http.StatusOK, status)
}

func (h *Handler) ClearStatus(c *gin.Context) {
	uid := auth.GetUserID(c)
	now := time.Now().UnixMilli()
	_, _ = h.DB.Exec(`UPDATE users SET status_emoji = '', status_text = '', status_busy = 0, status_updated_at = ?, updated_at = ? WHERE id = ?`, now, now, uid)
	h.Hub.SendToUsers(h.friendIDsOf(uid), "social.status", map[string]interface{}{
		"userId": uid,
		"status": nil,
	})
	c.JSON(http.StatusOK, gin.H{"ok": true})
}

func (h *Handler) UpdateNowPlaying(c *gin.Context) {
	uid := auth.GetUserID(c)
	var req struct {
		Track      *model.Track `json:"track"`
		IsPlaying  bool         `json:"isPlaying"`
		PositionMs int64        `json:"positionMs"`
		Visibility string       `json:"visibility"`
		Incognito  *bool        `json:"incognito"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "参数错误"})
		return
	}
	vis := req.Visibility
	if vis != "public" && vis != "friends" && vis != "private" {
		vis = "friends"
	}
	incog := 0
	if req.Incognito != nil && *req.Incognito {
		incog = 1
	} else if req.Incognito == nil {
		_ = h.DB.QueryRow(`SELECT incognito FROM now_playing WHERE user_id = ?`, uid).Scan(&incog)
	}
	playing := 0
	if req.IsPlaying {
		playing = 1
	}
	trackJSON := ""
	if req.Track != nil && req.Track.SongID != "" {
		b, _ := json.Marshal(req.Track)
		trackJSON = string(b)
	}
	now := time.Now().UnixMilli()
	_, _ = h.DB.Exec(`
		INSERT INTO now_playing (user_id, track_json, is_playing, position_ms, visibility, incognito, updated_at)
		VALUES (?, ?, ?, ?, ?, ?, ?)
		ON CONFLICT(user_id) DO UPDATE SET
			track_json = excluded.track_json,
			is_playing = excluded.is_playing,
			position_ms = excluded.position_ms,
			visibility = excluded.visibility,
			incognito = excluded.incognito,
			updated_at = excluded.updated_at`,
		uid, trackJSON, playing, req.PositionMs, vis, incog, now,
	)

	if incog == 0 && vis != "private" {
		h.Hub.SendToUsers(h.friendIDsOf(uid), "social.now_playing", map[string]interface{}{
			"userId": uid,
			"nowPlaying": model.NowPlaying{
				Track:       req.Track,
				IsPlaying:   req.IsPlaying,
				PositionMs:  req.PositionMs,
				Visibility:  vis,
				Incognito:   false,
				UpdatedAtMs: now,
			},
		})
	}
	c.JSON(http.StatusOK, gin.H{"ok": true, "updatedAtMs": now, "incognito": incog == 1, "visibility": vis})
}
