//
//  SCDrawerContainerViewController.h
//  SpotifyClone
//
//  【架构定位】MVC - Container Controller 层（已登录主界面顶层抽屉容器）
//  【核心功能】包裹左侧 SCSideDrawerViewController + 右侧 SCMainTabBarController：
//  - 规范管理父子控制器生命周期（addChildViewController / didMoveToParentViewController）
//  - 支持点击左上角头像打开、点击半透明遮罩关闭、以及左缘 28pt 滑动 / 拖动手势交互与边界控制
//  【调用关系】由 SCAppCoordinator 在登录/游客激活后作为 Window 根控制器装配；
//  内部通过 mainViewController 与 drawerViewController 协调主界面与侧边菜单联动。
//

#import <UIKit/UIKit.h>
#import "SCSideDrawerViewController.h"

NS_ASSUME_NONNULL_BEGIN

@interface SCDrawerContainerViewController : UIViewController

/// 右侧底层主内容控制器（实际为 SCMainTabBarController）
@property (nonatomic, strong, readonly) UIViewController *mainViewController;
/// 左侧滑出抽屉控制器
@property (nonatomic, strong, readonly) SCSideDrawerViewController *drawerViewController;
/// 当前抽屉是否处于完全展开（或目标展开）状态
@property (nonatomic, assign, readonly) BOOL isDrawerOpen;

/// 指定初始化方法：注入主界面控制器与侧边抽屉控制器
- (instancetype)initWithMainViewController:(UIViewController *)mainVC
                      drawerViewController:(SCSideDrawerViewController *)drawerVC NS_DESIGNATED_INITIALIZER;
/// 禁用未注入子控制器的默认初始化方法
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;
- (instancetype)initWithNibName:(nullable NSString *)nibNameOrNil bundle:(nullable NSBundle *)nibBundleOrNil NS_UNAVAILABLE;

/// 展开左侧抽屉并刷新用户信息，可选阻尼弹簧动画
- (void)openDrawerAnimated:(BOOL)animated;
/// 收起左侧抽屉并渐隐半透明遮罩层
- (void)closeDrawerAnimated:(BOOL)animated;
/// 切换抽屉当前开合状态
- (void)toggleDrawer;

@end

NS_ASSUME_NONNULL_END
