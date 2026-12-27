package realtime

import (
	"database/sql"
	"encoding/json"
	"net/http"
	"sync"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/gorilla/websocket"
	"spotify-clone-server/internal/auth"
)

type Envelope struct {
	Event string      `json:"event"`
	Data  interface{} `json:"data"`
}

type Client struct {
	hub    *Hub
	conn   *websocket.Conn
	userID int64
	send   chan []byte
	closed bool
	mu     sync.Mutex
}

type Hub struct {
	db            *sql.DB
	jwtSecret     string
	mu            sync.RWMutex
	userClients   map[int64]map[*Client]bool
	roomClients   map[int64]map[*Client]bool
	upgrader      websocket.Upgrader
	OnUserOffline func(userID int64)
}

func NewHub(database *sql.DB, jwtSecret string) *Hub {
	return &Hub{
		db:          database,
		jwtSecret:   jwtSecret,
		userClients: make(map[int64]map[*Client]bool),
		roomClients: make(map[int64]map[*Client]bool),
		upgrader: websocket.Upgrader{
			ReadBufferSize:  2048,
			WriteBufferSize: 2048,
			CheckOrigin:     func(r *http.Request) bool { return true },
		},
	}
}

func (h *Hub) HandleWS(c *gin.Context) {
	token := c.Query("token")
	if token == "" {
		token = auth.ExtractBearer(c.GetHeader("Authorization"))
	}
	if token == "" {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "missing token"})
		return
	}
	userID, err := auth.ParseAccessToken(h.jwtSecret, token)
	if err != nil {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "invalid token"})
		return
	}

	conn, err := h.upgrader.Upgrade(c.Writer, c.Request, nil)
	if err != nil {
		return
	}

	client := &Client{
		hub:    h,
		conn:   conn,
		userID: userID,
		send:   make(chan []byte, 64),
	}
	now := time.Now().UnixMilli()
	becameOnline := h.register(client)
	_, _ = h.db.Exec(`UPDATE users SET last_seen_at = ? WHERE id = ?`, now, userID)
	if becameOnline {
		h.broadcastPresence(userID, true, now)
	}

	// 自动订阅该用户当前所在的未关闭房间
	rows, err := h.db.Query(`
		SELECT rm.room_id FROM room_members rm
		JOIN rooms r ON r.id = rm.room_id
		WHERE rm.user_id = ? AND r.is_closed = 0`, userID)
	if err == nil {
		defer rows.Close()
		for rows.Next() {
			var rid int64
			if err := rows.Scan(&rid); err == nil {
				h.addClientToRoom(client, rid)
			}
		}
	}

	// 发送欢迎与服务器时间
	client.enqueue("connected", map[string]interface{}{
		"userId":       userID,
		"serverTimeMs": time.Now().UnixMilli(),
	})

	go client.writePump()
	go client.readPump()
}

func (h *Hub) register(c *Client) bool {
	h.mu.Lock()
	defer h.mu.Unlock()
	if h.userClients[c.userID] == nil {
		h.userClients[c.userID] = make(map[*Client]bool)
	}
	becameOnline := len(h.userClients[c.userID]) == 0
	h.userClients[c.userID][c] = true
	return becameOnline
}

func (h *Hub) unregister(c *Client) {
	becameOffline := false
	h.mu.Lock()
	if set, ok := h.userClients[c.userID]; ok {
		delete(set, c)
		if len(set) == 0 {
			delete(h.userClients, c.userID)
			becameOffline = true
		}
	}
	for rid, set := range h.roomClients {
		if _, ok := set[c]; ok {
			delete(set, c)
			if len(set) == 0 {
				delete(h.roomClients, rid)
			}
		}
	}
	h.mu.Unlock()
	c.close()
	now := time.Now().UnixMilli()
	_, _ = h.db.Exec(`UPDATE users SET last_seen_at = ? WHERE id = ?`, now, c.userID)
	if becameOffline {
		h.broadcastPresence(c.userID, false, now)
		if h.OnUserOffline != nil {
			h.OnUserOffline(c.userID)
		}
	}
}

// presenceAudience 查询所有可能展示该用户头像/在线状态的对象（锁外执行 SQL）。
func (h *Hub) presenceAudience(userID int64) []int64 {
	rows, err := h.db.Query(`
		SELECT DISTINCT other_id FROM (
			SELECT follower_id AS other_id FROM follows WHERE followee_id = ?
			UNION
			SELECT followee_id AS other_id FROM follows WHERE follower_id = ?
			UNION
			SELECT cm2.user_id AS other_id
			FROM conversation_members cm1
			JOIN conversation_members cm2 ON cm1.conversation_id = cm2.conversation_id
			WHERE cm1.user_id = ? AND cm2.user_id != ?
			UNION
			SELECT rm2.user_id AS other_id
			FROM room_members rm1
			JOIN room_members rm2 ON rm1.room_id = rm2.room_id
			JOIN rooms r ON r.id = rm1.room_id AND r.is_closed = 0
			WHERE rm1.user_id = ? AND rm2.user_id != ?
		) WHERE other_id != ?`,
		userID, userID, userID, userID, userID, userID, userID,
	)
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

func (h *Hub) broadcastPresence(userID int64, isOnline bool, lastSeenMs int64) {
	audience := h.presenceAudience(userID)
	if len(audience) == 0 {
		return
	}
	h.SendToUsers(audience, "social.presence", map[string]interface{}{
		"userId":     userID,
		"isOnline":   isOnline,
		"lastSeenMs": lastSeenMs,
	})
}

func (h *Hub) addClientToRoom(c *Client, roomID int64) {
	h.mu.Lock()
	defer h.mu.Unlock()
	if h.roomClients[roomID] == nil {
		h.roomClients[roomID] = make(map[*Client]bool)
	}
	h.roomClients[roomID][c] = true
}

func (h *Hub) JoinRoomChannel(userID, roomID int64) {
	h.mu.Lock()
	defer h.mu.Unlock()
	clients := h.userClients[userID]
	if len(clients) == 0 {
		return
	}
	if h.roomClients[roomID] == nil {
		h.roomClients[roomID] = make(map[*Client]bool)
	}
	for c := range clients {
		h.roomClients[roomID][c] = true
	}
}

func (h *Hub) LeaveRoomChannel(userID, roomID int64) {
	h.mu.Lock()
	defer h.mu.Unlock()
	set := h.roomClients[roomID]
	if set == nil {
		return
	}
	for c := range set {
		if c.userID == userID {
			delete(set, c)
		}
	}
	if len(set) == 0 {
		delete(h.roomClients, roomID)
	}
}

func (h *Hub) IsOnline(userID int64) bool {
	h.mu.RLock()
	defer h.mu.RUnlock()
	return len(h.userClients[userID]) > 0
}

func (h *Hub) SendToUser(userID int64, event string, data interface{}) {
	raw, err := json.Marshal(Envelope{Event: event, Data: data})
	if err != nil {
		return
	}
	h.mu.RLock()
	set := h.userClients[userID]
	targets := make([]*Client, 0, len(set))
	for c := range set {
		targets = append(targets, c)
	}
	h.mu.RUnlock()

	for _, c := range targets {
		c.enqueueRaw(raw)
	}
}

func (h *Hub) SendToUsers(userIDs []int64, event string, data interface{}) {
	seen := make(map[int64]bool, len(userIDs))
	for _, id := range userIDs {
		if seen[id] {
			continue
		}
		seen[id] = true
		h.SendToUser(id, event, data)
	}
}

func (h *Hub) BroadcastRoom(roomID int64, event string, data interface{}) {
	raw, err := json.Marshal(Envelope{Event: event, Data: data})
	if err != nil {
		return
	}
	h.mu.RLock()
	set := h.roomClients[roomID]
	targets := make([]*Client, 0, len(set))
	for c := range set {
		targets = append(targets, c)
	}
	h.mu.RUnlock()

	for _, c := range targets {
		c.enqueueRaw(raw)
	}
}

// BroadcastAll 向当前所有在线 WebSocket 连接广播事件（如房间大厅创建/关闭/人数变更）。
func (h *Hub) BroadcastAll(event string, data interface{}) {
	raw, err := json.Marshal(Envelope{Event: event, Data: data})
	if err != nil {
		return
	}
	h.mu.RLock()
	targets := make([]*Client, 0)
	for _, set := range h.userClients {
		for c := range set {
			targets = append(targets, c)
		}
	}
	h.mu.RUnlock()

	for _, c := range targets {
		c.enqueueRaw(raw)
	}
}

func (c *Client) enqueue(event string, data interface{}) {
	raw, err := json.Marshal(Envelope{Event: event, Data: data})
	if err != nil {
		return
	}
	c.enqueueRaw(raw)
}

func (c *Client) enqueueRaw(raw []byte) {
	c.mu.Lock()
	defer c.mu.Unlock()
	if c.closed {
		return
	}
	select {
	case c.send <- raw:
	default:
		// 慢消费者直接丢弃最旧消息避免阻塞广播
	}
}

func (c *Client) close() {
	c.mu.Lock()
	if c.closed {
		c.mu.Unlock()
		return
	}
	c.closed = true
	close(c.send)
	c.mu.Unlock()
	_ = c.conn.Close()
}

func (c *Client) readPump() {
	defer c.hub.unregister(c)
	c.conn.SetReadLimit(64 * 1024)
	_ = c.conn.SetReadDeadline(time.Now().Add(70 * time.Second))
	c.conn.SetPongHandler(func(string) error {
		_ = c.conn.SetReadDeadline(time.Now().Add(70 * time.Second))
		return nil
	})

	for {
		_, message, err := c.conn.ReadMessage()
		if err != nil {
			return
		}
		_ = c.conn.SetReadDeadline(time.Now().Add(70 * time.Second))

		var env struct {
			Event string                 `json:"event"`
			Data  map[string]interface{} `json:"data"`
		}
		if err := json.Unmarshal(message, &env); err != nil {
			continue
		}

		switch env.Event {
		case "ping":
			c.enqueue("pong", map[string]interface{}{
				"clientTimeMs": env.Data["clientTimeMs"],
				"serverTimeMs": time.Now().UnixMilli(),
			})
		case "dm.typing":
			if peerVal, ok := env.Data["peerId"].(float64); ok {
				c.hub.SendToUser(int64(peerVal), "dm.typing", map[string]interface{}{
					"conversationId": env.Data["conversationId"],
					"userId":         c.userID,
					"isTyping":       env.Data["isTyping"],
				})
			}
		case "room.subscribe":
			if ridVal, ok := env.Data["roomId"].(float64); ok {
				rid := int64(ridVal)
				var exists int
				err := c.hub.db.QueryRow(`SELECT 1 FROM room_members WHERE room_id = ? AND user_id = ?`, rid, c.userID).Scan(&exists)
				if err == nil && exists == 1 {
					c.hub.addClientToRoom(c, rid)
				}
			}
		case "room.unsubscribe":
			if ridVal, ok := env.Data["roomId"].(float64); ok {
				c.hub.LeaveRoomChannel(c.userID, int64(ridVal))
			}
		}
	}
}

func (c *Client) writePump() {
	ticker := time.NewTicker(25 * time.Second)
	defer func() {
		ticker.Stop()
		c.close()
	}()

	for {
		select {
		case msg, ok := <-c.send:
			_ = c.conn.SetWriteDeadline(time.Now().Add(10 * time.Second))
			if !ok {
				_ = c.conn.WriteMessage(websocket.CloseMessage, []byte{})
				return
			}
			if err := c.conn.WriteMessage(websocket.TextMessage, msg); err != nil {
				return
			}
		case <-ticker.C:
			_ = c.conn.SetWriteDeadline(time.Now().Add(10 * time.Second))
			if err := c.conn.WriteMessage(websocket.PingMessage, nil); err != nil {
				return
			}
		}
	}
}
