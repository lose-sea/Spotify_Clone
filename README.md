# SpotifyClone（Objective-C iOS 音乐播放器）

基于 **Objective-C + UIKit（纯代码 Masonry）+ AVPlayer + WCDB.objc + AFNetworking** 构建的高还原度 **Spotify iOS 原生深色风格** 音乐播放器。项目接入本机部署的 `NeteaseCloudMusicApi` 提供真实曲库、搜索、歌单/专辑/艺人详情、实时歌词与离线下载播放能力；全项目 **101 个 `.h/.m/.mm` 源码文件（51 组核心源码）** 均内置详细中文工程注释，并配套从零搭建与逐文件深度学习文档。

> **免责声明**：本项目所对接的网易云音乐接口为第三方非官方社区开源服务，仓库内参考截图与 UI 复刻仅用于个人学习与技术研究，严禁用于任何商业用途。

---

## 核心功能一览

- **账号与游客系统**
  - 暗紫舞台光效登录欢迎页（支持邮箱登录、免费注册、Google / Apple / Facebook 占位提示与底部「以游客身份继续」）。
  - 极简邮箱登录/注册表单（密码显隐切换与格式校验）；邮箱账号密码采用 **随机盐 + CommonCrypto SHA-256** 存储至本地 WCDB。
  - 游客模式使用固定 `guest` userId 存本地 WCDB，退出登录后保留本地收藏、歌单、播放/搜索历史与下载关联，重启自动恢复登录态。
- **首页（`UICollectionViewCompositionalLayout`）**
  - 顶栏圆形头像呼出侧边抽屉 + 5 个筛选 Chip（**全部 / 音乐 / 关注中 / 播客 / 有声书**；播客、有声书为诚实占位空态）。
  - 单一 `UICollectionView` 混排 2 列快速访问卡、3 行横向分页「开始收听」（在播歌曲名亮起 Spotify 绿）、横滑「今日推荐」歌单、「你最爱的艺人」圆卡、「收录你喜爱歌曲的专辑」与「热门排行榜」等分区。
- **侧边个人菜单抽屉（`SCDrawerContainerViewController` + `SCSideDrawerViewController`）**
  - 82% 屏宽 `#1F1F1F` 抽屉 + 半透明遮罩 + 屏幕左缘 28pt 边缘右滑手势（不与首页横滑冲突）。
  - 顶部融合账号卡（头像 / 昵称 / 查看个人资料 / 添加账号）、中部可滚动功能区（收听统计、最近播放、你的更新、设置和隐私、下载内容、活动/邀请好友、消息引导），以及**底部固定独立栏位放置红色胶囊「退出登录」按钮**，始终锚定安全区底部不被滚动遮挡。
- **真实搜索系统**
  - 三态切换状态机：未激活浏览分类网格 ↔ 激活态 WCDB 搜索历史（单条左滑删除 / 一键清空）与实时联想 ↔ 搜索结果分页列表（歌曲 / 专辑 / 艺人 / 歌单 4 分类）。
  - 320ms 输入防抖 + 自动取消上一未完成请求（`NSURLSessionDataTask cancel`），断网或异常时展示真实错误态与重试按钮。
- **音乐库、5 Tab 与创建浮层**
  - 底部 5 入口（**主页 / 搜索 / 音乐库 / Premium / 创建(+)**），点击「创建」拦截 Tab 切换并在原地弹出 Spotify 风格圆角新建歌单浮层。
  - 音乐库支持「我喜欢的歌曲」置顶、自建歌单增删改与曲目管理、收藏歌单/专辑、关注艺人及离线已下载筛选。
- **AVPlayer 音频引擎、歌词与离线下载**
  - 全局单例 `SCMusicPlayerManager` + 常驻悬浮 `SCMiniPlayerView` + 可滚动 `SCFullPlayerViewController`（封面主色渐变背景、内嵌「歌词预览」卡）+ 全屏滚动 `SCLyricViewController`（LRC 解析、二分高亮同步、防手动拖动回弹、点击任意行跳播）+ `SCPlayQueueViewController`。
  - 支持顺序 / 随机 / 单曲循环、后台播放（`UIBackgroundModes: audio`）、锁屏封面与远程播控（`MPNowPlayingInfoCenter` / `MPRemoteCommandCenter`）、来电中断与拔耳机自动暂停。
  - 播放/下载前实时拉取 `/song/url/v1`，自动升级 `https://`、识别 `freeTrialInfo` 标注 VIP「试听版」、无可用地址提示「暂无播放权限」；离线下载支持进度刷新、暂停/恢复/重试、多账号音频文件复用与引用计数清理、断网离线优先播放。

---

## 技术栈、第三方库与素材来源

### 核心依赖（CocoaPods）

| 依赖库 | 固定版本 | 用途 |
| --- | --- | --- |
| `AFNetworking` | `4.0.1` | HTTP 网络层封装（`Podfile` 的 `post_install` 自动移除 iOS 26/27 私有头 `<netinet6/in6.h>`） |
| `SDWebImage` | `5.21.7` | 封面异步加载与内存/磁盘缓存（配合 `?param=宽y高` 裁剪大幅降低流量与内存） |
| `YYModel` | `1.0.4` | JSON → Objective-C Model 映射与多接口字段兼容转换 |
| `Masonry` | `1.1.0` | 100% 纯代码链式 Auto Layout 布局（无 Storyboard/XIB 业务界面） |
| `WCDB.objc` | `2.1.16` | 腾讯开源 SQLite/SQLCipher ORM，10 表多账号持久化（`.mm` 隔离封装） |

### 图标与视觉素材来源

- **界面图标**：全部采用 Apple 系统原生 **SF Symbols**（随 `UIImage systemImageNamed:` 加载，无外部版权图标库）。
- **登录页舞台背景**：原创无版权暗紫舞台氛围背景图 `login_hero_bg`（存放于 `SpotifyClone/Assets.xcassets/login_hero_bg.imageset`）。

---

## 项目目录结构

仓库总计 **51 组核心源码（101 个 `.h/.m/.mm` 文件）** + 3 组工程配置（`Podfile`、`Config/*.xcconfig`、`Info.plist`）：

```text
Spotify_Clone/
├── SpotifyClone.xcodeproj / SpotifyClone.xcworkspace
├── Podfile / Podfile.lock
├── Config/
│   └── Config.example.xcconfig          # 接口地址模板（本地复制为 Secrets.xcconfig，已 gitignore）
├── SpotifyClone/
│   ├── main.m / AppDelegate.* / SceneDelegate.* / Info.plist
│   ├── App/                             # SCAppCoordinator（顶层窗口与登录/主界面路由）
│   ├── Controllers/
│   │   ├── Login/                       # SCLoginWelcomeViewController, SCEmailAuthViewController
│   │   ├── Main/                        # SCMainTabBarController, SCPremiumPlaceholderViewController
│   │   ├── Drawer/                      # SCDrawerContainerViewController, SCSideDrawerViewController
│   │   ├── Home/                        # SCHomeViewController
│   │   ├── Search/                      # SCSearchViewController
│   │   ├── Library/                     # SCLibraryViewController
│   │   ├── Detail/                      # SCPlaylistDetailVC, SCAlbumDetailVC, SCArtistDetailVC
│   │   ├── Player/                      # SCFullPlayerVC, SCLyricVC, SCPlayQueueVC
│   │   ├── Download/                    # SCDownloadViewController
│   │   └── Settings/                    # SCSecondaryPages（最近播放 / 设置与隐私 / 个人资料）
│   ├── Views/                           # Common（MediaCard / SongCell / CreateSheet）, Home, Player（MiniPlayer）
│   ├── Models/                          # User, Song, Album, Artist, Playlist, Lyric, LyricParser, Download, UserRecordModels
│   ├── Services/                        # SCAPIConstants, SCNetworkManager, SCMusicService, SCSearchService
│   ├── Managers/                        # User, Library, MusicPlayer, PlayerQueue, AudioSession, RemoteCommand, Download
│   ├── Database/                        # SCDatabaseManager.h / .mm（WCDB 10 张表封装）
│   ├── Utils/                           # SCTheme, SCURLHelper, SCToast, SCPasswordHasher
│   ├── Base.lproj/LaunchScreen.storyboard
│   └── Assets.xcassets/                 # AppIcon, AccentColor, login_hero_bg
├── Spotify截图/                         # 界面还原参考截图
└── Docs/                                # 10 份配套设计、接口、数据库与学习文档
```

---

## 核心架构与关键模块说明

### 1. 四层架构（MVC + Service + Manager + Database）

```text
Controllers / Views  ──▶  Managers（会话/音乐库/播放/下载状态中枢）
        │                        │                    │
        │                        ▼                    ▼
        └──────────▶  Services（AFNetworking）   Database（SCDatabaseManager.mm · WCDB 10 表）
                                 │                    │
                                 └─────────┬──────────┘
                                           ▼
                                Models（YYModel） + Utils
```

- **职责红线**：`Controller` 禁止直接操作 `SCDatabaseManager` 或直接调用 `AFNetworking`；数据库读写与耗时歌词解析均在后台队列执行，所有 UIKit 更新统一回到主线程。

### 2. 播放器架构

- 核心类：`SCMusicPlayerManager`（AVPlayer 引擎）+ `SCPlayerQueueManager`（队列与顺序/随机/单曲循环状态机）+ `SCAudioSessionManager`（`AVAudioSessionCategoryPlayback`、来电中断、拔耳机自动暂停）+ `SCRemoteCommandManager`（锁屏与控制中心）。
- **关键工程点**：通过递增 `loadToken` 防止快速连续切歌时旧请求回调覆盖当前曲目；严格成对增删 `AVPlayerItem.status` 与 `AVPlayer.timeControlStatus` KVO；周期性时间观察者内部使用 `weak/strong` 并在 `dealloc` 释放；通过四大通知同步驱动 `SCMiniPlayerView`、`SCFullPlayerViewController`、`SCLyricViewController` 与锁屏控件。

### 3. 下载、缓存与离线播放

- `SCDownloadManager` 使用独立 `NSURLSession` + `NSURLSessionDownloadDelegate` 管理 `NSURLSessionDownloadTask`，支持实时进度更新、暂停生成 `resumeData` 断点续传与恢复。
- 音频落盘至沙盒 `Documents/Downloads/<songId>.mp3`，WCDB 仅存**相对路径**与任务状态，不存音频二进制与会过期的播放 URL；播放时优先命中本地离线文件，删除下载记录时校验 WCDB `remainingRefsForSong` 引用计数，仅当无其他账号引用时才删除物理文件。
- 封面图片统一经 `SCURLHelper` 升级 `https://` 并拼接 `?param=宽y高` 裁剪后交由 `SDWebImage` 缓存。

### 4. 搜索系统与 301 匿名兜底

- `SCSearchViewController` 结合 320ms 防抖与 `SCSearchService` 的 `cancelCurrentSearch`，保证旧网络请求在发出新搜索时立即取消，彻底避免竞态覆盖。
- `SCNetworkManager` 默认无 Cookie 请求，当后端返回业务码 `301`（需要登录）时，自动调用 `/register/anonimous` 获取匿名游客 Cookie 并单次重试。

### 5. WCDB 10 表与多账号隔离

- `SCDatabaseManager.mm` 使用 Objective-C++ 隔离 `WCDB.objc` 的 WINQ C++ 宏，所有读写通过私有串行队列 `com.spotifyclone.wcdb.serial` 异步执行。
- **表隔离策略**：`sc_favorites`、`sc_playlists`、`sc_playlist_songs`、`sc_play_history`、`sc_search_history` 与 `sc_downloads` 均按 `userId` 隔离；`sc_songs`、`sc_albums`、`sc_artists` 元数据表及沙盒音频文件全局复用。

---

## 环境要求与运行步骤

- **环境要求**：Xcode 16+（已在 Xcode 27.1 实测通过）、iOS 15.0+、CocoaPods 1.17+、Node.js 12+（已在 Node v24 实测）。

### 1. 启动本地网易云 API（独立终端）

```bash
cd "/Users/lose_sea/Documents/github/音乐API/NeteaseCloudMusicApi"
node app.js
# 看到 server running @ http://localhost:3000 即启动成功
```

### 2. 配置 API 地址（模拟器 vs 真机）

```bash
cp Config/Config.example.xcconfig Config/Secrets.xcconfig
```

- **iOS 模拟器**：默认 `SC_API_BASE_URL = http:/$()/localhost:3000` 即可。
- **真机调试**（同一 Wi-Fi）：在 Mac 终端运行 `ipconfig getifaddr en0` 获取局域网 IP，将 `Config/Secrets.xcconfig` 修改为 `SC_API_BASE_URL = http:/$()/192.168.x.x:3000`（`SCAPIConstants` 会在编译期通过 `Info.plist` 读取该地址）。

### 3. 安装依赖并运行

```bash
pod install
open SpotifyClone.xcworkspace   # 务必打开 .xcworkspace 而非 .xcodeproj
```

在 Xcode 中选择 `iPhone 18 Pro`（或任意 iOS 15+ 模拟器）按下 **`⌘R`** 即可编译运行。

---

## 配套文档导航

| 文档 | 定位与阅读建议 |
| --- | --- |
| [Docs/SETUP_AND_ESSENTIALS_GUIDE.md](Docs/SETUP_AND_ESSENTIALS_GUIDE.md) | **工程搭建前置必读**：从零建纯代码项目 5 步配置、`Podfile`/`xcconfig` 与起手架构原理解析 |
| [Docs/DETAILED_STUDY_GUIDE.md](Docs/DETAILED_STUDY_GUIDE.md) | **逐文件深度学习手册（01 ~ 54 站）**：按科学顺序拆解全项目 54 组文件、重点方法与 5 条断点追踪路线 |
| [Docs/ARCHITECTURE.md](Docs/ARCHITECTURE.md) | 工程四层架构、导航流转、核心调用链与多账号/游客隔离设计 |
| [Docs/API_DOCUMENTATION.md](Docs/API_DOCUMENTATION.md) | 本地 `NeteaseCloudMusicApi` v4.8.9 24 个实测接口字段与避坑结论 |
| [Docs/DATABASE_DESIGN.md](Docs/DATABASE_DESIGN.md) | WCDB 10 张表字段、复合主键/索引设计与迁移说明 |
| [Docs/FILE_GUIDE.md](Docs/FILE_GUIDE.md) | 核心 `.h/.m` 职责与接口速查 |
| [Docs/LEARNING_ROADMAP.md](Docs/LEARNING_ROADMAP.md) | 第 0 ~ 11 阶段宏观学习路线总表与高频易错点 |
| [Docs/DEVELOPMENT_LOG.md](Docs/DEVELOPMENT_LOG.md) | 分阶段开发日志与实测排坑记录 |
| [Docs/PROGRESS.md](Docs/PROGRESS.md) | 当前阶段进度总览 |
| [Docs/question.md](Docs/question.md) | 学习过程中高频技术问题与原理笔记 |

---

## 常见问题（FAQ）与后续扩展

### 常见问题

1. **只打开了 `.xcodeproj` 导致找不到 `<Masonry/Masonry.h>` 等 Pod 头文件**
   集成 CocoaPods 后必须打开 `SpotifyClone.xcworkspace` 进行编译。
2. **在 `.xcconfig` 中写 `http://localhost:3000` 地址被截断**
   `.xcconfig` 语法会将 `//` 识别为行注释，必须写成 `http:/$()/localhost:3000`；`SCAPIConstants` 也内置了未展开 `$(...)` 时的本地默认回退。
3. **新版 Xcode 下 `pod install` 或 Pods 脚本报错**
   工程已设置 `objectVersion = 77`（兼容 CocoaPods 1.17）、关闭 `ENABLE_USER_SCRIPT_SANDBOXING = NO`，并通过 `Podfile` 的 `post_install` 自动移除 `AFNetworking` 中的私有头 `<netinet6/in6.h>`，重新执行 `pod install` 依然有效。
4. **部分搜索到的歌曲点击后提示「试听版」或「暂无播放权限」**
   受网易云音乐版权与 VIP 限制，`/song/url/v1` 对试听曲目会返回带 `freeTrialInfo` 的片段流，对无版权曲目返回空 URL，客户端均已按实测策略做出明确提示，属于预期行为。

### 后续可扩展方向

- 接入网易云真实二维码 / 手机号登录态，解锁完整 VIP 曲库与个人云端歌单同步。
- 为播放器增加频谱动效、睡眠定时自动停止与均衡器音效调节。
- 补充单元测试与 UI 自动化测试（针对 `SCLyricParser`、`SCPlayerQueueManager`、`SCPasswordHasher` 等核心纯逻辑类）。
