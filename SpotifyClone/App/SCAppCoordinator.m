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
#import "../Controllers/Settings/SCListeningStatsViewController.h"
#import "../Controllers/Social/SCFriendsViewController.h"
#import "../Controllers/Social/SCListenRoomViewController.h"
#import "../Managers/SCUserManager.h"
#import "../Managers/SCSocialManager.h"
#import "../Managers/SCLibraryManager.h"
#import "../Managers/SCListeningStatsManager.h"
#import "../Managers/SCMusicPlayerManager.h"
#import "../Database/SCDatabaseManager.h"
#import "../Utils/SCTheme.h"
#import "../Utils/SCToast.h"

@interface SCAppCoordinator ()

/// 持有由 SceneDelegate 注入的应用主窗口，用于统一替换 rootViewController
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

/// 启动协调流程：先建表再置入暗色占位页，最后异步恢复会话避免主线程被数据库读取阻塞
- (void)start {
    
//    打开 WCDB 数据库文件并确保所需的表结构创建/升级完成
    [[SCDatabaseManager sharedManager] setupDatabase];

    // 先展示暗色占位防闪烁，随后异步恢复 WCDB 本地登录会话
    // 原因：restoreSessionWithCompletion: 在后台队列查询数据库，若此时不给 window 设置 rootViewController 并 makeKeyAndVisible，启动瞬间会出现短暂黑屏或系统警告
    UIViewController *launchHolder = [[UIViewController alloc] init];
    launchHolder.view.backgroundColor = [SCTheme backgroundColor];
    self.window.rootViewController = launchHolder;
    [self.window makeKeyAndVisible];

    // 使用 weakSelf 防止异步回调 Block 延长 self 的生命周期（虽然 Coordinator 通常常驻，但保持统一的内存安全习惯）
    __weak typeof(self) weakSelf = self;
    [[SCUserManager sharedManager] restoreSessionWithCompletion:^(BOOL loggedIn) {
        if (loggedIn) {
            // 会话恢复后先重载当前 userId 隔离的曲库与收听统计，再切到主界面
            [[SCLibraryManager sharedManager] reloadForCurrentUser];
            [[SCListeningStatsManager sharedManager] reloadForCurrentUser];
            // 直接进入主界面
            [weakSelf showMainInterfaceAnimated:NO];
        } else {
            // 进入登录界面
            [weakSelf showLoginFlowAnimated:NO];
        }
    }];
}

/// 构建并展示登录欢迎流程（包裹在隐藏导航栏的 UINavigationController 中，便于 push 邮箱登录/注册页）
- (void)showLoginFlowAnimated:(BOOL)animated {
    SCLoginWelcomeViewController *welcomeVC = [[SCLoginWelcomeViewController alloc] init];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:welcomeVC];
    nav.navigationBarHidden = YES;

    __weak typeof(self) weakSelf = self;
    
    // 登录或注册成功回调：通过 Coordinator 统一切换到主界面，LoginVC 自身完全不需要知道主界面类的存在
    welcomeVC.onAuthSuccess = ^(SCUserModel *user, BOOL isRegister) {
        // 刷新当前用户的本地数据/曲库与收听统计
        [[SCLibraryManager sharedManager] reloadForCurrentUser];
        [[SCListeningStatsManager sharedManager] reloadForCurrentUser];
        [weakSelf showMainInterfaceAnimated:YES];
        NSString *msg = isRegister
            ? [NSString stringWithFormat:@"注册成功，欢迎 %@", user.nickname]
            : [NSString stringWithFormat:@"欢迎回来，%@", user.nickname];
        [SCToast showMessage:msg];
    };

    // 游客登录回调：使用固定 guest userId 恢复本地游客数据后进入主界面
    welcomeVC.onGuestContinueTap = ^{
        [[SCUserManager sharedManager] loginAsGuestWithCompletion:^(SCUserModel *user) {
            [[SCLibraryManager sharedManager] reloadForCurrentUser];
            [[SCListeningStatsManager sharedManager] reloadForCurrentUser];
            [weakSelf showMainInterfaceAnimated:YES];
            [SCToast showMessage:@"已以游客身份进入（本地数据将自动保留）"];
        }];
    };

    [self switchRootViewController:nav animated:animated];
}


/// 组装主界面容器（侧滑抽屉容器 + 5 Tab 主控制器 + 抽屉二级路由）并设为根控制器
- (void)showMainInterfaceAnimated:(BOOL)animated {
    SCMainTabBarController *tabVC = [[SCMainTabBarController alloc] init];
    SCSideDrawerViewController *drawerVC = [[SCSideDrawerViewController alloc] init];
    SCDrawerContainerViewController *containerVC = [[SCDrawerContainerViewController alloc] initWithMainViewController:tabVC
                                                                                                  drawerViewController:drawerVC];

    // 这里必须全部使用 __weak 弱引用：
    // 因为 containerVC 强持有 tabVC 和 drawerVC，而下面的 Block 会被 tabVC / drawerVC 强持有，
    // 若 Block 内部直接捕获强引用，就会形成「VC -> Block -> ContainerVC -> VC」的经典循环引用导致退出登录时页面无法销毁（内存泄漏）
    __weak typeof(self) weakSelf = self;
    __weak SCDrawerContainerViewController *weakContainer = containerVC;
    __weak SCMainTabBarController *weakTab = tabVC;

    tabVC.onRequestOpenDrawer = ^{
        [weakContainer openDrawerAnimated:YES];
    };

    
    // 抽屉和设置共用退出流程；点击账号行本身不弹确认或密码框。
    dispatch_block_t performLogout = ^{
        [weakSelf requestLogoutFromController:weakContainer];
    };

    dispatch_block_t openAddAccount = ^{
        [weakSelf presentAddAccountFlowFromViewController:weakContainer];
    };

    __block BOOL switchingAccount = NO;
    void (^switchAccount)(SCUserModel *) = ^(SCUserModel *account) {
        if (switchingAccount) return;
        switchingAccount = YES;
        [[SCUserManager sharedManager] switchToSavedAccount:account completion:^(BOOL ok, NSString * _Nullable errorMessage) {
            switchingAccount = NO;
            if (!weakContainer || weakSelf.window.rootViewController != weakContainer) return;
            if (!ok) {
                [SCToast showMessage:errorMessage ?: @"切换账号失败"];
                return;
            }
            [[SCMusicPlayerManager sharedManager] pause];
            [[SCLibraryManager sharedManager] reloadForCurrentUser];
            [[SCListeningStatsManager sharedManager] reloadForCurrentUser];
            [weakSelf showMainInterfaceAnimated:YES];
            NSString *name = account.nickname.length > 0 ? account.nickname : (account.isGuest ? @"游客 (Guest)" : account.userId);
            [SCToast showMessage:[NSString stringWithFormat:@"已切换账号：%@", name]];
        }];
    };

    SCSettingsViewController *(^makeSettingsVC)(void) = ^{
        SCSettingsViewController *settingsVC = [[SCSettingsViewController alloc] init];
        settingsVC.onLogoutTap = performLogout;
        settingsVC.onAddAccountTap = openAddAccount;
        settingsVC.onSwitchAccount = switchAccount;
        return settingsVC;
    };

    // 侧滑抽屉菜单点击路由：收起抽屉后，在当前激活的 Tab 导航栈中 Push 对应二级页面
    drawerVC.onMenuAction = ^(SCDrawerMenuAction action) {
        [weakContainer closeDrawerAnimated:YES];        // 无论点击哪一项,都先收起抽屉
        switch (action) {
            case SCDrawerMenuActionProfile: {   // 个人资料
                SCProfileViewController *profileVC = [[SCProfileViewController alloc] init];
                profileVC.onOpenSettingsTap = ^{
                    [weakTab pushViewControllerInActiveTab:makeSettingsVC()];
                };
                [weakTab pushViewControllerInActiveTab:profileVC];
                break;
            }
            case SCDrawerMenuActionListeningStats: // 收听统计信息
                [weakTab pushViewControllerInActiveTab:[[SCListeningStatsViewController alloc] init]];
                break;
            case SCDrawerMenuActionRecentPlays:     // 最近播放
                [weakTab pushViewControllerInActiveTab:[[SCRecentPlayViewController alloc] init]];
                break;
            case SCDrawerMenuActionDownloads:           // 下载内容
                [weakTab pushViewControllerInActiveTab:[[SCDownloadViewController alloc] init]];
                break;
            case SCDrawerMenuActionSettings:
                [weakTab pushViewControllerInActiveTab:makeSettingsVC()];
                break;
            case SCDrawerMenuActionFriends:
                if ([SCSocialManager sharedManager].isCloudSessionActive) {
                    [weakTab pushViewControllerInActiveTab:[[SCFriendsViewController alloc] init]];
                } else {
                    [SCToast showMessage:@"请先连接 Go 社交后端并使用正式/演示账号登录"];
                }
                break;
            case SCDrawerMenuActionListenRooms:
                if ([SCSocialManager sharedManager].isCloudSessionActive) {
                    [weakTab pushViewControllerInActiveTab:[[SCRoomsLobbyViewController alloc] init]];
                } else {
                    [SCToast showMessage:@"请先连接 Go 社交后端并使用正式/演示账号登录"];
                }
                break;
            case SCDrawerMenuActionLogout:
                performLogout();
                break;
        }
    };

    [self switchRootViewController:containerVC animated:animated];
}

/// 多账号时明确区分「返回登录页」和「注销会话」，避免退出后用户不知情地仍能切回。
- (void)requestLogoutFromController:(UIViewController *)presenter {
    SCUserManager *manager = [SCUserManager sharedManager];
    SCUserModel *current = manager.currentUser;
    if (!current || !presenter) return;
    __weak typeof(self) weakSelf = self;
    [manager fetchSwitchableAccountsWithCompletion:^(NSArray<SCUserModel *> *accounts) {
        if (manager.currentUser != current || weakSelf.window.rootViewController != presenter || presenter.presentedViewController) return;
        if (accounts.count < 2 || current.isGuest || [current.userId isEqualToString:SCDemoUserId]) {
            [weakSelf returnToLoginKeepingSessions:NO];
            return;
        }
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"保留快捷切换？"
                                                                       message:@"保留后，登录其他账号即可免密切回。彻底退出会从快捷列表移除当前账号，不会删除本机数据。"
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"保留快捷切换并返回登录页" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            [weakSelf returnToLoginKeepingSessions:YES];
        }]];
        [alert addAction:[UIAlertAction actionWithTitle:@"彻底退出当前账号" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *action) {
            [weakSelf returnToLoginKeepingSessions:NO];
        }]];
        [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
        [presenter presentViewController:alert animated:YES completion:nil];
    }];
}

- (void)returnToLoginKeepingSessions:(BOOL)keepSessions {
    [[SCMusicPlayerManager sharedManager] pause];
    if (keepSessions) {
        [[SCUserManager sharedManager] returnToLoginKeepingSavedSessions];
    } else {
        [[SCUserManager sharedManager] logout];
    }
    [self showLoginFlowAnimated:YES];
    [SCToast showMessage:keepSessions ? @"已保留快捷切换" : @"已退出登录"];
}

/// 从设置页全屏弹出登录/注册页以添加新账号，取消时保留当前会话
- (void)presentAddAccountFlowFromViewController:(UIViewController *)presenter {
    SCLoginWelcomeViewController *welcomeVC = [[SCLoginWelcomeViewController alloc] init];
    welcomeVC.isAddAccountMode = YES;
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:welcomeVC];
    nav.navigationBarHidden = YES;
    nav.modalPresentationStyle = UIModalPresentationFullScreen;

    __weak typeof(self) weakSelf = self;
    __weak UINavigationController *weakNav = nav;

    welcomeVC.onCancelTap = ^{
        [weakNav dismissViewControllerAnimated:YES completion:nil];
    };

    welcomeVC.onAuthSuccess = ^(SCUserModel *user, BOOL isRegister) {
        [[SCMusicPlayerManager sharedManager] pause];
        [[SCLibraryManager sharedManager] reloadForCurrentUser];
        [[SCListeningStatsManager sharedManager] reloadForCurrentUser];
        [weakSelf showMainInterfaceAnimated:YES];
        NSString *msg = isRegister
            ? [NSString stringWithFormat:@"已注册并切换为 %@", user.nickname]
            : [NSString stringWithFormat:@"已添加并切换为 %@", user.nickname];
        [SCToast showMessage:msg];
    };

    welcomeVC.onGuestContinueTap = ^{
        [[SCMusicPlayerManager sharedManager] pause];
        [[SCUserManager sharedManager] loginAsGuestWithCompletion:^(__unused SCUserModel *user) {
            [[SCLibraryManager sharedManager] reloadForCurrentUser];
            [[SCListeningStatsManager sharedManager] reloadForCurrentUser];
            [weakSelf showMainInterfaceAnimated:YES];
            [SCToast showMessage:@"已切换为游客身份"];
        }];
    };

    [presenter presentViewController:nav animated:YES completion:nil];
}



#pragma mark - Private

/// 统一切换 UIWindow 的 rootViewController（切换后旧根控制器及其子控制器树会自动释放）
- (void)switchRootViewController:(UIViewController *)rootViewController animated:(BOOL)animated {
    if (!animated) {
        // 判断是打开 APP 之后第一次进入,不用动画
        self.window.rootViewController = rootViewController;
        return;
    }
    // 使用 UIView transitionWithView 在整个窗口层级执行 0.25s CrossDissolve 交叉淡入淡出，避免直接赋值导致生硬闪切
    [UIView transitionWithView:self.window
                      duration:0.25
                       options:UIViewAnimationOptionTransitionCrossDissolve
                    animations:^{
                        self.window.rootViewController = rootViewController;
                    }
                    completion:nil];
}

@end
