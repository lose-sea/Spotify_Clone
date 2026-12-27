# Go 社交与一起听后端架构与接口文档

[文档目录](../README.md#配套文档导航) · [Go 后端逐步深度学习教程](Go后端逐步深度学习教程.md) · [音乐 API 接口文档](音乐API接口文档.md) · [数据库设计](数据库设计.md)

> **服务源码目录**：[`Server/`](../Server)（13 个 `.go` 文件）  
> **技术栈**：Go `1.26.0` · Gin `v1.12.0` · `gorilla/websocket v1.5.3` · `golang-jwt/jwt/v5` · `golang.org/x/crypto (bcrypt)` · `modernc.org/sqlite v1.64.0`（纯 Go 免 CGO）  
> **默认地址**：HTTP `http://localhost:8080` · WebSocket `ws://localhost:8080/ws` · SQLite `./data/social.db`

---

## 1. 定位与双后端协同架构

本项目采用**「曲库 API + 自建社交后端 + 本机 WCDB」三方职责分离**的工程架构。音频播放流不经 Go 后端中转，也不在服务端持久化会过期的播放 URL：

```text
                        ┌──────────────────────────────────────────────┐
                        │        第三方音乐曲库 API（只读曲库）           │
                        │   默认：https://music.api.yezau.com           │
                        │   搜索 / 推荐 / 歌单 / 专辑 / 歌词 / 评论 / 取链 │
                        └──────────────────────▲───────────────────────┘
                                               │ HTTPS（AFNetworking）
                                               │ 音频流直接走 CDN（约20分钟过期）
┌──────────────────────────────────────────────┴──────────────────────────────────────────────┐
│                              SpotifyClone iOS 客户端（Objective-C）                          │
│                                                                                             │
│  本机 WCDB（10 张表）                SCSocialAPIClient (REST + 401 自动续签)                   │
│  • 离线下载与沙盒相对路径            SCRealtimeClient (NSURLSessionWebSocketTask + 时钟对时)  │
│  • 本地歌单 / 收藏 / 播放历史         SCSocialManager (同步状态机 + 漂移纠偏 + VIP 30s 截停)   │
└──────────────────────────────────────────────┬───────────────────────────┬──────────────────┘
                                               │ HTTP / JSON (37 个接口)    │ WS 长连接 (/ws)
                                               │ Authorization: Bearer JWT │ 双协程心跳与广播
                        ┌──────────────────────▼───────────────────────────▼──────────────────┐
                        │           自建 Go 社交与一起听后端（Server/）                          │
                        │   Gin 路由 + AuthMiddleware + Handler + WebSocket Hub                │
                        │   SQLite WAL（Server/data/social.db，11 张表）                        │
                        │   账号 / JWT / 好友 / 状态 / 正在听 / 私信 / 一起听房间与共享队列       │
                        └─────────────────────────────────────────────────────────────────────┘
```

### 为什么这样拆分？

1. **版权与带宽隔离**：Go 后端只存歌曲元数据 JSON（`songId`、`name`、`artistName`、`coverURL`、`durationMs`），**绝不存音频文件或过期 CDN 签名 URL**；每台设备进入一起听房间时各自向曲库 API 独立取链播放。
2. **数据权威边界清晰**：本机下载记录、沙盒音频文件、离线歌词和游客历史归本机 **WCDB**；跨账号/跨设备的身份认证、互关好友、私信、在线状态与一起听房间状态归 **Go + SQLite**。

---

## 2. 技术栈选型与源码目录全览

### 2.1 核心依赖（[`Server/go.mod`](../Server/go.mod)）

| 依赖包 | 版本 | 职责与选型理由 |
| --- | --- | --- |
| `github.com/gin-gonic/gin` | `v1.12.0` | 高性能 HTTP 路由、分组中间件、JSON 绑定与校验 |
| `github.com/gorilla/websocket` | `v1.5.3` | 稳定成熟的 WebSocket 升级、帧读写与 Ping/Pong 心跳控制 |
| `github.com/golang-jwt/jwt/v5` | `v5.4.0` | HS256 JWT Access Token 签发与签名/过期校验 |
| `golang.org/x/crypto` | `v0.62.0` | `bcrypt` 密码哈希（内置随机盐与自适应计算成本） |
| `modernc.org/sqlite` | `v1.64.0` | **纯 Go 实现的 SQLite 驱动**，无需安装 C 编译器或开启 CGO，Mac/Linux 直接 `go run .` |

### 2.2 全部 13 个 Go 源码文件职责表

| 文件路径 | 核心职责 |
| --- | --- |
| [`Server/main.go`](../Server/main.go) | 程序入口、`NewRouter` 装配全部 CORS、`/health`、`/ws` 与 `/api/v1` 路由组 |
| [`Server/server_test.go`](../Server/server_test.go) | 基于 `:memory:` SQLite + `httptest.NewServer` 的端到端集成测试 |
| [`Server/internal/config/config.go`](../Server/internal/config/config.go) | 环境变量读取（`PORT`、`DB_PATH`、`JWT_SECRET`）与默认值兜底 |
| [`Server/internal/auth/jwt.go`](../Server/internal/auth/jwt.go) | `bcrypt` 加解密、JWT 签发/解析、Refresh Token 生成与 SHA-256 摘要、`AuthMiddleware` |
| [`Server/internal/db/db.go`](../Server/internal/db/db.go) | SQLite 连接池配置、4 项 `PRAGMA` 调优、11 张表幂等建表与索引 |
| [`Server/internal/db/seed.go`](../Server/internal/db/seed.go) | 幂等种子数据初始化（3 个演示账号、互关关系、正在听、私信、房间 `SPOT26`） |
| [`Server/internal/model/models.go`](../Server/internal/model/models.go) | 全部前后端 JSON DTO 定义（`UserDTO`、`MessageDTO`、`ConversationDTO`、`RoomDTO` 等） |
| [`Server/internal/realtime/hub.go`](../Server/internal/realtime/hub.go) | WebSocket `Hub` 中心、`Client` 双协程读写泵、多端在线映射、房间广播与对时 `ping/pong` |
| [`Server/internal/handler/handler.go`](../Server/internal/handler/handler.go) | `Handler` 依赖注入结构体、通用 `fetchUserDTO`、`friendIDsOf`、`ensureConversation`、邀请码生成 |
| [`Server/internal/handler/auth_handler.go`](../Server/internal/handler/auth_handler.go) | 注册、登录、演示账号一键登录、Refresh Token 轮换、登出吊销 |
| [`Server/internal/handler/social_handler.go`](../Server/internal/handler/social_handler.go) | 个人资料、搜索用户、关注/取关/互关好友/动态/拉黑、心情状态、正在听上报 |
| [`Server/internal/handler/dm_handler.go`](../Server/internal/handler/dm_handler.go) | 私信会话列表、打开会话、消息历史、发送消息（`clientMsgId` 幂等去重）、已读游标 |
| [`Server/internal/handler/room_handler.go`](../Server/internal/handler/room_handler.go) | 房间列表、创建、邀请码进房、离房移交/关闭、播放控制、权限设置、共享队列、房内聊天 |

---

## 3. 启动、环境变量、预置数据与测试

### 3.1 启动与测试命令

```bash
cd Server

# 启动服务（默认监听 :8080，自动创建并初始化 ./data/social.db）
go run .

# 运行端到端集成测试（使用内存数据库，不污染 ./data/social.db）
go test -v ./...

# 编译独立二进制文件
go build -o /tmp/spotify-social-server .
```

### 3.2 环境变量配置（全部可选）

| 变量名 | 默认值 | 说明 |
| --- | --- | --- |
| `PORT` | `8080` | HTTP 与 WebSocket 监听端口 |
| `DB_PATH` | `./data/social.db` | SQLite 数据库文件路径（支持 `:memory:` 用于测试） |
| `JWT_SECRET` | `spotify-clone-dev-secret-change-in-production-2026` | HS256 签名密钥（**生产部署务必覆盖为强随机字符串**） |

### 3.3 幂等种子数据（[`seed.go`](../Server/internal/db/seed.go)）

首次启动且 `demo_spotify` 不存在时自动写入；重复启动自动跳过：

- **3 个演示账号（密码均为 `Spotify123`）**：
  - `demo_spotify`（`Spotify 体验官` · `demo@spotify.local`）— iOS 登录页「演示账号一键登录」直连此账号
  - `alice_music`（`Alice · 独立流行` · `alice@spotify.local`）— 预置正在听《晴天》
  - `bob_beats`（`Bob · 深夜节拍` · `bob@spotify.local`）— 预置正在听《夜曲》
- **社交关系**：三方两两互关（互关即好友）。
- **预置私信**：Alice 已给 `demo_spotify` 发送 1 条欢迎文字 + 1 条《晴天》歌曲分享卡。
- **预置一起听房间**：**深夜音乐客厅**，邀请码 **`SPOT26`**，`public` + `everyone`（全员可控），房主 Alice，成员 Alice & Bob，当前曲目《晴天》，共享队列预置《夜曲》和《稻香》。

### 3.4 iOS 客户端连接地址切换

[`SCSocialAPIClient.m`](../SpotifyClone/Services/SCSocialAPIClient.m) 默认连接 `http://localhost:8080`，并支持通过 `SCSocialAPIClient.baseURLString`（持久化在 `NSUserDefaults` 键 `com.spotifyclone.social.baseURL`）动态修改：
- **模拟器**：直接使用默认 `http://localhost:8080`（WebSocket 自动派生为 `ws://localhost:8080/ws`）。
- **真机调试**：在「设置和隐私」或登录弹窗中改为 Mac 的局域网地址（例如 `http://192.168.1.10:8080`），确保手机与 Mac 处于同一网络且防火墙放行 `8080` 端口。
- **生产部署**：配置 HTTPS 反向代理后填入 `https://your-domain.com`，`SCRealtimeClient` 会自动将其转为 `wss://your-domain.com/ws`。

---

## 4. SQLite 11 张表完整设计

### 4.1 连接池与 PRAGMA 调优（[`db.go`](../Server/internal/db/db.go)）

```go
database.SetMaxOpenConns(1)
database.SetMaxIdleConns(1)
```

| PRAGMA | 值 | 作用 |
| --- | --- | --- |
| `journal_mode` | `WAL` | 开启预写日志，提高崩溃安全性与并发读性能 |
| `foreign_keys` | `ON` | 强制启用 SQLite 外键约束与 `ON DELETE CASCADE` 级联删除（SQLite 默认关闭！） |
| `busy_timeout` | `5000` | 写锁争用时最多等待 5000ms 而非立刻报 `SQLITE_BUSY` |
| `synchronous` | `NORMAL` | WAL 模式下兼顾性能与断电安全 |

> [!WARNING]
> **真实踩坑复盘：SQLite 单连接嵌套查询死锁**  
> 在 `SetMaxOpenConns(1)` 下，如果外层 `rows, err := db.Query(...)` 尚未 `rows.Close()`，就在 `for rows.Next()` 循环体内部再调用 `db.QueryRow(...)`（例如先查好友 ID 再逐个查 `fetchUserDTO`），内层查询会永久阻塞等待唯一的连接归还，导致接口或测试卡死！  
> **正确做法**（已在 `social_handler.go`、`dm_handler.go`、`room_handler.go` 统一采用）：先遍历 `rows` 将 ID 收集到 `[]int64` 切片 → 立即显式执行 `_ = rows.Close()` → 再循环切片执行子查询。

### 4.2 全部 11 张表结构明细

| 表名 | 主键 / 唯一约束 | 关键外键与级联 | 索引 | 核心字段与设计要点 |
| --- | --- | --- | --- | --- |
| `users` | `id` (自增 PK)<br>`UNIQUE(username)`<br>`UNIQUE(username_lower)` | — | 主键 / 唯一索引 | `username`, `username_lower`(忽略大小写查重), `email`, `password_hash`(bcrypt), `nickname`, `bio`, `status_emoji/text/busy/updated_at`, `last_seen_at`, `created_at`, `updated_at` |
| `refresh_tokens` | `id` (自增 PK)<br>`UNIQUE(token_hash)` | `user_id → users(id) CASCADE` | `idx_refresh_tokens_user(user_id)` | 只存 `token_hash`（SHA-256），不存明文；`expires_at`（30 天）、`revoked_at`（非 0 即已吊销） |
| `follows` | 复合 PK `(follower_id, followee_id)` | 均关联 `users(id) CASCADE` | `idx_follows_followee(followee_id)` | `CHECK(follower_id != followee_id)` 禁止自己关注自己；**互关即好友**（无独立 `friends` 表） |
| `blocks` | 复合 PK `(blocker_id, blocked_id)` | 均关联 `users(id) CASCADE` | 复合主键 | `CHECK(blocker_id != blocked_id)`；拉黑时同步删除双方双向 `follows` 记录 |
| `now_playing` | `user_id` (PK) | `user_id → users(id) CASCADE` | 主键 | `track_json`, `is_playing`, `position_ms`, `visibility`(`public`/`friends`/`private`), `incognito`, `updated_at` |
| `conversations` | `id` (自增 PK)<br>`UNIQUE(dm_key)` | — | 唯一索引 | `dm_key = fmt.Sprintf("%d_%d", minID, maxID)`，保证任意两人之间**绝对只有一条私信会话**；`last_message_id` 冗余加速列表预览 |
| `conversation_members` | 复合 PK `(conversation_id, user_id)` | 关联 `conversations` / `users` CASCADE | `idx_conv_members_user(user_id)` | `last_read_message_id` **单调递增已读游标**，未读数实时计算 `id > last_read_message_id AND sender_id != viewerID` |
| `messages` | `id` (自增 PK)<br>`UNIQUE(sender_id, client_msg_id)` | `conversation_id` / `room_id` / `sender_id` CASCADE | `idx_messages_conv(conversation_id, id)`<br>`idx_messages_room(room_id, id)` | 私信与房内聊天共用表；`type` 支持 `text`/`track_share`/`room_invite`/`system`；`payload_json` 存结构化卡片数据 |
| `rooms` | `id` (自增 PK)<br>`UNIQUE(invite_code)` | `host_user_id → users(id) CASCADE` | 唯一索引 | `invite_code`（6 位去易混字符码）、`privacy`(`public`/`friends`/`private`)、`control_mode`(`everyone`/`host_only`)、`current_track_json`、`is_playing`、`position_ms`、`state_version`、`is_closed`、`updated_at` |
| `room_members` | 复合 PK `(room_id, user_id)` | 关联 `rooms` / `users` CASCADE | `idx_room_members_user(user_id)` | `joined_at` 用于房主离开时按加入时间最早顺序自动移交房主权限 |
| `room_queue` | `id` (自增 PK) | `room_id → rooms` / `added_by_id → users` CASCADE | `idx_room_queue_room(room_id, id)` | 共享点歌队列，按 `id ASC` 先进先出；切下一首时读取队首并删除该行 |

---

## 5. 认证与安全机制（JWT + Refresh Token 轮换）

1. **密码哈希**：使用 `bcrypt.GenerateFromPassword([]byte(password), bcrypt.DefaultCost)`，密码长度校验 ≥ 6 位，用户名校验正则 `^[A-Za-z0-9_]{3,20}$`。
2. **Access Token（JWT HS256）**：有效期 **24 小时**，载荷包含 `uid`（`int64` 用户 ID）、`iat`、`exp`。请求头格式：`Authorization: Bearer <accessToken>`。
3. **Refresh Token 轮换（Rotation）**：
   - 生成 32 字节加密随机字节转 hex（64 字符）返回给客户端；服务端**仅存储其 SHA-256 哈希**到 `refresh_tokens` 表，有效期 **30 天**。
   - 调用 `POST /api/v1/auth/refresh` 时，校验未吊销且未过期后，**立即把旧 token 标记 `revoked_at = now`** 并签发一对全新的 Access + Refresh Token，降低令牌泄露风险。
4. **中间件拦截**：`/api/v1` 下除 `/auth/*` 外全部挂载 `auth.AuthMiddleware(cfg.JWTSecret)`，解析失败直接返回 `401 Unauthorized`；合法时将 `uid` 存入 Gin Context 供后续 Handler 通过 `auth.GetUserID(c)` 读取。
5. **客户端无感续签**：[`SCSocialAPIClient.m`](../SpotifyClone/Services/SCSocialAPIClient.m) 收到任意需鉴权接口返回 `401` 且存在 `refreshToken` 时，自动调用 `/api/v1/auth/refresh`，更新本地 Token 后**单次重放**原请求（`allowRetry:NO` 防止死循环）。

---

## 6. 全部 37 个 REST API 接口完整文档

> 统一约定：请求与响应均为 `application/json`；所有时间戳字段（`*Ms`）均为 **Unix 毫秒时间戳**；失败时返回 `{"error": "中文错误描述"}`。需鉴权接口均需携带 `Authorization: Bearer <accessToken>`。

### 6.1 系统健康检查（1 个）

| 方法 | 路径 | 鉴权 | 响应示例 |
| --- | --- | --- | --- |
| `GET` | `/health` | 否 | `200`: `{"status":"ok","service":"spotify-clone-social-go","serverTimeMs":1735000000000}` |

### 6.2 认证接口（5 个 · `/api/v1/auth`）

| 方法 | 路径 | 鉴权 | 请求 Body | 成功响应与状态码 | 关键错误码 |
| --- | --- | --- | --- | --- | --- |
| `POST` | `/api/v1/auth/register` | 否 | `{"username","password","email?","nickname?"}` | `201`: `AuthResponse`（`accessToken`, `refreshToken`, `user`） | `400` 格式不合法；`409` 用户名已存在 |
| `POST` | `/api/v1/auth/login` | 否 | `{"account"(或"username"),"password"}`（支持用户名或邮箱） | `200`: `AuthResponse` | `400` 缺参数；`401` 未注册或密码错误 |
| `POST` | `/api/v1/auth/demo` | 否 | 无 | `200`: 演示账号 `demo_spotify` 的 `AuthResponse` | `404` 演示账号未初始化 |
| `POST` | `/api/v1/auth/refresh` | 否 | `{"refreshToken"}` | `200`: 新一对 `AuthResponse`（旧 token 已吊销） | `400` 缺参数；`401` 已失效/已吊销/已过期 |
| `POST` | `/api/v1/auth/logout` | 否 | `{"refreshToken"}` | `200`: `{"ok":true}`（吊销对应 refresh token） | — |

### 6.3 用户、社交关系、心情状态与正在听（15 个）

| 方法 | 路径 | 鉴权 | 请求参数 / Body | 成功响应 | 说明与业务规则 |
| --- | --- | --- | --- | --- | --- |
| `GET` | `/api/v1/users/me` | 是 | 无 | `200`: `UserDTO`（含 `email`） | 仅自己可读取 `email` |
| `PATCH` | `/api/v1/users/me` | 是 | `{"nickname?","bio?"}` | `200`: 更新后的 `UserDTO` | 昵称 1~32 字，简介最长 160 字 |
| `GET` | `/api/v1/users/search` | 是 | `?q=关键词`（可空） | `200`: `{"users":[UserDTO]}` | 排除自己，最多 30 条，按 `last_seen_at` 倒序 |
| `GET` | `/api/v1/users/:id` | 是 | 路径 `id` | `200`: `UserDTO` | 若非本人，隐去 `email` 并按隐私过滤 `nowPlaying` |
| `POST` | `/api/v1/social/follow/:userId` | 是 | 路径 `userId` | `200`: `{"isFollowing":true,"isFriend":bool,"message":"..."}` | 触发 WS 事件 `social.follow` 通知对方 |
| `DELETE` | `/api/v1/social/follow/:userId` | 是 | 路径 `userId` | `200`: `{"isFollowing":false,"isFriend":false}` | 单向取消关注 |
| `GET` | `/api/v1/social/friends` | 是 | 无 | `200`: `{"users":[UserDTO]}` | 单表自连接查询互关用户，过滤已拉黑 |
| `GET` | `/api/v1/social/following` | 是 | 无 | `200`: `{"users":[UserDTO]}` | 我关注的人列表 |
| `GET` | `/api/v1/social/followers` | 是 | 无 | `200`: `{"users":[UserDTO]}` | 关注我的人列表 |
| `GET` | `/api/v1/social/activity` | 是 | 无 | `200`: `{"users":[UserDTO]}` | 关注列表按 `COALESCE(np.updated_at, last_seen_at)` 倒序，最多 30 人 |
| `POST` | `/api/v1/social/block/:userId` | 是 | 路径 `userId` | `200`: `{"ok":true}` | 写入 `blocks` 并同时删除双向 `follows` |
| `DELETE` | `/api/v1/social/block/:userId` | 是 | 路径 `userId` | `200`: `{"ok":true}` | 解除拉黑 |
| `PUT` | `/api/v1/status` | 是 | `{"emoji","text","isBusy"}` | `200`: `UserStatus` | 文本截断 40 字，推送 WS `social.status` 给所有好友 |
| `DELETE` | `/api/v1/status` | 是 | 无 | `200`: `{"ok":true}` | 清空状态并推送 `social.status`（`status:null`）给所有好友 |
| `PUT` | `/api/v1/now-playing` | 是 | `{"track?","isPlaying","positionMs","visibility?","incognito?"}` | `200`: `{"ok":true,"updatedAtMs","incognito","visibility"}` | `visibility` 默认 `friends`；`incognito=true` 或 `private` 时**服务端不向好友广播**且查资料时过滤 |

### 6.4 实时私信接口（5 个 · `/api/v1/dm`）

| 方法 | 路径 | 鉴权 | 请求参数 / Body | 成功响应 | 说明与业务规则 |
| --- | --- | --- | --- | --- | --- |
| `GET` | `/api/v1/dm/conversations` | 是 | 无 | `200`: `{"conversations":[ConversationDTO],"totalUnread":int}` | 按会话 `updated_at` 倒序，含对方资料、最新消息、未读数 |
| `POST` | `/api/v1/dm/conversations` | 是 | `{"peerId":int64}` | `200`: `ConversationDTO` | 基于 `dm_key=min_max` 幂等获取或创建唯一会话 |
| `GET` | `/api/v1/dm/conversations/:id/messages` | 是 | 路径 `id` | `200`: `{"messages":[MessageDTO]}` | 校验会话成员权限（非成员 `403`），按 `id ASC` 返回最多 200 条 |
| `POST` | `/api/v1/dm/conversations/:id/messages` | 是 | `{"clientMsgId","type","body","payload?"}` | 新消息 `201` / 幂等重复 `200`: `MessageDTO` | `type` 为 `text` / `track_share` / `room_invite`；**按 `(sender_id, client_msg_id)` 幂等去重**；推送 WS `dm.message` 给双方 |
| `POST` | `/api/v1/dm/conversations/:id/read` | 是 | `{"lastReadMessageId":int64}`（0 则取最新） | `200`: `{"ok":true,"lastReadMessageId":int64}` | SQL `MAX(last_read_message_id, ?)` 保证已读游标只进不退 |

### 6.5 一起听房间接口（11 个 · `/api/v1/rooms`）

| 方法 | 路径 | 鉴权 | 请求参数 / Body | 成功响应 | 说明与业务规则 |
| --- | --- | --- | --- | --- | --- |
| `GET` | `/api/v1/rooms` | 是 | 无 | `200`: `{"rooms":[RoomDTO]}` | 返回所有未关闭的 `public` 房、我已加入的房、以及互关好友开的 `friends` 房 |
| `POST` | `/api/v1/rooms` | 是 | `{"name","privacy","controlMode","initialTrack?"}` | `201`: `RoomDTO`（含 `members` & `queue`） | 生成 6 位防混淆邀请码（不含 `0/O/1/I`），自动将房主加入频道 |
| `GET` | `/api/v1/rooms/:id` | 是 | 路径 `id` | `200`: `RoomDTO`（含详情） | 不存在或已关闭返回 `404` |
| `POST` | `/api/v1/rooms/join` | 是 | `{"roomId"}` 或 `{"inviteCode"}` | `200`: `RoomDTO`（含详情） | 邀请码自动转大写；加入 WS 房间频道并广播 `room.state` |
| `POST` | `/api/v1/rooms/:id/leave` | 是 | 路径 `id` | `200`: `{"closed":bool,"newHostId?":int64}` | **最后 1 人离开则关闭房间**并广播 `room.closed`；**房主离开则自动移交**给最早加入的成员并广播 `room.state` |
| `POST` | `/api/v1/rooms/:id/playback` | 是 | `{"action","track?","positionMs","expectedVersion?"}` | `200`: `RoomDTO`（`stateVersion + 1`） | `action` 支持 `play` / `pause` / `seek` / `switch_track` / `next`；`host_only` 模式下非房主返回 `403`；广播 `room.playback` |
| `PATCH` | `/api/v1/rooms/:id/settings` | 是 | `{"controlMode?","privacy?"}` | `200`: `RoomDTO` | **仅房主可调用**（否则 `403`）；广播 `room.state` |
| `POST` | `/api/v1/rooms/:id/queue` | 是 | `{"track":Track}` | `200`: `{"queue":[RoomQueueItemDTO],"room":RoomDTO}` | 若房间当前无播放曲目，自动开播该首；广播 `room.state` |
| `DELETE` | `/api/v1/rooms/:id/queue/:itemId` | 是 | 路径 `id`, `itemId` | `200`: `{"queue":[RoomQueueItemDTO],"room":RoomDTO}` | 移除队列指定项；广播 `room.state` |
| `GET` | `/api/v1/rooms/:id/messages` | 是 | 路径 `id` | `200`: `{"messages":[MessageDTO]}` | 按 `id ASC` 返回最多 200 条房内消息 |
| `POST` | `/api/v1/rooms/:id/messages` | 是 | `{"clientMsgId","type?","body","payload?"}` | `201`: `MessageDTO` | 需先加入房间（否则 `403`）；广播 `room.chat` |

---

## 7. WebSocket 实时协议完整规范（`GET /ws`）

### 7.1 建连、保活与并发模型（[`hub.go`](../Server/internal/realtime/hub.go)）

- **握手鉴权**：`ws://localhost:8080/ws?token=<accessToken>`（也支持 `Authorization: Bearer <token>` 请求头）。校验失败返回 HTTP `401`。
- **自动恢复订阅**：握手成功后自动查询 `room_members` 中未关闭的房间并重新订阅；随即发送 `connected` 事件。
- **双协程读写泵**：每个连接启动独立的 `readPump`（处理上行事件、读上限 64KB、70 秒读超时）与 `writePump`（每 25 秒发 WebSocket 协议级 Ping、10 秒写超时）。
- **多端在线与快照广播**：`userClients` 为 `map[int64]map[*Client]bool`，支持同一账号多设备同时在线；广播时先在 `RLock` 下拷贝目标 `*Client` 切片并立即释放锁，再向各缓冲 `chan []byte`（容量 64）非阻塞写入，**防止慢消费者拖垮全房或死锁**。
- **缓冲满策略说明**：当前 `enqueueRaw` 使用 `select { case c.send <- raw: default: }`，缓冲区满时直接丢弃**新到达**的消息（注：源码注释误写为“丢弃最旧消息”，后续学习时可尝试改成真正的淘汰旧消息逻辑）。

### 7.2 统一消息信封格式

```json
{
  "event": "事件名",
  "data": { }
}
```

### 7.3 全部 4 个上行事件（Client → Server）

| `event` | `data` 载荷 | 服务端行为 |
| --- | --- | --- |
| `ping` | `{"clientTimeMs": 1735000000000}` | 立即回发 `pong`，用于心跳保活与客户端 NTP 式时钟偏移校准 |
| `dm.typing` | `{"peerId": 2, "conversationId": 1, "isTyping": true}` | 实时转发 `dm.typing` 给目标用户（不落库） |
| `room.subscribe` | `{"roomId": 1}` | 校验 `room_members` 成员资格后加入内存房间频道 |
| `room.unsubscribe` | `{"roomId": 1}` | 将该用户移出房间频道 |

### 7.4 全部 11 个下行事件（Server → Client）

| `event` | 推送范围 | `data` 核心内容 | 触发时机 |
| --- | --- | --- | --- |
| `connected` | 当前连接 | `{"userId", "serverTimeMs"}` | WS 握手成功后立即发送 |
| `pong` | 当前连接 | `{"clientTimeMs", "serverTimeMs"}` | 响应客户端 `ping` 对时 |
| `dm.typing` | 对方所有在线连接 | `{"conversationId", "userId", "isTyping"}` | 对方正在输入 |
| `dm.message` | 会话双方所有连接 | `MessageDTO` | 发送私信（文本/歌曲卡/邀请卡） |
| `social.follow` | 被关注者 | `{"fromUserId", "isFriend"}` | 有人关注了自己 |
| `social.status` | 操作者的所有好友 | `{"userId", "status"(或null)}` | 更新或清除心情状态 |
| `social.now_playing` | 操作者的所有好友 | `{"userId", "nowPlaying"}` | 非隐身且非 `private` 的切歌/播停上报 |
| `room.state` | 房间全员 | 完整 `RoomDTO` | 进房、离房/移交、改设置、增删队列 |
| `room.playback` | 房间全员 | 完整 `RoomDTO`（含新 `stateVersion`） | `play`/`pause`/`seek`/`switch_track`/`next` |
| `room.chat` | 房间全员 | `MessageDTO` | 房内发聊天弹幕 |
| `room.closed` | 原房间频道 | `{"roomId"}` | 最后一名成员离开房间 |

---

## 8. 一起听毫秒级同步引擎与 VIP 30 秒试听闭环

### 8.1 客户端时钟偏移校准（[`SCRealtimeClient.m`](../SpotifyClone/Services/SCRealtimeClient.m)）

建连后客户端以 `0.22s` 间隔连续发送 5 次 `ping`（之后每 20 秒心跳 1 次），每次收到 `pong` 计算样本：

$$\text{offset}_i = \text{serverTimeMs} - \frac{\text{sendMs} + \text{recvMs}}{2}$$

保留最近最多 7 个样本并取**中位数**作为 `clockOffsetMs`，有效消除偶发网络抖动尖峰。

### 8.2 理论进度推算与漂移纠偏（[`SCSocialManager.m`](../SpotifyClone/Managers/SCSocialManager.m)）

- **进房接管**：`activateRoom:` 在建房/进房成功时先调用 `syncActiveRoomPlayback`，让播放器立即撤下旧播放项，空房保持静音。新曲在 `AVPlayerItem` 就绪后按最新房间状态定位再播放，暂停中的房间只定位。空房首次点歌的 `room.state` 和点歌请求回包同样检查曲目变化。
- **理论当前进度**：
  - 若房间处于暂停：`posSec = positionMs / 1000.0`
  - 若房间处于播放：`posSec = positionMs / 1000.0 + max(0, (estimatedServerTimeMs - updatedAtMs) / 1000.0)`
  - 上限钳位：`posSec = min(posSec, effectiveActiveRoomDurationSeconds)`
- **漂移纠偏定时器（`driftTimer`）**：每 `2.0s` 检查一次本地 `AVPlayer.currentTime` 与 `expected` 的差值；若偏差 ≥ `0.8s` 且尚未到达歌曲末尾，则静默执行 `seekToTime:expected`。

### 8.3 VIP 30 秒试听截停闭环（2026-12-24 修复）

```mermaid
sequenceDiagram
    participant UI as SCListenRoomViewController
    participant SM as SCSocialManager
    participant PM as SCMusicPlayerManager
    participant Go as Go Server (/api/v1/rooms/:id/playback)

    Go-->>SM: room.playback（歌曲元数据含完整 durationMs=240s）
    SM->>PM: prepareSynchronizedSong（优先本地，否则实时取链）
    PM-->>UI: 回调 isTrial=YES, trialEndSeconds=30, duration≈30s
    SM->>SM: effectiveActiveRoomDurationSeconds 返回真实 30s
    UI->>UI: 进度条上限改为 0:30，徽标显示「VIP 试听版（30秒）」
    PM->>PM: 播放到 30s 触发 AVPlayerItemDidPlayToEndTime
    PM->>SM: onCurrentTrackDidFinish(song) 返回 YES（拦截单曲循环）
    PM->>PM: 暂停并停在 0:30
    SM->>SM: handleActiveRoomTrackDidReachEnd（stateVersion 防抖）
    alt 共享队列还有下一首 且 有控制权
        SM->>Go: action="next"
        Go-->>SM: 广播下一首 room.playback
    else 共享队列为空 且 有控制权
        SM->>Go: action="pause", positionMs=30000
        Go-->>SM: 广播暂停在 0:30（再次点播放自动从 0s 重播）
    end
```

---

## 9. 附录：可直接复制执行的 `curl` 全链路联调命令

```bash
# 1. 健康检查
curl -fsS http://localhost:8080/health | python3 -m json.tool

# 2. 演示账号一键登录并提取 Token
TOKEN=$(curl -fsS -X POST http://localhost:8080/api/v1/auth/demo \
  | python3 -c "import sys,json; print(json.load(sys.stdin)['accessToken'])")
echo "TOKEN=${TOKEN:0:24}..."

# 3. 查询我的资料与互关好友
curl -fsS -H "Authorization: Bearer $TOKEN" http://localhost:8080/api/v1/users/me | python3 -m json.tool
curl -fsS -H "Authorization: Bearer $TOKEN" http://localhost:8080/api/v1/social/friends | python3 -m json.tool

# 4. 查看公开一起听房间（应包含 SPOT26「深夜音乐客厅」）
curl -fsS -H "Authorization: Bearer $TOKEN" http://localhost:8080/api/v1/rooms | python3 -m json.tool

# 5. 加入 SPOT26 房间并发送一条房内聊天
ROOM_ID=$(curl -fsS -X POST -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" \
  -d '{"inviteCode":"SPOT26"}' http://localhost:8080/api/v1/rooms/join \
  | python3 -c "import sys,json; print(json.load(sys.stdin)['roomId'])")

curl -fsS -X POST -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" \
  -d '{"clientMsgId":"curl-test-1","body":"大家好，来自 curl 的问候！"}' \
  "http://localhost:8080/api/v1/rooms/${ROOM_ID}/messages" | python3 -m json.tool

# 6. 验证未带 Token 访问受保护接口返回 401
curl -i -s http://localhost:8080/api/v1/users/me | head -n 1
```
