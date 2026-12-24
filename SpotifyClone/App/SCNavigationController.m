//
//  SCNavigationController.m
//  SpotifyClone
//
//  【架构定位】MVC - Navigation Controller 基类实现
//  【核心技术点】
//  1. 隐藏 navigationBar 后系统会自动禁用 interactivePopGestureRecognizer，需接管其 delegate 恢复边缘侧滑返回；
//  2. 在 gestureRecognizerShouldBegin: 中校验 viewControllers.count > 1、非转场中（!isTransitioning && transitionCoordinator == nil），
//     避免根视图触发侧滑卡死或动画并发竞态；
//  3. 通过 shouldBeRequiredToFailByGestureRecognizer: 让边缘返回优先于页面内部横向滚动视图。
//

#import "SCNavigationController.h"
#import "../Utils/SCTheme.h"

@interface SCNavigationController () <UIGestureRecognizerDelegate, UINavigationControllerDelegate>

@property (nonatomic, assign) BOOL isTransitioning;

@end

@implementation SCNavigationController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationBarHidden = YES;
    self.view.backgroundColor = [SCTheme backgroundColor];
    self.delegate = self;
    // 隐藏导航栏后系统会禁用侧滑返回，这里接管 delegate 恢复它
    self.interactivePopGestureRecognizer.delegate = self;
}

- (void)pushViewController:(UIViewController *)viewController animated:(BOOL)animated {
    if (animated && self.viewControllers.count > 0) {
        self.isTransitioning = YES;
    }
    [super pushViewController:viewController animated:animated];
}

#pragma mark - UINavigationControllerDelegate

- (void)navigationController:(UINavigationController *)navigationController
      willShowViewController:(UIViewController *)viewController
                    animated:(BOOL)animated {
    if (self.onTopViewControllerChange) {
        self.onTopViewControllerChange(viewController);
    }
}

- (void)navigationController:(UINavigationController *)navigationController
       didShowViewController:(UIViewController *)viewController
                    animated:(BOOL)animated {
    self.isTransitioning = NO;
    if (self.onTopViewControllerChange) {
        self.onTopViewControllerChange(viewController);
    }
}

#pragma mark - UIGestureRecognizerDelegate

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer {
    if (gestureRecognizer == self.interactivePopGestureRecognizer) {
        return self.viewControllers.count > 1 && !self.isTransitioning && self.transitionCoordinator == nil;
    }
    return YES;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)otherGestureRecognizer {
    if (gestureRecognizer == self.interactivePopGestureRecognizer) {
        return YES;
    }
    return NO;
}

- (UIViewController *)childViewControllerForStatusBarStyle {
    return self.topViewController;
}

@end
