package handler

import (
	"database/sql"
	"net/http"
	"regexp"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"spotify-clone-server/internal/auth"
	"spotify-clone-server/internal/model"
)

var usernameRe = regexp.MustCompile(`^[A-Za-z0-9_]{3,20}$`)

func (h *Handler) issueAuthResponse(userID int64) (model.AuthResponse, error) {
	access, err := auth.GenerateAccessToken(h.Cfg.JWTSecret, userID)
	if err != nil {
		return model.AuthResponse{}, err
	}
	rawRefresh, hashRefresh, err := auth.GenerateRefreshToken()
	if err != nil {
		return model.AuthResponse{}, err
	}
	now := time.Now().UnixMilli()
	expires := time.Now().Add(30 * 24 * time.Hour).UnixMilli()
	if _, err := h.DB.Exec(`
		INSERT INTO refresh_tokens (user_id, token_hash, expires_at, revoked_at, created_at)
		VALUES (?, ?, ?, 0, ?)`, userID, hashRefresh, expires, now); err != nil {
		return model.AuthResponse{}, err
	}
	u, err := h.fetchUserDTO(userID, userID, true)
	if err != nil {
		return model.AuthResponse{}, err
	}
	return model.AuthResponse{
		AccessToken:  access,
		RefreshToken: rawRefresh,
		User:         u,
	}, nil
}

func (h *Handler) Register(c *gin.Context) {
	var req struct {
		Username string `json:"username"`
		Password string `json:"password"`
		Email    string `json:"email"`
		Nickname string `json:"nickname"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "请求参数格式错误"})
		return
	}
	username := strings.TrimSpace(req.Username)
	if !usernameRe.MatchString(username) {
		c.JSON(http.StatusBadRequest, gin.H{"error": "用户名只能包含 3-20 位英文字母、数字或下划线"})
		return
	}
	if len(req.Password) < 6 {
		c.JSON(http.StatusBadRequest, gin.H{"error": "密码长度不能少于 6 位"})
		return
	}
	lower := strings.ToLower(username)
	var existing int64
	if err := h.DB.QueryRow(`SELECT id FROM users WHERE username_lower = ?`, lower).Scan(&existing); err == nil && existing > 0 {
		c.JSON(http.StatusConflict, gin.H{"error": "该用户名已被注册，请更换一个或直接登录"})
		return
	}
	nickname := strings.TrimSpace(req.Nickname)
	if nickname == "" {
		nickname = username
	}
	email := strings.ToLower(strings.TrimSpace(req.Email))
	if email == "" {
		email = lower + "@local"
	}
	passHash, err := auth.HashPassword(req.Password)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "密码加密失败"})
		return
	}
	now := time.Now().UnixMilli()
	res, err := h.DB.Exec(`
		INSERT INTO users (username, username_lower, email, password_hash, nickname, bio, last_seen_at, created_at, updated_at)
		VALUES (?, ?, ?, ?, ?, '', ?, ?, ?)`,
		username, lower, email, passHash, nickname, now, now, now,
	)
	if err != nil {
		c.JSON(http.StatusConflict, gin.H{"error": "创建账号失败，用户名可能已存在"})
		return
	}
	uid, _ := res.LastInsertId()
	resp, err := h.issueAuthResponse(uid)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "签发令牌失败"})
		return
	}
	c.JSON(http.StatusCreated, resp)
}

func (h *Handler) Login(c *gin.Context) {
	var req struct {
		Account  string `json:"account"`
		Username string `json:"username"`
		Password string `json:"password"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "请求参数格式错误"})
		return
	}
	acc := strings.ToLower(strings.TrimSpace(req.Account))
	if acc == "" {
		acc = strings.ToLower(strings.TrimSpace(req.Username))
	}
	if acc == "" || req.Password == "" {
		c.JSON(http.StatusBadRequest, gin.H{"error": "请输入用户名和密码"})
		return
	}
	var uid int64
	var hash string
	err := h.DB.QueryRow(`
		SELECT id, password_hash FROM users WHERE username_lower = ? OR LOWER(email) = ? LIMIT 1`, acc, acc,
	).Scan(&uid, &hash)
	if err == sql.ErrNoRows {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "该账号尚未注册，请先注册"})
		return
	}
	if err != nil || !auth.CheckPassword(hash, req.Password) {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "用户名或密码错误"})
		return
	}
	_, _ = h.DB.Exec(`UPDATE users SET last_seen_at = ? WHERE id = ?`, time.Now().UnixMilli(), uid)
	resp, err := h.issueAuthResponse(uid)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "签发令牌失败"})
		return
	}
	c.JSON(http.StatusOK, resp)
}

func (h *Handler) DemoLogin(c *gin.Context) {
	var uid int64
	err := h.DB.QueryRow(`SELECT id FROM users WHERE username_lower = 'demo_spotify'`).Scan(&uid)
	if err != nil || uid <= 0 {
		c.JSON(http.StatusNotFound, gin.H{"error": "演示账号未初始化"})
		return
	}
	_, _ = h.DB.Exec(`UPDATE users SET last_seen_at = ? WHERE id = ?`, time.Now().UnixMilli(), uid)
	resp, err := h.issueAuthResponse(uid)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "签发令牌失败"})
		return
	}
	c.JSON(http.StatusOK, resp)
}

func (h *Handler) RefreshToken(c *gin.Context) {
	var req struct {
		RefreshToken string `json:"refreshToken"`
	}
	if err := c.ShouldBindJSON(&req); err != nil || strings.TrimSpace(req.RefreshToken) == "" {
		c.JSON(http.StatusBadRequest, gin.H{"error": "缺少 refreshToken"})
		return
	}
	hash := auth.HashToken(strings.TrimSpace(req.RefreshToken))
	var id, uid, expiresAt, revokedAt int64
	err := h.DB.QueryRow(`
		SELECT id, user_id, expires_at, revoked_at FROM refresh_tokens WHERE token_hash = ?`, hash,
	).Scan(&id, &uid, &expiresAt, &revokedAt)
	if err != nil || revokedAt > 0 || time.Now().UnixMilli() > expiresAt {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "刷新令牌已失效，请重新登录"})
		return
	}
	// 轮换 refresh token
	_, _ = h.DB.Exec(`UPDATE refresh_tokens SET revoked_at = ? WHERE id = ?`, time.Now().UnixMilli(), id)
	resp, err := h.issueAuthResponse(uid)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "签发新令牌失败"})
		return
	}
	c.JSON(http.StatusOK, resp)
}

func (h *Handler) Logout(c *gin.Context) {
	var req struct {
		RefreshToken string `json:"refreshToken"`
	}
	_ = c.ShouldBindJSON(&req)
	if strings.TrimSpace(req.RefreshToken) != "" {
		hash := auth.HashToken(strings.TrimSpace(req.RefreshToken))
		_, _ = h.DB.Exec(`UPDATE refresh_tokens SET revoked_at = ? WHERE token_hash = ?`, time.Now().UnixMilli(), hash)
	}
	c.JSON(http.StatusOK, gin.H{"ok": true})
}
