//
//  AppDelegate.h
//  SpotifyClone
//
//  Created by lose_sea on 2026/12/1.
//
//  【架构定位】进程级应用代理（UIApplicationDelegate）。
//  【核心职责】负责进程启动初始化与 UISceneSession 多窗口场景配置；
//  在 iOS 13+ 多 Scene 架构下，UIWindow 的创建与界面路由已剥离至 SceneDelegate 与 SCAppCoordinator。
//

#import <UIKit/UIKit.h>

@interface AppDelegate : UIResponder <UIApplicationDelegate>


@end

