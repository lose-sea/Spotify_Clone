package handler

import (
	"database/sql"
	"encoding/json"
	"net/http"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"spotify-clone-server/internal/auth"
	"spotify-clone-server/internal/model"
)

func (h *Handler) fetchRoomDTO(roomID int64, includeDetails bool) (model.RoomDTO, error) {
	var r model.RoomDTO
	var trackJSON string
	var isPlaying, isClosed int
	err := h.DB.QueryRow(`
		SELECT r.id, r.name, r.invite_code, r.privacy, r.control_mode, r.host_user_id, u.nickname,
		       r.current_track_json, r.is_playing, r.position_ms, r.state_version, r.is_closed, r.updated_at
		FROM rooms r
		JOIN users u ON u.id = r.host_user_id
		WHERE r.id = ?`, roomID,
	).Scan(&r.RoomID, &r.Name, &r.InviteCode, &r.Privacy, &r.ControlMode, &r.HostUserID, &r.HostName,
		&trackJSON, &isPlaying, &r.PositionMs, &r.StateVersion, &isClosed, &r.UpdatedAtMs)
	if err != nil {
		return r, err
	}
	r.IsPlaying = isPlaying == 1
	r.IsClosed = isClosed == 1
	if trackJSON != "" {
		var tr model.Track
		if json.Unmarshal([]byte(trackJSON), &tr) == nil && tr.SongID != "" {
			r.CurrentTrack = &tr
		}
	}
	_ = h.DB.QueryRow(`SELECT COUNT(*) FROM room_members WHERE room_id = ?`, roomID).Scan(&r.MemberCount)

	if includeDetails {
		// 成员列表
		mRows, err := h.DB.Query(`
			SELECT rm.user_id, u.username, u.nickname, rm.joined_at
			FROM room_members rm
			JOIN users u ON u.id = rm.user_id
			WHERE rm.room_id = ?
			ORDER BY rm.joined_at ASC`, roomID)
		if err == nil {
			defer mRows.Close()
			members := make([]model.RoomMemberDTO, 0)
			for mRows.Next() {
				var m model.RoomMemberDTO
				if mRows.Scan(&m.UserID, &m.Username, &m.Nickname, &m.JoinedMs) == nil {
					m.IsHost = m.UserID == r.HostUserID
					m.IsOnline = h.Hub.IsOnline(m.UserID)
					members = append(members, m)
				}
			}
			r.Members = members
			r.MemberCount = len(members)
		}

		// 共享点歌队列
		qRows, err := h.DB.Query(`
			SELECT rq.id, rq.track_json, rq.added_by_id, u.nickname, rq.created_at
			FROM room_queue rq
			JOIN users u ON u.id = rq.added_by_id
			WHERE rq.room_id = ?
			ORDER BY rq.id ASC`, roomID)
		if err == nil {
			defer qRows.Close()
			queue := make([]model.RoomQueueItemDTO, 0)
			for qRows.Next() {
				var item model.RoomQueueItemDTO
				var tj string
				if qRows.Scan(&item.ItemID, &tj, &item.AddedByID, &item.AddedByName, &item.CreatedAtMs) == nil {
					if json.Unmarshal([]byte(tj), &item.Track) == nil {
						queue = append(queue, item)
					}
				}
			}
			r.Queue = queue
		}
	}
	return r, nil
}

func (h *Handler) ListRooms(c *gin.Context) {
	uid := auth.GetUserID(c)
	rows, err := h.DB.Query(`
		SELECT DISTINCT r.id FROM rooms r
		LEFT JOIN room_members rm ON rm.room_id = r.id AND rm.user_id = ?
		LEFT JOIN follows f1 ON f1.follower_id = ? AND f1.followee_id = r.host_user_id
		LEFT JOIN follows f2 ON f2.follower_id = r.host_user_id AND f2.followee_id = ?
		WHERE r.is_closed = 0 AND (
			r.privacy = 'public'
			OR rm.user_id IS NOT NULL
			OR (r.privacy = 'friends' AND f1.follower_id IS NOT NULL AND f2.follower_id IS NOT NULL)
		)
		ORDER BY r.updated_at DESC`, uid, uid, uid)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "加载房间列表失败"})
		return
	}
	var rids []int64
	for rows.Next() {
		var rid int64
		if rows.Scan(&rid) == nil {
			rids = append(rids, rid)
		}
	}
	_ = rows.Close()

	rooms := make([]model.RoomDTO, 0, len(rids))
	for _, rid := range rids {
		if r, re := h.fetchRoomDTO(rid, false); re == nil {
			rooms = append(rooms, r)
		}
	}
	c.JSON(http.StatusOK, gin.H{"rooms": rooms})
}

func (h *Handler) CreateRoom(c *gin.Context) {
	uid := auth.GetUserID(c)
	var req struct {
		Name         string       `json:"name"`
		Privacy      string       `json:"privacy"`
		ControlMode  string       `json:"controlMode"`
		InitialTrack *model.Track `json:"initialTrack"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "参数错误"})
		return
	}
	name := strings.TrimSpace(req.Name)
	if name == "" {
		name = "一起听音乐房"
	}
	if len([]rune(name)) > 30 {
		name = string([]rune(name)[:30])
	}
	privacy := req.Privacy
	if privacy != "public" && privacy != "friends" && privacy != "private" {
		privacy = "public"
	}
	controlMode := req.ControlMode
	if controlMode != "host_only" && controlMode != "everyone" {
		controlMode = "everyone"
	}
	trackJSON := ""
	isPlaying := 0
	if req.InitialTrack != nil && req.InitialTrack.SongID != "" {
		b, _ := json.Marshal(req.InitialTrack)
		trackJSON = string(b)
		isPlaying = 1
	}

	var code string
	for i := 0; i < 8; i++ {
		cand := generateInviteCode()
		var tmp int
		if h.DB.QueryRow(`SELECT 1 FROM rooms WHERE invite_code = ?`, cand).Scan(&tmp) != nil {
			code = cand
			break
		}
	}
	if code == "" {
		code = generateInviteCode()
	}

	now := time.Now().UnixMilli()
	res, err := h.DB.Exec(`
		INSERT INTO rooms (name, invite_code, privacy, control_mode, host_user_id, current_track_json, is_playing, position_ms, state_version, is_closed, updated_at, created_at)
		VALUES (?, ?, ?, ?, ?, ?, ?, 0, 1, 0, ?, ?)`,
		name, code, privacy, controlMode, uid, trackJSON, isPlaying, now, now,
	)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "创建房间失败"})
		return
	}
	rid, _ := res.LastInsertId()
	_, _ = h.DB.Exec(`INSERT OR REPLACE INTO room_members (room_id, user_id, joined_at) VALUES (?, ?, ?)`, rid, uid, now)
	h.Hub.JoinRoomChannel(uid, rid)

	room, _ := h.fetchRoomDTO(rid, true)
	h.Hub.BroadcastAll("room.list_updated", map[string]interface{}{"roomId": rid})
	c.JSON(http.StatusCreated, room)
}

func (h *Handler) GetRoom(c *gin.Context) {
	rid, ok := parseIDParam(c, "id")
	if !ok {
		c.JSON(http.StatusBadRequest, gin.H{"error": "无效的房间 ID"})
		return
	}
	room, err := h.fetchRoomDTO(rid, true)
	if err != nil || room.IsClosed {
		c.JSON(http.StatusNotFound, gin.H{"error": "房间不存在或已关闭"})
		return
	}
	c.JSON(http.StatusOK, room)
}

func (h *Handler) JoinRoom(c *gin.Context) {
	uid := auth.GetUserID(c)
	var req struct {
		RoomID     int64  `json:"roomId"`
		InviteCode string `json:"inviteCode"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "参数错误"})
		return
	}
	var rid int64
	if req.RoomID > 0 {
		err := h.DB.QueryRow(`SELECT id FROM rooms WHERE id = ? AND is_closed = 0`, req.RoomID).Scan(&rid)
		if err != nil {
			c.JSON(http.StatusNotFound, gin.H{"error": "房间不存在或已关闭"})
			return
		}
	} else if strings.TrimSpace(req.InviteCode) != "" {
		code := strings.ToUpper(strings.TrimSpace(req.InviteCode))
		err := h.DB.QueryRow(`SELECT id FROM rooms WHERE invite_code = ? AND is_closed = 0`, code).Scan(&rid)
		if err != nil {
			c.JSON(http.StatusNotFound, gin.H{"error": "未找到该邀请码对应的房间"})
			return
		}
	} else {
		c.JSON(http.StatusBadRequest, gin.H{"error": "请提供房间 ID 或邀请码"})
		return
	}

	now := time.Now().UnixMilli()
	_, _ = h.DB.Exec(`INSERT OR IGNORE INTO room_members (room_id, user_id, joined_at) VALUES (?, ?, ?)`, rid, uid, now)
	h.Hub.JoinRoomChannel(uid, rid)

	room, _ := h.fetchRoomDTO(rid, true)
	h.Hub.BroadcastRoom(rid, "room.state", room)
	h.Hub.BroadcastAll("room.list_updated", map[string]interface{}{"roomId": rid})
	c.JSON(http.StatusOK, room)
}

func (h *Handler) removeUserFromRoom(uid, rid int64) (closed bool, newHostID int64) {
	var hostID int64
	if err := h.DB.QueryRow(`SELECT host_user_id FROM rooms WHERE id = ? AND is_closed = 0`, rid).Scan(&hostID); err != nil {
		return true, 0
	}
	_, _ = h.DB.Exec(`DELETE FROM room_members WHERE room_id = ? AND user_id = ?`, rid, uid)
	h.Hub.LeaveRoomChannel(uid, rid)

	var remainCount int
	_ = h.DB.QueryRow(`SELECT COUNT(*) FROM room_members WHERE room_id = ?`, rid).Scan(&remainCount)
	now := time.Now().UnixMilli()
	if remainCount == 0 {
		_, _ = h.DB.Exec(`UPDATE rooms SET is_closed = 1, is_playing = 0, updated_at = ? WHERE id = ?`, now, rid)
		h.Hub.BroadcastAll("room.closed", map[string]interface{}{"roomId": rid})
		return true, 0
	}

	newHostID = hostID
	if hostID == uid {
		if err := h.DB.QueryRow(`SELECT user_id FROM room_members WHERE room_id = ? ORDER BY joined_at ASC LIMIT 1`, rid).Scan(&newHostID); err == nil && newHostID > 0 {
			_, _ = h.DB.Exec(`UPDATE rooms SET host_user_id = ?, state_version = state_version + 1, updated_at = ? WHERE id = ?`, newHostID, now, rid)
		}
	}
	room, _ := h.fetchRoomDTO(rid, true)
	h.Hub.BroadcastRoom(rid, "room.state", room)
	h.Hub.BroadcastAll("room.list_updated", map[string]interface{}{"roomId": rid})
	return false, newHostID
}

// HandleUserOffline 当用户最后一个 WebSocket 连接断开时自动将其移出所有一起听房间；无人房间自动关闭。
func (h *Handler) HandleUserOffline(uid int64) {
	rows, err := h.DB.Query(`
		SELECT rm.room_id FROM room_members rm
		JOIN rooms r ON r.id = rm.room_id
		WHERE rm.user_id = ? AND r.is_closed = 0`, uid)
	if err != nil {
		return
	}
	var rids []int64
	for rows.Next() {
		var rid int64
		if rows.Scan(&rid) == nil {
			rids = append(rids, rid)
		}
	}
	_ = rows.Close()

	for _, rid := range rids {
		h.removeUserFromRoom(uid, rid)
	}
}

func (h *Handler) LeaveRoom(c *gin.Context) {
	uid := auth.GetUserID(c)
	rid, ok := parseIDParam(c, "id")
	if !ok {
		c.JSON(http.StatusBadRequest, gin.H{"error": "无效的房间 ID"})
		return
	}
	closed, newHostID := h.removeUserFromRoom(uid, rid)
	if closed {
		c.JSON(http.StatusOK, gin.H{"closed": true})
		return
	}
	c.JSON(http.StatusOK, gin.H{"closed": false, "newHostId": newHostID})
}

func (h *Handler) RoomPlayback(c *gin.Context) {
	uid := auth.GetUserID(c)
	rid, ok := parseIDParam(c, "id")
	if !ok {
		c.JSON(http.StatusBadRequest, gin.H{"error": "无效的房间 ID"})
		return
	}
	var member int
	if err := h.DB.QueryRow(`SELECT 1 FROM room_members WHERE room_id = ? AND user_id = ?`, rid, uid).Scan(&member); err != nil {
		c.JSON(http.StatusForbidden, gin.H{"error": "你不在该房间中"})
		return
	}
	var req struct {
		Action          string       `json:"action"` // play | pause | seek | switch_track | next
		Track           *model.Track `json:"track"`
		PositionMs      int64        `json:"positionMs"`
		ExpectedVersion int64        `json:"expectedVersion"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "参数错误"})
		return
	}

	var hostID, curVersion, curPos, curUpdated int64
	var controlMode, curTrackJSON string
	var curPlaying int
	err := h.DB.QueryRow(`
		SELECT host_user_id, control_mode, current_track_json, is_playing, position_ms, state_version, updated_at
		FROM rooms WHERE id = ? AND is_closed = 0`, rid,
	).Scan(&hostID, &controlMode, &curTrackJSON, &curPlaying, &curPos, &curVersion, &curUpdated)
	if err != nil {
		c.JSON(http.StatusNotFound, gin.H{"error": "房间不存在或已关闭"})
		return
	}
	if controlMode == "host_only" && hostID != uid {
		c.JSON(http.StatusForbidden, gin.H{"error": "当前房间仅房主可以控制播放"})
		return
	}

	now := time.Now().UnixMilli()
	nextTrackJSON := curTrackJSON
	nextPlaying := curPlaying
	nextPos := req.PositionMs
	if nextPos < 0 {
		nextPos = 0
	}

	switch req.Action {
	case "play":
		nextPlaying = 1
		if req.PositionMs == 0 && curPlaying == 0 {
			nextPos = curPos
		}
	case "pause":
		nextPlaying = 0
		if req.PositionMs == 0 && curPlaying == 1 {
			nextPos = curPos + (now - curUpdated)
		}
	case "seek":
		nextPos = req.PositionMs
	case "switch_track":
		if req.Track == nil || req.Track.SongID == "" {
			c.JSON(http.StatusBadRequest, gin.H{"error": "缺少歌曲信息"})
			return
		}
		b, _ := json.Marshal(req.Track)
		nextTrackJSON = string(b)
		nextPlaying = 1
		nextPos = 0
	case "next":
		var qID int64
		var qTrackJSON string
		qErr := h.DB.QueryRow(`SELECT id, track_json FROM room_queue WHERE room_id = ? ORDER BY id ASC LIMIT 1`, rid).Scan(&qID, &qTrackJSON)
		if qErr == sql.ErrNoRows {
			c.JSON(http.StatusBadRequest, gin.H{"error": "共享队列暂无下一首歌曲，快去点歌吧"})
			return
		}
		if qErr == nil {
			_, _ = h.DB.Exec(`DELETE FROM room_queue WHERE id = ?`, qID)
			nextTrackJSON = qTrackJSON
			nextPlaying = 1
			nextPos = 0
		}
	default:
		c.JSON(http.StatusBadRequest, gin.H{"error": "未知的播放指令"})
		return
	}

	_, _ = h.DB.Exec(`
		UPDATE rooms
		SET current_track_json = ?, is_playing = ?, position_ms = ?, state_version = state_version + 1, updated_at = ?
		WHERE id = ?`,
		nextTrackJSON, nextPlaying, nextPos, now, rid,
	)
	room, _ := h.fetchRoomDTO(rid, true)
	h.Hub.BroadcastRoom(rid, "room.playback", room)
	c.JSON(http.StatusOK, room)
}

func (h *Handler) UpdateRoomSettings(c *gin.Context) {
	uid := auth.GetUserID(c)
	rid, ok := parseIDParam(c, "id")
	if !ok {
		c.JSON(http.StatusBadRequest, gin.H{"error": "无效的房间 ID"})
		return
	}
	var hostID int64
	if err := h.DB.QueryRow(`SELECT host_user_id FROM rooms WHERE id = ? AND is_closed = 0`, rid).Scan(&hostID); err != nil {
		c.JSON(http.StatusNotFound, gin.H{"error": "房间不存在"})
		return
	}
	if hostID != uid {
		c.JSON(http.StatusForbidden, gin.H{"error": "只有房主可以修改房间设置"})
		return
	}
	var req struct {
		ControlMode *string `json:"controlMode"`
		Privacy     *string `json:"privacy"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "参数错误"})
		return
	}
	now := time.Now().UnixMilli()
	if req.ControlMode != nil && (*req.ControlMode == "host_only" || *req.ControlMode == "everyone") {
		_, _ = h.DB.Exec(`UPDATE rooms SET control_mode = ?, state_version = state_version + 1, updated_at = ? WHERE id = ?`, *req.ControlMode, now, rid)
	}
	if req.Privacy != nil && (*req.Privacy == "public" || *req.Privacy == "friends" || *req.Privacy == "private") {
		_, _ = h.DB.Exec(`UPDATE rooms SET privacy = ?, state_version = state_version + 1, updated_at = ? WHERE id = ?`, *req.Privacy, now, rid)
	}
	room, _ := h.fetchRoomDTO(rid, true)
	h.Hub.BroadcastRoom(rid, "room.state", room)
	h.Hub.BroadcastAll("room.list_updated", map[string]interface{}{"roomId": rid})
	c.JSON(http.StatusOK, room)
}

func (h *Handler) AddRoomQueueItem(c *gin.Context) {
	uid := auth.GetUserID(c)
	rid, ok := parseIDParam(c, "id")
	if !ok {
		c.JSON(http.StatusBadRequest, gin.H{"error": "无效的房间 ID"})
		return
	}
	var member int
	if err := h.DB.QueryRow(`SELECT 1 FROM room_members WHERE room_id = ? AND user_id = ?`, rid, uid).Scan(&member); err != nil {
		c.JSON(http.StatusForbidden, gin.H{"error": "你不在该房间中"})
		return
	}
	var req struct {
		Track model.Track `json:"track"`
	}
	if err := c.ShouldBindJSON(&req); err != nil || req.Track.SongID == "" {
		c.JSON(http.StatusBadRequest, gin.H{"error": "缺少歌曲信息"})
		return
	}
	b, _ := json.Marshal(req.Track)
	now := time.Now().UnixMilli()
	_, err := h.DB.Exec(`INSERT INTO room_queue (room_id, track_json, added_by_id, created_at) VALUES (?, ?, ?, ?)`, rid, string(b), uid, now)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "添加队列失败"})
		return
	}
	// 如果当前房间没有播放曲目，自动开始播放这首
	var curTrack string
	_ = h.DB.QueryRow(`SELECT current_track_json FROM rooms WHERE id = ?`, rid).Scan(&curTrack)
	if curTrack == "" {
		_, _ = h.DB.Exec(`UPDATE rooms SET current_track_json = ?, is_playing = 1, position_ms = 0, state_version = state_version + 1, updated_at = ? WHERE id = ?`, string(b), now, rid)
	}
	room, _ := h.fetchRoomDTO(rid, true)
	h.Hub.BroadcastRoom(rid, "room.state", room)
	c.JSON(http.StatusOK, gin.H{"queue": room.Queue, "room": room})
}

func (h *Handler) RemoveRoomQueueItem(c *gin.Context) {
	uid := auth.GetUserID(c)
	rid, ok := parseIDParam(c, "id")
	itemID, ok2 := parseIDParam(c, "itemId")
	if !ok || !ok2 {
		c.JSON(http.StatusBadRequest, gin.H{"error": "参数错误"})
		return
	}
	var member int
	if err := h.DB.QueryRow(`SELECT 1 FROM room_members WHERE room_id = ? AND user_id = ?`, rid, uid).Scan(&member); err != nil {
		c.JSON(http.StatusForbidden, gin.H{"error": "你不在该房间中"})
		return
	}
	_, _ = h.DB.Exec(`DELETE FROM room_queue WHERE id = ? AND room_id = ?`, itemID, rid)
	room, _ := h.fetchRoomDTO(rid, true)
	h.Hub.BroadcastRoom(rid, "room.state", room)
	c.JSON(http.StatusOK, gin.H{"queue": room.Queue, "room": room})
}

func (h *Handler) ListRoomMessages(c *gin.Context) {
	rid, ok := parseIDParam(c, "id")
	if !ok {
		c.JSON(http.StatusBadRequest, gin.H{"error": "无效的房间 ID"})
		return
	}
	rows, err := h.DB.Query(`SELECT id FROM messages WHERE room_id = ? ORDER BY id ASC LIMIT 200`, rid)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "获取房内消息失败"})
		return
	}
	var mids []int64
	for rows.Next() {
		var mid int64
		if rows.Scan(&mid) == nil {
			mids = append(mids, mid)
		}
	}
	_ = rows.Close()

	msgs := make([]model.MessageDTO, 0, len(mids))
	for _, mid := range mids {
		if m, me := h.fetchMessageByID(mid); me == nil {
			msgs = append(msgs, m)
		}
	}
	c.JSON(http.StatusOK, gin.H{"messages": msgs})
}

func (h *Handler) SendRoomMessage(c *gin.Context) {
	uid := auth.GetUserID(c)
	rid, ok := parseIDParam(c, "id")
	if !ok {
		c.JSON(http.StatusBadRequest, gin.H{"error": "无效的房间 ID"})
		return
	}
	var member int
	if err := h.DB.QueryRow(`SELECT 1 FROM room_members WHERE room_id = ? AND user_id = ?`, rid, uid).Scan(&member); err != nil {
		c.JSON(http.StatusForbidden, gin.H{"error": "请先加入房间"})
		return
	}
	var req struct {
		ClientMsgID string                 `json:"clientMsgId"`
		Type        string                 `json:"type"`
		Body        string                 `json:"body"`
		Payload     map[string]interface{} `json:"payload"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "参数错误"})
		return
	}
	body := strings.TrimSpace(req.Body)
	if body == "" {
		c.JSON(http.StatusBadRequest, gin.H{"error": "消息内容不能为空"})
		return
	}
	msgType := strings.TrimSpace(req.Type)
	if msgType == "" {
		msgType = "text"
	}
	clientMsgID := strings.TrimSpace(req.ClientMsgID)
	if clientMsgID == "" {
		clientMsgID = generateInviteCode() + "-" + time.Now().Format("150405.000")
	}
	payloadJSON := ""
	if len(req.Payload) > 0 {
		b, _ := json.Marshal(req.Payload)
		payloadJSON = string(b)
	}
	now := time.Now().UnixMilli()
	res, err := h.DB.Exec(`
		INSERT INTO messages (room_id, client_msg_id, sender_id, type, body, payload_json, created_at)
		VALUES (?, ?, ?, ?, ?, ?, ?)`,
		rid, clientMsgID, uid, msgType, body, payloadJSON, now,
	)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "发送失败"})
		return
	}
	msgID, _ := res.LastInsertId()
	msg, _ := h.fetchMessageByID(msgID)
	h.Hub.BroadcastRoom(rid, "room.chat", msg)
	c.JSON(http.StatusCreated, msg)
}
