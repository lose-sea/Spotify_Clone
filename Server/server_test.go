package main

import (
	"bytes"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/gorilla/websocket"
	"spotify-clone-server/internal/config"
	"spotify-clone-server/internal/db"
	"spotify-clone-server/internal/model"
)

func TestFullSocialAndListenTogetherFlow(t *testing.T) {
	gin.SetMode(gin.TestMode)
	database, err := db.Open(":memory:")
	if err != nil {
		t.Fatalf("open db: %v", err)
	}
	defer database.Close()

	if err := db.Seed(database); err != nil {
		t.Fatalf("seed db: %v", err)
	}
	// Verify seed is idempotent
	if err := db.Seed(database); err != nil {
		t.Fatalf("seed idempotent: %v", err)
	}

	cfg := &config.Config{Port: "0", DBPath: ":memory:", JWTSecret: "test-secret"}
	router, _ := NewRouter(database, cfg)
	ts := httptest.NewServer(router)
	defer ts.Close()

	doJSON := func(method, path, token string, body interface{}) (int, []byte) {
		t.Helper()
		var buf bytes.Buffer
		if body != nil {
			_ = json.NewEncoder(&buf).Encode(body)
		}
		req, _ := http.NewRequest(method, ts.URL+path, &buf)
		req.Header.Set("Content-Type", "application/json")
		if token != "" {
			req.Header.Set("Authorization", "Bearer "+token)
		}
		resp, err := http.DefaultClient.Do(req)
		if err != nil {
			t.Fatalf("%s %s failed: %v", method, path, err)
		}
		defer resp.Body.Close()
		var out bytes.Buffer
		_, _ = out.ReadFrom(resp.Body)
		return resp.StatusCode, out.Bytes()
	}

	// 1. Health check
	code, _ := doJSON("GET", "/health", "", nil)
	if code != 200 {
		t.Fatalf("expected health 200, got %d", code)
	}

	// 2. Demo login
	code, raw := doJSON("POST", "/api/v1/auth/demo", "", nil)
	if code != 200 {
		t.Fatalf("demo login failed: %d %s", code, raw)
	}
	var demoAuth model.AuthResponse
	if err := json.Unmarshal(raw, &demoAuth); err != nil || demoAuth.AccessToken == "" {
		t.Fatalf("invalid demo auth response: %s", raw)
	}

	// 3. Seeded friends & rooms visible
	code, raw = doJSON("GET", "/api/v1/social/friends", demoAuth.AccessToken, nil)
	if code != 200 || !strings.Contains(string(raw), "alice_music") {
		t.Fatalf("expected seeded friends, got %d %s", code, raw)
	}
	code, raw = doJSON("GET", "/api/v1/rooms", demoAuth.AccessToken, nil)
	if code != 200 || !strings.Contains(string(raw), "SPOT26") {
		t.Fatalf("expected seeded room SPOT26, got %d %s", code, raw)
	}

	// 4. Register a new user & mutual follow with demo
	code, raw = doJSON("POST", "/api/v1/auth/register", "", map[string]string{
		"username": "charlie_test",
		"password": "Password123",
		"nickname": "Charlie",
	})
	if code != 201 {
		t.Fatalf("register failed: %d %s", code, raw)
	}
	var charlieAuth model.AuthResponse
	_ = json.Unmarshal(raw, &charlieAuth)

	code, raw = doJSON("POST", fmt.Sprintf("/api/v1/social/follow/%d", demoAuth.User.UserID), charlieAuth.AccessToken, nil)
	if code != 200 || !strings.Contains(string(raw), `"isFollowing":true`) {
		t.Fatalf("follow failed: %d %s", code, raw)
	}
	code, raw = doJSON("POST", fmt.Sprintf("/api/v1/social/follow/%d", charlieAuth.User.UserID), demoAuth.AccessToken, nil)
	if code != 200 || !strings.Contains(string(raw), `"isFriend":true`) {
		t.Fatalf("mutual follow failed: %d %s", code, raw)
	}
	// Mutual follow auto-sends DM "我们已经互相关注" to the original follower (charlie) with unread >= 1
	code, raw = doJSON("GET", "/api/v1/dm/conversations", charlieAuth.AccessToken, nil)
	if code != 200 || !strings.Contains(string(raw), "我们已经互相关注") || !strings.Contains(string(raw), `"totalUnread":1`) {
		t.Fatalf("expected mutual-follow greeting DM for charlie, got %d %s", code, raw)
	}

	// 5. WebSocket ping/pong & room sync broadcast
	wsURL := "ws" + strings.TrimPrefix(ts.URL, "http") + "/ws?token=" + demoAuth.AccessToken
	wsConn, _, err := websocket.DefaultDialer.Dial(wsURL, nil)
	if err != nil {
		t.Fatalf("ws dial failed: %v", err)
	}
	defer wsConn.Close()
	_ = wsConn.SetReadDeadline(time.Now().Add(3 * time.Second))

	// Consume connected
	_, _, err = wsConn.ReadMessage()
	if err != nil {
		t.Fatalf("ws connected read failed: %v", err)
	}
	_ = wsConn.WriteJSON(map[string]interface{}{"event": "ping", "data": map[string]interface{}{"clientTimeMs": time.Now().UnixMilli()}})
	_, msg, err := wsConn.ReadMessage()
	if err != nil || !strings.Contains(string(msg), `"pong"`) {
		t.Fatalf("expected pong, got err=%v msg=%s", err, msg)
	}

	// 5b. Real-time presence push when mutual friend connects & disconnects
	waitPresence := func(wantUserID int64, wantOnline bool) {
		t.Helper()
		_ = wsConn.SetReadDeadline(time.Now().Add(3 * time.Second))
		for i := 0; i < 6; i++ {
			_, rawMsg, rErr := wsConn.ReadMessage()
			if rErr != nil {
				t.Fatalf("wait presence (online=%v) failed: %v", wantOnline, rErr)
			}
			var env struct {
				Event string `json:"event"`
				Data  struct {
					UserID   int64 `json:"userId"`
					IsOnline bool  `json:"isOnline"`
				} `json:"data"`
			}
			if json.Unmarshal(rawMsg, &env) == nil && env.Event == "social.presence" && env.Data.UserID == wantUserID && env.Data.IsOnline == wantOnline {
				return
			}
		}
		t.Fatalf("did not receive social.presence for user=%d online=%v", wantUserID, wantOnline)
	}

	charlieWSURL := "ws" + strings.TrimPrefix(ts.URL, "http") + "/ws?token=" + charlieAuth.AccessToken
	charlieWS, _, err := websocket.DefaultDialer.Dial(charlieWSURL, nil)
	if err != nil {
		t.Fatalf("charlie ws dial failed: %v", err)
	}
	waitPresence(charlieAuth.User.UserID, true)
	_ = charlieWS.Close()
	waitPresence(charlieAuth.User.UserID, false)

	// 6. Open DM and send idempotent message
	code, raw = doJSON("POST", "/api/v1/dm/conversations", demoAuth.AccessToken, map[string]int64{"peerId": charlieAuth.User.UserID})
	if code != 200 {
		t.Fatalf("open conv failed: %d %s", code, raw)
	}
	var conv model.ConversationDTO
	_ = json.Unmarshal(raw, &conv)
	code, raw = doJSON("POST", fmt.Sprintf("/api/v1/dm/conversations/%d/messages", conv.ConversationID), demoAuth.AccessToken, map[string]interface{}{
		"clientMsgId": "cid-1",
		"type":        "text",
		"body":        "Hello Charlie!",
	})
	if code != 201 {
		t.Fatalf("send dm failed: %d %s", code, raw)
	}
	// Duplicate clientMsgId returns 200 with same message
	code, _ = doJSON("POST", fmt.Sprintf("/api/v1/dm/conversations/%d/messages", conv.ConversationID), demoAuth.AccessToken, map[string]interface{}{
		"clientMsgId": "cid-1",
		"type":        "text",
		"body":        "Hello Charlie!",
	})
	if code != 200 {
		t.Fatalf("expected idempotent 200, got %d", code)
	}

	// 7. Create room, join by invite code, switch track, add queue, host leave transfers ownership
	code, raw = doJSON("POST", "/api/v1/rooms", demoAuth.AccessToken, map[string]interface{}{
		"name":        "测试一起听",
		"privacy":     "public",
		"controlMode": "host_only",
	})
	if code != 201 {
		t.Fatalf("create room failed: %d %s", code, raw)
	}
	var room model.RoomDTO
	_ = json.Unmarshal(raw, &room)

	code, raw = doJSON("POST", "/api/v1/rooms/join", charlieAuth.AccessToken, map[string]string{"inviteCode": room.InviteCode})
	if code != 200 {
		t.Fatalf("join room failed: %d %s", code, raw)
	}

	// host_only blocks non-host
	code, _ = doJSON("POST", fmt.Sprintf("/api/v1/rooms/%d/playback", room.RoomID), charlieAuth.AccessToken, map[string]interface{}{
		"action": "pause",
	})
	if code != 403 {
		t.Fatalf("expected 403 for non-host in host_only room, got %d", code)
	}

	// Host switches track
	code, raw = doJSON("POST", fmt.Sprintf("/api/v1/rooms/%d/playback", room.RoomID), demoAuth.AccessToken, map[string]interface{}{
		"action": "switch_track",
		"track": map[string]interface{}{
			"songId":     "186016",
			"name":       "晴天",
			"artistName": "周杰伦",
		},
	})
	if code != 200 || !strings.Contains(string(raw), `"stateVersion":2`) {
		t.Fatalf("host switch_track failed: %d %s", code, raw)
	}

	// Host leaves -> Charlie becomes host
	code, raw = doJSON("POST", fmt.Sprintf("/api/v1/rooms/%d/leave", room.RoomID), demoAuth.AccessToken, nil)
	if code != 200 || !strings.Contains(string(raw), fmt.Sprintf(`"newHostId":%d`, charlieAuth.User.UserID)) {
		t.Fatalf("expected host transfer to %d, got %d %s", charlieAuth.User.UserID, code, raw)
	}
}

func TestRoomAutoLeaveAndCloseOnOffline(t *testing.T) {
	gin.SetMode(gin.TestMode)
	database, err := db.Open(":memory:")
	if err != nil {
		t.Fatalf("open db: %v", err)
	}
	defer database.Close()
	if err := db.Seed(database); err != nil {
		t.Fatalf("seed db: %v", err)
	}

	cfg := &config.Config{Port: "0", DBPath: ":memory:", JWTSecret: "test-secret"}
	router, _ := NewRouter(database, cfg)
	ts := httptest.NewServer(router)
	defer ts.Close()

	doJSON := func(method, path, token string, body interface{}) (int, []byte) {
		t.Helper()
		var buf bytes.Buffer
		if body != nil {
			_ = json.NewEncoder(&buf).Encode(body)
		}
		req, _ := http.NewRequest(method, ts.URL+path, &buf)
		req.Header.Set("Content-Type", "application/json")
		if token != "" {
			req.Header.Set("Authorization", "Bearer "+token)
		}
		resp, err := http.DefaultClient.Do(req)
		if err != nil {
			t.Fatalf("%s %s failed: %v", method, path, err)
		}
		defer resp.Body.Close()
		var out bytes.Buffer
		_, _ = out.ReadFrom(resp.Body)
		return resp.StatusCode, out.Bytes()
	}

	_, raw := doJSON("POST", "/api/v1/auth/demo", "", nil)
	var demoAuth model.AuthResponse
	_ = json.Unmarshal(raw, &demoAuth)

	_, raw = doJSON("POST", "/api/v1/auth/register", "", map[string]string{
		"username": "offline_user",
		"password": "Password123",
		"nickname": "OfflineUser",
	})
	var otherAuth model.AuthResponse
	_ = json.Unmarshal(raw, &otherAuth)

	wsBase := "ws" + strings.TrimPrefix(ts.URL, "http") + "/ws?token="
	demoWS, _, err := websocket.DefaultDialer.Dial(wsBase+demoAuth.AccessToken, nil)
	if err != nil {
		t.Fatalf("demo ws dial failed: %v", err)
	}
	defer demoWS.Close()
	otherWS, _, err := websocket.DefaultDialer.Dial(wsBase+otherAuth.AccessToken, nil)
	if err != nil {
		t.Fatalf("other ws dial failed: %v", err)
	}

	code, raw := doJSON("POST", "/api/v1/rooms", demoAuth.AccessToken, map[string]interface{}{
		"name":        "离线测试房",
		"privacy":     "public",
		"controlMode": "everyone",
	})
	if code != 201 {
		t.Fatalf("create room failed: %d %s", code, raw)
	}
	var room model.RoomDTO
	_ = json.Unmarshal(raw, &room)

	code, raw = doJSON("POST", "/api/v1/rooms/join", otherAuth.AccessToken, map[string]int64{"roomId": room.RoomID})
	if code != 200 || !strings.Contains(string(raw), `"memberCount":2`) {
		t.Fatalf("join room expected 2 members, got %d %s", code, raw)
	}

	// other goes offline -> auto-removed from room, demo receives room.state with memberCount 1
	_ = otherWS.Close()
	_ = demoWS.SetReadDeadline(time.Now().Add(3 * time.Second))
	gotMemberDrop := false
	for i := 0; i < 8; i++ {
		_, msg, rErr := demoWS.ReadMessage()
		if rErr != nil {
			t.Fatalf("waiting for room.state after offline failed: %v", rErr)
		}
		var env struct {
			Event string        `json:"event"`
			Data  model.RoomDTO `json:"data"`
		}
		if json.Unmarshal(msg, &env) == nil && env.Event == "room.state" && env.Data.RoomID == room.RoomID && env.Data.MemberCount == 1 {
			gotMemberDrop = true
			break
		}
	}
	if !gotMemberDrop {
		t.Fatalf("did not receive room.state with memberCount=1 after other went offline")
	}

	// demo goes offline -> last member gone, room automatically closed & removed from lobby
	_ = demoWS.Close()
	deadline := time.Now().Add(3 * time.Second)
	closed := false
	for time.Now().Before(deadline) {
		c, _ := doJSON("GET", fmt.Sprintf("/api/v1/rooms/%d", room.RoomID), otherAuth.AccessToken, nil)
		if c == 404 {
			closed = true
			break
		}
		time.Sleep(50 * time.Millisecond)
	}
	if !closed {
		t.Fatalf("expected room %d to auto-close after all members went offline", room.RoomID)
	}
	_, listRaw := doJSON("GET", "/api/v1/rooms", otherAuth.AccessToken, nil)
	if strings.Contains(string(listRaw), room.InviteCode) {
		t.Fatalf("closed room %s should not appear in lobby list: %s", room.InviteCode, listRaw)
	}
}
