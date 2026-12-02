# iOS（Objective-C）从零搭建工程：必掌握步骤与原理解析

> 本文提炼自本项目 **第 0 阶段 ~ 第 3 阶段（步骤 3.2）** 中真正值得掌握的核心步骤，去掉了只用于自动化校验的辅助命令。以后你自己从零新建任何 Objective-C / UIKit 项目，都可以直接按这份清单操作。

---

## 一、仓库初始化与忽略规则（开工第一步）

### 1. 先建 `.gitignore`，再提交代码

- **做什么**：在仓库根目录创建 `.gitignore`，至少忽略 `Pods/`、`DerivedData/`、`xcuserdata/`、`build/`、`.DS_Store`、`Config/Secrets.xcconfig`。
- **为了什么**：
  - `Pods/` 体积庞大且可由 `pod install` 随时还原，入库会污染 Git 历史；
  - `xcuserdata/` 保存的是个人 Xcode 窗口布局与断点，团队或换机必然频繁冲突；
  - `Secrets.xcconfig` 存本机 IP、密钥或私密配置，严禁上传公开仓库。
- **容易踩的坑**：`.gitignore` 只对**未追踪**文件生效；如果 `.DS_Store` 已经提前 `git commit` 进去了，必须用 `git rm --cached <文件>` 移出索引才会真正忽略。

### 2. 外部后端服务独立存放
- **做什么**：本地网易云 API（`NeteaseCloudMusicApi`）放在本仓库之外的独立目录，不复制进 App 仓库，不改其源码。
- **为了什么**：保持前后端边界清晰，避免把几百 MB 的 `node_modules` 和第三方后端代码混进 iOS 仓库。

---

## 二、写业务代码前，先实测真实接口（第 0 阶段习惯）

- **做什么**：在写 Model 和网络层之前，先读接口文档/源码，并用 `curl`（或 Postman）实际发一遍请求，记录真实 JSON 层级和边界情况。
- **为了什么**：很多第三方/后端文档与真实返回不一致，提前 10 分钟实测能省掉写完代码再大规模返工的时间。
- **本项目实测避过的 4 个真实坑**：
  1. `/search` 返回的专辑缺少封面 `picUrl`，必须改用 `/cloudsearch`；
  2. `/playlist/detail` 未登录时 `tracks` 会被截断为前 10 首，歌曲列表必须分页调 `/playlist/track/all`；
  3. 音频播放 URL 有效期只有 `1200` 秒（20 分钟），所以**绝不能存进数据库**，必须播放/下载前实时获取；
  4. 封面图和音频 CDN 都支持把 `http://` 升级成 `https://`，且封面加 `?param=200y200` 可省流 94%。

---

## 三、Xcode 纯代码工程配置（每个项目必做 5 步）

> 参考文件：[project.pbxproj](file:///Users/lose_sea/Documents/github/Spotify_Clone/SpotifyClone.xcodeproj/project.pbxproj)、[Info.plist](file:///Users/lose_sea/Documents/github/Spotify_Clone/SpotifyClone/Info.plist)

### 步骤 1：设置最低部署版本（Deployment Target）
- **操作**：Xcode 左侧选蓝标 Project → Info / Target → General → Minimum Deployments → 改为 `iOS 15.0`。
- **为了什么**：Xcode 新建工程默认把最低版本设为当前最新系统（如 iOS 27.0），这会导致旧设备与部分三方库无法兼容；同时 `Podfile` 里的 `platform :ios, '15.0'` 必须与工程一致。

### 步骤 2：彻底移除 `Main.storyboard`（清 3 处、留 1 处）

- **操作**：
  1. 删除 `Base.lproj/Main.storyboard`（⚠️ **保留 `LaunchScreen.storyboard`**）；
  2. Target → Build Settings 搜索 `Main Storyboard`（`INFOPLIST_KEY_UIMainStoryboardFile`），选中按 `Delete` 清空；
  3. 打开 `Info.plist` → `Application Scene Manifest` → `Scene Configuration` → `Item 0` → 删除 `Storyboard Name`（`UISceneStoryboardFile`）。
- **为了什么**：
  - 新版 Xcode 会把 Build Settings 里的 `INFOPLIST_KEY_*` 合并进最终 `Info.plist`，**少清任何一处都会在启动时直接闪退**（报 `Could not find a storyboard named 'Main'`）；
  - 保留 `LaunchScreen.storyboard` 是为了让系统识别 App 支持现代全面屏分辨率，避免黑边缩放。

### 步骤 3：配置最小化 ATS 网络安全策略
- **操作**：在 `Info.plist` 新增 `App Transport Security Settings` (`NSAppTransportSecurity`) 字典 → 内部新增 `Allow Local Networking` (`NSAllowsLocalNetworking`) = `YES`。
- **为了什么**：iOS 默认拦截所有非加密 `http://` 请求。因为线上图片/音频可走 `https://`，只需开最小范围的 `NSAllowsLocalNetworking` 放行本机 `http://localhost:3000` 和局域网真机调试 IP，而不要盲目开全局 `NSAllowsArbitraryLoads`。

### 步骤 4：锁定深色外观（纯深色 App 专用）
- **操作**：在 `Info.plist` 根级新增 `Appearance` (`UIUserInterfaceStyle`) = `Dark`。
- **为了什么**：让系统键盘、系统弹窗、状态栏默认全套走深色风格，与 Spotify 深色界面浑然一体。

### 步骤 5：适配 CocoaPods 的两个新版 Xcode 兼容项（遇到报错会排查即可）
- **操作 A**：Project → Build Settings → `User Script Sandboxing` (`ENABLE_USER_SCRIPT_SANDBOXING`) 改为 **`No`**。
  - **为了什么**：新版 Xcode 默认开启脚本沙箱，会拦截 CocoaPods 在 Build Phase 里拷贝资源与嵌入框架的脚本（典型报错 `Sandbox: rsync deny`）。
- **操作 B**：若新 Xcode 刚发布、`pod install` 报错 `Unable to find compatibility version string for object version 110`，在 Xcode 右侧 File Inspector 将 Project Format 降为兼容格式（对应 `objectVersion = 77`，依然保留新版文件系统同步分组）。

---

## 四、CocoaPods 依赖管理与环境变量（`.xcconfig`）

> 参考文件：[Podfile](file:///Users/lose_sea/Documents/github/Spotify_Clone/Podfile)、[Config.example.xcconfig](file:///Users/lose_sea/Documents/github/Spotify_Clone/Config/Config.example.xcconfig)

### 步骤 1：编写 `Podfile` 并执行 `pod install`
- **操作**：在项目根目录建 `Podfile`，声明 `platform :ios, '15.0'`、`use_frameworks! :linkage => :static` 及锁定版本号的 5 个核心库（`AFNetworking`、`SDWebImage`、`YYModel`、`Masonry`、`WCDB.objc`），终端运行 `pod install`。
- **为了什么**：
  - **锁定版本号**：防止日后换电脑重新 `pod install` 拉到破坏性大版本导致编译失败；
  - **用 `post_install` 统一修复三方库兼容问题**（如统一 Pods 的 `IPHONEOS_DEPLOYMENT_TARGET = 15.0`、移除 AFNetworking 里已私有化的 `<netinet6/in6.h>`）：**黄金铁律是绝不手动改 `Pods/` 目录里的源码**，因为下次 `pod install` 会全部冲掉，写在 `post_install` 里才能永久复现。
- **必记操作**：`pod install` 完成后，**以后永远只打开 `SpotifyClone.xcworkspace`，不再打开 `.xcodeproj`**（否则找不到 Pods 里的头文件与静态库）。

### 步骤 2：用 `.xcconfig` 抽离接口 Base URL（拒绝硬编码域名）
- **操作**：
  1. 建模板 `Config/Config.example.xcconfig`（入 Git）与私有覆盖 `Config/Secrets.xcconfig`（进 `.gitignore`）；
  2. 写入 `SC_API_BASE_URL = http:/$()/localhost:3000`（真机调试改 Mac 局域网 IP）；
  3. 在 `Info.plist` 添加 `SCAPIBaseURL = $(SC_API_BASE_URL)`；
  4. 代码里通过 `[[NSBundle mainBundle] objectForInfoDictionaryKey:@"SCAPIBaseURL"]` 读取。
- **为了什么**：切换测试/真机/正式环境只需改配置文件，不用动业务源码，也避免私密地址泄露进 Git。
- **经典语法坑**：`.xcconfig` 会把 `//` 识别为行注释，所以 URL 里的双斜杠必须拆成 `http:/$()/`（构建期 `$()` 展开为空，最终变成 `http://`）。

---

## 五、纯代码启动与 UIKit 架构起手式（核心必会代码）

### 1. 纯代码建窗口 + 协调器分层（`SceneDelegate` + `SCAppCoordinator`）
- **参考文件**：[SceneDelegate.m](file:///Users/lose_sea/Documents/github/Spotify_Clone/SpotifyClone/SceneDelegate.m)、[SCAppCoordinator.h](file:///Users/lose_sea/Documents/github/Spotify_Clone/SpotifyClone/App/SCAppCoordinator.h)、[SCAppCoordinator.m](file:///Users/lose_sea/Documents/github/Spotify_Clone/SpotifyClone/App/SCAppCoordinator.m)
- **核心流程**：`SceneDelegate` 的 `willConnectToSession:` → `[[UIWindow alloc] initWithWindowScene:]` → 创建 `SCAppCoordinator` → `[appCoordinator start]` → 设置 `window.rootViewController` → `[window makeKeyAndVisible]`。
- **为了什么 & 关键考点**：
  - **Coordinator 模式**：把「登录流 ↔ 主界面」的根视图切换收口到一个类，登录页和设置页无需知道 `UIWindow` 的存在；
  - **`NS_DESIGNATED_INITIALIZER` + `NS_UNAVAILABLE`**：禁用 `init`/`new`，编译期强制传入 `UIWindow`，杜绝漏传空指针；
  - **打破 4 跳循环引用**：`Coordinator → window → rootVC → Block 回调 → Coordinator` 极易构成引用环，凡是传给子页的 Block 内访问 `self`，必须 `__weak typeof(self) weakSelf = self;` + `__strong` 强转；
  - **iOS 15+ `UITabBarAppearance`**：`standardAppearance` 和 `scrollEdgeAppearance` **必须同时设置**，否则页面滚到底或无滚动内容时 TabBar 会变透明。

### 2. 全局设计系统 `SCTheme`（禁止硬编码颜色/字号）
- **参考文件**：[SCTheme.h](file:///Users/lose_sea/Documents/github/Spotify_Clone/SpotifyClone/Utils/SCTheme.h)、[SCTheme.m](file:///Users/lose_sea/Documents/github/Spotify_Clone/SpotifyClone/Utils/SCTheme.m)
- **为了什么**：把色板、字号、圆角、间距集中管理，全局视觉一致、后续微调只改一处。
- **OC 考点**：布局尺寸常量在 `.h` 用 `FOUNDATION_EXPORT const CGFloat` 声明、在 `.m` 唯一定义，避免多文件导入产生 `duplicate symbol` 链接冲突。

### 3. 线程安全全局浮层 `SCToast`
- **参考文件**：[SCToast.m](file:///Users/lose_sea/Documents/github/Spotify_Clone/SpotifyClone/Utils/SCToast.m)
- **必掌握 3 个实战点**：
  1. 操作 UIKit 前检查 `[NSThread isMainThread]`，子线程自动 `dispatch_async(dispatch_get_main_queue(), ...)` 切回主线程；
  2. iOS 15+ 不再用已废弃的 `UIApplication.sharedApplication.keyWindow`，改遍历 `connectedScenes` 找前台激活的 `UIWindowScene` 下的 `isKeyWindow`；
  3. 固定 `tag` 在弹新提示前先移除旧提示，防止连点重叠；延迟淡出块里弱引用 `toastView`。

### 4. Masonry 与 Core Animation 黄金法则（登录欢迎页实战）
- **参考文件**：[SCLoginWelcomeViewController.m](file:///Users/lose_sea/Documents/github/Spotify_Clone/SpotifyClone/Controllers/Login/SCLoginWelcomeViewController.m)
- **必掌握 3 个实战点**：
  1. **Masonry 约束只在 `viewDidLoad`（或 `initWithFrame:`）创建一次**，且对齐 `safeAreaLayoutGuide`（注意 Masonry 1.1.0 提供的是 `mas_safeAreaLayoutGuideLeft/Right/Top/Bottom` 与 `mas_safeAreaLayoutGuide`，没有 `Leading/Trailing`）；
  2. **`CAGradientLayer` / `CAShapeLayer` 等 `CALayer` 不支持 Auto Layout**，必须在 `viewDidLayoutSubviews`（或自定义 View 的 `layoutSubviews`）里同步设置 `layer.frame = targetView.bounds`；
  3. **自底向上锚定安全区**：按钮区从 `mas_safeAreaLayoutGuideBottom` 向上串联排布，天然适配从小屏到 Pro Max 的全部机型，不遮挡 Home Indicator。

---

## 六、新建 iOS 纯代码项目快速自检表

- [ ] 先建 `.gitignore`（含 `Pods/`、`xcuserdata/`、`DerivedData/`、`Secrets.xcconfig`）
- [ ] Minimum Deployments 调至目标版本（如 `iOS 15.0`），与 `Podfile` 保持一致
- [ ] 移除 `Main.storyboard` 三处引用，保留 `LaunchScreen.storyboard`
- [ ] 配置最小 ATS（`NSAllowsLocalNetworking = YES`），必要时锁定 `UIUserInterfaceStyle`
- [ ] `User Script Sandboxing = No` → 写 `Podfile` → `pod install` → 改开 `.xcworkspace`
- [ ] `SceneDelegate` 纯代码建 `UIWindow` + `Coordinator` 管路由 + `Theme` 统一设计 Token
