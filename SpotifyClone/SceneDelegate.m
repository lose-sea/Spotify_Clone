//
//  SceneDelegate.m
//  SpotifyClone
//
//  纯代码启动入口：创建 UIWindow 并交由 SCAppCoordinator 统一管理根视图流转。
//  【调用关系】系统创建 Scene -> scene:willConnectToSession: -> 创建 UIWindow -> 启动 SCAppCoordinator。
//

#import "SceneDelegate.h"
#import "App/SCAppCoordinator.h"

@interface SceneDelegate ()

/// 强持有顶层路由协调器，保证其生命周期与当前 UIWindowScene 一致，内部通过 Block 回调处理登录/主界面切换
@property (nonatomic, strong) SCAppCoordinator *appCoordinator;

@end



@implementation SceneDelegate

/// 场景即将连接至会话时触发（纯代码工程在此手动绑定 UIWindowScene 并构建初始界面）
- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)connectionOptions {
    // 防御性类型检查：确认传入的 scene 是可用于显示界面的 UIWindowScene（而非 CarPlay 等其他场景）
    if (![scene isKindOfClass:[UIWindowScene class]]) {
        return;
    }

    UIWindowScene *windowScene = (UIWindowScene *)scene;
    // 注意：iOS 13+ 必须使用 initWithWindowScene: 创建窗口，不能再使用无参数的 initWithFrame:，否则窗口无法关联到当前屏幕场景
    self.window = [[UIWindow alloc] initWithWindowScene:windowScene];
    // 全应用强制锁定深色模式，即使系统处于浅色外观也能保证 Spotify 原生暗色视觉与系统控件（键盘、弹窗、状态栏）一致
    self.window.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;

    // Coordinator 模式解耦：SceneDelegate 只负责提供 window，所有登录检查与首页/登录页切换全部委托给 SCAppCoordinator
    self.appCoordinator = [[SCAppCoordinator alloc] initWithWindow:self.window];
    [self.appCoordinator start];
}

@end
