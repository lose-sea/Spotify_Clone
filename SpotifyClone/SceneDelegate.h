//
//  SceneDelegate.h
//  SpotifyClone
//
//  Created by lose_sea on 2026/12/1.
//
//  【架构定位】UIWindowScene 生命周期代理（iOS 13+ 窗口级入口）。
//  【核心职责】持有应用主窗口 UIWindow，并在场景连接时初始化 SCAppCoordinator 接管根视图路由。
//

#import <UIKit/UIKit.h>

@interface SceneDelegate : UIResponder <UIWindowSceneDelegate>

/// 当前场景对应的主窗口，必须由 SceneDelegate 强持有以防方法返回后窗口被立即释放
@property (strong, nonatomic) UIWindow * window;

@end

