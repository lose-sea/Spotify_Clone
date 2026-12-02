# 开发日志（DEVELOPMENT_LOG）

> 按阶段记录真实完成内容、遇到的问题与解决方案，保持与代码严格同步。

---

## 2026-12-01 · 第 0 阶段：环境检查与本地网易云 API 实测

### 完成内容
- 对齐全部产品与架构决策，创建 `AGENTS.md`、`Docs/PROGRESS.md`、`.gitignore`。
- 验证本机工具链：Xcode 27.1、Ruby 4.0.10、CocoaPods 1.17.0、Node v24.12.0、npm 11.6.2、可用模拟器 `iPhone 18 Pro`（iOS 27.0）。
- 审查本地 `NeteaseCloudMusicApi v4.8.9` 全部 279 个模块，并对 24 个核心接口执行真实 `curl` 实测，输出 `Docs/API_DOCUMENTATION.md`。

### 遇到的问题与排查结论
1. **Xcode 27 工程默认设置与 CocoaPods 冲突隐患**：检查 `project.pbxproj` 发现当前 `IPHONEOS_DEPLOYMENT_TARGET = 27.0` 且 `ENABLE_USER_SCRIPT_SANDBOXING = YES`。已登记至 `Docs/PROGRESS.md`，将在第 2 阶段通过 Xcode 界面手动修改，避免手改 pbxproj。
2. **`/search` 缺少专辑封面**：实测 `/search` 的 `album` 不含 `picUrl`，改用 `/cloudsearch` 解决。
3. **`/playlist/detail` 未登录仅返回 10 首**：实测 `trackCount = 109` 时 `tracks` 仅 10 条，确定歌单列表统一分页走 `/playlist/track/all`。
4. **VIP 试听与 HTTPS 升级**：实测 `/song/url/v1` 对 VIP 歌曲返回带 `freeTrialInfo` 的可播试听流（有效期 `expi = 1200` 秒）；封面与音频 URL 替换 `https://` 均返回 `HTTP/2 200`，封面加 `?param=200y200` 体积减少 94%，因此 `Info.plist` 只需最小 ATS 配置 `NSAllowsLocalNetworking = YES`。

---

## 2026-12-02 · 第 1 阶段：UI 规范与架构设计

### 完成内容
- 逐张审查 `Spotify截图/` 全部 25 张实机截图与 `login_flow_reference.jpg`，编写 `Docs/UI_SPEC.md`（深色 Design Token、字体间距、截图映射表与 4 类缺失参考图补齐方案）。
- 编写 `Docs/ARCHITECTURE.md`（MVC + Service + Manager 分层、目录规划、窗口与导航流、三大核心调用链、游客模式与 WCDB 多账号 `userId` 隔离规则）与 `Docs/LEARNING_ROADMAP.md` 初稿。

### 关键设计确认
- 放弃浅色主题，100% 还原 Spotify 原生深色界面；保留 5 Tab（含 Premium 占位与创建浮层）与首页 5 Chip（播客/有声书诚实空态）。
- 启动页/登录页/注册页专以 `login_flow_reference.jpg` 图 1~3 为基准，其余页面遵循实机截图。

---

## 2026-12-02 · 第 2 ~ 11 阶段：工程配置、全功能成品构建与编译验收

### 完成内容
- **工程与依赖（第 2 阶段）**：调低部署版本至 iOS 15.0、移除 `Main.storyboard`、关闭 `ENABLE_USER_SCRIPT_SANDBOXING`、将 `objectVersion` 调为 `77` 兼容 CocoaPods 1.17.0；配置 5 个核心 Pod 与 `post_install` 补丁（移除 AFNetworking `<netinet6/in6.h>` + 注入 `Config/*.xcconfig`）。
- **全功能落地（第 3 ~ 10 阶段）**：依次完成工具与 YYModel 数据模型、AFNetworking 真实网易云服务层、WCDB.objc 10 表多账号数据库、AVPlayer+AudioSession+RemoteCommand 播放引擎、NSURLSessionDownloadTask 离线下载、侧边抽屉与 5-Tab 悬浮 MiniPlayer 主容器、CompositionalLayout 首页、防抖分页搜索页、音乐库、歌单/专辑/艺人详情、完整播放器、全屏滚动 LRC 歌词、播放队列、最近播放/下载管理/设置/个人资料页，并完成 `README.md` 与全套 `Docs/` 收尾。

### 实战遇到并解决的问题
1. **Xcode 27 `objectVersion = 110` 导致 `pod install` 报错**：通过将 `objectVersion` 调整为工程自带的 `preferredProjectObjectVersion = 77` 解决，同时完整保留 `PBXFileSystemSynchronizedRootGroup`。
2. **Masonry 1.1.0 Safe Area 属性名差异**：Masonry 1.1.0 暴露 `mas_safeAreaLayoutGuideLeft/Right` 与 `mas_safeAreaLayoutGuide`，不含 `Leading/Trailing/CenterY`；统一改用标准属性。
3. **Objective-C ARC 属性命名规则**：`newAlbums` 因以 `new` 开头触发 ARC ownership 编译错误，改名为 `latestAlbums`。
4. **WCDB.objc 2.1.16 头文件模块名**：静态 Framework 下正确导入为 `#import <WCDBObjc/WCDBObjc.h>`，且全部 WCDB C++ 宏封装在 `SCDatabaseManager.mm` 中保持其他 `.m` 纯净。
