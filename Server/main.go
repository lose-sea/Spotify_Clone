package main

import (
	"database/sql"
	"log"
	"net/http"
	"time"

	"github.com/gin-gonic/gin"
	"spotify-clone-server/internal/auth"
	"spotify-clone-server/internal/config"
	"spotify-clone-server/internal/db"
	"spotify-clone-server/internal/handler"
	"spotify-clone-server/internal/realtime"
)

func NewRouter(database *sql.DB, cfg *config.Config) (*gin.Engine, *realtime.Hub) {
	hub := realtime.NewHub(database, cfg.JWTSecret)
	h := handler.New(database, hub, cfg)
	hub.OnUserOffline = h.HandleUserOffline

	r := gin.Default()
	r.Use(func(c *gin.Context) {
		c.Writer.Header().Set("Access-Control-Allow-Origin", "*")
		c.Writer.Header().Set("Access-Control-Allow-Headers", "Content-Type, Authorization")
		c.Writer.Header().Set("Access-Control-Allow-Methods", "GET, POST, PUT, PATCH, DELETE, OPTIONS")
		if c.Request.Method == http.MethodOptions {
			c.AbortWithStatus(http.StatusNoContent)
			return
		}
		c.Next()
	})

	r.GET("/health", func(c *gin.Context) {
		c.JSON(http.StatusOK, gin.H{
			"status":       "ok",
			"service":      "spotify-clone-social-go",
			"serverTimeMs": time.Now().UnixMilli(),
		})
	})

	r.GET("/ws", hub.HandleWS)

	api := r.Group("/api/v1")
	{
		authGroup := api.Group("/auth")
		authGroup.POST("/register", h.Register)
		authGroup.POST("/login", h.Login)
		authGroup.POST("/demo", h.DemoLogin)
		authGroup.POST("/refresh", h.RefreshToken)
		authGroup.POST("/logout", h.Logout)

		protected := api.Group("")
		protected.Use(auth.AuthMiddleware(cfg.JWTSecret))
		{
			protected.GET("/users/me", h.GetMe)
			protected.PATCH("/users/me", h.UpdateMe)
			protected.GET("/users/search", h.SearchUsers)
			protected.GET("/users/:id", h.GetUserProfile)

			protected.POST("/social/follow/:userId", h.FollowUser)
			protected.DELETE("/social/follow/:userId", h.UnfollowUser)
			protected.GET("/social/friends", h.GetFriends)
			protected.GET("/social/following", h.GetFollowing)
			protected.GET("/social/followers", h.GetFollowers)
			protected.POST("/social/block/:userId", h.BlockUser)
			protected.DELETE("/social/block/:userId", h.UnblockUser)

			protected.PUT("/status", h.UpdateStatus)
			protected.DELETE("/status", h.ClearStatus)

			protected.GET("/dm/conversations", h.ListConversations)
			protected.POST("/dm/conversations", h.OpenConversation)
			protected.GET("/dm/conversations/:id/messages", h.ListMessages)
			protected.POST("/dm/conversations/:id/messages", h.SendMessage)
			protected.POST("/dm/conversations/:id/read", h.MarkConversationRead)

			protected.GET("/rooms", h.ListRooms)
			protected.POST("/rooms", h.CreateRoom)
			protected.GET("/rooms/:id", h.GetRoom)
			protected.POST("/rooms/join", h.JoinRoom)
			protected.POST("/rooms/:id/leave", h.LeaveRoom)
			protected.POST("/rooms/:id/playback", h.RoomPlayback)
			protected.PATCH("/rooms/:id/settings", h.UpdateRoomSettings)
			protected.POST("/rooms/:id/queue", h.AddRoomQueueItem)
			protected.DELETE("/rooms/:id/queue/:itemId", h.RemoveRoomQueueItem)
			protected.GET("/rooms/:id/messages", h.ListRoomMessages)
			protected.POST("/rooms/:id/messages", h.SendRoomMessage)
		}
	}
	return r, hub
}

func main() {
	cfg := config.Load()
	database, err := db.Open(cfg.DBPath)
	if err != nil {
		log.Fatalf("failed to open db: %v", err)
	}
	defer database.Close()

	if err := db.Seed(database); err != nil {
		log.Fatalf("failed to seed db: %v", err)
	}

	// 启动瞬间无在线连接，清理上次进程残留或种子数据中的离线房间成员并关闭空房间
	now := time.Now().UnixMilli()
	_, _ = database.Exec(`DELETE FROM room_members`)
	_, _ = database.Exec(`UPDATE rooms SET is_closed = 1, is_playing = 0, updated_at = ? WHERE is_closed = 0`, now)

	r, _ := NewRouter(database, cfg)
	addr := ":" + cfg.Port
	log.Printf("SpotifyClone Go Social Server listening on %s (db=%s)", addr, cfg.DBPath)
	if err := r.Run(addr); err != nil {
		log.Fatalf("server exited: %v", err)
	}
}
