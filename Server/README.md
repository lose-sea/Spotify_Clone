# SpotifyClone Go 社交与一起听后端（Server）

轻量级 Go 社交后端，提供：
- 用户注册 / 登录 / 演示账号一键登录 / JWT + Refresh Token 轮换
- 互关即好友、用户搜索、拉黑、心情状态、正在听动态（支持隐身开关）
- 实时私信（文本 / 歌曲分享卡 / 一起听邀请卡，`clientMsgId` 幂等去重）
- 一起听房间（建房、邀请码进房、权限切换、共享队列、房内聊天、房主离房自动移交）
- WebSocket 实时推送（`/ws`，含心跳保活与 `ping/pong` 毫秒级时钟对时）

## 启动命令

```bash
cd Server
go run .
# 默认监听 http://localhost:8080，SQLite 数据库位于 ./data/social.db
```

环境变量（均可选）：
- `PORT`：监听端口，默认 `8080`
- `DB_PATH`：SQLite 文件路径，默认 `./data/social.db`
- `JWT_SECRET`：JWT 签名密钥

## 预置演示账号（密码均为 `Spotify123`）
- `demo_spotify`（Spotify 体验官，iOS 登录页「演示账号一键登录」直连此账号）
- `alice_music`（Alice · 独立流行）
- `bob_beats`（Bob · 深夜节拍）
- 预置公开一起听房间：**深夜音乐客厅**，邀请码 **`SPOT26`**

## 测试

```bash
cd Server
go test -v ./...
```
