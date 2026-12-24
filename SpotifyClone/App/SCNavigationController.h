//
//  SCNavigationController.h
//  SpotifyClone
//
//  【架构定位】MVC - Navigation Controller 基类（隐藏系统原生导航栏场景下的侧滑返回修复）
//  【核心职责】
//  1. 统一隐藏原生导航栏并配置深色背景与状态栏转发；
//  2. 接管系统 interactivePopGestureRecognizer.delegate，恢复隐藏导航栏后的边缘侧滑返回手势；
//  3. 通过栈深度与转场状态守卫，防止根控制器误触发侧滑或快速连续 push/pop 导致的导航栈卡死。
//  【调用关系】由 SCMainTabBarController 的 wrapNav: 方法创建并包装各主 Tab 子控制器。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface SCNavigationController : UINavigationController

/// 导航栈顶控制器即将或已经切换时回调（供 SCMainTabBarController 同步底部悬浮组件显隐）
@property (nonatomic, copy, nullable) void (^onTopViewControllerChange)(UIViewController * _Nullable topVC);

@end

NS_ASSUME_NONNULL_END
