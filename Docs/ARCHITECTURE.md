# SpotifyClone 架构与导航设计（ARCHITECTURE）

> 架构模式：**MVC + Service + Manager**（Objective-C 纯代码 + Masonry，类前缀统一 `SC`）。  
> 核心红线：**Controller 不得直接操作 WCDB 数据库，也不得直接发 AFNetworking 请求**；网络与数据库一律异步执行，UI 刷新强制切回主线程。

---

## 1. 分层架构图

```text
+-------------------------------------------------------------------+
|  Presentation 层（Controllers / Views / Coordinator）              |
|  SCAppCoordinator · SCMainTabBarController · SCDrawerContainerVC   |
|  SCLogin / SCHome / SCSearch / SCLibrary / SCPlayer / SCDetail     |
+------------------------------+------------------------------------+
                               | 调用业务接口 / 订阅通知与状态
+------------------------------v------------------------------------+
|  Business & State 层（Services / Managers）                        |
|  Services（无状态接口封装）: SCNetworkManager · SCSearchService     |
|    SCMusicService · SCAlbumService · SCArtistService · SCLyricSvc  |
|  Managers（状态与协调）: SCUserManager · SCMusicPlayerManager       |
|    SCPlayerQueueManager · SCDownloadManager · SCHistoryManager     |
+------------------------------+------------------------------------+
                               | 读写模型 / 发起网络与文件 IO
+------------------------------v------------------------------------+
|  Data & Core 层（Models / Database / Storage / Config）            |
|  Models（YYModel 映射）: SCUserModel · SCSongModel · SCAlbumModel  |
|  Database（WCDB.objc）: SCDatabaseManager + 10 张核心表            |
|  Local Files: Sandbox Documents/Downloads（音频缓存全局复用）        |
+-------------------------------------------------------------------+
```

---

## 2. 源码目录规划（位于 `SpotifyClone/`，Xcode 文件系统同步分组）

```text
SpotifyClone/
├── App/          (AppDelegate, SceneDelegate, SCAppCoordinator)
├── Controllers/  (Login, Main, Home, Search, Library, Player, Detail, Drawer, Settings)
├── Views/        (Common, Home, Search, Library, Player, Drawer)
├── Models/       (SCUserModel, SCSongModel, SCAlbumModel, SCArtistModel, SCPlaylistModel, SCLyricModel, SCDownloadModel)
├── Services/     (SCNetworkManager, SCAPIConstants, SCUserService, SCMusicService, SCSearchService, SCAlbumService, SCArtistService, SCLyricService)
├── Managers/     (SCUserManager, SCMusicPlayerManager, SCPlayerQueueManager, SCPlayerStateManager, SCAudioSessionManager, SCRemoteCommandManager, SCDownloadManager, SCLyricManager)
├── Database/     (SCDatabaseManager, Tables, Migrations)
├── Utils/        (SCTheme, SCConstants, SCURLHelper, SCPasswordHasher, SCToast)
└── Resources/    (Assets.xcassets)
```

---

## 3. 导航与窗口层级流转

```text
App 启动 (SceneDelegate → SCAppCoordinator)
  ├── 未登录 ──▶ UINavigationController(SCLoginWelcomeVC)
  │                 ├── 点「登录」──────▶ SCEmailLoginVC ──┐
  │                 ├── 点「免费注册」──▶ SCRegisterVC ────┼── 登录/注册成功 ──▶ 进入主容器
  │                 ├── 点 Google/Apple/FB ──▶ Toast「暂未支持」
  │                 └── 点「以游客身份继续」──▶ 激活固定 guest 账号 ──▶ 进入主容器
  │
  └── 已登录 ──▶ SCDrawerContainerVC（根容器，负责侧滑手势 + 遮罩）
                    ├── 左侧抽屉：SCSideDrawerVC（个人资料 / 最近播放 / 下载管理 / 设置 / 退出登录）
                    └── 主内容区：SCMainTabBarController（5 Tab + 全局悬浮 SCMiniPlayerView）
                          ├── Tab 0 主页（UINavigationController → SCHomeVC，顶栏 5 Chip）
                          ├── Tab 1 搜索（UINavigationController → SCSearchVC → 激活历史 / 结果页）
                          ├── Tab 2 音乐库（UINavigationController → SCLibraryVC → 歌单/艺人详情）
                          ├── Tab 3 Premium（SCPremiumPlaceholderVC，诚实提示暂未支持）
                          └── Tab 4 创建(+)（拦截切换，原地弹出新建歌单菜单浮层）
                                │
                                └── 点击全局 SCMiniPlayerView ──▶ Present SCFullPlayerVC（下拉手势关闭）
                                                                      ├── 点击「显示歌词」──▶ SCLyricVC
                                                                      └── 点击队列图标 ──▶ SCPlayQueueSheetVC
```

---

## 4. 三大核心调用链

1. **点击歌曲播放**：
   `SCHomeVC / SCSearchResultVC` → `SCMusicPlayerManager`（实时通过 `SCMusicService` 请求 `/song/url/v1`，先检本地离线文件）→ `SCPlayerQueueManager` 更新队列 → `AVPlayer` 播放（标注试听或提示无权限）→ `SCPlayerStateManager` 发主线程通知 → `SCMiniPlayerView`、`SCFullPlayerVC`、`SCLyricVC`、`SCRemoteCommandManager` 同步刷新。
2. **实时搜索与防抖**：
   `SCSearchVC` 输入变化 → `300ms` 防抖取消旧任务 → `SCSearchService`（取消上一未完成 `NSURLSessionDataTask`）→ `SCNetworkManager`（AFNetworking）→ 本地网易云 `/cloudsearch` → `YYModel` 映射模型 → 主线程渲染分页列表 / 错误态；确认搜索同步异步写入 `WCDB` `SearchHistory` 表。
3. **离线下载与播放**：
   `SCDetailVC / SCPlayerVC` → `SCDownloadManager`（实时拉取音频 URL → 创建 `NSURLSessionDownloadTask`）→ 进度回调主线程刷新 → 校验文件写入沙盒 `Documents/Downloads/<songId>.mp3` → 异步更新 `WCDB` `Download` 表（仅存相对路径与状态，不存音频二进制与过期 URL）→ 播放时优先命中本地文件。

---

## 5. 游客模式与 WCDB 多账号隔离规则

- **本地账号体系**：邮箱账号密码采用「随机盐 + SHA-256」哈希存 `User` 表，不明文存储；游客模式固定 `userId = @"guest"`、`isGuest = YES`、无密码。
- **退出与恢复**：退出登录仅清除 `NSUserDefaults` 中的当前登录态 `currentUserId` 并由 `SCAppCoordinator` 切换回登录欢迎页；**不删除 `guest` 或正式账号在 WCDB 中的数据**，下次游客登录自动恢复（不做游客升级正式账号迁移）。
- **表级隔离策略**：
  - **按 `userId` 隔离**：`Favorite`、`Playlist`、`PlaylistSong`、`PlayHistory`、`SearchHistory`、`Download`（用户下载关联记录）。
  - **全局复用**：`Song`、`Album`、`Artist` 元数据表与沙盒音频文件（删除下载记录时检查无其他账号引用再物理删除文件）。
