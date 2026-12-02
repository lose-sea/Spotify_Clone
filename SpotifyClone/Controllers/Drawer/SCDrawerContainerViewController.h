//
//  SCDrawerContainerViewController.h
//  SpotifyClone
//
//  主界面顶层抽屉容器（包裹左侧 SCSideDrawerViewController + 右侧 SCMainTabBarController）：
//  支持点击左上角头像打开、点击半透明遮罩关闭、以及左缘滑动 / 拖动手势交互与边界控制。
//

#import <UIKit/UIKit.h>
#import "SCSideDrawerViewController.h"

NS_ASSUME_NONNULL_BEGIN

@interface SCDrawerContainerViewController : UIViewController

@property (nonatomic, strong, readonly) UIViewController *mainViewController;
@property (nonatomic, strong, readonly) SCSideDrawerViewController *drawerViewController;
@property (nonatomic, assign, readonly) BOOL isDrawerOpen;

- (instancetype)initWithMainViewController:(UIViewController *)mainVC
                      drawerViewController:(SCSideDrawerViewController *)drawerVC NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;
- (instancetype)initWithNibName:(nullable NSString *)nibNameOrNil bundle:(nullable NSBundle *)nibBundleOrNil NS_UNAVAILABLE;

- (void)openDrawerAnimated:(BOOL)animated;
- (void)closeDrawerAnimated:(BOOL)animated;
- (void)toggleDrawer;

@end

NS_ASSUME_NONNULL_END
