# 源码文件指南（FILE_GUIDE）

> 与真实源码树 100% 同步。按架构分层列出全部核心模块职责与关键调用链。

---

## 核心业务调用链

1. **点击歌曲播放**：
   `SCHomeViewController / SCSearchViewController / SCPlaylistDetailViewController` → `SCMusicPlayerManager`（优先检查 `SCDownloadManager` 本地离线文件 → 未命中则调用 `SCMusicService` 实时请求 `/song/url/v1`）→ `SCPlayerQueueManager` → `AVPlayer` → 通知 `SCPlayerTrackDidChange / StateDidChange / ProgressDidChange / LyricDidUpdate` → `SCMiniPlayerView`、`SCFullPlayerViewController`、`SCLyricViewController`、`SCRemoteCommandManager` 同步更新。
2. **实时搜索与防抖**：
   `SCSearchViewController`（320ms 防抖）→ `SCSearchService`（取消上一 `NSURLSessionDataTask`）→ `SCNetworkManager`（AFNetworking + 301 自动匿名兜底）→ `/cloudsearch` → `YYModel` → 列表展示；确认搜索同步经 `SCLibraryManager` 写入 WCDB `sc_search_history`。
3. **离线下载与复用**：
   `SCSongActionHelper / SCFullPlayerViewController` → `SCDownloadManager`（实时拉取 `/song/url/v1` → `NSURLSessionDownloadTask`）→ 写入 `Documents/Downloads/<songId>.mp3` → `SCDatabaseManager` 更新 `sc_downloads` → `SCDownloadViewController` 实时刷新进度并支持离线播放。

---

## 模块文件清单

| 目录 | 核心文件 | 职责说明 |
| --- | --- | --- |
| `App/` | `SceneDelegate`, `SCAppCoordinator` | 纯代码创建 `UIWindow`；启动恢复 WCDB 会话；协调登录流与主界面抽屉/Tab 容器切换 |
| `Utils/` | `SCTheme`, `SCToast`, `SCURLHelper`, `SCPasswordHasher` | Spotify 深色 Design Token、主线程安全提示条、HTTPS+`?param=` 裁剪与时长格式化、加盐 SHA-256 哈希 |
| `Models/` | `SCUserModel`, `SCSongModel`, `SCAlbumModel`, `SCArtistModel`, `SCPlaylistModel`, `SCLyricModel`, `SCLyricParser`, `SCDownloadModel`, `SCUserRecordModels` | YYModel 业务模型、标准 LRC 歌词解析器（支持二分查找）、多账号关联记录模型 |
| `Services/` | `SCAPIConstants`, `SCNetworkManager`, `SCMusicService`, `SCSearchService` | 读取 `Info.plist` 动态地址；AFNetworking 封装与 301 匿名 Cookie 兜底；首页并发推荐、播放链、歌单/专辑/艺人、歌词与搜索服务 |
| `Database/` | `SCDatabaseManager.{h,mm}` | WCDB.objc 2.1.16 Objective-C++ ORM 隔离层，后台串行队列维护 10 张表与版本迁移 |
| `Managers/` | `SCUserManager`, `SCLibraryManager`, `SCDownloadManager`, `SCMusicPlayerManager`, `SCPlayerQueueManager`, `SCAudioSessionManager`, `SCRemoteCommandManager` | 用户/游客会话、多账号收藏/自建歌单/历史、断点下载管理、全局 AVPlayer 播放与后台/锁屏/中断控制 |
| `Views/` | `SCMediaCardCell`, `SCSongTableViewCell`, `SCMiniPlayerView`, `SCCreateSheetView` | 首页多样式卡片、通用歌曲行与更多操作弹窗、悬浮迷你播放器、底部「创建(+)」圆角浮层 |
| `Controllers/Login/` | `SCLoginWelcomeViewController`, `SCEmailAuthViewController` | 暗紫光效登录欢迎页（含三圆形占位与游客继续）、极简双输入框登录/注册复用页 |
| `Controllers/Main/` | `SCMainTabBarController`, `SCPremiumPlaceholderViewController` | 5 Tab 主容器（拦截创建 Tab 弹浮层 + 挂载悬浮 MiniPlayer）、Premium 诚实占位页 |
| `Controllers/Drawer/` | `SCDrawerContainerViewController`, `SCSideDrawerViewController` | 82% 屏宽侧边抽屉容器（左缘手势防冲突 + 遮罩）与个人菜单 |
| `Controllers/Home/` | `SCHomeViewController` | `UICollectionViewCompositionalLayout` 首页 + 顶栏 5 Chip（全部/音乐/关注中/播客/有声书） |
| `Controllers/Search/` | `SCSearchViewController` | 彩色分类浏览网格、WCDB 搜索历史、320ms 防抖 `/cloudsearch` 4 分类分页结果 |
| `Controllers/Library/` | `SCLibraryViewController` | 音乐库筛选、置顶我喜欢的歌曲、自建歌单管理、收藏歌单/专辑、关注艺人、下载入口 |
| `Controllers/Detail/` | `SCPlaylistDetailViewController`, `SCAlbumDetailViewController`, `SCArtistDetailViewController` | 歌单（在线/自建/我喜欢三合一）、专辑与艺人详情页 |
| `Controllers/Player/` | `SCFullPlayerViewController`, `SCLyricViewController`, `SCPlayQueueViewController` | 完整播放器（含内嵌歌词预览卡）、全屏滚动点击跳播歌词页、播放队列管理 Sheet |
| `Controllers/Download/` | `SCDownloadViewController` | 离线下载列表、进度显示、暂停/恢复/重试/左滑删除与点击离线秒播 |
| `Controllers/Settings/` | `SCSecondaryPages`（最近播放 / 设置和隐私 / 个人资料） | WCDB 最近播放历史、图片缓存清理与 API 展示、昵称编辑与账号统计 |
