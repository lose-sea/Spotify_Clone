# SpotifyClone 分阶段学习自检问题与解答（Question）

> 本文件按 `Docs/DETAILED_STUDY_GUIDE.md` 的学习阶段持续累积：每学完一个阶段，将核心原理自检题、易错点与本阶段讨论过的问题统一沉淀到这里，方便复盘与面试准备。

---

## 第 1 ~ 2 阶段：工程配置、启动链路与顶层路由（`Podfile` / `SceneDelegate` / `SCAppCoordinator`）

### Q1. 为什么登录成功后不是由 `SCLoginWelcomeViewController` 直接 `present` 主界面，而是回调给 `SCAppCoordinator` 替换 `window.rootViewController`？
**答案**：主要有 3 个核心原因：
1. **彻底释放内存（防控制器堆叠）**：如果用 `present`，登录页会一直压在主界面底下永远不被销毁；如果用户多次“登录 → 退出 → 再登录”，页面会越叠越厚造成严重的内存泄漏。直接替换 `window.rootViewController` 时，旧的登录页导航栈失去唯一强引用，ARC 会自动将其完整回收。
2. **解耦职责（Coordinator 模式）**：登录页只负责“完成表单校验和认证”，不应该知道自己登录成功后要组装哪 5 个 Tab、要不要包抽屉容器。通过 `onAuthSuccess` Block 回调给顶层总管 `SCAppCoordinator`，页面间完全零耦合。
3. **统一管理根视图转场与状态栏/手势**：主界面成为真正的根控制器后，侧边抽屉手势、系统状态栏样式、模态弹出完整播放器（`SCFullPlayerViewController`）都不会受到底层残留登录页的干扰。

---

### Q2. 如果 `SceneDelegate` 里不声明 `self.appCoordinator` 属性，只写成局部变量会发生什么？
**答案**：**页面虽然能打开第一屏，但后续所有登录成功、游客进入、退出登录等顶层切换都会全部静默失效。**
- 原因：局部变量在 `scene:willConnectToSession:options:` 方法执行结束那一瞬间就会被 ARC 立刻销毁释放。
- 而 `SCAppCoordinator` 内部传给登录页、抽屉页、Tab 栏的回调 Block 里全都使用了 `__weak typeof(self) weakSelf`。对象一旦提前释放，`weakSelf` 自动变成 `nil`，后续触发回调时向 `nil` 发消息什么都不会发生。

---

### Q3. `SceneDelegate.m` 中为什么在强转 `UIWindowScene` 前要加 `if (![scene isKindOfClass:[UIWindowScene class]]) return;`？
**答案**：
1. **防止向下转型运行时崩溃**：方法签名给的参数是父类 `UIScene *`，而 `[[UIWindow alloc] initWithWindowScene:]` 需要子类 `UIWindowScene *`。Objective-C 的 C 风格强转 `(UIWindowScene *)scene` 在运行时**不做任何类型检查**，如果传进来的不是 `UIWindowScene`（例如 CarPlay 的 `CPTemplateApplicationScene` 或异常 `nil`），调用子类专属方法会直接 Crash（`unrecognized selector sent to instance`）。
2. **工程防御规范**：在 OC 中凡是出现“父类强转子类”，前面一律配 `isKindOfClass:` 校验，是标准的防御式编程习惯（对应 Swift 的 `guard let windowScene = scene as? UIWindowScene else { return }`）。

---

### Q4. `SCAppCoordinator.h` 里为什么要同时用 `NS_UNAVAILABLE` 禁用 `init` 和 `new`？为什么不能只写在 `.m` 里？
**答案**：
1. **为什么封死无参构造**：`SCAppCoordinator` 必须依赖外部注入的 `UIWindow` 才能工作。加上 `NS_UNAVAILABLE` 后，谁写 `[[SCAppCoordinator alloc] init]` 或 `[SCAppCoordinator new]`，编译器在**编译期**就直接划红线报错，强制调用唯一正门 `initWithWindow:`（`NS_DESIGNATED_INITIALIZER`）。
2. **为什么必须同时禁 `init` 和 `new`**：两者都是从父类 `NSObject` 继承来的独立入口（`+new` 等价于 `alloc + init`），只禁一个还能从另一个绕过去。
3. **为什么必须写在 `.h` 而不能只写在 `.m`**：因为 `init` 和 `new` 是父类 `NSObject.h` 早就公开声明的，藏不住；外部调用方（如 `SceneDelegate.m`）编译时只 `#import "SCAppCoordinator.h"`，根本看不到 `.m`，所以必须在 `.h` 这张“对外合同”上显式贴出禁用标记。

---

### Q5. `initWithWindow:` 里为什么写 `_window = window;` 而不是 `self.window = window;`？
**答案**：这是 Objective-C 的经典规范——**在 `init` 和 `dealloc` 方法里直接操作底层成员变量（`_window`），不要走 setter 方法（`self.window`）**。因为此时对象还没完全初始化完毕，走 setter 可能会意外触发 KVO 监听，或者在子类重写 setter 时访问到尚未初始化的其他属性，引发隐蔽 Bug。

---

### Q6. `SCAppCoordinator.m` 的 `start` 方法里，为什么要先挂一个空的深色 `launchHolder` 并立刻 `makeKeyAndVisible`，再去查登录态？
**答案**：因为 `[[SCUserManager sharedManager] restoreSessionWithCompletion:]` 是**异步查询 WCDB 数据库**的。如果等数据库查完再设置 `rootViewController` 并显示窗口，冷启动瞬间可能会闪黑屏或白屏；先挂一个 `#121212` 深色占位页顶住并立刻点亮窗口，就能让启动画面无缝过渡到首页或登录页。

---

### Q7. `showMainInterfaceAnimated:` 里为什么要同时声明 `weakSelf`、`weakContainer`、`weakTab` 三个弱引用？如果漏掉 `weakContainer` 会发生什么？
**答案**：如果漏掉 `weakContainer`，退出登录时**整个主界面（抽屉 + 5 个 Tab + 所有子页面）都会内存泄漏、永远释放不掉**。
- 强引用死环链条：`containerVC` 强持有 `tabVC` 和 `drawerVC` → `tabVC.onRequestOpenDrawer` 和 `drawerVC.onMenuAction`（`copy` 属性）强持有 Block → 如果 Block 内部直接强捕获 `containerVC`，就形成了 `containerVC → tabVC → Block → containerVC` 的闭环。
- 加上 `weakContainer` 和 `weakTab` 后打破强引用环，退出登录替换 `window.rootViewController` 时整套主界面就能被 ARC 安全释放。

---

### Q8. `dispatch_block_t` 是什么？`switch` 的 `case SCDrawerMenuActionSettings:` 为什么要额外加一对花括号 `{ }`？
**答案**：
- **`dispatch_block_t`**：苹果 GCD 头文件里定义好的类型别名，等价于无参无返回的 Block：`typedef void (^dispatch_block_t)(void);`。用它替代手写 `void (^)(void)` 更清爽可读，本项目大量用于点击回调与局部动作复用（如 `performLogout`）。
- **`case` 里的花括号 `{ }`**：C / Objective-C 的语法规定，在 `switch` 的某个 `case` 分支内部如果要**声明新的局部变量**（这里是 `SCSettingsViewController *settingsVC`），必须用 `{ }` 限定变量作用域，否则编译器报错。

---

### Q9. 什么是 Storyboard？为什么本项目不用 Storyboard，却保留了 `LaunchScreen.storyboard`？
**答案**：
- Storyboard 是 Xcode 的可视化拖控件/拉线跳转设计文件（底层是 XML）。中大型工程普遍采用**纯代码 + Masonry**，因为 Storyboard 在多人协作时极易产生难以合并的 Git XML 冲突，且复杂动态布局（如 `CompositionalLayout`、抽屉手势约束）和组件复用都不如纯代码直观可控。
- 保留 `LaunchScreen.storyboard` 是因为冷启动最初零点几秒还没开始执行业务代码，苹果要求用静态启动配置顶住防白屏，用它放纯色底和 Logo 最标准省事。

---

### Q10. 如果后续给项目搭后端，是不是就没有必要用 WCDB 了？
**答案**：**不是替代关系，而是互补关系**。
- **迁到后端**：`sc_users`（账号与密码鉴权必须完全交后端，本地改用 Keychain 存 Token）、以及需要跨设备同步的收藏/自建歌单/播放历史（以后端作为唯一权威数据源）。
- **留在 WCDB**：
  1. 离线下载（`sc_downloads` 与本地沙盒相对路径 `Downloads/<songId>.mp3`、多账号引用计数）天然只属于本机，后端管不到；
  2. 本地缓存镜像（先读 WCDB 秒开界面，再后台拉后端接口更新），保证弱网/断网可用；
  3. 游客模式与本地高频搜索历史。
- 且因为本项目 Controller 全通过 `Managers` 隔离了数据库，以后接后端基本不用大改页面代码，只需升级 `SCUserManager` 和 `SCLibraryManager` 内部实现即可。

---

## 后续阶段待整理（每学完一阶段持续追加）

- **第 3 阶段（Utils 工具层）**：`SCTheme` / `SCURLHelper` / `SCToast` / `SCPasswordHasher`（待学习后补充）
- **第 4 阶段（Models 数据模型层）**：`YYModel` 映射、复合主键、LRC 正则与二分查找（待学习后补充）
- **第 5 阶段（Services 网络层）**：`AFNetworking`、301 匿名兜底、`dispatch_group` 并发、搜索取消防竞态（待学习后补充）
- **第 6 阶段（Database 持久化层）**：`WCDB.objc` `.mm` 隔离、串行队列线程安全（待学习后补充）
- **第 7 阶段（Managers 业务与音频中枢）**：`AVPlayer` KVO/时间观察者、`loadToken`、`NSURLSessionDownloadTask` 断点续传（待学习后补充）
- **第 8 ~ 9 阶段（Views 与 Controllers）**：Masonry 纪律、抽屉 28pt 手势冲突、`CompositionalLayout`、搜索防抖三态机（待学习后补充）
