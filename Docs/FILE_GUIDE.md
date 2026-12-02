# 源码文件指南（FILE_GUIDE）

> 随阶段推进增量维护，与真实代码保持严格一致。记录每个核心 `.h/.m` 的职责、所属模块、调用关系与关键执行流程。

---

## 一、App 入口与顶层协调模块（`SpotifyClone/App/`）

### 1. `SceneDelegate.h` / `SceneDelegate.m`
- **所属模块**：App 生命周期入口
- **创建原因**：移除 `Main.storyboard` 后，接管 iOS 15+ 多 Scene 窗口创建职责。
- **关键属性**：`window`（强持有主窗口）、私有 `appCoordinator`（强持有顶层协调器）。
- **调用关系**：由系统 `UIApplicationMain` 在场景连接时调用 → 初始化 `UIWindow`（强制深色）→ 创建 `SCAppCoordinator` → 调用 `[appCoordinator start]`。

### 2. `SCAppCoordinator.h` / `SCAppCoordinator.m`
- **所属模块**：顶层路由协调器
- **公开方法**：
  - `-initWithWindow:`（指定初始化方法，`init`/`new` 已标记 `NS_UNAVAILABLE`）
  - `-start`
  - `-showLoginFlowAnimated:`
  - `-showMainInterfaceAnimated:`
- **执行流程与内存管理**：集中执行 `window.rootViewController` 淡入淡出切换；在向子控制器传递切换回调 Block 时使用 `__weak/__strong` 打破 `Coordinator -> window -> rootVC -> Block -> Coordinator` 潜在循环引用。

---

## 二、基础设计系统与工具模块（`SpotifyClone/Utils/`）

### 3. `SCTheme.h` / `SCTheme.m`
- **所属模块**：视觉设计 Token 与布局常量
- **创建原因**：按 `Docs/UI_SPEC.md` 集中管理全部 Spotify 原生深色色值、字体层级与尺寸常量，杜绝 Controller 硬编码颜色。
- **关键技术**：布局尺寸使用 `FOUNDATION_EXPORT const CGFloat`（在 `.m` 唯一定义），避免头文件里直接写常量引起多编译单元符号冲突。
- **调用关系**：被全项目所有 ViewController 与自定义 View 调用；不依赖任何业务模块。

### 4. `SCToast.h` / `SCToast.m`
- **所属模块**：全局轻量提示组件
- **公开方法**：`+showMessage:`、`+showMessage:inView:`
- **核心流程与线程安全**：
  1. 任意线程调用均自动检测 `[NSThread isMainThread]`，非主线程切回主队列再操作 UIKit。
  2. 通过 `UIApplication.sharedApplication.connectedScenes` 查找当前激活的 `UIWindow`（取代已废弃的 `keyWindow`）。
  3. 通过固定 `tag` 替换已有提示防堆叠，使用 Masonry 对齐 `safeAreaLayoutGuideBottom` 上方 72pt（避让 TabBar），2 秒后弱引用淡出移除。
