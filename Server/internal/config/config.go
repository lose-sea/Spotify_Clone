package config

import (
	"os"
	"strings"
)

type Config struct {
	Port      string
	DBPath    string
	JWTSecret string
}

func Load() *Config {
	port := strings.TrimSpace(os.Getenv("PORT"))
	if port == "" {
		port = "8080"
	}
	dbPath := strings.TrimSpace(os.Getenv("DB_PATH"))
	if dbPath == "" {
		dbPath = "./data/social.db"
	}
	secret := strings.TrimSpace(os.Getenv("JWT_SECRET"))
	if secret == "" {
		secret = "spotify-clone-dev-secret-change-in-production-2026"
	}
	return &Config{
		Port:      port,
		DBPath:    dbPath,
		JWTSecret: secret,
	}
}
