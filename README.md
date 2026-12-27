# SpotifyClone（Objective-C iOS 音乐播放器 + Go 社交与一起听后端）

基于 **Objective-C + UIKit（纯代码 Masonry）+ AVPlayer + WCDB.objc + AFNetworking** 构建的高还原度 **Spotify iOS 原生深色风格** 音乐播放器，并配套自建 **Go + Gin + WebSocket + SQLite** 社交与一起听后端（[`Server/`](Server)）。默认通过第三方 HTTPS 音乐服务访问曲库，支持搜索、歌单/专辑/艺人详情、歌词、评论浏览、离线播放，以及**多账号切换、云端账号、互关好友、实时在线状态、心情状态、实时私信、一起听房间同步播放**。第一次拉取请先看[环境要求与快速启动](#环境要求与快速启动)；想了解实现可从[学习路线图](Docs/学习路线图.md)开始。

> **免责声明**：本项目所对接的网易云音乐接口为第三方非官方社区开源服务，仓库内参考截图与 UI 复刻仅用于个人学习与技术研究，严禁用于任何商业用途。

---

## 核心功能一览

- **账号与游客系统**
  - 暗紫舞台光效登录欢迎页（支持邮箱登录、免费注册、Google / Apple 占位提示、等宽**「演示账号一键登录」**直连 Go 后端 `demo_spotify` 账号，以及底部「以游客身份继续」）。已移除 Facebook 入口及底部冗余提示。
  - 极简邮箱登录/注册表单（密码显隐切换与格式校验）；本地邮箱账号密码采用 **随机盐 + CommonCrypto SHA-256** 存储至 WCDB；Go 社交后端账号采用 **`bcrypt` + HS256 JWT（24h）+ Refresh Token 轮换（30d）**。
  - 游客使用固定 `guest` ID；退出后保留收藏、歌单、播放/搜索历史和下载记录，下次进入游客模式可继续使用。
  - 从「设置和隐私 → 账号与切换」添加或切换已保存账号。切换会暂停播放，并按当前账号重新加载音乐库和收听统计；Go 社交登录凭证按本地账号分别保存。
- **首页（`UICollectionViewCompositionalLayout` + 无限滚动分页）**
  - 顶栏圆形头像呼出侧边抽屉 + 4 个筛选 Chip（**全部 / [音乐 → 弹簧展开 关注中] / 专辑**；已移除播客、有声书）。
  - 单一 `UICollectionView` 混排 2 列快速访问卡、3 行横向分页「开始收听」（在播歌曲名亮起 Spotify 绿）、横滑推荐歌单/电台/艺人/专辑/榜单；**「全部 / 音乐 / 专辑」三大 Tab 均支持下滑至距底部 280pt 自动增量分页加载更多真实分区**（含全局 `SCHomeLoadMoreFooterView` 与失败冷却防抖）。
  - 「专辑」Tab 首屏展示「本周新碟精选」，后续 4 页并发拉取华语、欧美、日语、韩语新碟及流派热门专辑；首页刷新失败时保留已加载内容。
- **侧边个人菜单抽屉（`SCDrawerContainerViewController` + `SCSideDrawerViewController`）**
  - 82% 屏宽 `#1F1F1F` 抽屉 + 半透明遮罩 + 屏幕左缘 28pt 边缘右滑手势（不与首页横滑冲突，详情页自动让位给系统侧滑返回）。
  - 顶部展示当前账号头像、昵称与状态，并可进入个人资料；添加或切换账号在「设置和隐私」中完成。底部保留独立的「退出登录」按钮。
- **真实搜索系统**
  - 三态切换状态机：未激活浏览分类网格 ↔ 激活态 WCDB 搜索历史（单条左滑删除 / 一键清空）与实时联想 ↔ 搜索结果分页列表（歌曲 / 专辑 / 艺人 / 歌单 4 分类）。
  - 320ms 输入防抖 + 自动取消上一未完成请求（`NSURLSessionDataTask cancel`），断网或异常时展示真实错误态与重试按钮。
- **音乐库、四栏导航与 Go 社交/一起听**
  - 底部为 **主页 / 搜索 / 音乐库 / 社交**，创建歌单入口位于音乐库右上角。
  - **好友与私信**：支持找用户、关注与拉黑、心情状态和实时在线状态。互关成为好友，并自动在会话中插入一条提示。私信支持文字、歌曲分享卡和房间邀请卡，通过 `clientMsgId` 避免重复发送。新版不再提供「好友正在听」动态及其隐身开关。
  - **一起听**：可以从大厅创建房间或加入房间，支持邀请码、同步播放、共享队列、控制权限与房内聊天。成员的最后一条 WebSocket 连接断开后会自动离房；房主离开时有其他成员则移交房主，无人则关闭房间。
  - **私聊页（`SCChatViewController`）与一起听房间（`SCListenRoomViewController`）自动隐藏底部悬浮 `SCMiniPlayerView`** 并消除多余底部留白，返回上级页面自动恢复显示；房间页与私聊页均支持平滑键盘避让。
  - 播放器可读取热门评论和楼层回复；自己写的评论、回复和点赞状态保存在本机 `NSUserDefaults`。
  - 音乐库支持「我喜欢的歌曲」置顶、自建歌单增删改与曲目管理、收藏歌单/专辑、关注艺人及离线已下载筛选；另附本地收听统计图表页（`SCListeningStatsViewController`）。
- **AVPlayer 音频引擎、歌词、离线下载与 VIP 试听同步**
  - 全局单例 `SCMusicPlayerManager` + 常驻悬浮 `SCMiniPlayerView`（支持 `suppressed` 按页抑制）+ 可滚动 `SCFullPlayerViewController`（封面主色渐变背景、内嵌「歌词预览」卡）+ 全屏滚动 `SCLyricViewController`（LRC 解析、二分高亮同步、防手动拖动回弹、点击任意行跳播）+ `SCPlayQueueViewController`。
  - 支持顺序 / 随机 / 单曲循环、后台播放（`UIBackgroundModes: audio`）、锁屏封面与远程播控（`MPNowPlayingInfoCenter` / `MPRemoteCommandCenter`）、来电中断与拔耳机自动暂停。
  - 一起听播放 **VIP 试听歌曲** 时，自动以真实试听片段时长（约 `0:30`）作为进度条上限并在状态徽标显示「VIP 试听版（XX秒）」，播到末尾后拦截本地单曲循环并自动切共享队列下一首或暂停在末尾。
  - 播放/下载前实时拉取 `/song/url/v1`，自动升级 `https://`、无可用地址提示「暂无播放权限」；离线下载支持进度刷新、暂停/恢复/重试、多账号音频文件复用与引用计数清理、断网离线优先播放。

---

## 技术栈、第三方库与素材来源

### iOS 客户端依赖（CocoaPods）

| 依赖库 | 固定版本 | 用途 |
| --- | --- | --- |
| `AFNetworking` | `4.0.1` | 曲库 HTTP 网络层封装（`Podfile` 的 `post_install` 自动移除 iOS 26/27 私有头 `<netinet6/in6.h>`） |
| `SDWebImage` | `5.21.7` | 封面异步加载与内存/磁盘缓存（配合 `?param=宽y高` 裁剪大幅降低流量与内存） |
| `YYModel` | `1.0.4` | JSON → Objective-C Model 映射与多接口字段兼容转换 |
| `Masonry` | `1.1.0` | 100% 纯代码链式 Auto Layout 布局（无 Storyboard/XIB 业务界面） |
| `WCDB.objc` | `2.1.16` | 腾讯开源 SQLite/SQLCipher ORM，本机多账号持久化（`.mm` 隔离封装；间接依赖 `WCDBOptimizedSQLCipher 1.4.8`） |

版本由 [`Podfile`](Podfile) 与 [`Podfile.lock`](Podfile.lock) 锁定，首次拉取请使用 `pod install`。`post_install` 会注入默认曲库配置和可选的本地覆盖，无需手改 Xcode 工程。

### Go 社交与一起听后端依赖（[`Server/go.mod`](Server/go.mod)）

| 依赖包 | 固定版本 | 用途 |
| --- | --- | --- |
| `github.com/gin-gonic/gin` | `v1.12.0` | REST 路由、中间件分组与 JSON 校验 |
| `github.com/gorilla/websocket` | `v1.5.3` | WebSocket 长连接、心跳与房间实时广播 |
| `github.com/golang-jwt/jwt/v5` | `v5.4.0` | HS256 JWT Access Token 签发与校验 |
| `golang.org/x/crypto` | `v0.62.0` | `bcrypt` 密码哈希与校验 |
| `modernc.org/sqlite` | `v1.64.0` | 纯 Go SQLite 驱动（免 CGO），本地 WAL 持久化 |

### 图标与视觉素材来源

- **界面图标**：全部采用 Apple 系统原生 **SF Symbols**（无外部版权图标库）。
- **登录页舞台背景**：原创无版权暗紫舞台氛围背景图 `login_hero_bg`（存放于 `SpotifyClone/Assets.xcassets/login_hero_bg.imageset`）。

---

## 项目目录结构

仓库分为 iOS 客户端、Go 社交后端和中文学习文档：

```text
Spotify_Clone/
├── SpotifyClone.xcodeproj / SpotifyClone.xcworkspace
├── Podfile / Podfile.lock
├── Config/
│   └── Config.example.xcconfig          # 默认远程曲库地址（可选 Secrets.xcconfig 覆盖）
├── Server/                              # Go 社交与一起听后端
│   ├── main.go / server_test.go / go.mod / go.sum / README.md
│   └── internal/
│       ├── config/                      # 环境变量配置加载
│       ├── auth/                        # bcrypt、HS256 JWT、Refresh Token、AuthMiddleware
│       ├── db/                          # SQLite 表迁移 + PRAGMA + 幂等种子数据
│       ├── model/                       # 前后端 JSON DTO 定义
│       ├── realtime/                    # WebSocket Hub 双协程读写泵与房间广播
│       └── handler/                     # auth / social / dm / room REST 接口
├── SpotifyClone/                        # iOS 客户端
│   ├── main.m / AppDelegate.* / SceneDelegate.* / Info.plist
│   ├── App/                             # SCAppCoordinator, SCNavigationController
│   ├── Controllers/
│   │   ├── Login/                       # SCLoginWelcomeVC（含演示一键登录）, SCEmailAuthVC
│   │   ├── Main/                        # SCMainTabBarController（四栏 + 按页抑制 MiniPlayer）
│   │   ├── Drawer/                      # SCDrawerContainerVC, SCSideDrawerVC
│   │   ├── Home/                        # SCHomeVC（4 Chip 含专辑 + 无限分页）
│   │   ├── Search/                      # SCSearchVC
│   │   ├── Library/                     # SCLibraryVC
│   │   ├── Social/                      # SCSocialVC, SCFriendsVC, SCChatVC, SCListenRoomVC
│   │   ├── Detail/                      # SCPlaylistDetailVC, SCAlbumDetailVC, SCArtistDetailVC
│   │   ├── Player/                      # 完整播放器、歌词、队列与评论抽屉
│   │   ├── Download/                    # SCDownloadVC
│   │   └── Settings/                    # SCSecondaryPages, SCListeningStatsVC
│   ├── Views/                           # Common, Home, Player（SCMiniPlayerView）, Settings（Charts）
│   ├── Models/                          # 曲库模型 + SCSocialModels + SCCommentModel + 歌词模型
│   ├── Services/                        # 曲库服务 + SCSocialAPIClient + SCRealtimeClient
│   ├── Managers/                        # User, Library, Player, Queue, AudioSession, Remote, Download, Stats, Social
│   ├── Database/                        # SCDatabaseManager.h / .mm（WCDB 10 张表）
│   ├── Utils/                           # SCTheme, SCURLHelper, SCToast, SCPasswordHasher
│   └── Assets.xcassets / Base.lproj
├── Spotify截图/                         # 界面还原参考截图
└── Docs/                                # 架构、接口、数据库和逐步学习文档
```

---

## 环境要求与快速启动

- **iOS**：macOS + Xcode（项目使用 27.1），最低部署目标 iOS 15.0，CocoaPods 锁文件由 1.17.0 生成。
- **Go**：使用社交功能时需 Go 1.26.0 或更新版本。后端使用纯 Go SQLite，不需要配置独立数据库或为 SQLite 安装 C 编译器。

| 想体验什么 | 需要启动什么 |
| --- | --- |
| 游客模式、曲库搜索、播放和本地音乐库 | 只启动 iOS App。曲库默认直连第三方 HTTPS 服务 `https://music.api.yezau.com`，不用启动 Go 或 Node。 |
| 演示账号、云账号、好友、私信和一起听 | 另启动本仓库的 Go 后端。Go 后端不提供曲库或音频流。 |
| 对照调试本机曲库 | 可选的外部 Node 曲库服务，不是 Go 后端的一部分。切换方法见[工程搭建与环境配置](Docs/工程搭建与环境配置.md)。 |

### 1. 首次拉取：安装 iOS 依赖并运行

先确认 `pod --version` 可正常运行，再在仓库根目录执行：

```bash
pod install
open SpotifyClone.xcworkspace
```

在 Xcode 中选 `SpotifyClone` scheme 和任意已安装的 iPhone 模拟器，按 `⌘R`。`Pods/` 未提交，`pod install` 会生成 Xcode 所需的 `.xcconfig`；请打开 `.xcworkspace`，不要单独打开 `.xcodeproj`。若要使用真机，在 `SpotifyClone` target 的 **Signing & Capabilities → Team** 中选自己的开发团队。

### 2. 按需启动 Go 社交后端

在另一个终端，从仓库根目录执行：

```bash
cd Server
go run .
```

默认使用 `8080` 端口，数据库位于 `Server/data/social.db`。可在另一终端运行 `curl -fsS http://localhost:8080/health` 检查服务是否启动，正常时返回 `status: "ok"`。

- **模拟器**默认访问 `http://localhost:8080`。先启动服务，再在登录页选择「演示账号一键登录」。
- **真机**上的 `localhost` 指手机本身。让 iPhone 和 Mac 加入同一局域网，先进入游客模式，再到「设置和隐私 → 应用与隐私 → Go 社交后端地址（点击修改）」填写 `http://<Mac 局域网 IP>:8080`。然后通过「账号与切换 → 添加账号」，用演示账号或自己的云账号登录。
- **联调**：本地演示账号为 `demo_spotify`、`alice_music`、`bob_beats`（均用测试密码 `Spotify123`）。建议用两个账号从「一起听大厅」新建房间并共享邀请码。服务启动时会关闭旧房间，种子数据里的 `SPOT26` 也不能作为固定入口。

后端配置项 `PORT`、`DB_PATH`、`JWT_SECRET` 及 `go test -v ./...` 的使用说明见 [Server README](Server/README.md)。

---

## 配套文档导航

| 文档 | 定位与阅读建议 |
| --- | --- |
| [学习路线图](Docs/学习路线图.md) | 第一次阅读：跟着一首歌做实验，再按 iOS + Go 双路线复习 |
| [工程搭建与环境配置](Docs/工程搭建与环境配置.md) | 启动 iOS 工程与 Go 后端、切换远程/本机环境 |
| [项目架构与导航](Docs/项目架构与导航.md) | 四栏导航、业务分层、本机 WCDB 与双后端协同边界 |
| [源码文件速查](Docs/源码文件速查.md) | 按问题定位 iOS 与 Go 后端第一处断点及全量文件表 |
| [逐文件深度学习指南](Docs/逐文件深度学习指南.md) | 01～68 站，覆盖核心 iOS 模块与社交客户端，含 6 条断点追踪路线 |
| [Server README](Server/README.md) | 当前后端启动、配置、演示与测试说明 |
| [Go 社交与一起听后端架构与接口文档](Docs/Go社交与一起听后端架构与接口文档.md) | 架构与 WebSocket 学习参考；当前路由以 [`Server/main.go`](Server/main.go) 为准 |
| [Go 后端逐步深度学习教程](Docs/Go后端逐步深度学习教程.md) | 面向 OC 开发者的第 0～10 课详细教程（含代码拆解、死锁复盘、实验与自测题） |
| [音乐 API 接口文档](Docs/音乐API接口文档.md) | 第三方曲库远程接口样例、评论分页与本机 Node 对照 |
| [数据库设计](Docs/数据库设计.md) | 本机 WCDB 的主键/索引、双账号实验，及与服务端 SQLite 的分工 |
| [学习问答与原理解析](Docs/学习问答与原理解析.md) | Q1～Q22：涵盖 ARC、布局死循环、分页、WebSocket、VIP 试听与幂等去重 |
| [项目开发进度](Docs/项目开发进度.md) | 当前版本、已验证范围与待手动验收清单 |
| [开发日志](Docs/开发日志.md) | 按日期复盘全部功能演进、排错过程与验证记录 |

---

## 常见问题（FAQ）

1. **`Unable to open base configuration reference file` 或找不到 Pod 头文件**：在仓库根目录运行 `pod install`，确认成功后重新打开 `SpotifyClone.xcworkspace`。
2. **`Signing for "SpotifyClone" requires a development team`**：如果只是验证项目能否运行，改选 iPhone 模拟器；真机需要配置自己的 Team。
3. **`No visible @interface ... switchSessionForUser:`**：这是旧版 `main` 的代码缺失，不是 CocoaPods 或签名问题。先更新到最新 `main`；当前代码已补齐声明和实现。
4. **演示账号登录失败或社交页连不上**：先检查 Go 后端 `/health`；模拟器用 `localhost`，真机检查局域网 IP、端口和 Mac 防火墙。曲库正常并不代表 Go 后端已连接。
5. **在 `.xcconfig` 写曲库地址时被截断**：`//` 会被当作行注释，例如 `http://localhost:3000` 要写成 `http:/$()/localhost:3000`。App 内填写社交后端地址时则用正常的 `http://`。
6. **歌曲显示「VIP 试听版」或「暂无播放权限」**：由曲库接口返回的试听或播放权限决定。一起听房间会在到达实际试听时长上限时切下一首或暂停。
