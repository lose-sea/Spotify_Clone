//
//  SceneDelegate.m
//  SpotifyClone
//
//  纯代码启动入口：创建 UIWindow 并交由 SCAppCoordinator 统一管理根视图流转。
//

#import "SceneDelegate.h"
#import "App/SCAppCoordinator.h"

@interface SceneDelegate ()

@property (nonatomic, strong) SCAppCoordinator *appCoordinator;

@end



@implementation SceneDelegate

- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)connectionOptions {
    if (![scene isKindOfClass:[UIWindowScene class]]) {
        return;
    }

    UIWindowScene *windowScene = (UIWindowScene *)scene;
    self.window = [[UIWindow alloc] initWithWindowScene:windowScene];
    self.window.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;

    self.appCoordinator = [[SCAppCoordinator alloc] initWithWindow:self.window];
    [self.appCoordinator start];
}

@end
