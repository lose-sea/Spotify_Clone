# SpotifyClone 逐文件深度学习路径指南

> 本文档面向已具备 Objective-C 基础语法（类、属性、协议/代理、Block）的学习者，按照**“先配置骨架 → 再基础设施与数据模型 → 再网络与数据库 → 再业务与音频引擎 → 再通用组件 → 最后由简到繁啃页面控制器”**的科学顺序，把全项目 **59 组核心文件**（3 组工程配置 + 56 组源码，共 **111 个 `.h/.m/.mm` 文件**）逐一拆解，精确到**每个文件做什么、先看哪些核心方法、涉及哪些 iOS/OC 知识点**。当前仓库全部源码均已补充详尽的中文工程注释，读代码时可结合注释对照理解。
>
> 注：如还没搞懂纯代码 Xcode 工程是怎么从零搭起来的，建议先读前置文档 `Docs/SETUP_AND_ESSENTIALS_GUIDE.md`；学习过程遇到高频原理疑问可参考 `Docs/question.md`；宏观阶段总表见 `Docs/LEARNING_ROADMAP.md`。本文档专门作为**源码阅读顺序手册**，可直接按编号从 `01` 一路打卡到 `59`。

> **只想弄懂这次切换？** 先读 [运行指南](SETUP_AND_ESSENTIALS_GUIDE.md)第四节，再按 02 → 03 → 21 → 22 → 24 → 23 → 31 追一次“搜索 → 点歌”。对照 [API 实测](API_DOCUMENTATION.md)区分 JSON、音频和本机记录。第 56～59 站讲评论与社交，原有编号不变。

---

## 一、学习前必看：为什么按这个顺序读？

### 1. 千万不要一上来就看首页或搜索页
像 `SCHomeViewController.m`（约 62 KB）和 `SCSearchViewController.m`（约 71 KB）同时串联了 CompositionalLayout、网络防抖、WCDB 搜索历史、播放器联动、自定义 Cell 和弹窗菜单。如果直接硬啃大文件，很容易被满屏的跨模块调用劝退。

### 2. 正确的“由底向上、先骨架后血肉”策略

```text
第 1 阶段：工程配置（Podfile / xcconfig / Info.plist）       ← 搞懂项目怎么跑起来
第 2 阶段：启动入口与总控路由（main → App/Scene → Coordinator）← 搞懂 App 打开后第一屏怎么来的
第 3 阶段：全局基础工具（Utils）                              ← 零业务依赖，建立视觉和工具共识
第 4 阶段：数据模型层（Models）                               ← 搞懂项目里流转的数据长什么样
第 5 阶段：网络与接口服务层（Services）                       ← 搞懂真实数据怎么从后端拿回来
第 6 阶段：数据库持久化层（Database）                         ← 搞懂 10 张表和多账号隔离怎么落地
第 7 阶段：核心业务与音频管理层（Managers）                   ← 全项目含金量最高的“大脑层”
第 8 阶段：通用自定义视图（Views）                            ← 搞懂 Masonry 纯代码组件封装
第 9 阶段：页面控制器（Controllers，由浅入深）                ← 最后拼装所有积木，看懂完整业务闭环
```

### 3. 全项目架构依赖总图（读代码时牢记两条铁律）
```text
┌─────────────────────────────────────────────────────────────────────────┐
│                    App 入口与顶层路由 (SceneDelegate / SCAppCoordinator)  │
└────────────────────────────────────┬────────────────────────────────────┘
                                     ▼
┌─────────────────────────────────────────────────────────────────────────┐
│             页面层 Controllers（登录 / 抽屉 / Tab / 首页 / 搜索 / 播放器）  │
│                          ▲                        │                     │
│                NSNotification / Block             │ 组合复用             │
│                          │                        ▼                     │
│             自定义视图层 Views（Cell / MiniPlayer / CreateSheet）         │
└──────────────────────────┴────────────────────────┬─────────────────────┘
                                                    ▼
┌─────────────────────────────────────────────────────────────────────────┐
│         核心状态与业务中枢 Managers（User / Library / Player / Download）  │
└────────────────────┬──────────────────────────────┬─────────────────────┘
                     ▼                              ▼
┌────────────────────────────────────┐ ┌──────────────────────────────────┐
│     网络服务层 Services             │ │     本地持久化层 Database         │
│ (SCNetworkManager / Music / Search)│ │ (SCDatabaseManager.mm · WCDB 10表)│
└────────────────────┬───────────────┘ └────────────────┬─────────────────┘
                     └──────────────┬───────────────────┘
                                    ▼
┌─────────────────────────────────────────────────────────────────────────┐
│             数据模型层 Models（YYModel）  +  基础工具层 Utils            │
└─────────────────────────────────────────────────────────────────────────┘
```
- **铁律 1**：`Controller` 禁止直接操作 `SCDatabaseManager` 或直接调 `AFNetworking`，必须通过 `Managers` 和 `Services` 中转。
- **铁律 2**：所有数据库读写与耗时解析都在后台队列执行，所有 UIKit 更新必须切回主线程（`dispatch_get_main_queue()`）。

### 4. 单个文件的“四步高效读法”

1. **先读 `.h` 头文件**：只花 1 分钟看懂它的对外职责、公开属性、方法和发出的通知名（`FOUNDATION_EXPORT`）。
2. **再看 `.m` 顶部 `@interface ()` 私有扩展**：看它持有哪些子对象、代理、弱引用和状态字段。
3. **顺着入口方法往下追**：Manager 看 `+sharedManager` 和核心业务方法；Controller 看 `viewDidLoad` → UI 搭建 → 数据加载 → 交互事件；View 看 `initWithFrame:` → Masonry 约束 → `configureWith...`。
4. **动手验证**：在关键行打 1 个 Xcode 断点（或 `NSLog`），在模拟器操作触发一次，亲眼确认调用栈。

---

## 二、逐文件详细学习路径（第 01 ~ 59 站）

---

### 第 1 阶段：工程配置与运行机制（01 ~ 03）
> **阶段目标**：搞懂第三方库是怎么引入的、为什么必须打开 `.xcworkspace`、远程音乐地址如何从构建配置传到运行中的 App，以及为什么支持后台播放音频。

#### 01. `Podfile`

- **做什么的**：CocoaPods 依赖管理与构建脚本配置，固定了项目用到的 5 个核心第三方库（`AFNetworking 4.0.1`、`SDWebImage 5.21.7`、`YYModel 1.0.4`、`Masonry 1.1.0`、`WCDB.objc 2.1.16`）。
- **重点看什么**：
  - `use_frameworks! :linkage => :static`（静态库链接方式）。
  - `post_install` 钩子做的三件事：统一 Pods 最低部署版本到 iOS 15.0；自动清理 AFNetworking 在 iOS 26/27 SDK 下的私有头 `<netinet6/in6.h>` 报错；把 `Config/*.xcconfig` 注入到 Pods 的构建配置中。
- **涉及知识点**：CocoaPods 原理、`post_install` Ruby 脚本、静态 Framework vs 动态库、`.xcconfig` 配置文件继承。

#### 02. `Config/Config.example.xcconfig`

- **做什么的**：提供 API 根地址（`SC_API_BASE_URL`）的默认值，避免在每个 Service 中重复写域名。配置会进入构建产物，不能用来保密。
- **重点看什么**：`SC_API_BASE_URL = https:/$()/music.api.yezau.com` 是默认值。`Config/Secrets.xcconfig` 是可选的个人覆盖；本机 Node 仅用于手动切换对照。
- **涉及知识点**：Xcode Build Settings 与 `.xcconfig` 语法（`//` 会被当成注释截断，必须用空变量 `$()` 隔开）、模拟器 `localhost` 与真机局域网 IP 的区别。

#### 03. `SpotifyClone/Info.plist`

- **做什么的**：App 的系统级声明清单。
- **重点看什么**：
  - `SCAPIBaseURL = $(SC_API_BASE_URL)`：把 `.xcconfig` 里的构建变量映射到运行时可读的 `Info.plist`。
  - `NSAppTransportSecurity` → `NSAllowsLocalNetworking = YES`：允许访问本机 HTTP 接口（`localhost:3000`）而不全盘放开不安全 HTTP。
  - `UIApplicationSceneManifest`：纯代码指定 `SceneDelegate`，完全脱离 Storyboard。
  - `UIBackgroundModes` → `audio`：向系统申请后台音频播放权限（注：深色外观是通过 `SceneDelegate` 中的 `window.overrideUserInterfaceStyle = UIUserInterfaceStyleDark` 全局锁定，而不依赖 `Info.plist` 键值）。
- **涉及知识点**：ATS（App Transport Security）、iOS 13+ 多窗口 Scene 生命周期配置、后台音频权限机制。

---

### 第 2 阶段：App 启动链路与顶层路由骨架（04 ~ 07）
> **阶段目标**：完整追踪按下 `⌘R` 后，从 C 语言 `main` 函数一直到屏幕上出现登录页或主界面的全过程。

#### 04. `SpotifyClone/main.m`

- **做什么的**：整个 iOS 程序的 C 语言入口。
- **重点看什么**：`@autoreleasepool` 和 `UIApplicationMain(argc, argv, nil, appDelegateClassName)`。
- **涉及知识点**：iOS 启动流程、主线程 RunLoop 创建、`UIApplication` 单例与自动释放池。

#### 05. `SpotifyClone/AppDelegate.h` & `.m`

- **做什么的**：进程级生命周期代理，负责为新连接的前台窗口提供 `UISceneConfiguration`。
- **重点看什么**：`application:didFinishLaunchingWithOptions:` 和 `application:configurationForConnectingSceneSession:options:`。
- **涉及知识点**：iOS 13+ 后 `AppDelegate`（管进程）与 `SceneDelegate`（管窗口/UI）的职责拆分。

#### 06. `SpotifyClone/SceneDelegate.h` & `.m`

- **做什么的**：纯代码创建主窗口 `UIWindow` 的入口。
- **重点看什么**：`scene:willConnectToSession:options:` 中手动 `[[UIWindow alloc] initWithWindowScene:]`、强制深色模式 `overrideUserInterfaceStyle = UIUserInterfaceStyleDark`，并把 `window` 交给 `SCAppCoordinator`。
- **涉及知识点**：无 Storyboard 纯代码建窗、强引用持有 `SCAppCoordinator` 防止被提前释放、全局深色外观锁死。

#### 07. `SpotifyClone/App/SCAppCoordinator.h` & `.m`

- **做什么的**：全应用的**顶层路由协调器（Coordinator 模式）**，统一掌管“启动占位 → 登录流 ↔ 主界面（侧边抽屉 + 四栏导航）”的根视图切换与退出登录。
- **重点看什么**：
  - `initWithWindow:` 指定初始化器（`NS_DESIGNATED_INITIALIZER`）与禁用默认 `init`/`new`（`NS_UNAVAILABLE`）。
  - `start`：初始化数据库 → 先放深色占位页防白屏闪烁 → 异步恢复 WCDB 会话 → 决定进主界面还是登录页。
  - `showMainInterfaceAnimated:`：如何组装 `SCMainTabBarController` + `SCSideDrawerViewController` + `SCDrawerContainerViewController`，并用 Block 解耦抽屉菜单点击和退出登录。
  - `switchRootViewController:animated:`：使用 `UIView transitionWithView:options:UIViewAnimationOptionTransitionCrossDissolve` 做淡入淡出根视图切换。
- **涉及知识点**：Coordinator 设计模式、避免 Block 循环引用（`__weak typeof(self) weakSelf`、`weakContainer`、`weakTab`）、跨控制器解耦通信。

---

### 第 3 阶段：全局基础工具层 Utils（08 ~ 11）
> **阶段目标**：这些文件几乎不依赖业务，代码精炼，是理解全项目 UI 风格、图片优化和安全存储的基石。

#### 08. `SpotifyClone/Utils/SCTheme.h` & `.m`
- **做什么的**：Spotify 原生深色设计令牌（Design Tokens）中心，统一管理所有颜色、字号、间距、圆角，以及封面主色提取算法。
- **重点看什么**：
  - `FOUNDATION_EXPORT const CGFloat` 常量声明规范。
  - `+colorWithHex:alpha:` 位运算拆解 RGB。
  - `+dominantDarkTintFromImage:fallback:`：从专辑封面提取暗调主色，用于 MiniPlayer、完整播放器与歌单详情的动态渐变背景。
- **涉及知识点**：Design Token 工程化（杜绝在 Controller 硬编码色值）、十六进制位运算、Core Graphics / 图像像素采样与色彩亮度/饱和度调整（HSB）。

#### 09. `SpotifyClone/Utils/SCURLHelper.h` & `.m`
- **做什么的**：网易云资源 URL 规范化与展示文本格式化工具。
- **重点看什么**：
  - `+httpsURLStringFromString:`（自动把 `http://` 升级为 `https://` 适配 ATS）。
  - `+imageURLWithString:size:`（给网易云图片 CDN 拼 `?param=宽y高` 裁剪参数，大幅省流和降内存）。
  - `+formatMilliseconds:` / `+formatSeconds:` / `+formatPlayCount:`。
- **涉及知识点**：`NSURLComponents` / 字符串处理、移动端图片按需裁剪优化（避免把 2000×2000 原图解码塞进 56×56 的缩略图导致 OOM）。

#### 10. `SpotifyClone/Utils/SCToast.h` & `.m`

- **做什么的**：全局轻量悬浮提示条（深色胶囊样式）。
- **重点看什么**：如何在任意子线程安全调用（内部自动判主线程并 `dispatch_async(dispatch_get_main_queue(), ...)`）、如何通过 `UIApplication.sharedApplication.connectedScenes` 找到当前活跃的 `keyWindow`。
- **涉及知识点**：iOS 15+ 获取 KeyWindow 的正确姿势（替代已废弃的 `UIApplication.sharedApplication.keyWindow`）、UIView 渐显渐隐动画、主线程安全封装。

#### 11. `SpotifyClone/Utils/SCPasswordHasher.h` & `.m`

- **做什么的**：本地账号密码安全工具，彻底杜绝数据库明文存密码。
- **重点看什么**：`generateRandomSalt`（32 位十六进制随机盐）、`hashPassword:withSalt:`（`CC_SHA256` 计算摘要）、`verifyPassword:salt:expectedHash:`。
- **涉及知识点**：`<CommonCrypto/CommonDigest.h>`、加盐哈希（Salted SHA-256）防彩虹表原理、`SecRandomCopyBytes` 加密级随机数。

---

### 第 4 阶段：数据模型层 Models（12 ~ 20）

> **阶段目标**：搞懂后端 JSON 如何通过 `YYModel` 映射成 Objective-C 对象，以及为什么有些字段“故意不入库”。

#### 12. `SpotifyClone/Models/SCUserModel.h` & `.m`

- **做什么的**：本地用户模型（兼容正式账号与固定 `guest` 游客账号）。
- **重点看什么**：字段设计（`userId`、`email`、`nickname`、`passwordHash`、`salt`、`isGuest`）及 `-avatarInitial` 头像首字母提取。
- **涉及知识点**：值对象建模、本地鉴权数据结构。  

#### 13. `SpotifyClone/Models/SCSongModel.h` & `.m`

- **做什么的**：全项目流转频率最高的歌曲模型。
- **重点看什么**：
  - `<YYModel>` 协议方法：`+modelCustomPropertyMapper` 和 `-modelCustomTransformFromDictionary:`（重点看它怎么同时兼容 `/cloudsearch`、`/song/detail`、`/playlist/track/all` 和 `/personalized/newsong` 四种字段名不统一的 JSON 结构！）。
  - 区分**持久化元数据**与**运行时瞬态字段**（`playURL`、`isTrial`、`trialEndSeconds` 绝不入库，因为网易云播放链约 20 分钟过期）。
- **涉及知识点**：`YYModel` 自定义字段映射与二次数据清洗、时效性字段防脏缓存设计。  

#### 14. `SpotifyClone/Models/SCAlbumModel.h` & `.m`

- **做什么的**：专辑模型。
- **重点看什么**：YYModel 如何兼容不同接口里 `picUrl`/`blurPicUrl`、`artist.name`/`artists[0].name` 等嵌套结构。
- **涉及知识点**：`YYModel` 键路径映射（KeyPath Mapping）。

#### 15. `SpotifyClone/Models/SCArtistModel.h` & `.m`
- **做什么的**：艺人模型。
- **重点看什么**：头像 URL（`img1v1Url` / `picUrl`）、单曲数与专辑数字段映射。
- **涉及知识点**：`YYModel` 字段兜底与容错。

#### 16. `SpotifyClone/Models/SCPlaylistModel.h` & `.m`

- **做什么的**：歌单模型，同时承载**网易云在线歌单**和**用户本地自建歌单**。
- **重点看什么**：`isUserCreated` 与 `userId` 如何区分在线歌单和本地自建歌单。
- **涉及知识点**：单一模型复用设计（在线数据与本地自建数据统一驱动同一个详情页）。

#### 17. `SpotifyClone/Models/SCUserRecordModels.h` & `.m`
- **做什么的**：按 `userId` 隔离的 4 张关联/历史表模型集合：`SCFavoriteRecord`（收藏）、`SCPlaylistSongRecord`（歌单-歌曲多对多关联）、`SCPlayHistoryRecord`（播放历史）、`SCSearchHistoryRecord`（搜索历史）。
- **重点看什么**：每一张表的复合主键拼接规则（例如 `recordKey = "<userId>_<type>_<targetId>"`），这是实现多账号数据隔离与 `insertOrReplace` 自动去重的关键！
- **涉及知识点**：关系型数据库多对多拆表设计、复合主键（Composite Key）去重技巧、`NS_ENUM` 枚举定义。

#### 18. `SpotifyClone/Models/SCDownloadModel.h` & `.m`

- **做什么的**：离线下载任务与记录模型。     
- **重点看什么**：`SCDownloadStatus` 5 态状态机（Pending / Downloading / Paused / Completed / Failed）以及 `relativePath`（**只存相对路径 `"Downloads/<songId>.mp3"`，绝不存沙盒绝对路径！**）。
- **涉及知识点**：iOS 沙盒机制（每次重新编译安装或升级 App，沙盒容器 UUID 都会变，存绝对路径会导致重装后全部找不到文件）。

#### 19. `SpotifyClone/Models/SCLyricModel.h` & `.m`

- **做什么的**：单行歌词（`SCLyricLine`）与整首歌词模型（`SCLyricModel`）。
- **重点看什么**：`-lineIndexForTime:` 方法——如何在已排序的时间戳数组中用**二分查找**在 $O(\log n)$ 时间内定位当前播放行。
- **涉及知识点**：二分查找算法在实际 UI 刷新（每秒 4 次进度回调）中的性能价值。

#### 20. `SpotifyClone/Models/SCLyricParser.h` & `.m`

- **做什么的**：标准 LRC 歌词解析器。
- **重点看什么**：`+parseWithSongId:lrcText:translatedLrcText:` 如何用正则解析 `[mm:ss.SS]` / `[mm:ss.SSS]`、处理同一行带多个时间戳（如副歌复用）、按时间升序排序，以及把双语翻译歌词按时间戳合并。
- **涉及知识点**：`NSRegularExpression` 正则捕获组、字符串拆分、数组自定义排序（`sortedArrayUsingComparator:`）。

---

### 第 5 阶段：网络与业务接口服务层 Services（21 ~ 24）

> **阶段目标**：看懂项目如何优雅封装 AFNetworking，解决并发请求、301 匿名兜底、搜索防抖取消旧请求和统一错误处理。  

#### 21. `SpotifyClone/Services/SCAPIConstants.h` & `.m`

- **做什么的**：集中声明 20+ 个网易云接口路径常量，并从 `Info.plist` 动态读取 `SCAPIBaseURL`。
- **重点看什么**：`+baseURLString` 从 `NSBundle` 读取 `SCAPIBaseURL`。值缺失、为空或仍含未展开的占位符（如 `$(SC_API_BASE_URL)`）时，使用 https://music.api.yezau.com。这里不检测网络是否可达，超时不会切到本机。
- **涉及知识点**：`NSBundle` 读取 Info.plist、`.xcconfig` 占位符防御、常量集中管理。

#### 22. `SpotifyClone/Services/SCNetworkManager.h` & `.m`

- **做什么的**：基于 `AFNetworking 4.0.1` 的统一网络底盘（单例）。
- **重点看什么**：
  - `AFHTTPSessionManager` 初始化与序列化器配置（代码内已附带详细中文注释：`baseURL`、`AFHTTPRequestSerializer` 12 秒超时、`AFJSONResponseSerializer` 扩充 `text/plain` / `text/html` 白名单防解析报错）。
  - `executeGET:parameters:allowAnonRetry:success:failure:`：遇到业务码 `301`（需要登录）时，自动调用 `/register/anonimous` 拿匿名游客 Cookie 并以 `allowAnonRetry = NO` 单次重试，防止无限递归。
  - 区分三层错误：`NSURLErrorDomain` 描述断网、超时等传输问题；`task.response` 提供 HTTP 429、5xx 等状态；JSON 的 `code` 属于业务层。业务 301 并非 HTTP 301 跳转。
  - `NSURLErrorCancelled` 原样交回搜索服务，后者静默忽略；其他网络失败保留 `NSUnderlyingErrorKey`，方便追查原始原因。
- **涉及知识点**：AFNetworking 封装、HTTP Cookie 机制、拦截器与自动重试（防死循环的 `allowAnonRetry` 标志）、自定义 `NSErrorDomain`、主线程回调保证。

#### 23. `SpotifyClone/Services/SCMusicService.h` & `.m`

- **做什么的**：首页推荐、实时播放链、歌单/专辑/艺人详情、LRC 歌词、分类歌单的业务接口层。
- **重点看什么**：
  - `+fetchHomeFeedWithCompletion:`：使用 **`dispatch_group_t`** 并发拉取推荐歌单、新歌、热门艺人、新碟和榜单 5 个接口，合并为 `SCHomeFeedPayload`。一个接口可拆出多个 UI 分区。
  - `+fetchPlayableURLForSongId:completion:`：解析 `/song/url/v1` 返回的 `freeTrialInfo` 判断是否为 VIP 30 秒试听，并自动升级 HTTPS。
  - `+fetchPlaylistDetailWithId:completion:`：并发请求 `/playlist/detail` 的头信息和 `/playlist/track/all` 的首批曲目（`limit=50, offset=0`）。首批并不保证包含整张歌单。
  - `+fetchLyricForSongId:`：拿到 LRC 原文后在**后台并发队列**调用 `SCLyricParser` 解析，再切回主线程。
- **涉及知识点**：GCD `dispatch_group_enter` / `dispatch_group_leave` / `dispatch_group_notify` 并发聚合、JSON → `YYModel` 批量转换、后台解析不卡 UI。

#### 24. `SpotifyClone/Services/SCSearchService.h` & `.m`

- **做什么的**：搜索业务服务（支持歌曲/专辑/艺人/歌单 4 分类分页、联想建议、热搜词）。
- **重点看什么**：`activeSearchTask` 和 `activeSuggestTask` 分开管理主搜索与联想。取消旧任务能减少无用请求，但已经排队的回调仍可能执行，所以第 55 站还要比较 `searchToken`。
- **涉及知识点**：网络请求竞态条件（Race Condition）治理、`NSURLSessionDataTask cancel`、分页参数 `limit`/`offset` 与 `hasMore` 判断。

---

### 第 6 阶段：数据库持久化层 Database（25）
> **阶段目标**：吃透腾讯开源的 `WCDB.objc` 如何在纯 OC 项目中通过 `.mm` 文件做隔离封装，实现 10 张表的多账号持久化。

#### 25. `SpotifyClone/Database/SCDatabaseManager.h` & `.mm`

- **做什么的**：全项目唯一的数据库访问中心（单例），管理 `Documents/SpotifyClone.wcdb.sqlite` 中的 10 张表。
- **重点看什么**：
  - **为什么后缀是 `.mm`**：WCDB.objc 底层使用 C++ 语法（WINQ），把所有 `WCDB_PROPERTY` / `WCDB_IMPLEMENTATION` / `WCDB_PRIMARY` / `WCDB_INDEX` 宏全集中在 `.mm` 文件里，外部所有 `.m` 文件都能保持纯 Objective-C，避免编译污染。
  - **线程模型**：私有后台串行队列 `dispatch_queue_create("com.spotifyclone.wcdb.serial", DISPATCH_QUEUE_SERIAL)`，所有读写串行异步入队，查完后通过 `dispatch_async(dispatch_get_main_queue(), ...)` 回调，既防并发写锁冲突又不阻塞主线程。
  - **按 `in(songIds)` 批量查询后恢复原顺序**：看 `fetchSongsByIds:` 和 `fetchPlayHistoryForUser:` 里用字典 `map` 按原 `ids` 顺序重排的经典写法。
  - **多账号下载引用计数**：看 `deleteDownloadForUser:songId:` 删除当前用户记录后，统计还剩几个账号引用同一首歌，返回 `remainingRefsForSong`。
- **涉及知识点**：Objective-C++（`.mm`）混编隔离、ORM 映射与 Category 扩展协议、SQLite 主键与索引设计、GCD 串行队列线程安全、数据库 Schema 版本迁移。

---

### 第 7 阶段：核心业务与音频管理层 Managers（26 ~ 32）
> **阶段目标**：这是整个项目**含金量最高**的阶段！涵盖账号会话、内存缓存索引、AVPlayer 生产级播放架构、后台锁屏播控、以及断点续传离线下载。

#### 26. `SpotifyClone/Managers/SCUserManager.h` & `.m`

- **做什么的**：用户注册、登录、游客模式与会话持久化管理器。
- **重点看什么**：
  - 密码校验流程（调用 `SCPasswordHasher` 加盐哈希比对）。
  - 游客模式固定 `SCGuestUserId = @"guest"`，退出登录只清 `NSUserDefaults` 中的当前 `userId`，不删 WCDB 数据，下次进游客自动恢复。
  - 状态变更发出 `SCUserDidChangeNotification` 通知各页面刷新头像/昵称。
- **涉及知识点**：`NSUserDefaults` 存轻量登录态 vs `WCDB` 存结构化业务数据、正则格式校验、观察者模式（`NSNotificationCenter`）。

#### 27. `SpotifyClone/Managers/SCLibraryManager.h` & `.m`
- **做什么的**：当前用户的收藏、自建歌单 CRUD、播放历史与搜索历史协调器。
- **重点看什么**：
  - **内存索引加速**：`reloadForCurrentUser` 会把当前用户喜欢的所有 `songId` / `artistId` / `playlistId` / `albumId` 缓存到 `NSMutableSet` 中，这样表格滚动时 `isSongLiked:` 可以同步 $O(1)$ 毫秒级返回，绝不在 `cellForRow` 里查数据库！
  - 每次变更后广播 `SCLibraryDidChangeNotification`。
- **涉及知识点**：内存缓存 + 数据库双写一致性、多账号切换时清空/重载内存缓存防串号。

#### 28. `SpotifyClone/Managers/SCPlayerQueueManager.h` & `.m`
- **做什么的**：纯粹的播放队列与播放模式（顺序 / 随机 / 单曲循环）状态机，不碰任何 AVPlayer 细节。
- **重点看什么**：`setQueue:startIndex:`、`insertNextSong:`、`advanceToNextSongAutomatic:`（区分“播完自动切下一首”和“用户手动点下一首”，在单曲循环模式下行为不同）、`cyclePlayMode`。
- **涉及知识点**：单一职责原则（把队列算法和音频引擎拆开）、循环索引取模计算、`arc4random_uniform` 避免随机到同一首歌。

#### 29. `SpotifyClone/Managers/SCAudioSessionManager.h` & `.m`
- **做什么的**：系统音频会话管理器，管后台播放、来电打断、拔耳机自动暂停。
- **重点看什么**：
  - `AVAudioSessionCategoryPlayback`（支持锁屏和静音开关下播放）。
  - 监听 `AVAudioSessionInterruptionNotification`（来电/闹钟中断暂停，结束后按 `AVAudioSessionInterruptionOptionShouldResume` 恢复）。
  - 监听 `AVAudioSessionRouteChangeNotification`（检测 `AVAudioSessionRouteChangeReasonOldDeviceUnavailable` 实现拔耳机自动暂停）。
- **涉及知识点**：`AVAudioSession` 生命周期与系统音频中断处理。

#### 30. `SpotifyClone/Managers/SCRemoteCommandManager.h` & `.m`
- **做什么的**：锁屏界面、控制中心、AirPods 耳机线控的远程播控与媒体信息同步。
- **重点看什么**：
  - `MPRemoteCommandCenter` 注册播放/暂停/上下首/拖动进度条（`changePlaybackPositionCommand`）命令。
  - `MPNowPlayingInfoCenter` 更新锁屏歌名、歌手、时长、当前进度、播放速率和异步加载的封面 `MPMediaItemArtwork`。
- **涉及知识点**：`<MediaPlayer/MediaPlayer.h>` 系统级媒体控件集成、远程事件通过 Block 回调给主播放器解耦。

#### 31. `SpotifyClone/Managers/SCMusicPlayerManager.h` & `.m`（★ 核心必精读）
- **做什么的**：全局唯一的 `AVPlayer` 音频播放中枢，整合了前面 28/29/30 三个子 Manager。
- **重点看什么**：
  - **防快速切歌错乱的 `loadToken` 递增令牌**：连续狂点切歌时，只认最新一次 `myToken` 的异步 URL 和歌词回调。
  - **离线优先策略**：先查 `SCDownloadManager` 本地沙盒文件，命中直接本地秒播；未命中再实时调 `/song/url/v1`。
  - **KVO 安全范式**：给 `AVPlayerItem` 监听 `status`，给 `AVPlayer` 监听 `timeControlStatus`；使用静态指针 `context` 区分监听源；切歌前先 `removeObservedItem` 移除旧监听，再挂新监听，`dealloc` 兜底移除。
  - **周期时间观察者防循环引用**：`addPeriodicTimeObserverForInterval:` 每 0.25 秒更新进度，Block 内严格 `weakSelf`/`strongSelf`，并在 `dealloc` 中 `removeTimeObserver:`。
  - **四大通知广播**：`TrackDidChange`、`StateDidChange`、`ProgressDidChange`、`LyricDidUpdate`，驱动所有播放器 UI 自动同步。
- **涉及知识点**：AVFoundation 播放全链路、KVO 崩溃防护、Block 循环引用、`CMTime` 与 `isnan`/`isinf` 防御性编程、异步竞态令牌模式。

#### 32. `SpotifyClone/Managers/SCDownloadManager.h` & `.m`（★ 核心必精读）
- **做什么的**：基于 `NSURLSessionDownloadTask` 的离线音频下载引擎。
- **重点看什么**：
  - 为什么用独立 `NSURLSession` + `NSURLSessionDownloadDelegate` 监听下载进度（`URLSession:downloadTask:didWriteData:...`）和完成落盘（`didFinishDownloadingToURL:`，把系统临时文件 `moveItemAtURL:` 移到 `Documents/Downloads/<songId>.mp3`）。
  - 暂停时通过 `cancelByProducingResumeData:` 保存断点续传数据 `resumeData`，恢复时用 `downloadTaskWithResumeData:` 续传。
  - 删除下载时结合 WCDB 的 `remainingRefsForSong`：仅当没有任何账号再引用该歌曲时，才物理删除沙盒里的 `.mp3` 文件。
- **涉及知识点**：`NSURLSessionDownloadTask` 代理生命周期、沙盒文件管理（`NSFileManager`）、断点续传机制、多用户共享文件引用计数。

---

### 第 8 阶段：通用自定义视图层 Views（33 ~ 37）
> **阶段目标**：掌握纯代码 + Masonry 布局纪律、Cell 复用防数据错乱、以及悬浮组件与弹出浮层的交互实现。

#### 33. `SpotifyClone/Views/Common/SCMediaCardCell.h` & `.m`
- **做什么的**：首页与通用列表复用的 4 个 CollectionView 组件：`SCQuickAccessCell`（2 列快捷卡）、`SCMediaCardCell`（方形/圆形大卡）、`SCHomeSongRowCell`（横向分页歌曲行）、`SCSectionHeaderView`（分区标题头）。
- **重点看什么**：
  - Masonry 约束只在 `initWithFrame:` 中 `mas_makeConstraints` 创建一次，绝不在 `configureWith...` 中重复创建。
  - `isCircle` 切换方形封面和圆形艺人头像时如何处理 `cornerRadius` 与 `prepareForReuse`。
- **涉及知识点**：`UICollectionViewCell` 复用机制与状态重置、`SDWebImage` 异步图片加载（配合 `SCURLHelper` 裁剪）、`UICollectionReusableView` 补充视图。

#### 34. `SpotifyClone/Views/Home/SCHomeCells.h` & `.m`
- **做什么的**：首页高还原度特色卡片集合：`SCHomeTagMediaCardCell`（带专辑/EP标签）、`SCHomeRadioCardCell`（Spotify 彩色三头像推荐电台卡）、`SCHomeArtistCircleCell`（圆卡）、`SCHomeReleaseCardCell`（「关注中」动态取色大卡片）。
- **重点看什么**：`SCHomeReleaseCardCell` 如何在图片下载完成回调中调用 `SCTheme dominantDarkTintFromImage:` 动态给卡片换背景色，并用 Block 暴露播放/喜欢/更多按钮点击事件。
- **涉及知识点**：复杂自定义 Cell 布局、异步回调中防止 Cell 复用错位、视图层不直接处理业务（事件外抛给 Controller）。

#### 35. `SpotifyClone/Views/Common/SCSongTableViewCell.h` & `.m`
- **做什么的**：全项目通用的 64pt 歌曲行 Cell + 统一的歌曲操作弹窗工具类 `SCSongActionHelper`。
- **重点看什么**：
  - `SCSongTableViewCell`：展示序号、在播状态 Spotify 绿字高亮、离线已下载标识、右侧「更多」按钮。
  - `SCSongActionHelper`：把“喜欢 / 下一首播放 / 加入自建歌单 / 下载离线音频 / 新建歌单弹窗”抽成一个全局复用工具类，避免每个 Controller 都重复写一套 `UIAlertController`。
- **涉及知识点**：`UITableViewCell` 封装、`UIAlertController`（ActionSheet 与带输入框的 Alert）、跨页面 UI 逻辑抽离复用。

#### 36. `SpotifyClone/Views/Common/SCCreateSheetView.h` & `.m`
- **做什么的**：原五栏版本的创建浮层。当前四栏版本不再从 TabBar 调用它，创建歌单请看音乐库右上角。
- **重点看什么**：半透明背景遮罩点击关闭、从底部弹起的弹性动画（Spring Animation）以及 `showInView:aboveAnchorView:` 定位方式。
- **涉及知识点**：自定义底部浮层（Bottom Sheet）、手势穿透与遮罩拦截、UIView 弹簧动画。

#### 37. `SpotifyClone/Views/Player/SCMiniPlayerView.h` & `.m`
- **做什么的**：常驻悬浮在底部 TabBar 上方 6pt 的全局迷你播放器。
- **重点看什么**：
  - 监听 `SCMusicPlayerManager` 的 Track/State/Progress 通知自动刷新封面、歌名、播放/暂停图标和底部极细进度条。
  - 根据封面主色动态切换整个迷你条的背景色；点击整条触发 `onExpandTap` 弹出完整播放器。
- **涉及知识点**：观察者模式自动驱动 UI 同步（无需页面手动传值）、`dealloc` 移除通知监听、进度条平滑更新。

---

### 第 9 阶段：页面控制器与导航（38 ~ 55，按由浅入深排序）
> **阶段目标**：把前面所有模块串联成完整的 App。先看容器与简单页面，再看播放器与详情页，最后攻克三大最复杂的主页面。

#### 9A. 容器与导航骨架（38 ~ 42）

#### 38. `SpotifyClone/Controllers/Drawer/SCDrawerContainerViewController.h` & `.m`（★ 手势重点）
- **做什么的**：最外层容器控制器，左藏侧边抽屉，右放主 TabBar。
- **重点看什么**：
  - **父子控制器规范**：`addChildViewController:` → `addSubview:` → `didMoveToParentViewController:` 三步曲。
  - **动态约束动画**：用 `MASConstraint *drawerLeftConstraint` 缓存左侧约束，拖动或开关抽屉时动态改 `mas_equalTo(...)` 并调 `[self.view layoutIfNeeded]`。
  - **手势冲突解决（精华！）**：`gestureRecognizerShouldBegin:` 中，纵向速度大于横向直接放行给列表滚动；抽屉关闭时先通过 `isMainNavigationAtRoot` 检查当前激活 Tab 是否位于根页面（处于二级及以上页面时直接返回 `NO`，将左边缘 28pt 右滑手势让位给 `SCNavigationController` 的系统侧滑返回，避免在详情页误拉出抽屉），仅在根页面且屏幕最左 28pt 边缘右滑才触发抽屉，完美避免与首页横向滚动的 `UICollectionView` 及二级页侧滑返回抢手势！
- **涉及知识点**：自定义容器控制器（View Controller Containment）、Masonry 动态约束、`UIPanGestureRecognizer` 速度/位移判定与多手势冲突治理。

#### 39. `SpotifyClone/Controllers/Drawer/SCSideDrawerViewController.h` & `.m`
- **做什么的**：左侧 82% 宽度的个人菜单抽屉（顶部融合账号卡 + 中部可滚动菜单区 + 底部固定「退出登录」栏）。
- **重点看什么**：
  - 三段式布局改造：顶部账号融合卡、中间 `UIScrollView`（设置 `contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever` 避免安全区自动偏移错位）容纳收听统计/最近播放/更新/设置/下载内容/活动/消息引导、**底部固定 `bottomBar` 放置红色胶囊「退出登录」按钮**（始终锚定 `mas_safeAreaLayoutGuideBottom`，不被长列表滚动遮挡）。
  - 监听 `SCUserDidChangeNotification` 实时同步昵称与头像，通过 `onMenuAction` Block 把菜单点击回传给 `SCAppCoordinator` 统一路由。
- **涉及知识点**：枚举驱动路由（`SCDrawerMenuAction`）、固定底栏 + 滚动区上下防遮挡约束、`UIScrollViewContentInsetAdjustmentNever`、UI 与路由解耦。

#### 40. `SpotifyClone/Controllers/Main/SCMainTabBarController.h` & `.m`
- **做什么的**：四栏主容器（主页 / 搜索 / 音乐库 / 社交），同时全局挂载悬浮的 `SCMiniPlayerView`。
- **重点看什么**：
  - `setupChildTabs`：从 `viewControllers` 的排列顺序确认当前四个入口。第 36、42 站是保留的旧组件，社交页见第 59 站。
  - `wrapNav:title:icon:selectedIcon:`：使用 `SCNavigationController` 包装 4 个 Tab 子控制器，隐藏系统原生导航栏的同时保留二级页面边缘侧滑返回能力。
  - `SCMiniPlayerView` 挂载在 `self.view` 上方，所以切 Tab 不会打断播放；点击展开模态弹出 `SCFullPlayerViewController`。
  - `pushViewControllerInActiveTab:`：让抽屉菜单可以从当前激活的任意 Tab 导航栈平滑 Push 二级页。
- **涉及知识点**：`UITabBarController` 子控制器装配、`UITabBarAppearance` 深色外观（iOS 15+）、全局悬浮视图管理。

#### 41. `SpotifyClone/App/SCNavigationController.h` & `.m`（★ 侧滑返回重点）
- **做什么的**：主 Tab 统一使用的自定义导航控制器基类，解决隐藏原生 `UINavigationBar` 后系统侧滑返回手势失效的问题，并统一深色背景与状态栏样式转发。
- **重点看什么**：
  - `viewDidLoad` 中设置 `navigationBarHidden = YES` 后，将 `self.interactivePopGestureRecognizer.delegate = self` 主动接管系统边缘侧滑手势。
  - `gestureRecognizerShouldBegin:` 中严格执行 `self.viewControllers.count > 1 && !self.isTransitioning && self.transitionCoordinator == nil` 守卫（防止根控制器触发侧滑卡死导航栈，以及快速连点 `push` 引起转场动画竞态）。
  - `gestureRecognizer:shouldBeRequiredToFailByGestureRecognizer:` 让边缘侧滑返回优先于页面内部横向 `UIScrollView` 滚动。
  - `childViewControllerForStatusBarStyle` 将状态栏样式控制权转发给栈顶 `topViewController`。
- **涉及知识点**：`interactivePopGestureRecognizer` 原理与代理接管、导航栈状态守卫（`isTransitioning` + `transitionCoordinator`）、手势失败依赖（Failure Requirement）、状态栏外观转发。

#### 42. `SpotifyClone/Controllers/Main/SCPremiumPlaceholderViewController.h` & `.m`
- **做什么的**：原 Premium 会员页占位组件，当前四栏导航未挂载。
- **重点看什么**：`UIScrollView` + Masonry 垂直滚动内容撑开技巧（`contentView` 约束到 `scrollView` 四边并固定宽度）。
- **涉及知识点**：`UIScrollView` 与 Auto Layout / Masonry 配合的标准写法。

#### 9B. 登录与认证流（43 ~ 44）

#### 43. `SpotifyClone/Controllers/Login/SCLoginWelcomeViewController.h` & `.m`
- **做什么的**：暗紫舞台光效登录欢迎页（支持进邮箱登录、进注册页、3 个第三方占位按钮、底部游客继续）。
- **重点看什么**：`CAGradientLayer` 在 `viewDidLayoutSubviews` 中更新 `frame` 实现背景图到底部 `#121212` 的无缝过渡。
- **涉及知识点**：`CAGradientLayer` 渐变层（为什么必须在 `viewDidLayoutSubviews` 设 frame，因为 Masonry 算完布局后才有真实尺寸）、`UIStackView` 按钮排布。

#### 44. `SpotifyClone/Controllers/Login/SCEmailAuthViewController.h` & `.m`
- **做什么的**：登录与注册双模式复用的极简表单页。
- **重点看什么**：通过模式枚举复用同一套界面、密码输入框明文/密文切换（`secureTextEntry`）、键盘弹起收起与表单校验防重复点击。
- **涉及知识点**：`UITextField` 与 `UITextFieldDelegate`、登录/注册页面模式复用、对接 `SCUserManager` 异步回调。

#### 9C. 播放器与歌词三剑客（45 ~ 47）

#### 45. `SpotifyClone/Controllers/Player/SCPlayQueueViewController.h` & `.m`
- **做什么的**：当前播放队列管理弹窗（切歌、左滑移出队列）。
- **重点看什么**：以 iOS 15+ `UISheetPresentationController` 弹窗形式展示队列列表，并与 `SCMusicPlayerManager.queueManager` 联动。
- **涉及知识点**：`UISheetPresentationController` 半屏弹窗、`UITableView` 左滑删除（`trailingSwipeActionsConfigurationForRowAtIndexPath:`）。

#### 46. `SpotifyClone/Controllers/Player/SCLyricViewController.h` & `.m`（★ 交互亮点）
- **做什么的**：全屏滚动歌词页（支持中英双语、当前行放大高亮、点击任意一行跳转播放）。
- **重点看什么**：
  - 监听进度通知 → 调 `SCLyricModel lineIndexForTime:` 二分定位 → `scrollToRowAtIndexPath:atScrollPosition:UITableViewScrollPositionMiddle`。
  - **防手动拖动回弹机制**：监听 `scrollViewWillBeginDragging:` 标记用户正在手动浏览，暂停自动滚动几秒后再恢复，避免用户滑歌词时页面拼命往回弹。
  - 点击任意行调用 `seekToTime:line.timestamp` 实现点哪唱哪。
- **涉及知识点**：`UIScrollViewDelegate` 拖拽状态追踪、延迟调度防抖、动态行高计算（`UITableViewAutomaticDimension`）。

#### 47. `SpotifyClone/Controllers/Player/SCFullPlayerViewController.h` & `.m`
- **做什么的**：全屏可滚动完整播放器（封面动态主色渐变背景、拖动进度条 Seek、播控、喜欢、下载、队列、内嵌「歌词预览」卡片、下滑关闭）。
- **重点看什么**：
  - **`UISlider` 拖动防抖动**：按下拖动时设置 `isDraggingSlider = YES` 屏蔽播放器定时进度刷新，松手（`TouchUpInside` / `TouchUpOutside`）时才真正调 `seekToTime:`，防止滑块来回跳动。
  - 动态提取封面主色刷新背景渐变。
  - 内嵌歌词预览卡点击无缝跳转 `SCLyricViewController`。
- **涉及知识点**：`UISlider` 连续事件与防抖、多媒体页面多通知联动、实时状态与本地收藏/下载状态双同步。

#### 9D. 下载管理与抽屉二级页（48 ~ 49）

#### 48. `SpotifyClone/Controllers/Download/SCDownloadViewController.h` & `.m`
- **做什么的**：离线下载管理页（展示下载进度条、暂停/恢复/重试按钮、左滑删除、点击离线秒播）。
- **重点看什么**：监听 `SCDownloadDidUpdateNotification` 刷新进度，点击已完成的歌曲直接交给 `SCMusicPlayerManager` 走本地沙盒播放。
- **涉及知识点**：任务状态机 UI 映射（5 种下载状态对应不同按钮与文案）、进度实时刷新优化。

#### 49. `SpotifyClone/Controllers/Settings/SCSecondaryPages.h` & `.m`
- **做什么的**：把 3 个轻量抽屉二级页收在一个文件里：`SCRecentPlayViewController`（最近播放）、`SCSettingsViewController`（设置与缓存清理）、`SCProfileViewController`（个人资料与改昵称）。
- **重点看什么**：
  - `SCSettingsViewController` 如何调用 `SDImageCache.sharedImageCache` 计算和清理磁盘图片缓存。
  - `SCProfileViewController` 修改昵称后写回 WCDB 并触发全局 `SCUserDidChangeNotification` 同步更新抽屉和首页头像。
- **涉及知识点**：`SDImageCache` 缓存管理、轻量化页面合并组织。

#### 9E. 详情页三剑客（50 ~ 52）

#### 50. `SpotifyClone/Controllers/Detail/SCAlbumDetailViewController.h` & `.m`
- **做什么的**：专辑详情页（封面头图、收藏专辑、全部播放、按曲序展示歌曲列表）。
- **重点看什么**：最标准的“详情页模板”——网络拉取 → 加载态/错误态切换 → Header 视图 + `UITableView` → 点击播放整张专辑。
- **涉及知识点**：列表页标准状态机（Loading / Content / Empty / Error）、整表播放队列传递。

#### 51. `SpotifyClone/Controllers/Detail/SCArtistDetailViewController.h` & `.m`
- **做什么的**：艺人详情页（艺人头图、关注/取消关注、热门歌曲、专辑列表与艺人简介）。
- **重点看什么**：单页聚合展示多接口数据（`/artists` + `/artist/album` + `/artist/desc`），关注状态与 `SCLibraryManager` 实时同步，以及专辑行使用系统原生 `UITableViewCellAccessoryDisclosureIndicator` 精简自定义箭头子视图。
- **涉及知识点**：多区块 `UITableView` 分区管理（`numberOfSectionsInTableView:`）、系统原生 `accessoryType` 复用。

#### 52. `SpotifyClone/Controllers/Detail/SCPlaylistDetailViewController.h` & `.m`
- **做什么的**：歌单详情页，同时兼容**在线歌单、用户自建歌单、「我喜欢的歌曲」虚拟歌单**三种模式。
- **重点看什么**：
  - 如何在同一个 Controller 中通过模式区分：在线歌单走 `SCMusicService` 分页拉曲；自建歌单和“我喜欢”走 `SCLibraryManager` 读本地 WCDB，并支持重命名歌单、删除歌单和从歌单移除歌曲。
  - 顶部动态取色渐变背景头图。
- **涉及知识点**：高复用 Controller 设计、分页加载（Load More）、在线/离线双数据源统一渲染。

#### 9F. 三大主 Tab 核心页面（53 ~ 55，压轴大关）

#### 53. `SpotifyClone/Controllers/Library/SCLibraryViewController.h` & `.m`
- **做什么的**：音乐库 Tab（顶栏头像呼出抽屉、筛选 Chip：歌单/艺人/专辑/已下载、置顶「我喜欢的歌曲」、自建歌单与收藏列表、搜索与排序）。
- **重点看什么**：监听 `SCLibraryDidChangeNotification`、`SCUserDidChangeNotification` 和 `SCDownloadDidUpdateNotification`，把来自 WCDB 的多种数据模型聚合筛选后统一渲染。
- **涉及知识点**：多数据源内存聚合与筛选、监听业务通知自动刷新。

#### 54. `SpotifyClone/Controllers/Home/SCHomeViewController.h` & `.m`（★ UIKit 布局巅峰）
- **做什么的**：Spotify 风格首页，全项目布局最丰富的一页。
- **重点看什么**：
  - **`UICollectionViewCompositionalLayout` 实战**：如何在一个 `UICollectionView` 里同时实现：
    1. 2 列网格快速访问卡
    2. 3 行纵向分组 + 横向分页滚动的「开始收听」（`orthogonalScrollingBehavior = UICollectionLayoutSectionOrthogonalScrollingBehaviorGroupPaging`）
    3. 横向连续滚动的「今日推荐」方形卡、「推荐电台」彩色卡、「最爱艺人」圆卡
    4. 「关注中」Tab 下的单列动态取色发布大卡
  - 顶栏 5 个筛选 Chip（全部 / 音乐 / 关注中 / 播客 / 有声书）切换时动态重建布局与刷新分区。
  - 监听播放器切歌通知，精准刷新「开始收听」里当前在播歌曲的 Spotify 绿字高亮。
- **涉及知识点**：`UICollectionViewCompositionalLayout`（`NSCollectionLayoutItem` / `Group` / `Section` / `BoundarySupplementaryItem`）、正交滚动（Orthogonal Scrolling）、下拉刷新（`UIRefreshControl`）。

#### 55. `SpotifyClone/Controllers/Search/SCSearchViewController.h` & `.m`（★ 交互最复杂）
- **做什么的**：完整搜索系统（未激活态彩色分类浏览网格 + 激活态 WCDB 搜索历史与联想词 + 320ms 联想防抖 + `/cloudsearch` 4 分类分页结果 + 真实网络错误重试态）。
- **重点看什么**：
  - **三态切换状态机**：浏览分类态（Browse） ↔ 输入历史/联想态（History/Suggest） ↔ 搜索结果态（Result，含歌曲/专辑/艺人/歌单 4 个子 Tab）。
  - **320ms 搜索防抖（Debounce）**：每次输入变化取消前一个 `dispatch_block_t`（或 `NSObject cancelPreviousPerformRequestsWithTarget:`）并重新延时 320ms 触发，同时配合 `SCSearchService cancelCurrentSearch` 取消未返回的旧网络请求。
  - 滚动到底部自动分页加载更多（`scrollViewDidScroll:` 触发 `offset` 递增）。
  - 搜索历史单条左滑删除、一键清空与多账号隔离。
- **涉及知识点**：页面状态切换、输入防抖与请求取消、分页和过期响应过滤、真实弱网/断网错误处理。

---

### 第 10 阶段：评论与社交（56 ~ 59）

#### 56. `SpotifyClone/Models/SCCommentModel.h` & `.m`
- **做什么的**：把作者、正文、时间和上级引用映射成对象。
- **重点看什么**：[模型实现](../SpotifyClone/Models/SCCommentModel.m)用 `modelCustomPropertyMapper` 把 JSON 的 `timeStr` 映射到 `timeText`，用 `modelContainerPropertyGenericClass` 指定 `beReplied` 数组元素类型。
- **自测**：`beReplied` 表示这条评论引用了谁，不是楼下回复列表。回复列表从哪里拿？见下一站。

#### 57. `SpotifyClone/Services/SCCommentService.h` & `.m`
- **做什么的**：读取远端主评与楼层回复，合并按本机账号和歌曲保存的操作。
- **重点看什么**：[服务实现](../SpotifyClone/Services/SCCommentService.m)的 `fetchThreads:` 取热门主评首屏；`expandThread:completion:` 先看缓存是否够显示，再决定是否请求下一页。`cursor` 决定从哪一页取，`visibleCount` 决定展示多少条。
- **自测**：请求未完成就收起楼层，为什么不会被晚到的响应重新撑开？看 `collapseThread:` 如何增加 `pageGeneration`，以及回调如何比较请求发出时的值。

#### 58. `SpotifyClone/Controllers/Player/SCCommentSheetViewController.h` & `.m`
- **做什么的**：完整播放器按歌曲 ID 打开[评论抽屉](../SpotifyClone/Controllers/Player/SCCommentSheetViewController.m)，展示楼层并处理回复输入。
- **重点看什么**：比较 `replyRoot`（回复归属的楼层）和 `target`（具体回复谁）。选中楼内某条回复，再追 `saveText:root:target:`，观察为什么新回复只在本机可见。

#### 59. `SpotifyClone/Controllers/Social/SCSocialViewController.h` & `.m`
- **做什么的**：第四个 Tab 展示本机账号、当前曲目和系统分享入口。
- **重点看什么**：在[社交页](../SpotifyClone/Controllers/Social/SCSocialViewController.m)对比 `refreshSong:`、`shareSong` 和 `showServiceStatus:`。播放通知只在当前 App 内分发，分享发送的是公开链接；好友、私聊和一起听仍未连接业务后端。

---

## 三、学完单文件后：5 条端到端断点追踪路线

读完单个文件后，强烈建议在 Xcode 里按下面 5 条主干链路打断点跑一遍，把整个项目彻底串成一个整体：

1. **启动与自动登录链路**
   `SceneDelegate.m` → `SCAppCoordinator.m (start)` → `SCDatabaseManager.mm (setupDatabase)` → `SCUserManager.m (restoreSessionWithCompletion:)` → `SCAppCoordinator.m (showMainInterfaceAnimated:)` → `SCHomeViewController.m (viewDidLoad)`
2. **点击未下载歌曲到本机各播放器界面同步**
   `SCHomeViewController.m` → `SCMusicPlayerManager.m (playSongs:startIndex:)` → `SCDownloadManager.m (localAudioURLForSongId:)` → `SCMusicService.m (fetchPlayableURLForSongId:)` → `SCMusicPlayerManager.m (startAVPlayerWithURL:)` → 通知广播 → `SCMiniPlayerView.m` & `SCFullPlayerViewController.m` & `SCLyricViewController.m` & `SCRemoteCommandManager.m`
3. **跟着一次搜索走：每个断点看什么？**
   - [搜索页](../SpotifyClone/Controllers/Search/SCSearchViewController.m)：输入“周杰伦”，停顿约 320ms，观察 `triggerLiveSuggest`。切换到歌曲分类，追 `executeFilteredSearchForKeyword:type:reset:saveHistory:`。注意保存搜索历史是可选操作，发生在发请求前。
   - [搜索服务](../SpotifyClone/Services/SCSearchService.m)：在发起 `GET` 前用 `po params` 查看 `keywords`、`type`、`limit`、`offset`。歌曲第一页通常是 `type=1, limit=20, offset=0`。联想预览也会查艺人和歌单，不要把它们当成重复请求。
   - [网络层](../SpotifyClone/Services/SCNetworkManager.m)：在 `executeGET:parameters:allowAnonRetry:success:failure:` 中执行 `po path` 和 `po self.sessionManager.baseURL`。路径应为 `/cloudsearch`，默认主机为 `music.api.yezau.com`。仅 JSON 业务码为 301 时才进入匿名重试；不要打印 Cookie。
   - **回到搜索服务**：在 `hasMore` 计算后比较 `items.count`、`totalCount` 和 `offset`。再回控制器检查 `myToken` 是否等于 `searchToken`。如果请求成功但列表没有更新，先确认它是否已过期。
4. **喜欢歌曲与多账号隔离链路**
   `SCSongTableViewCell.m (SCSongActionHelper)` → `SCLibraryManager.m (toggleLikeSong:)` → 更新内存 `NSSet` + 写 `SCDatabaseManager.mm (sc_favorites)` → 广播 `SCLibraryDidChangeNotification` → `SCLibraryViewController.m` 自动刷新
5. **离线下载、暂停续传与安全清理链路**
   `SCDownloadManager.m (downloadSong:)` → `SCMusicService.m` 拿最新 URL → `NSURLSessionDownloadTask` 下载 → `didFinishDownloadingToURL:` 移入 `Documents/Downloads/<songId>.mp3` → `SCDatabaseManager.mm (saveDownload:)` → 删除时 `deleteDownloadForUser:` 校验引用计数是否为 0

---

## 四、推荐学习节奏与动手打卡清单（建议 7~10 天吃透）

- [ ] **Day 1（01 ~ 11）**：不启动本机 Node，编译并核对默认 HTTPS 地址；读完配置、启动链和 Utils。
  - *小练习*：在 `SCTheme.m` 临时改一下 `brandGreenColor` 跑一次看全局绿色怎么联动变化（验证完改回）。
- [ ] **Day 2（12 ~ 20）**：读完全部 9 组 Models，重点看 `SCSongModel.m` 的 YYModel 兼容和 `SCLyricParser.m` 的正则 + 二分查找。
  - *小练习*：在 `SCLyricModel.m` 的 `lineIndexForTime:` 打断点，观察播放时每秒 4 次查找到的行号变化。
- [ ] **Day 3（21 ~ 25）**：读完 Services 网络层和 `SCDatabaseManager.mm` 10 张表。
  - *小练习*：在默认配置下搜索一个新词，然后让测试设备断网再搜另一个词。比较成功与失败回调，恢复网络后重试。关闭 Mac 上的 Node 不会让远程接口断网。
- [ ] **Day 4 ~ 5（26 ~ 32）**：精读全部 7 个 Managers（重点精读 `SCMusicPlayerManager.m` 和 `SCDownloadManager.m`）。
  - *小练习*：在 `SCMusicPlayerManager.m` 观察 `loadToken` 在快速连点 5 次下一首时如何拦截过期的网络回调；下载一首允许离线的歌曲，断网重开 App，验证本地播放分支没有请求播放链接。歌词仍可能单独联网。
- [ ] **Day 6（33 ~ 44）**：读完 5 组 Views、抽屉手势容器、四栏导航装配、自定义导航控制器与登录流。
  - *小练习*：在 `SCDrawerContainerViewController.m` 的 `gestureRecognizerShouldBegin:` 打印 `startPoint.x` 和 `velocity`，并在二级详情页测试屏幕左边缘右滑，观察 `isMainNavigationAtRoot` 如何把左边缘手势让位给 `SCNavigationController` 的侧滑返回。
- [ ] **Day 7（45 ~ 52）**：读完播放器三剑客、下载页、设置页和详情页三剑客。
  - *小练习*：在 `SCLyricViewController.m` 手动滑动歌词，断点追踪防自动回弹逻辑。
- [ ] **Day 8 ~ 9（53 ~ 55）**：压轴攻克音乐库、首页 `CompositionalLayout` 和搜索三态防抖。
  - *小练习*：试着在 `SCHomeViewController.m` 给其中一个横向滚动分区改一下 `group` 宽度或间距，直观理解 `NSCollectionLayoutDimension` 的 `fractionalWidth` 和 `absolute`。
- [ ] **Day 10（56 ~ 59）**：跟踪评论分页、收起复用和社交分享。
  - *小练习*：展开同一楼层两次，记录两次的 `time` 和 `visibleCount`；收起再展开，预测是否会重新请求。再区分哪些数据来自远端、哪些来自本机。
