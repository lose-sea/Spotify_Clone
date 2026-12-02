//
//  SCAppCoordinator.m
//  SpotifyClone
//

#import "SCAppCoordinator.h"
#import "../Controllers/Login/SCLoginWelcomeViewController.h"
#import "../Controllers/Login/SCEmailAuthViewController.h"
#import "../Utils/SCTheme.h"
#import "../Utils/SCToast.h"
#import <Masonry/Masonry.h>

#pragma mark - 主界面临时骨架占位页（步骤 3.4 ~ 3.8 逐页替换为真实 Spotify 页面）

@interface SCSkeletonPlaceholderVC : UIViewController

@property (nonatomic, copy) NSString *pageTitle;
@property (nonatomic, copy) NSString *subtitleText;
@property (nonatomic, copy, nullable) NSString *actionTitle;
@property (nonatomic, copy, nullable) dispatch_block_t actionHandler;

@end

@implementation SCSkeletonPlaceholderVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme backgroundColor];

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.text = self.pageTitle;
    titleLabel.textColor = [SCTheme textPrimaryColor];
    titleLabel.font = [SCTheme pageTitleFont];
    titleLabel.textAlignment = NSTextAlignmentCenter;
    titleLabel.numberOfLines = 0;

    UILabel *subtitleLabel = [[UILabel alloc] init];
    subtitleLabel.text = self.subtitleText;
    subtitleLabel.textColor = [SCTheme textSecondaryColor];
    subtitleLabel.font = [SCTheme subheadlineFont];
    subtitleLabel.textAlignment = NSTextAlignmentCenter;
    subtitleLabel.numberOfLines = 0;

    [self.view addSubview:titleLabel];
    [self.view addSubview:subtitleLabel];

    [titleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.centerY.equalTo(self.view.mas_safeAreaLayoutGuide).offset(-36.0);
        make.left.equalTo(self.view.mas_safeAreaLayoutGuideLeft).offset(24.0);
        make.right.equalTo(self.view.mas_safeAreaLayoutGuideRight).offset(-24.0);
    }];

    [subtitleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(titleLabel.mas_bottom).offset(12.0);
        make.left.right.equalTo(titleLabel);
    }];

    if (self.actionTitle.length > 0) {
        UIButton *actionButton = [UIButton buttonWithType:UIButtonTypeSystem];
        [actionButton setTitle:self.actionTitle forState:UIControlStateNormal];
        [actionButton setTitleColor:[SCTheme pureBlackColor] forState:UIControlStateNormal];
        actionButton.titleLabel.font = [SCTheme bodyBoldFont];
        actionButton.backgroundColor = [SCTheme brandGreenColor];
        actionButton.layer.cornerRadius = 24.0;
        [actionButton addTarget:self action:@selector(handleActionTapped) forControlEvents:UIControlEventTouchUpInside];

        [self.view addSubview:actionButton];
        [actionButton mas_makeConstraints:^(MASConstraintMaker *make) {
            make.top.equalTo(subtitleLabel.mas_bottom).offset(28.0);
            make.centerX.equalTo(self.view);
            make.height.mas_equalTo(48.0);
            make.width.mas_greaterThanOrEqualTo(220.0);
        }];
    }
}

- (void)handleActionTapped {
    if (self.actionHandler) {
        self.actionHandler();
    }
}

@end

#pragma mark - SCAppCoordinator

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
    [self showLoginFlowAnimated:NO];
    [self.window makeKeyAndVisible];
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
            __strong typeof(weakSelf) strongSelf = weakSelf;
            // 第 3 阶段为 UI 壳演示：自动取邮箱前缀作昵称并进入主界面；第 5 阶段将接入 WCDB 加盐哈希校验
            NSString *nickname = [[email componentsSeparatedByString:@"@"] firstObject] ?: email;
            [strongSelf showMainInterfaceAnimated:YES];
            NSString *tip = (submitMode == SCEmailAuthModeRegister)
                ? [NSString stringWithFormat:@"注册成功，欢迎 %@（Mock 壳）", nickname]
                : [NSString stringWithFormat:@"登录成功，欢迎回来 %@（Mock 壳）", nickname];
            [SCToast showMessage:tip];
        };
        [weakNav pushViewController:authVC animated:YES];
    };

    welcomeVC.onEmailLoginTap = ^{
        pushEmailAuth(SCEmailAuthModeLogin);
    };
    welcomeVC.onRegisterTap = ^{
        pushEmailAuth(SCEmailAuthModeRegister);
    };
    welcomeVC.onGuestContinueTap = ^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        [strongSelf showMainInterfaceAnimated:YES];
        [SCToast showMessage:@"已以游客身份进入 SpotifyClone"];
    };

    [self switchRootViewController:nav animated:animated];
}

- (void)showMainInterfaceAnimated:(BOOL)animated {
    UITabBarController *tabBarController = [[UITabBarController alloc] init];
    [self configureDarkTabBarAppearance:tabBarController.tabBar];

    __weak typeof(self) weakSelf = self;
    NSArray<NSDictionary *> *tabConfigs = @[
        @{@"title": @"主页",    @"icon": @"house",            @"selectedIcon": @"house.fill"},
        @{@"title": @"搜索",    @"icon": @"magnifyingglass",  @"selectedIcon": @"magnifyingglass"},
        @{@"title": @"音乐库",  @"icon": @"books.vertical",   @"selectedIcon": @"books.vertical.fill"},
        @{@"title": @"Premium", @"icon": @"waveform.circle",  @"selectedIcon": @"waveform.circle.fill"},
        @{@"title": @"创建",    @"icon": @"plus",             @"selectedIcon": @"plus"}
    ];

    NSMutableArray<UIViewController *> *viewControllers = [NSMutableArray arrayWithCapacity:tabConfigs.count];
    for (NSDictionary *config in tabConfigs) {
        SCSkeletonPlaceholderVC *vc = [[SCSkeletonPlaceholderVC alloc] init];
        vc.pageTitle = config[@"title"];
        vc.subtitleText = @"主界面骨架（步骤 3.4 ~ 3.8 逐页还原）";
        if ([config[@"title"] isEqualToString:@"主页"]) {
            vc.actionTitle = @"退出返回登录欢迎页";
            vc.actionHandler = ^{
                __strong typeof(weakSelf) strongSelf = weakSelf;
                [strongSelf showLoginFlowAnimated:YES];
            };
        }

        UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
        nav.navigationBarHidden = YES;
        nav.tabBarItem = [[UITabBarItem alloc] initWithTitle:config[@"title"]
                                                       image:[UIImage systemImageNamed:config[@"icon"]]
                                               selectedImage:[UIImage systemImageNamed:config[@"selectedIcon"]]];
        [viewControllers addObject:nav];
    }

    tabBarController.viewControllers = viewControllers;
    [self switchRootViewController:tabBarController animated:animated];
}

#pragma mark - Private

- (void)configureDarkTabBarAppearance:(UITabBar *)tabBar {
    UITabBarAppearance *appearance = [[UITabBarAppearance alloc] init];
    [appearance configureWithOpaqueBackground];
    appearance.backgroundColor = [SCTheme colorWithHex:0x0C0C0C alpha:0.96];

    UIColor *normalColor = [SCTheme textSecondaryColor];
    UIColor *selectedColor = [SCTheme textPrimaryColor];
    appearance.stackedLayoutAppearance.normal.iconColor = normalColor;
    appearance.stackedLayoutAppearance.normal.titleTextAttributes = @{NSForegroundColorAttributeName: normalColor};
    appearance.stackedLayoutAppearance.selected.iconColor = selectedColor;
    appearance.stackedLayoutAppearance.selected.titleTextAttributes = @{NSForegroundColorAttributeName: selectedColor};

    tabBar.standardAppearance = appearance;
    tabBar.scrollEdgeAppearance = appearance;
    tabBar.tintColor = selectedColor;
}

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
