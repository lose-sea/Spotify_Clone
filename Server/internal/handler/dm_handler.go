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

func (h *Handler) fetchConversationDTO(convID, viewerID int64) (model.ConversationDTO, error) {
	var dto model.ConversationDTO
	dto.ConversationID = convID
	var lastMsgID, lastReadID int64
	if err := h.DB.QueryRow(`SELECT last_message_id, updated_at FROM conversations WHERE id = ?`, convID).Scan(&lastMsgID, &dto.UpdatedAtMs); err != nil {
		return dto, err
	}
	_ = h.DB.QueryRow(`SELECT last_read_message_id FROM conversation_members WHERE conversation_id = ? AND user_id = ?`, convID, viewerID).Scan(&lastReadID)

	var peerID int64
	if err := h.DB.QueryRow(`SELECT user_id FROM conversation_members WHERE conversation_id = ? AND user_id != ? LIMIT 1`, convID, viewerID).Scan(&peerID); err != nil {
		return dto, err
	}
	peer, err := h.fetchUserDTO(peerID, viewerID, false)
	if err != nil {
		return dto, err
	}
	dto.Peer = peer

	if lastMsgID > 0 {
		if msg, err := h.fetchMessageByID(lastMsgID); err == nil {
			dto.LastMessage = &msg
		}
	}
	_ = h.DB.QueryRow(`
		SELECT COUNT(*) FROM messages
		WHERE conversation_id = ? AND id > ? AND sender_id != ?`,
		convID, lastReadID, viewerID).Scan(&dto.UnreadCount)
	return dto, nil
}

func (h *Handler) ListConversations(c *gin.Context) {
	uid := auth.GetUserID(c)
	rows, err := h.DB.Query(`
		SELECT c.id FROM conversations c
		JOIN conversation_members cm ON cm.conversation_id = c.id
		WHERE cm.user_id = ?
		ORDER BY c.updated_at DESC`, uid)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "加载会话列表失败"})
		return
	}
	var cids []int64
	for rows.Next() {
		var cid int64
		if rows.Scan(&cid) == nil {
			cids = append(cids, cid)
		}
	}
	_ = rows.Close()

	convs := make([]model.ConversationDTO, 0, len(cids))
	var totalUnread int64
	for _, cid := range cids {
		if dto, err := h.fetchConversationDTO(cid, uid); err == nil {
			totalUnread += dto.UnreadCount
			convs = append(convs, dto)
		}
	}
	c.JSON(http.StatusOK, gin.H{"conversations": convs, "totalUnread": totalUnread})
}

func (h *Handler) OpenConversation(c *gin.Context) {
	uid := auth.GetUserID(c)
	var req struct {
		PeerID int64 `json:"peerId"`
	}
	if err := c.ShouldBindJSON(&req); err != nil || req.PeerID <= 0 || req.PeerID == uid {
		c.JSON(http.StatusBadRequest, gin.H{"error": "无效的聊天对象"})
		return
	}
	var exists int
	if err := h.DB.QueryRow(`SELECT 1 FROM users WHERE id = ?`, req.PeerID).Scan(&exists); err != nil {
		c.JSON(http.StatusNotFound, gin.H{"error": "用户不存在"})
		return
	}
	convID, err := h.ensureConversation(uid, req.PeerID)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "创建会话失败"})
		return
	}
	dto, err := h.fetchConversationDTO(convID, uid)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "加载会话失败"})
		return
	}
	c.JSON(http.StatusOK, dto)
}

func (h *Handler) ListMessages(c *gin.Context) {
	uid := auth.GetUserID(c)
	convID, ok := parseIDParam(c, "id")
	if !ok {
		c.JSON(http.StatusBadRequest, gin.H{"error": "无效的会话 ID"})
		return
	}
	var member int
	if err := h.DB.QueryRow(`SELECT 1 FROM conversation_members WHERE conversation_id = ? AND user_id = ?`, convID, uid).Scan(&member); err != nil {
		c.JSON(http.StatusForbidden, gin.H{"error": "无权访问该会话"})
		return
	}
	rows, err := h.DB.Query(`
		SELECT id FROM messages WHERE conversation_id = ? ORDER BY id ASC LIMIT 200`, convID)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "获取消息失败"})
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

func (h *Handler) SendMessage(c *gin.Context) {
	uid := auth.GetUserID(c)
	convID, ok := parseIDParam(c, "id")
	if !ok {
		c.JSON(http.StatusBadRequest, gin.H{"error": "无效的会话 ID"})
		return
	}
	var member int
	if err := h.DB.QueryRow(`SELECT 1 FROM conversation_members WHERE conversation_id = ? AND user_id = ?`, convID, uid).Scan(&member); err != nil {
		c.JSON(http.StatusForbidden, gin.H{"error": "无权发送消息"})
		return
	}
	var req struct {
		ClientMsgID string                 `json:"clientMsgId"`
		Type        string                 `json:"type"`
		Body        string                 `json:"body"`
		Payload     map[string]interface{} `json:"payload"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "消息格式错误"})
		return
	}
	msgType := strings.TrimSpace(req.Type)
	if msgType == "" {
		msgType = "text"
	}
	if msgType != "text" && msgType != "track_share" && msgType != "room_invite" {
		c.JSON(http.StatusBadRequest, gin.H{"error": "不支持的消息类型"})
		return
	}
	body := strings.TrimSpace(req.Body)
	if msgType == "text" && body == "" {
		c.JSON(http.StatusBadRequest, gin.H{"error": "消息内容不能为空"})
		return
	}
	clientMsgID := strings.TrimSpace(req.ClientMsgID)
	if clientMsgID == "" {
		clientMsgID = generateInviteCode() + "-" + time.Now().Format("150405.000")
	}

	// 幂等去重
	var existID int64
	if err := h.DB.QueryRow(`SELECT id FROM messages WHERE sender_id = ? AND client_msg_id = ?`, uid, clientMsgID).Scan(&existID); err == nil && existID > 0 {
		msg, _ := h.fetchMessageByID(existID)
		c.JSON(http.StatusOK, msg)
		return
	}

	payloadJSON := ""
	if len(req.Payload) > 0 {
		b, _ := json.Marshal(req.Payload)
		payloadJSON = string(b)
	}
	now := time.Now().UnixMilli()
	res, err := h.DB.Exec(`
		INSERT INTO messages (conversation_id, client_msg_id, sender_id, type, body, payload_json, created_at)
		VALUES (?, ?, ?, ?, ?, ?, ?)`,
		convID, clientMsgID, uid, msgType, body, payloadJSON, now,
	)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "发送消息失败"})
		return
	}
	msgID, _ := res.LastInsertId()
	_, _ = h.DB.Exec(`UPDATE conversations SET last_message_id = ?, updated_at = ? WHERE id = ?`, msgID, now, convID)
	_, _ = h.DB.Exec(`UPDATE conversation_members SET last_read_message_id = ? WHERE conversation_id = ? AND user_id = ?`, msgID, convID, uid)

	msg, _ := h.fetchMessageByID(msgID)

	var peerID int64
	_ = h.DB.QueryRow(`SELECT user_id FROM conversation_members WHERE conversation_id = ? AND user_id != ? LIMIT 1`, convID, uid).Scan(&peerID)
	h.Hub.SendToUsers([]int64{uid, peerID}, "dm.message", msg)

	c.JSON(http.StatusCreated, msg)
}

func (h *Handler) MarkConversationRead(c *gin.Context) {
	uid := auth.GetUserID(c)
	convID, ok := parseIDParam(c, "id")
	if !ok {
		c.JSON(http.StatusBadRequest, gin.H{"error": "无效的会话 ID"})
		return
	}
	var req struct {
		LastReadMessageID int64 `json:"lastReadMessageId"`
	}
	_ = c.ShouldBindJSON(&req)
	target := req.LastReadMessageID
	if target <= 0 {
		_ = h.DB.QueryRow(`SELECT last_message_id FROM conversations WHERE id = ?`, convID).Scan(&target)
	}
	_, _ = h.DB.Exec(`
		UPDATE conversation_members SET last_read_message_id = MAX(last_read_message_id, ?)
		WHERE conversation_id = ? AND user_id = ?`, target, convID, uid)
	c.JSON(http.StatusOK, gin.H{"ok": true, "lastReadMessageId": target})
}
