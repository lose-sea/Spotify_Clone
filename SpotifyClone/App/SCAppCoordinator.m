//
//  SCAppCoordinator.m
//  SpotifyClone
//
//  全应用顶层窗口路由协调器：
//  - 启动时异步恢复 WCDB 本地用户/游客会话
//  - 衔接 SCLoginWelcomeViewController / SCEmailAuthViewController 与 SCUserManager
//  - 衔接主界面 SCDrawerContainerViewController + SCMainTabBarController + 抽屉二级跳转
//

#import "SCAppCoordinator.h"
#import "../Controllers/Login/SCLoginWelcomeViewController.h"
#import "../Controllers/Login/SCEmailAuthViewController.h"
#import "../Controllers/Drawer/SCDrawerContainerViewController.h"
#import "../Controllers/Drawer/SCSideDrawerViewController.h"
#import "../Controllers/Main/SCMainTabBarController.h"
#import "../Controllers/Download/SCDownloadViewController.h"
#import "../Controllers/Settings/SCSecondaryPages.h"
#import "../Managers/SCUserManager.h"
#import "../Managers/SCLibraryManager.h"
#import "../Managers/SCMusicPlayerManager.h"
#import "../Database/SCDatabaseManager.h"
#import "../Utils/SCTheme.h"
#import "../Utils/SCToast.h"

@interface SCAppCoordinator ()

@property (nonatomic, strong) UIWindow *window;

@end

@implementation SCAppCoordinator

- (instancetype)initWithWindow:(UIWindow *)window {
    self = [super init];
    if (self) {
        _window = window;
    }
    return self;
}

- (void)start {
    [[SCDatabaseManager sharedManager] setupDatabase];

    // 先展示暗色占位防闪烁，随后异步恢复 WCDB 本地登录会话
    UIViewController *launchHolder = [[UIViewController alloc] init];
    launchHolder.view.backgroundColor = [SCTheme backgroundColor];
    self.window.rootViewController = launchHolder;
    [self.window makeKeyAndVisible];

    __weak typeof(self) weakSelf = self;
    [[SCUserManager sharedManager] restoreSessionWithCompletion:^(BOOL loggedIn) {
        if (loggedIn) {
            [[SCLibraryManager sharedManager] reloadForCurrentUser];
            [weakSelf showMainInterfaceAnimated:NO];
        } else {
            [weakSelf showLoginFlowAnimated:NO];
        }
    }];
}

- (void)showLoginFlowAnimated:(BOOL)animated {
    SCLoginWelcomeViewController *welcomeVC = [[SCLoginWelcomeViewController alloc] init];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:welcomeVC];
    nav.navigationBarHidden = YES;

    __weak typeof(self) weakSelf = self;
    __weak UINavigationController *weakNav = nav;

    void (^pushEmailAuth)(SCEmailAuthMode) = ^(SCEmailAuthMode mode) {
        SCEmailAuthViewController *authVC = [[SCEmailAuthViewController alloc] initWithMode:mode];
        authVC.onAuthSubmit = ^(NSString *email, NSString *password, SCEmailAuthMode submitMode) {
            if (submitMode == SCEmailAuthModeRegister) {
                [[SCUserManager sharedManager] registerWithEmail:email password:password completion:^(SCUserModel * _Nullable user, NSString * _Nullable errorMessage) {
                    if (errorMessage || !user) {
                        [SCToast showMessage:errorMessage ?: @"注册失败"];
                        return;
                    }
                    [[SCLibraryManager sharedManager] reloadForCurrentUser];
                    [weakSelf showMainInterfaceAnimated:YES];
                    [SCToast showMessage:[NSString stringWithFormat:@"注册成功，欢迎 %@", user.nickname]];
                }];
            } else {
                [[SCUserManager sharedManager] loginWithEmail:email password:password completion:^(SCUserModel * _Nullable user, NSString * _Nullable errorMessage) {
                    if (errorMessage || !user) {
                        [SCToast showMessage:errorMessage ?: @"登录失败"];
                        return;
                    }
                    [[SCLibraryManager sharedManager] reloadForCurrentUser];
                    [weakSelf showMainInterfaceAnimated:YES];
                    [SCToast showMessage:[NSString stringWithFormat:@"欢迎回来，%@", user.nickname]];
                }];
            }
        };
        [weakNav pushViewController:authVC animated:YES];
    };

    welcomeVC.onEmailLoginTap = ^{ pushEmailAuth(SCEmailAuthModeLogin); };
    welcomeVC.onRegisterTap = ^{ pushEmailAuth(SCEmailAuthModeRegister); };
    welcomeVC.onGuestContinueTap = ^{
        [[SCUserManager sharedManager] loginAsGuestWithCompletion:^(SCUserModel *user) {
            [[SCLibraryManager sharedManager] reloadForCurrentUser];
            [weakSelf showMainInterfaceAnimated:YES];
            [SCToast showMessage:@"已以游客身份进入（本地数据将自动保留）"];
        }];
    };

    [self switchRootViewController:nav animated:animated];
}

- (void)showMainInterfaceAnimated:(BOOL)animated {
    SCMainTabBarController *tabVC = [[SCMainTabBarController alloc] init];
    SCSideDrawerViewController *drawerVC = [[SCSideDrawerViewController alloc] init];
    SCDrawerContainerViewController *containerVC = [[SCDrawerContainerViewController alloc] initWithMainViewController:tabVC
                                                                                                  drawerViewController:drawerVC];

    __weak typeof(self) weakSelf = self;
    __weak SCDrawerContainerViewController *weakContainer = containerVC;
    __weak SCMainTabBarController *weakTab = tabVC;

    tabVC.onRequestOpenDrawer = ^{
        [weakContainer openDrawerAnimated:YES];
    };

    dispatch_block_t performLogout = ^{
        [[SCMusicPlayerManager sharedManager] pause];
        [[SCUserManager sharedManager] logout];
        [weakSelf showLoginFlowAnimated:YES];
        [SCToast showMessage:@"已退出登录"];
    };

    drawerVC.onMenuAction = ^(SCDrawerMenuAction action) {
        [weakContainer closeDrawerAnimated:YES];
        switch (action) {
            case SCDrawerMenuActionProfile:
                [weakTab pushViewControllerInActiveTab:[[SCProfileViewController alloc] init]];
                break;
            case SCDrawerMenuActionRecentPlays:
                [weakTab pushViewControllerInActiveTab:[[SCRecentPlayViewController alloc] init]];
                break;
            case SCDrawerMenuActionDownloads:
                [weakTab pushViewControllerInActiveTab:[[SCDownloadViewController alloc] init]];
                break;
            case SCDrawerMenuActionSettings: {
                SCSettingsViewController *settingsVC = [[SCSettingsViewController alloc] init];
                settingsVC.onLogoutTap = performLogout;
                [weakTab pushViewControllerInActiveTab:settingsVC];
                break;
            }
            case SCDrawerMenuActionLogout:
                performLogout();
                break;
        }
    };

    [self switchRootViewController:containerVC animated:animated];
}

#pragma mark - Private

- (void)switchRootViewController:(UIViewController *)rootViewController animated:(BOOL)animated {
    if (!animated) {
        self.window.rootViewController = rootViewController;
        return;
    }
    [UIView transitionWithView:self.window
                      duration:0.25
                       options:UIViewAnimationOptionTransitionCrossDissolve
                    animations:^{
                        self.window.rootViewController = rootViewController;
                    }
                    completion:nil];
}

@end
