# SpotifyClone 学习路线图（LEARNING_ROADMAP）

> 适用基础：已有 Objective-C 基础语法/属性/代理知识，重点攻克 **UIKit 布局与手势、ARC 内存与线程安全、AVPlayer 音频工程、WCDB 持久化架构**。  
> 单步学习闭环：**理解知识点 → 读对应 `.h/.m` → 理清调用链 → 复述执行流程 → 动手改 1 处验证 → 编译验收**。

---

## 分阶段路线总览（随各阶段推进增量补充真实文件与调试技巧）

| 阶段 | 核心学习目标 | 重点 OC / UIKit / 系统知识点 | 对应核心文件（增量更新） | 阶段完成标准 |
| --- | --- | --- | --- | --- |
| **第 0 阶段** | 工具链排查与真实 API 验证 | Xcode 同步分组、CocoaPods 沙箱脚本、HTTP/HTTPS 与 ATS、API 缓存与试听策略 | `AGENTS.md`、`Docs/API_DOCUMENTATION.md` | 环境全绿，24 个接口 `curl` 实测通过 ✅ |
| **第 1 阶段** | 先设计后编码的工程方法 | Design Token 体系、MVC+Service+Manager 边界、CompositionalLayout 选型 | `Docs/UI_SPEC.md`、`Docs/ARCHITECTURE.md` | 视觉规范、架构图与导航流全部对齐 ✅ |
| **第 2 阶段** | 纯代码工程配置与根导航骨架 | 去 Storyboard、SceneDelegate 建 Window、CocoaPods `post_install` 补丁、`.xcconfig` 注入 | `Podfile`、`Config/*.xcconfig`、`SceneDelegate`、`SCAppCoordinator` | `xcodebuild` 零错，模拟器展示空骨架 |
| **第 3 阶段** | Masonry 复杂界面与抽屉手势 | `mas_makeConstraints` 一次性纪律、`UICollectionViewCompositionalLayout`、`UIPanGestureRecognizer` 冲突处理 | `SCTheme`、`SCLogin*`、`SCMainTabBarVC`、`SCHomeVC`、`SCDrawerContainerVC`、`SCMiniPlayerView` | Mock 驱动全套核心页面可流畅交互 |
| **第 4 阶段** | 网络封装、防抖取消与模型映射 | AFNetworking Session 管理、YYModel 嵌套映射、搜索 300ms 防抖与 `NSURLSessionDataTask` cancel | `SCNetworkManager`、`SC*Model`、`SCSearchService`、`SCMusicService` | 首页与搜索切真实 API，断网显示真实错误态 |
| **第 5 阶段** | WCDB 多账号持久化与线程隔离 | WCDB.objc ORM 宏、复合索引/唯一约束、后台串行队列读写、主线程回调、Migration | `SCDatabaseManager`、`SC*Table`、`SCUserManager`、`SCHistoryManager` | 重启 App 后账号/游客/历史/收藏/歌单全保留 |
| **第 6 阶段** | AVPlayer 生产级播放架构 | KVO（`status`/`timeControlStatus`）安全增删、周期时间观察者防循环引用、`AVAudioSession` 后台与中断、锁屏 `MPNowPlayingInfoCenter` | `SCMusicPlayerManager`、`SCPlayerQueueManager`、`SCAudioSessionManager`、`SCRemoteCommandManager` | 多页状态实时同步，切歌/中断/后台稳定 |
| **第 7 阶段** | LRC 歌词解析与时间轴驱动 | 正则解析 `[mm:ss.SSS]`、二分查找当前行、用户手动拖动防自动回弹 | `SCLyricModel`、`SCLyricParser`、`SCLyricManager`、`SCLyricVC` | 歌词精准滚动高亮，点击任意行跳转播放 |
| **第 8 阶段** | 离线下载与沙盒文件生命周期 | `NSURLSessionDownloadTask` 断点续传（`resumeData`）、沙盒相对路径校验、引用计数清理 | `SCDownloadManager`、`SCDownloadVC` | 暂停/恢复/重启续传与断网离线播放可用 |
| **第 9 阶段** | 动画打磨与屏幕细节适配 | 封面主色提取、交互式转场/下滑关闭播放器、不同机型 Safe Area 适配 | `SCFullPlayerVC`、`SCDrawerContainerVC`、`SCPlaylistDetailVC` | 视觉与手势流畅度贴近 Spotify 原生 |
| **第 10 阶段** | 内存排查与异常稳定性验收 | Instruments Leaks / Retain Cycle 排查、弱网重试、空态/无版权容错 | 全项目自查与验收记录 | 18 项最终验收表全过，无明显泄漏与崩溃 |
| **第 11 阶段** | 工程文档与学习手册收尾 | 系统性复盘、文档与真实源码一致性校验 | `README.md`、`Docs/FILE_GUIDE.md`、`Docs/*.md` | 完整可交付文档与清晰学习档案 |

---

## 高频易错点速查（贯穿第 3 ~ 10 阶段）
1. **Block 循环引用**：Controller / Manager 持有 Block（或定时观察者、网络回调）时必须 `@weakify` / `__weak typeof(self) weakSelf = self;` + 内部 `__strong` 判空。
2. **Masonry 约束冲突**：绝不在 `layoutSubviews` 或 `cellForItemAtIndexPath:` 重复调用 `mas_makeConstraints`。
3. **KVO 崩溃**：切换 `AVPlayerItem` 前必须先 `removeObserver:` 旧 item，再 `addObserver:` 新 item，`dealloc` 兜底移除。
4. **主线程卡顿与线程安全**：WCDB 写入、图片解码、LRC 解析放后台队列，所有 UIKit 属性修改回 `dispatch_async(dispatch_get_main_queue(), ...)`。
