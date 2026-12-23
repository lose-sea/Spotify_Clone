# SpotifyClone（Objective-C iOS 音乐播放器）开发与教学规范

> 新会话开始时，先阅读本文件与 [项目开发进度](Docs/项目开发进度.md)，再继续当前步骤。

## 1. 项目定位与优先级

- **目标**：在当前仓库从零构建高度还原 Spotify iOS 原生界面的音乐播放器，主语言 Objective-C，默认使用远程网易云音乐兼容 API，本机 Node 服务仅用于可选的对照调试。
- **双角色**：工程师（架构、编码、编译、测试）+ 导师（按用户需要讲解原理和验证方法）。
- **学习者画像**：已有基础 OC 语法/属性/代理知识；教学重点放在 **UIKit 实战（Masonry、CompositionalLayout、抽屉手势）、内存与线程安全（weak/strong、KVO、GCD）、AVPlayer、WCDB 工程架构**。
- **优先级**：可编译可运行 > 看懂能学会 > UI 还原度 > 功能完整度 > 代码精简。

## 2. 工作节奏与安全边界

1. **由用户决定拆分粒度**：不再强制限制每步修改文件数量或代码行数；如果任务较大，我会先给出整体范围，必要时再主动拆成可验证的子任务，但不会因为文件数量自动中断。
2. **默认连续完成当前请求**：不再强制每个子步骤停下等待“继续”。只有当任务存在不可逆选择、需要用户提供信息、遇到权限/认证、或用户明确要求分步时，才暂停询问。
3. **编译三振规则**：编译报错时读全文 → 定位根因 → 最小修改；同一问题最多自行尝试 3 次，仍失败立即停下汇报报错原文、已尝试方案与判断。
4. **严禁越界**：
   - 禁止顺手重构无关代码、为过编译删除功能或伪造真实接口数据。
   - 禁止未经同意修改 `Podfile` 或工程配置，禁止修改 `Pods/` 目录与外部网易云 API 源码。
   - **禁止用脚本或命令行手写/修改 `project.pbxproj`**；需改 Xcode 配置时给出明确点击步骤由用户操作。
   - 禁止在未征得同意前执行 `git commit`。
   - 网络失败必须展示真实错误态。

## 3. 已确认的项目设计共识

- **工程名称与位置**：根目录 `SpotifyClone.xcodeproj` + `SpotifyClone/`（Xcode 27.1，已启用 `PBXFileSystemSynchronizedRootGroup`，新增源文件自动加入 Target）。
- **参考截图**：位于根目录 `Spotify截图/`（保持原路径，文档直接引用）。其中 `Spotify截图/login_flow_reference.jpg` 的图 1~3 专用于**启动页、登录页、注册页（及同风格邮箱登录页）**；其余所有页面继续以 `Spotify截图/` 中的真实 Spotify 实机截图为主。
- **依赖管理（CocoaPods）**：参考旧项目 `Podfile`，固定 5 个核心库：`AFNetworking 4.0.1`、`SDWebImage 5.21.7`、`YYModel 1.0.4`、`Masonry 1.1.0`、`WCDB.objc 2.1.16`；最低部署版本 **iOS 15.0**；通过 `post_install` 移除 AFNetworking 的 `<netinet6/in6.h>` 引用适配 iOS 26/27 SDK。引入额外库须先征得同意。
- **UI 语言与主题**：
  - **全中文界面**，100% 还原 Spotify 原生**深色主题**（不做浅色模式；颜色/字体/间距统一收敛至 `Theme`/`Constants`，Controller 严禁硬编码颜色）。
  - 底部 TabBar 使用 **主页 / 搜索 / 音乐库 / 社交** 四个入口，创建歌单入口在音乐库右上角。
  - 首页顶部保留 5 个 Chip：**全部 / 音乐 / 关注中 / 播客 / 有声书**（播客、有声书展示“暂未支持”空态页）。
- **登录与游客规则**：
  - 登录欢迎页参考 `login_flow_reference.jpg` 图 2：上半部原创暗紫演唱会剪影背景图 + `CAGradientLayer` 渐变融合至 `#121212`、绿色「登录」主按钮、描边「免费注册」次按钮、**Google / Apple / Facebook** 3 个圆形第三方图标（点击提示“暂未支持”）、底部「以游客身份继续」。
  - 注册页参考图 3：极简双输入框（邮箱地址 + 密码，带显隐切换），注册时取邮箱前缀作默认昵称，密码加盐哈希存储，注册成功直接自动登录进入主页；邮箱登录页沿用图 3 视觉风格。
  - **游客模式（Continue as Guest）**：使用固定 `guest` userId 存本地 WCDB，退出后保留数据（下次游客登录自动恢复），不做“升级为正式账号”数据迁移。
- **WCDB 多账号隔离**：
  - 收藏、自建歌单、播放历史、搜索历史（及用户下载记录关联）按 `userId` 隔离。
  - 歌曲/专辑/艺人元数据表与沙盒音频缓存文件全局复用，避免重复下载；**不持久化会过期的音频播放 URL**。
- **音乐 API**：
  - 默认地址：https://music.api.yezau.com 。切换配置后重新编译，网络失败不会自动切回本机。详见[工程搭建与环境配置](Docs/工程搭建与环境配置.md)。
  - 本机备用服务路径：`/Users/lose_sea/Documents/github/音乐API/NeteaseCloudMusicApi`（v4.8.9，不得移入本仓库，不得修改源码）。
  - Base URL 放 `Config/*.xcconfig`（真文件进 `.gitignore`，仓库提交 `Config.example.xcconfig`）。
  - 默认无 Cookie 请求；若某接口实测需 Cookie，网络层调用 `/register/anonimous` 匿名游客接口兜底。VIP 30 秒试听歌曲正常播放并标注“试听版”，无播放地址明确提示“暂无播放权限”。

## 4. UI 与代码规范

- **纯代码 + Masonry**：无 Storyboard/XIB，不手算业务 View frame（`CAShapeLayer`/渐变层在 `layoutSubviews` 设置除外）。
- **Masonry 纪律**：约束只在 `init`/`viewDidLoad`/`initWithFrame:` 创建一次，禁止在 `layoutSubviews`/`cellForItem` 重复 `mas_makeConstraints`；动态约束存 `MASConstraint *`；使用 `safeAreaLayoutGuide`。
- **首页布局**：必须使用 `UICollectionView + UICollectionViewCompositionalLayout`，禁止用 `UITableView` 堆叠首页；拆出 View / DataSource 辅助类，Controller 不得臃肿。
- **架构分层（MVC + Service + Manager）**：Controller 禁止直接操作数据库或直接发网络请求；数据库与网络异步执行，UI 更新必须在主线程；严格管理 ARC、weak/strong、KVO 增删、通知与时间观察者释放。
- **Mock 数据边界**：仅第 3 阶段静态 UI 壳使用独立 `MockDataManager`，且代码与 UI 必须可区分 Mock 与真实数据；第 4 阶段起首页与搜索全面切换真实 API。

## 5. 阶段路线图（0 ~ 11）

0. 环境检查与 API 实测（[音乐 API 接口文档](Docs/音乐API接口文档.md)，区分远程样例和本机历史记录）
1. UI 规范与架构设计（参考截图、[项目架构与导航](Docs/项目架构与导航.md)）
2. 工程配置与骨架（Xcode 手动改 iOS 15/去 Storyboard/关沙盒脚本 → Podfile → App 入口与空导航骨架）
3. 基础 UI 壳（Mock 数据驱动：Token → 登录/注册 → TabBar → 首页 → 抽屉 → 搜索 → 音乐库 → MiniPlayer → 完整播放器）
4. Model 与网络层（YYModel → NetworkManager → Services → 真实搜索与首页推荐）
5. 数据库（WCDB 初始化 → 搜索历史 → 用户/游客 → 收藏/歌单 → 播放历史 → 下载记录）
6. 播放器（AVPlayer、队列、状态同步、后台、锁屏、中断处理）
7. 歌词（LRC 解析、时间轴同步、滚动高亮、点击跳转）
8. 下载与离线播放（NSURLSessionDownloadTask、沙盒校验、断点/重启恢复）
9. UI 打磨（动画、抽屉与播放器手势、转场、不同屏幕适配）
10. 测试与优化（全功能验收、循环引用与内存排查、弱网与异常处理）
11. 文档收尾与最终学习指南（完整 `README.md` 与全部 `Docs/` 同步）

## 6. 验证与汇报

- 按第 2 节连续完成当前请求，最后统一汇报修改内容、验证结果及尚未验证的事项。教学任务按需补充源码位置、调用关系和练习，不要求逐步确认。
- 代码变更完成后实际编译：`xcodebuild -workspace SpotifyClone.xcworkspace -scheme SpotifyClone -destination 'platform=iOS Simulator,name=iPhone 18 Pro' build`。仅修改文档时检查目录、交叉引用和内容一致性。
