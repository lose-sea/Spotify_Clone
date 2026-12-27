# Go 后端逐步深度学习教程（Objective-C 开发者视角）

[文档目录](../README.md#配套文档导航) · [Go 社交与一起听后端架构与接口文档](Go社交与一起听后端架构与接口文档.md) · [学习路线图](学习路线图.md)

> **适用对象**：已经熟悉 Objective-C / iOS 开发，第一次接触或刚入门 Go 语言后端。  
> **学习方法**：教程严格绑定本仓库真实运行的 [`Server/`](../Server)（13 个 `.go` 文件），**每节课 = 核心概念对照 + 真实源码逐段拆解 + 避坑指南 + 可立即动手的实验**。建议边读边在终端执行命令，7~10 天彻底吃透。

---

## 第 0 课：用 Objective-C 视角 15 分钟看懂 Go 核心语法

先建立直觉映射，不要死背语法表：

| 概念 | Objective-C / iOS | Go 后端（`Server/`） | 关键差异提醒 |
| --- | --- | --- | --- |
| 依赖管理 | `Podfile` + `CocoaPods` | `go.mod` + `go.sum` | Go 工具链原生内置，`go mod tidy` 自动拉包 |
| 类与属性 | `@interface User : NSObject` + `@property` | `type UserDTO struct { UserID int64 `json:"userId"` }` | 没有继承，用**组合**和**结构体标签**做 JSON 映射 |
| 实例方法 | `- (void)SendToUser:(int64_t)id` | `func (h *Hub) SendToUser(userID int64, ...)` | `(h *Hub)` 叫接收者，相当于 OC 隐式 `self` |
| 可见性 | `.h` 暴露 / `.m` 隐藏 | **首字母大写**导出（public），**小写**包内私有 | 不需要分 `.h` 和 `.m` 两个文件！ |
| 错误处理 | `NSError **` 二级指针或 `failure:` Block | 多返回值 `(result, error)` | 约定**立刻检查** `if err != nil { return ... }` |
| 清理释放 | `dealloc` / `@finally` | `defer rows.Close()` | 函数返回前必定执行（类似 Swift `defer`），**后进先出** |
| 字典 / 数组 | `NSMutableDictionary` / `NSMutableArray` | `map[int64]bool` / `[]int64` | 零值 `map` 不能直接写，必须先 `make(...)` 初始化 |
| 并发模型 | GCD 队列 + Block + `@synchronized` | `go fn()` 协程 + `chan` 管道 + `sync.RWMutex` | 协程极轻（几 KB 栈），一个进程轻松挂上万条 WebSocket |
| JSON 序列化 | `YYModel` / `NSJSONSerialization` | `encoding/json` (`Marshal` / `Unmarshal`) | 字段靠 `` `json:"..."` `` tag 自动对应 |

### 读 Go 代码时的 3 个小习惯

1. **忽略返回值用 `_`**：如 `_, _ = h.db.Exec(...)` 表示显式忽略返回的 `sql.Result` 和 `error`（Go 编译器禁止声明了变量却不使用）。
2. **结构体指针 `*`**：`*Handler`、`*sql.DB` 类似 OC 对象指针，传参时避免拷贝整个大结构体，也能在方法内部修改字段。
3. **短变量声明 `:=`**：`now := time.Now().UnixMilli()` 自动推断类型，等价于 `var now int64 = ...`。

---

## 第 1 课：服务入口、配置加载与 Gin 路由中间件

**精读文件**：[`Server/internal/config/config.go`](../Server/internal/config/config.go)、[`Server/main.go`](../Server/main.go)

### 1.1 环境变量配置（`config.go`）

```go
func Load() *Config {
    port := strings.TrimSpace(os.Getenv("PORT"))
    if port == "" { port = "8080" }
    dbPath := strings.TrimSpace(os.Getenv("DB_PATH"))
    if dbPath == "" { dbPath = "./data/social.db" }
    ...
}
```
- **对比 iOS**：iOS 用 `Config/*.xcconfig` → `Info.plist`；后端通常直接读操作系统环境变量，方便同一份二进制部署到测试、预发、生产环境而无需重新编译。

### 1.2 为什么要把 `NewRouter` 从 `main()` 抽离？

打开 `main.go`，你会发现路由装配全部放在了 `func NewRouter(database *sql.DB, cfg *config.Config) (*gin.Engine, *realtime.Hub)` 中，而不是直接写死在 `main()` 里。

- **工程原因（可测试性）**：`main()` 会真实打开硬盘数据库 `./data/social.db` 并阻塞监听 `8080` 端口；而抽离出 `NewRouter` 后，[`server_test.go`](../Server/server_test.go) 可以传入 `:memory:` 内存数据库和 `httptest.NewServer(router)`，在 **0.1 秒内完成全链路 HTTP + WebSocket 真实测试**！

### 1.3 Gin 的中间件（Middleware）与路由分组

```go
api := r.Group("/api/v1")
{
    authGroup := api.Group("/auth")     // 公开：注册/登录/演示/刷新/登出
    ...
    protected := api.Group("")
    protected.Use(auth.AuthMiddleware(cfg.JWTSecret)) // 统一挂鉴权拦截器！
    {
        protected.GET("/users/me", h.GetMe)
        ...
    }
}
```
- **中间件心智模型**：就像一个洋葱壳，每个请求进到 `h.GetMe` 之前，必须先穿过 CORS 中间件 → `AuthMiddleware`。如果 `AuthMiddleware` 调用了 `c.AbortWithStatusJSON(401, ...)`，请求立刻被拦下返回，根本不会执行后面的 Handler，**避免在 31 个接口里重复写 Token 校验代码**！

### 动手实验 1
1. 在终端执行 `cd Server && PORT=8081 DB_PATH=/tmp/test_social.db go run .`。
2. 另开终端执行 `curl http://localhost:8081/health`，观察返回的 `serverTimeMs`。
3. 按 `Ctrl+C` 停掉，检查 `/tmp/test_social.db` 是否已自动生成（测试完可 `rm -f /tmp/test_social.db*`）。

---

## 第 2 课：纯 Go SQLite 建表、PRAGMA 调优与幂等种子数据

**精读文件**：[`Server/internal/db/db.go`](../Server/internal/db/db.go)、[`Server/internal/db/seed.go`](../Server/internal/db/seed.go)、[`Server/internal/model/models.go`](../Server/internal/model/models.go)

### 2.1 匿名导入 `_ "modernc.org/sqlite"` 是什么？

```go
import (
    "database/sql"
    _ "modernc.org/sqlite"
)
```
Go 标准库 `database/sql` 只定义了通用数据库接口，**不绑定具体数据库**。前导下划线 `_` 表示“只执行该包的 `init()` 注册驱动函数，不直接调用它的符号”。注册完成后，`sql.Open("sqlite", dbPath)` 就能找到驱动。

### 2.2 4 句保命 `PRAGMA`

- `PRAGMA journal_mode = WAL;`：读写分离预写日志，读操作不阻塞写。
- `PRAGMA foreign_keys = ON;`：**SQLite 历史坑点**——默认不检查外键！必须显式开启，`ON DELETE CASCADE` 才会生效（例如删房间时自动清理 `room_members` 和 `room_queue`）。
- `PRAGMA busy_timeout = 5000;`：遇到并发写锁先等 5 秒重试，而不是立刻报错。
- `PRAGMA synchronous = NORMAL;`：在 WAL 下平衡性能与崩溃安全。

### 2.3 本项目真实踩坑：单连接嵌套查询死锁

在 `db.go` 中设置了 `database.SetMaxOpenConns(1)`（避免 SQLite 多连接写锁竞争）。开发中测试一度直接卡死，根因是这样的错误写法：

```go
// ❌ 错误示范：rows 还没关闭，就在循环内又发起 QueryRow！
rows, _ := h.DB.Query(`SELECT id FROM users`)
defer rows.Close() // 等整个函数结束才关闭！
for rows.Next() {
    var id int64
    rows.Scan(&id)
    h.fetchUserDTO(id, uid, false) // 💥 卡死！唯一连接正被 rows 占着！
}
```

```go
// ✅ 正确写法（见 social_handler.go / dm_handler.go / room_handler.go）
rows, _ := h.DB.Query(`SELECT id FROM users`)
var ids []int64
for rows.Next() {
    var id int64
    if rows.Scan(&id) == nil { ids = append(ids, id) }
}
_ = rows.Close() // 立刻归还唯一连接！

for _, id := range ids {
    u, _ := h.fetchUserDTO(id, uid, false) // ✅ 安全执行
    users = append(users, u)
}
```

> **对比 iOS**：类似 WCDB 在串行队列上做 `dispatch_sync` 重入嵌套一样，单连接池下的未关闭游标同样会引发自我死锁。

### 2.4 幂等种子数据（`seed.go`）

**什么是幂等（Idempotent）？** 执行 1 次和执行 100 次结果完全相同。`Seed()` 开头先查 `demo_spotify` 是否存在，存在就直接 `return nil`，确保每次重启服务都不会重复插入好友或重复创建房间。

### 动手实验 2
```bash
# 查看已建好的全部 11 张表
sqlite3 Server/data/social.db ".tables"

# 查看预置账号（观察 password_hash 是 $2a$10$ 开头的 bcrypt 密文）
sqlite3 -header -column Server/data/social.db "SELECT id, username, nickname, status_text FROM users;"

# 查看预置一起听房间
sqlite3 -header -column Server/data/social.db "SELECT id, name, invite_code, control_mode, state_version FROM rooms;"
```

---

## 第 3 课：密码加密（bcrypt）、JWT 签发与双 Token 轮换

**精读文件**：[`Server/internal/auth/jwt.go`](../Server/internal/auth/jwt.go)、[`Server/internal/handler/auth_handler.go`](../Server/internal/handler/auth_handler.go)

### 3.1 为什么后端用 `bcrypt` 而不是普通 `SHA-256`？

- 本机 iOS `SCPasswordHasher` 用 `SHA-256 + 随机盐`，速度极快。但在服务端，**快反而是缺点**——黑客拖库后每秒能用 GPU 暴力猜解数十亿次。
- `bcrypt` **刻意设计成慢哈希**（单次约 50~100ms），并且自带随机盐嵌入密文字符串里（形如 `$2a$10$<22位盐><31位哈希>`），校验时只需 `bcrypt.CompareHashAndPassword(hash, plain)` 无需单独建 `salt` 列。

### 3.2 为什么需要 Access Token + Refresh Token 双令牌？

| 令牌 | 有效期 | 存储位置（服务端） | 用途 |
| --- | --- | --- | --- |
| **Access Token (JWT)** | 24 小时 | **不存库（无状态）** | 每次 API/WS 请求携带，服务器用 `JWT_SECRET` 验签即知 `uid` |
| **Refresh Token** | 30 天 | `refresh_tokens` 表（**仅存 SHA-256 哈希**） | 仅在 Access 过期时调用 `/auth/refresh` 换新，**每次刷新立即吊销旧令牌（轮换）** |

- **思考题**：为什么 JWT 过期时间不能设 10 年？因为 JWT 一旦签发就无法在服务端单方面作废；缩短 Access Token 有效期 + 数据库可吊销 Refresh Token，兼顾了**无状态高性能**与**登出/盗号可即时踢下线**。

### 3.3 `AuthMiddleware` 的返回值传递

```go
uid, err := ParseAccessToken(secret, raw)
if err != nil {
    c.AbortWithStatusJSON(http.StatusUnauthorized, gin.H{"error": "登录令牌无效或已过期"})
    return
}
c.Set(ContextUserIDKey, uid)
c.Next()
```
注意：`c.Set` / `c.Get` 的作用域仅限**当前这一次 HTTP 请求生命周期**，不同用户的并发请求各自拥有独立的 `*gin.Context`，绝不会串号。

### 动手实验 3
1. 用 `curl` 注册一个新账号 `learner_01`（密码 `123456`），记下返回的 `accessToken` 和 `refreshToken`。
2. 把 `accessToken` 复制到 [jwt.io](https://jwt.io/) 解码（**不要填真实生产密钥**），亲眼看看 Payload 里的 `uid`、`iat`、`exp`——理解 **JWT 是签名防篡改，不是加密隐藏内容！**
3. 调用 `POST /api/v1/auth/refresh` 换取新 Token，再拿**旧的** `refreshToken` 重试一次，确认服务端返回 `401`。

---

## 第 4 课：社交关系图谱、心情状态与隐私过滤

**精读文件**：[`Server/internal/handler/handler.go`](../Server/internal/handler/handler.go)、[`Server/internal/handler/social_handler.go`](../Server/internal/handler/social_handler.go)

### 4.1 用一张 `follows` 表同时表达关注、粉丝与好友

本项目没有冗余建 `friends` 表，而是用**单表自连接（Self Join）**查询互关即好友：

```sql
SELECT f1.followee_id
FROM follows f1
JOIN follows f2
  ON f1.follower_id = f2.followee_id
 AND f1.followee_id = f2.follower_id
WHERE f1.follower_id = ?
```
翻译成大白话：**我关注了 TA（`f1`），同时 TA 也关注了我（`f2`）**。这样的好处是永远不会出现“关注表和好友表数据不一致”的 Bug。

### 4.2 SQLite 的 Upsert 写法（`now_playing`）

`UpdateNowPlaying` 使用了 `INSERT ... ON CONFLICT(user_id) DO UPDATE SET ...`：
- 第一次上报切歌时自动 `INSERT`；
- 之后每次上报自动 `UPDATE`，**一条 SQL 原子完成**，不需要先 `SELECT` 再判断插入还是更新。

### 4.3 隐私控制必须在**后端**强制执行

看 `fetchUserDTO` 这行核心权限判断：
```go
canSee := viewerID == targetID ||
    (incognito == 0 && (visibility == "public" || (visibility == "friends" && u.IsFriend)))
```
如果只在 iOS UI 里隐藏“隐身好友的歌曲”，别人抓包依然能看到；**在服务端序列化 DTO 前直接过滤掉**才是真正的隐私保护。同时在 `UpdateNowPlaying` 广播 WS 前也判断 `if incog == 0 && vis != "private"`。

### 动手实验 4
1. 用第 3 课的 `learner_01` 搜索 `demo`，关注 `demo_spotify`。此时确认返回值 `isFollowing: true, isFriend: false`。
2. 切换 `demo_spotify` 的 Token 反向关注 `learner_01`，观察返回值变为 `isFriend: true`。
3. 调用 `PUT /api/v1/now-playing` 传 `incognito: true`，再用另一个账号调 `GET /api/v1/social/activity` 确认对方看不到曲目。

---

## 第 5 课：私信会话设计、游标未读数与弱网幂等去重

**精读文件**：[`Server/internal/handler/dm_handler.go`](../Server/internal/handler/dm_handler.go)

### 5.1 为什么会话表需要 `dm_key = min_max`？

假设 A（id=1）给 B（id=2）发消息，同时 B 也点开了 A 的私聊窗口。如果不加约束，数据库可能会建出两条重复会话（`1→2` 和 `2→1`）。  
`ensureConversation` 先排序保证 `minID < maxID`，拼出唯一键 `"1_2"` 加上 `UNIQUE(dm_key)` 约束，**并发下即使两边同时点开也只会命中同一条会话**。

### 5.2 用“游标”算未读数，不要维护易错的计数器

每次发消息都给 `unread_count + 1`，在并发/撤回/已读时极易漂移出错。本项目采用**已读水位线（Cursor）**：
- `conversation_members.last_read_message_id` 记录“我最后读到哪条消息 ID”。
- 查未读数：`SELECT COUNT(*) FROM messages WHERE conversation_id = ? AND id > ? AND sender_id != ?`（自己发的不算未读）。
- 标记已读：`UPDATE ... SET last_read_message_id = MAX(last_read_message_id, ?)`——**`MAX` 保证迟到的旧已读请求绝不会把游标往回拉**！

### 5.3 弱网发消息必备：`clientMsgId` 幂等去重

在地铁里点“发送”，服务端其实已经写入数据库并推送给了对方，但回包丢了。客户端重试时如果再发一次，就会出现两条一模一样的消息。  
解决方法：客户端每条消息生成 UUID 作为 `clientMsgId`；数据库建唯一索引 `UNIQUE(sender_id, client_msg_id)`。服务端收到请求先查是否已存在：
- **已存在**：直接把原消息返回（状态码 `200`），**不重复插库、不重复推送 WS**；
- **不存在**：插入并广播 WS `dm.message`（状态码 `201`）。

### 动手实验 5
用同一个 `clientMsgId: "idem-999"` 连续调用两次 `POST /api/v1/dm/conversations/:id/messages`，观察第一次返回 `201 Created`，第二次返回 `200 OK`，且两次返回的 `messageId` 完全一致！

---

## 第 6 课：WebSocket Hub 并发架构（Go 最精华实战）

**精读文件**：[`Server/internal/realtime/hub.go`](../Server/internal/realtime/hub.go)

这是整套后端最值得反复读三遍的文件。一个生产级 WebSocket 服务需要同时解决 5 个问题：

### 6.1 为什么用两个 Map？
```go
userClients map[int64]map[*Client]bool // userId -> 该用户的所有在线设备（支持多端登录！）
roomClients map[int64]map[*Client]bool // roomId -> 房间内所有在线连接
```
- 发私信、推状态 → 查 `userClients[userID]`。
- 一起听房间同步、房内聊天 → 查 `roomClients[roomID]`。

### 6.2 并发黄金技巧：拷贝快照后立刻释放锁！

看 `BroadcastRoom`（第 212 行）：
```go
h.mu.RLock()
set := h.roomClients[roomID]
targets := make([]*Client, 0, len(set))
for c := range set {
    targets = append(targets, c)
}
h.mu.RUnlock() // ← 立刻放锁！绝不持锁做网络发送！

for _, c := range targets {
    c.enqueueRaw(raw)
}
```
- **为什么要先拷贝再放锁？** 如果在持锁期间直接往连接写数据，某一个用户断网/卡顿就会拖住整把锁，连带全服所有新登录、心跳和别的房间广播全部冻结。
- **为什么读写都用 `RWMutex`？** 广播和查在线（`IsOnline`）只读 map，多协程可并发持 `RLock`；只有上线/下线/进退房才需要独占 `Lock`。

### 6.3 每个连接为什么要拆 `readPump` 和 `writePump` 两个 Goroutine？

`gorilla/websocket` 规定：**同一条 `conn` 允许 1 个读协程 + 1 个写协程并发，但禁止多个协程同时写 `conn`！**
- 所以所有业务 Handler 和广播**绝不直接调 `conn.WriteMessage`**，而是往 `client.send`（容量 64 的 buffered channel）塞字节数组；
- 只有 `writePump` 这**唯一一个协程**从 `c.send` 取出数据并写给网络，同时用 `time.NewTicker(25s)` 定期发 Ping 心跳，从架构上根绝并发写 Panic！

### 6.4 慢消费者保护（Non-blocking Send）

```go
select {
case c.send <- raw:
default:
    // 缓冲满（说明该客户端网络严重拥堵），直接丢弃本次新消息，避免阻塞广播协程
}
```
> **小作业**：源码注释写的是“丢弃最旧消息”，实际上这个 `select` 丢弃的是新消息。你能试着用 `select { case <-c.send: default: }` 先弹出一条旧消息再塞入新消息吗？

### 6.5 `c.close()` 为什么要加 `c.mu` 和 `c.closed` 标志？

Go 语言里对一个已经 `close` 的 `channel` 再次 `close` 或发送数据会直接 **Panic 崩溃**！用 `c.mu` + `c.closed` 确保无论 `readPump` 还是 `writePump` 先报错退出，关闭动作只执行一次。

### 动手实验 6
在终端同时打开两个窗口，用 `wscat`（或 Python `websockets`）分别以 `demo_spotify` 和 `alice_music` 的 Token 连接 `ws://localhost:8080/ws?token=...`，在一个窗口发 `{"event":"ping","data":{"clientTimeMs":1735000000000}}` 看 `pong` 返回；再用 `curl` 发一条私信，观察另一窗口**毫秒级实时弹出** `dm.message`！

---

## 第 7 课：一起听状态机、权限控制与房主自动移交

**精读文件**：[`Server/internal/handler/room_handler.go`](../Server/internal/handler/room_handler.go)

### 7.1 房间的“单一事实来源”模型

房间并不保存“此刻播放到几分几秒”的每秒定时器（否则 1000 个房间每秒要写 1000 次 DB！）。它只存 4 个字段：
- `current_track_json`（当前曲目）
- `is_playing`（是否正在播）
- `position_ms`（**上次状态变更那一刻**的进度）
- `updated_at`（**服务端毫秒时间戳**）
- `state_version`（每次变更单调递增的版本号）

任何客户端在任何时刻都能自己算出当前理论进度：`position_ms + (nowServerMs - updated_at)`！

### 7.2 邀请码设计细节

看 `handler.go` 的 `generateInviteCode()`：
```go
const chars = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
```
**细节点**：故意剔除了 `0/O` 和 `1/I`，防止用户肉眼抄邀请码时混淆；并用 `crypto/rand`（密码学安全随机数）而非普通 `math/rand`。

### 7.3 权限校验与房主离开边界

- **控制权校验**：`if controlMode == "host_only" && hostID != uid { return 403 }`。
- **空房自动回收**：`LeaveRoom` 删除成员后统计 `remainCount`；如果为 `0`，置 `is_closed = 1, is_playing = 0` 并广播 `room.closed`。
- **房主自动移交**：如果离开的是房主且房内还有人，查 `ORDER BY joined_at ASC LIMIT 1` 把 `host_user_id` 移交给最早加入的成员并广播 `room.state`。

### 动手实验 7
在房间内切到 `host_only` 模式，用另一个账号尝试发 `POST /api/v1/rooms/:id/playback` 暂停，验证服务端严格返回 `403`。

---

## 第 8 课：编写 0.1 秒跑完的端到端自动化测试

**精读文件**：[`Server/server_test.go`](../Server/server_test.go)

这个测试文件演示了 Go 后端测试的黄金套路：
1. `db.Open(":memory:")`：每个测试启动一份纯净内存 SQLite，测完即焚、零残留。
2. `db.Seed(database)` 调用两次：验证种子逻辑**幂等**。
3. `httptest.NewServer(router)`：在系统随机空闲端口启动真实 HTTP + WS 服务，测试结束 `defer ts.Close()` 自动关闭。
4. 用真实 `http.DefaultClient` 和 `websocket.DefaultDialer` 完整跑通 7 步核心链路（健康检查 → 演示登录 → 查预置好友/房间 → 注册并互关 → WS `ping/pong` → 私信幂等去重 → 建房/邀请码进房/`host_only` 403/房主切歌 `stateVersion:2`/房主离房移交）。

### 动手实验 8
执行 `cd Server && go test -v ./...`，确认 `PASS` 且耗时约 `0.1s`。  
**挑战练习**：在 `server_test.go` 末尾追加第 8 步测试：让最后一个成员 `charlie_test` 调用 `POST /api/v1/rooms/:id/leave`，断言返回 JSON 包含 `"closed":true` 且再查 `GET /api/v1/rooms/:id` 返回 `404`。

---

## 第 9 课：iOS 客户端全链路对接剖析（Go 后端 ↔ Objective-C）

按数据流向串联 iOS 端 5 层代码：

1. **模型层**：[`SCSocialModels.h`](../SpotifyClone/Models/SCSocialModels.h) / [`.m`](../SpotifyClone/Models/SCSocialModels.m)  
   手工编写 `fromDictionary:` 与 `toDictionary`，把 Go 的 JSON DTO 转为 OC 强类型对象，并提供 `[SCSocialTrack toSongModel]` 直接喂给播放器。
2. **REST 层**：[`SCSocialAPIClient.h`](../SpotifyClone/Services/SCSocialAPIClient.h) / [`.m`](../SpotifyClone/Services/SCSocialAPIClient.m)  
   封装 30+ 个方法；亮点在 `requestMethod:path:body:auth:allowRetry:completion:` 的 **401 自动续签 + 单次重放**（注意 `allowRetry:NO` 防止死循环）。
3. **WS 实时层**：[`SCRealtimeClient.h`](../SpotifyClone/Services/SCRealtimeClient.h) / [`.m`](../SpotifyClone/Services/SCRealtimeClient.m)  
   - 原生 `NSURLSessionWebSocketTask`（无需引第三方 Socket 库）。
   - `connectionEpoch` 令牌过滤旧连接关闭回调，防止重连竞态。
   - 指数退避重连（`1s → 2s → 4s → 8s → 15s` 封顶）。
   - 建连连发 5 次 `ping` 取中位数校准 `clockOffsetMs`。
4. **业务协调中枢**：[`SCSocialManager.h`](../SpotifyClone/Managers/SCSocialManager.h) / [`.m`](../SpotifyClone/Managers/SCSocialManager.m)  
   - 按账号保存 Token、调度 WS 房间订阅。`acceptRoomUpdate:syncPlayback:` 过滤其他房间及较旧版本的播放回包。
   - 进房时 `syncActiveRoomPlayback` 立即撤下不同的旧曲，空房停止播放。房间音频就绪后，`applyRemoteRoomPlayback:` 按最新服务器进度定位，只有房间正在播放才开播。
   - **VIP 30 秒试听截停**：通过 `effectiveActiveRoomDurationSeconds` 与 `SCMusicPlayerManager.onCurrentTrackDidFinish` 拦截回调，确保试听曲目到 30 秒精准停住或自动切队列下一首。
5. **UI 界面层**：
   - [`SCSocialViewController`](../SpotifyClone/Controllers/Social/SCSocialViewController.m)：社交总览、未读红点、隐身开关、快速入口。
   - [`SCFriendsViewController`](../SpotifyClone/Controllers/Social/SCFriendsViewController.m)：搜人、关注/互关好友、心情状态、拉黑、一键发起私聊/分享。
   - [`SCChatViewController`](../SpotifyClone/Controllers/Social/SCChatViewController.m)：会话列表与聊天页（文本/歌曲卡/邀请卡，隐藏 MiniPlayer，键盘避让）。
   - [`SCListenRoomViewController`](../SpotifyClone/Controllers/Social/SCListenRoomViewController.m)：房间大厅与同步房内页（点歌弹窗、共享队列、房内聊天、权限切换、VIP 试听标识、隐藏 MiniPlayer）。

---

## 第 10 课：7 天分步打卡清单 & 12 道自测题

### 7 天打卡路线

- [ ] **Day 1**：精读第 0~1 课（Go 语法对照、`config.go`、`main.go`），完成实验 1。
- [ ] **Day 2**：精读第 2 课（`db.go`、`seed.go`、`models.go`），用 `sqlite3` 查清 11 张表。
- [ ] **Day 3**：精读第 3~4 课（JWT 轮换、单表自连接互关、隐私过滤），完成实验 3、4。
- [ ] **Day 4**：精读第 5 课（`dm_key`、游标未读、`clientMsgId` 幂等），完成实验 5。
- [ ] **Day 5**：精读第 6 课（`hub.go` 双协程、快照放锁、channel 缓冲），完成实验 6。
- [ ] **Day 6**：精读第 7~8 课（一起听状态机、`server_test.go`），并完成第 8 课挑战测试。
- [ ] **Day 7**：精读第 9 课，在 Xcode + 终端双端打断点跑通一次完整的私信与一起听 VIP 试听流程。

### 12 道高频自测题（先独立思考，再看折叠答案）

1. **为什么 `modernc.org/sqlite` 需要用 `_` 匿名导入？**
   > 仅触发其 `init()` 向 `database/sql` 注册名为 `"sqlite"` 的驱动，业务代码面向标准接口编程。
2. **`SetMaxOpenConns(1)` 下，循环 `rows.Next()` 时再查 DB 为什么会死锁？如何解决？**
   > 唯一连接被外层未关闭的 `*sql.Rows` 占用，内层查询永远等不到空闲连接；先收集 ID 切片并立即 `rows.Close()`，再做子查询。
3. **Access Token（JWT）和 Refresh Token 各自解决了什么问题？**
   > Access 无状态高性能、短周期降低泄露窗口；Refresh 存库哈希可主动吊销，每次刷新轮换兼顾持久登录与安全性。
4. **JWT 里的 `uid` 能被用户自己修改吗？别人能看到 `uid` 吗？**
   > 不能修改（篡改后 HMAC-SHA256 验签失败）；但别人**能** Base64 解码看到，所以绝不能往 JWT 里放密码或隐私字段。
5. **为什么 SQLite 中建了 `ON DELETE CASCADE` 后还要执行 `PRAGMA foreign_keys = ON`？**
   > SQLite 出于历史兼容性默认关闭外键检查，必须对每个连接显式开启。
6. **两人同时向对方发私信，如何保证不会建出两条会话？**
   > `min_max` 规范化生成 `dm_key` 并添加 `UNIQUE(dm_key)` 数据库唯一约束。
7. **标记已读时为什么写 `MAX(last_read_message_id, ?)` 而不是直接赋值？**
   > 防止弱网下先发后到的旧请求把已读游标往回退，导致已读消息重新变成未读。
8. **`clientMsgId` 幂等去重依赖内存缓存还是数据库约束？为什么？**
   > 依赖数据库 `UNIQUE(sender_id, client_msg_id)`；内存缓存重启会丢且无法抗并发重入。
9. **WebSocket `BroadcastRoom` 为什么要先拷贝 `*Client` 切片再释放 `RLock`？**
   > 避免持锁做发送操作阻塞其他协程对在线表和房间表的读写，防止单点慢消费者拖死全服。
10. **为什么每个 WebSocket 连接必须用独立的 `writePump` 协程写数据？**
    > `gorilla/websocket` 不支持多协程并发写同一个 `conn`，通过 `chan []byte` 串行化写入彻底避免并发写崩溃。
11. **一起听房间为何不每秒在服务端把 `position_ms` 写入数据库？**
    > 高频写 DB 浪费资源；只需存状态变更时的 `(position_ms, updated_at, is_playing, state_version)`，客户端结合对时偏移自行外推当前秒数。
12. **为什么一起听播放 VIP 试听歌曲时，光靠 `room.currentTrack.durationMs` 不够？**
    > 元数据里存的是完整版时长（如 4 分钟），而实际播放链接只有约 30 秒试听片段；必须在客户端取链拿到真实时长后用 `effectiveActiveRoomDurationSeconds` 钳位进度条，并拦截 `AVPlayerItemDidPlayToEndTime` 通知服务端切歌或暂停。
