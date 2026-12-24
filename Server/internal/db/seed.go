package db

import (
	"database/sql"
	"encoding/json"
	"fmt"
	"time"

	"golang.org/x/crypto/bcrypt"
	"spotify-clone-server/internal/model"
)

func Seed(database *sql.DB) error {
	var existing int64
	err := database.QueryRow(`SELECT id FROM users WHERE username_lower = 'demo_spotify'`).Scan(&existing)
	if err == nil && existing > 0 {
		return nil
	}

	now := time.Now().UnixMilli()
	hashBytes, err := bcrypt.GenerateFromPassword([]byte("Spotify123"), bcrypt.DefaultCost)
	if err != nil {
		return fmt.Errorf("hash seed password: %w", err)
	}
	passHash := string(hashBytes)

	insertUser := func(username, email, nickname, bio, emoji, statusText string) (int64, error) {
		res, err := database.Exec(`
			INSERT INTO users (username, username_lower, email, password_hash, nickname, bio, status_emoji, status_text, status_updated_at, last_seen_at, created_at, updated_at)
			VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
			username, username, email, passHash, nickname, bio, emoji, statusText, now, now, now, now,
		)
		if err != nil {
			return 0, err
		}
		return res.LastInsertId()
	}

	demoID, err := insertUser("demo_spotify", "demo@spotify.local", "Spotify 体验官", "官方演示账号，已预置好友与一起听房间", "🎧", "沉浸听歌中")
	if err != nil {
		return fmt.Errorf("seed demo user: %w", err)
	}
	aliceID, err := insertUser("alice_music", "alice@spotify.local", "Alice · 独立流行", "喜欢周杰伦、独立摇滚与深夜黑胶", "🌙", "晚间放空中")
	if err != nil {
		return fmt.Errorf("seed alice: %w", err)
	}
	bobID, err := insertUser("bob_beats", "bob@spotify.local", "Bob · 深夜节拍", "鼓点、Lo-Fi 与通勤歌单收集者", "☕", "咖啡馆写代码")
	if err != nil {
		return fmt.Errorf("seed bob: %w", err)
	}

	// 三方互关（互关即好友）
	pairs := [][2]int64{
		{demoID, aliceID}, {aliceID, demoID},
		{demoID, bobID}, {bobID, demoID},
		{aliceID, bobID}, {bobID, aliceID},
	}
	for _, p := range pairs {
		_, _ = database.Exec(`INSERT OR IGNORE INTO follows (follower_id, followee_id, created_at) VALUES (?, ?, ?)`, p[0], p[1], now)
	}

	// 真实网易云曲目元数据（不存会过期的音频 URL）
	qingtian := model.Track{
		SongID:     "186016",
		Name:       "晴天",
		ArtistID:   "6452",
		ArtistName: "周杰伦",
		AlbumID:    "18905",
		AlbumName:  "叶惠美",
		CoverURL:   "https://p1.music.126.net/DpauyY7X2qT4bM8uH7e7nA==/109951165993136726.jpg",
		DurationMs: 269000,
	}
	yequ := model.Track{
		SongID:     "25706282",
		Name:       "夜曲",
		ArtistID:   "6452",
		ArtistName: "周杰伦",
		AlbumID:    "2285499",
		AlbumName:  "十一月的萧邦",
		CoverURL:   "https://p2.music.126.net/6y-UleORITEDbvrOLV0Q8A==/5639395138885805.jpg",
		DurationMs: 226000,
	}
	daoxiang := model.Track{
		SongID:     "186001",
		Name:       "稻香",
		ArtistID:   "6452",
		ArtistName: "周杰伦",
		AlbumID:    "18903",
		AlbumName:  "魔杰座",
		CoverURL:   "https://p2.music.126.net/DpauyY7X2qT4bM8uH7e7nA==/109951165993136726.jpg",
		DurationMs: 223000,
	}
	qtJSON, _ := json.Marshal(qingtian)
	yqJSON, _ := json.Marshal(yequ)
	dxJSON, _ := json.Marshal(daoxiang)

	// 预置好友「正在听」状态
	_, _ = database.Exec(`INSERT OR REPLACE INTO now_playing (user_id, track_json, is_playing, position_ms, visibility, incognito, updated_at) VALUES (?, ?, 1, 42000, 'friends', 0, ?)`, aliceID, string(qtJSON), now)
	_, _ = database.Exec(`INSERT OR REPLACE INTO now_playing (user_id, track_json, is_playing, position_ms, visibility, incognito, updated_at) VALUES (?, ?, 1, 68000, 'friends', 0, ?)`, bobID, string(yqJSON), now)

	// 预置 Alice 与演示账号的私信会话（含文字 + 歌曲分享卡）
	minID, maxID := demoID, aliceID
	if minID > maxID {
		minID, maxID = maxID, minID
	}
	dmKey := fmt.Sprintf("%d_%d", minID, maxID)
	convRes, err := database.Exec(`INSERT INTO conversations (dm_key, last_message_id, created_at, updated_at) VALUES (?, 0, ?, ?)`, dmKey, now-60000, now)
	if err == nil {
		convID, _ := convRes.LastInsertId()
		_, _ = database.Exec(`INSERT INTO conversation_members (conversation_id, user_id, last_read_message_id, joined_at) VALUES (?, ?, 0, ?)`, convID, demoID, now-60000)
		_, _ = database.Exec(`INSERT INTO conversation_members (conversation_id, user_id, last_read_message_id, joined_at) VALUES (?, ?, 0, ?)`, convID, aliceID, now-60000)

		m1, _ := database.Exec(`INSERT INTO messages (conversation_id, client_msg_id, sender_id, type, body, payload_json, created_at) VALUES (?, 'seed_dm_1', ?, 'text', '嗨！欢迎体验 SpotifyClone 社交与一起听，我在「深夜音乐客厅」等你 🎧', '', ?)`, convID, aliceID, now-45000)
		m1ID, _ := m1.LastInsertId()
		payload := map[string]interface{}{"track": qingtian}
		payloadBytes, _ := json.Marshal(payload)
		m2, _ := database.Exec(`INSERT INTO messages (conversation_id, client_msg_id, sender_id, type, body, payload_json, created_at) VALUES (?, 'seed_dm_2', ?, 'track_share', '分享给你这首《晴天》，点击卡片可以直接播放', ?, ?)`, convID, aliceID, string(payloadBytes), now-30000)
		m2ID, _ := m2.LastInsertId()
		lastID := m2ID
		if lastID == 0 {
			lastID = m1ID
		}
		_, _ = database.Exec(`UPDATE conversations SET last_message_id = ?, updated_at = ? WHERE id = ?`, lastID, now-30000, convID)
		_, _ = database.Exec(`UPDATE conversation_members SET last_read_message_id = ? WHERE conversation_id = ? AND user_id = ?`, lastID, convID, aliceID)
	}

	// 预置一个公开一起听房间（邀请码 SPOT26）
	roomRes, err := database.Exec(`
		INSERT INTO rooms (name, invite_code, privacy, control_mode, host_user_id, current_track_json, is_playing, position_ms, state_version, is_closed, updated_at, created_at)
		VALUES (?, 'SPOT26', 'public', 'everyone', ?, ?, 1, 15000, 1, 0, ?, ?)`,
		"深夜音乐客厅", aliceID, string(qtJSON), now, now,
	)
	if err == nil {
		roomID, _ := roomRes.LastInsertId()
		_, _ = database.Exec(`INSERT INTO room_members (room_id, user_id, joined_at) VALUES (?, ?, ?)`, roomID, aliceID, now-20000)
		_, _ = database.Exec(`INSERT INTO room_members (room_id, user_id, joined_at) VALUES (?, ?, ?)`, roomID, bobID, now-10000)
		_, _ = database.Exec(`INSERT INTO room_queue (room_id, track_json, added_by_id, created_at) VALUES (?, ?, ?, ?)`, roomID, string(yqJSON), aliceID, now-15000)
		_, _ = database.Exec(`INSERT INTO room_queue (room_id, track_json, added_by_id, created_at) VALUES (?, ?, ?, ?)`, roomID, string(dxJSON), bobID, now-8000)
		_, _ = database.Exec(`INSERT INTO messages (room_id, client_msg_id, sender_id, type, body, payload_json, created_at) VALUES (?, 'seed_room_1', ?, 'text', '欢迎来到深夜音乐客厅！所有人都可以点歌和控播~', '', ?)`, roomID, aliceID, now-5000)
	}

	return nil
}
