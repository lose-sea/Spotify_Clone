//
//  SCAppCoordinator.h
//  SpotifyClone
//
//  【架构定位】App 顶层路由协调器（Coordinator 模式）。
//  负责管理应用顶层窗口（UIWindow）的根视图切换：
//  在「登录/注册流程」与「主界面（抽屉 + 5 Tab 栏）」之间解耦切换，
//  避免在 SceneDelegate 或各个业务 Controller 中散落 rootViewController 切换逻辑。
//  【调用方】SceneDelegate 创建并触发 start。
//  【被调用方】SCDatabaseManager、SCUserManager、SCLibraryManager、SCMusicPlayerManager 及各顶层页面。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface SCAppCoordinator : NSObject

// NS_UNAVAILABLE 是苹果系统头文件里提供的一个编译器宏（底层展开就是 __attribute__ (unavailable))），贴在方法声明后面，意思非常简单：“禁止调用这个方法，谁写就直接编译报错”。
// 配合下方的 NS_DESIGNATED_INITIALIZER 强制外部必须通过 initWithWindow: 传入依赖窗口，防止构造出 window 为 nil 的无效协调器
- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;

/// 指定初始化方法：注入由 SceneDelegate 创建的主窗口
- (instancetype)initWithWindow:(UIWindow *)window NS_DESIGNATED_INITIALIZER;    // 指定初始化器宏

/// 应用启动入口：初始化数据库并异步恢复本地会话，根据当前登录态决定展示登录流或主界面
- (void)start;

/// 切换到登录欢迎流（未登录或退出登录时调用）
/// @param animated 是否以淡入淡出过渡动画切换根控制器
- (void)showLoginFlowAnimated:(BOOL)animated;

/// 切换到主界面 5 Tab 容器（邮箱登录、注册成功或游客进入时调用）
/// @param animated 是否以淡入淡出过渡动画切换根控制器
- (void)showMainInterfaceAnimated:(BOOL)animated;

@end

NS_ASSUME_NONNULL_END
