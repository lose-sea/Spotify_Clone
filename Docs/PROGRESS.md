# 项目开发进度（PROGRESS）

> 最后更新：2026-12-02（第 3 阶段 · 步骤 3.2）

## 当前状态

- **当前阶段**：第 3 阶段（基础 UI 壳 · Mock 数据驱动）
- **已完成步骤**：
  - 第 0 ~ 2 阶段全部完成
  - 步骤 3.1（`SCTheme`、`SCToast`、`Docs/FILE_GUIDE.md`）
  - 步骤 3.2（`login_hero_bg` 暗紫氛围背景图、`SCLoginWelcomeViewController` 登录欢迎页，含三圆形占位钮与游客进入，`SCAppCoordinator` 全面切用 `SCTheme` 并在 `iPhone 18 Pro` 启动验收）
- **下一步**：第 3 阶段 · 步骤 3.3（严格按 `login_flow_reference.jpg` 图 3 实现 `SCRegisterViewController` 注册页与 `SCEmailLoginViewController` 邮箱登录页，支持密码显隐切换与表单校验，接入 `SCAppCoordinator` 导航栈）

---

## 本机开发环境检查结果（2026-12-01）

| 工具 / 环境 | 检查结果 | 状态 |
| --- | --- | --- |
| Xcode | Xcode 27.1 (Build 27A9275) | ✅ 就绪 |
| Ruby | 4.0.10 (`arm64-darwin27`) | ✅ 就绪 |
| CocoaPods | 1.17.0 | ✅ 就绪 |
| Node.js | v24.12.0 | ✅ 就绪 |
| npm | 11.6.2 | ✅ 就绪 |
| 本地网易云 API | `/Users/lose_sea/Documents/github/音乐API/NeteaseCloudMusicApi` (v4.8.9，含 `node_modules`) | ✅ 就绪 |
| 可用 iOS 模拟器 | `iPhone 18 Pro` (iOS 27.0，当前 Booted)、`iPhone 18 Pro Max`、`iPhone 17e`、`iPhone Air`、`iPhone 17`、`iPhone Duo` (iOS 27.1) | ✅ 就绪 |

默认命令行编译目标模拟器：`platform=iOS Simulator,name=iPhone 18 Pro`。

---

## 阶段进度总览

- [x] **第 0 阶段：环境检查与 API 部署实测**
  - [x] 0.1 创建 `AGENTS.md`、`Docs/PROGRESS.md`、`.gitignore` 并完成环境检查
  - [x] 0.2 审查本地 `NeteaseCloudMusicApi` 源码与真实接口模块清单（279 个模块，第 7.3 节 23 个核心接口 + `/register/anonimous` 全部存在）
  - [x] 0.3 启动本地 API，使用 `curl` 实测全部 24 个接口与边界问题，输出 `Docs/API_DOCUMENTATION.md` 初稿
- [x] **第 1 阶段：UI 规范与架构设计**
  - [x] 1.1 审查全部截图并编写 `Docs/UI_SPEC.md`（色值/字体/间距/圆角 Token、截图映射与缺失项）
  - [x] 1.2 编写 `Docs/ARCHITECTURE.md`（MVC+Service+Manager 架构、导航流、核心调用链）、`Docs/LEARNING_ROADMAP.md` 与 `Docs/DEVELOPMENT_LOG.md` 初稿
- [x] **第 2 阶段：工程配置与导航骨架**
  - [x] 2.1 Xcode 工程基础配置（iOS 15.0、移除 Storyboard、关闭 User Script Sandboxing、配置最小 ATS 与深色模式）
  - [x] 2.2 创建 `Podfile`、`Config/Config.example.xcconfig`、`Config/Secrets.xcconfig` 并执行 `pod install`（5 个 Pod 全量编译通过）
  - [x] 2.3 搭建纯代码启动入口（`SceneDelegate`、`SCAppCoordinator`）与空导航骨架并编译+启动验收
- [ ] **第 3 阶段：基础 UI（Mock 壳）**
  - [x] 3.1 设计 Token 与基础工具（`SCTheme`、`SCToast`）+ `Docs/FILE_GUIDE.md` 初稿
  - [x] 3.2 登录欢迎页 `SCLoginWelcomeViewController`（按 `login_flow_reference.jpg` 图 2，含暗紫舞台光效背景图、`CAGradientLayer` 融黑、三圆形占位钮与游客入口）
  - [ ] 3.3 注册页与邮箱登录页（按图 3 极简双输入框，带显隐切换与表单校验）
  - [ ] 3.4 主容器骨架（`SCDrawerContainerVC` + `SCMainTabBarController` 5 Tab + 创建(+) 浮层 + 悬浮 `SCMiniPlayerView`）
  - [ ] 3.5 Mock 数据层 `SCMockDataManager` 与首页 `SCHomeVC`（`CompositionalLayout` + 顶部 5 Chip）
  - [ ] 3.6 侧边抽屉 `SCSideDrawerVC`（手势拖动、遮罩、菜单项）
  - [ ] 3.7 搜索页壳 & 音乐库壳
  - [ ] 3.8 完整播放器 `SCFullPlayerVC` 与歌单详情壳
- [ ] **第 4 阶段：Model 与网络层（接入真实 API）**
- [ ] **第 5 阶段：WCDB 数据库持久化**
- [ ] **第 6 阶段：AVPlayer 音频播放器**
- [ ] **第 7 阶段：歌词模块**
- [ ] **第 8 阶段：下载与离线播放**
- [ ] **第 9 阶段：UI 打磨与交互细节**
- [ ] **第 10 阶段：测试与性能优化**
- [ ] **第 11 阶段：文档收尾与 README**

---

## 重要决策记录

1. 沿用根目录 `SpotifyClone.xcodeproj` 与 `SpotifyClone/`，截图保留在 `Spotify截图/`。
2. 界面全中文、仅做 Spotify 原生深色主题；底部 5 Tab（主页/搜索/音乐库/Premium/创建），首页顶部 5 Chip（全部/音乐/关注中/播客/有声书），不支持项做诚实占位。
3. 游客模式使用固定 `guest` userId 存 WCDB，退出保留数据，不做账号升级迁移。
4. 收藏/自建歌单/播放历史/搜索历史按 `userId` 隔离，歌曲/专辑/艺人元数据与沙盒音频缓存全局复用。
5. 网易云 API 默认无 Cookie 请求，实测需 Cookie 时通过 `/register/anonimous` 兜底；VIP 试听标注“试听版”，无 URL 提示“暂无播放权限”。
6. 登录流程（启动页、登录欢迎页、注册页与邮箱登录页）参考 `Spotify截图/login_flow_reference.jpg` 图 1~3：暗紫演唱会剪影背景图 + 渐变融合、Google/Apple/Facebook 三圆形占位入口、极简邮箱+密码双输入框、注册自动登录；其余页面全部遵循 `Spotify截图/` 真机截图。

---

## 已知问题与待处理项

1. **历史 Git 追踪残留**：早期提交已追踪 `.DS_Store`、`Spotify截图/.DS_Store` 与 `SpotifyClone.xcodeproj/**/xcuserdata/`，新增 `.gitignore` 不会自动取消已追踪文件；可在下次提交时决定是否执行 `git rm --cached` 清理。
2. ~~Xcode 工程待调项~~：已于步骤 2.1 完成（iOS 15.0、去 Storyboard、关闭 User Script Sandboxing、配置最小 ATS 与深色模式）。
