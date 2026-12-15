//
//  AppDelegate.m
//  SpotifyClone
//
//  Created by lose_sea on 2026/12/1.
//
//  【架构定位】应用进程级生命周期实现。
//  【核心职责】响应应用启动完成事件，并为系统提供默认的 UISceneConfiguration 以实例化 SceneDelegate。
//

#import "AppDelegate.h"

@interface AppDelegate ()

@end

@implementation AppDelegate


/// 进程启动完成回调（在首屏 Scene 连接之前执行；本工程为纯代码无 Storyboard 启动，窗口创建交由 SceneDelegate）
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    // Override point for customization after application launch.
    return YES;
}


#pragma mark - UISceneSession lifecycle


/// 当系统需要创建新的 Scene 会话时回调，返回场景配置（Info.plist 中已将 Delegate 指定为 SceneDelegate）
- (UISceneConfiguration *)application:(UIApplication *)application configurationForConnectingSceneSession:(UISceneSession *)connectingSceneSession options:(UISceneConnectionOptions *)options {
    // Called when a new scene session is being created.
    // Use this method to select a configuration to create the new scene with.
    // @"Default Configuration" 对应 Info.plist -> Application Scene Manifest 中的配置名称
    return [[UISceneConfiguration alloc] initWithName:@"Default Configuration" sessionRole:connectingSceneSession.role];
}


/// 当用户在多任务后台划掉某个 Scene 会话时回调，可在此释放与特定窗口强绑定的资源
- (void)application:(UIApplication *)application didDiscardSceneSessions:(NSSet<UISceneSession *> *)sceneSessions {
    // Called when the user discards a scene session.
    // If any sessions were discarded while the application was not running, this will be called shortly after application:didFinishLaunchingWithOptions.
    // Use this method to release any resources that were specific to the discarded scenes, as they will not return.
}


@end
