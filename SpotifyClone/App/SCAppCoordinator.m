//
//  SCAppCoordinator.m
//  SpotifyClone
//

#import "SCAppCoordinator.h"
#import <Masonry/Masonry.h>

#pragma mark - 阶段 2 临时导航骨架占位页（第 3 阶段将替换为真实业务 Controller）

@interface SCSkeletonPlaceholderVC : UIViewController

@property (nonatomic, copy) NSString *pageTitle;
@property (nonatomic, copy) NSString *subtitleText;
@property (nonatomic, copy, nullable) NSString *actionTitle;
@property (nonatomic, copy, nullable) dispatch_block_t actionHandler;

@end

@implementation SCSkeletonPlaceholderVC

- (void)viewDidLoad {
    [super viewDidLoad];
    // 临时使用 UI_SPEC 定义的 Spotify 深色背景 #121212（步骤 3.1 统一收敛至 SCTheme）
    self.view.backgroundColor = [UIColor colorWithRed:18.0/255.0 green:18.0/255.0 blue:18.0/255.0 alpha:1.0];

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.text = self.pageTitle;
    titleLabel.textColor = [UIColor whiteColor];
    titleLabel.font = [UIFont systemFontOfSize:24.0 weight:UIFontWeightBold];
    titleLabel.textAlignment = NSTextAlignmentCenter;
    titleLabel.numberOfLines = 0;

    UILabel *subtitleLabel = [[UILabel alloc] init];
    subtitleLabel.text = self.subtitleText;
    subtitleLabel.textColor = [UIColor colorWithRed:179.0/255.0 green:179.0/255.0 blue:179.0/255.0 alpha:1.0];
    subtitleLabel.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightRegular];
    subtitleLabel.textAlignment = NSTextAlignmentCenter;
    subtitleLabel.numberOfLines = 0;

    [self.view addSubview:titleLabel];
    [self.view addSubview:subtitleLabel];

    // Masonry 约束仅在 viewDidLoad 中创建一次，且对齐 safeAreaLayoutGuide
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
        [actionButton setTitleColor:[UIColor blackColor] forState:UIControlStateNormal];
        actionButton.titleLabel.font = [UIFont systemFontOfSize:16.0 weight:UIFontWeightSemibold];
        actionButton.backgroundColor = [UIColor colorWithRed:30.0/255.0 green:215.0/255.0 blue:96.0/255.0 alpha:1.0];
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
    // 阶段 2 默认先展示登录骨架，待第 5 阶段接入 SCUserManager 后再按本地持久化登录态分流
    [self showLoginFlowAnimated:NO];
    [self.window makeKeyAndVisible];
}

- (void)showLoginFlowAnimated:(BOOL)animated {
    NSString *apiBaseURL = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"SCAPIBaseURL"] ?: @"未配置";

    SCSkeletonPlaceholderVC *loginSkeleton = [[SCSkeletonPlaceholderVC alloc] init];
    loginSkeleton.pageTitle = @"SpotifyClone · 登录流骨架";
    loginSkeleton.subtitleText = [NSString stringWithFormat:@"纯代码启动 + Masonry 验证通过\n本地 API 地址：%@", apiBaseURL];
    loginSkeleton.actionTitle = @"进入主界面骨架（5 Tab）";

    // 使用 weakSelf 防止 Coordinator -> window -> rootVC -> actionHandler -> Coordinator 形成循环引用
    __weak typeof(self) weakSelf = self;
    loginSkeleton.actionHandler = ^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        [strongSelf showMainInterfaceAnimated:YES];
    };

    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:loginSkeleton];
    nav.navigationBarHidden = YES;
    [self switchRootViewController:nav animated:animated];
}

- (void)showMainInterfaceAnimated:(BOOL)animated {
    UITabBarController *tabBarController = [[UITabBarController alloc] init];
    [self configureDarkTabBarAppearance:tabBarController.tabBar];

    __weak typeof(self) weakSelf = self;
    NSArray<NSDictionary *> *tabConfigs = @[
        @{@"title": @"主页",   @"icon": @"house",            @"selectedIcon": @"house.fill"},
        @{@"title": @"搜索",   @"icon": @"magnifyingglass",  @"selectedIcon": @"magnifyingglass"},
        @{@"title": @"音乐库", @"icon": @"books.vertical",   @"selectedIcon": @"books.vertical.fill"},
        @{@"title": @"Premium",@"icon": @"waveform.circle",  @"selectedIcon": @"waveform.circle.fill"},
        @{@"title": @"创建",   @"icon": @"plus",             @"selectedIcon": @"plus"}
    ];

    NSMutableArray<UIViewController *> *viewControllers = [NSMutableArray arrayWithCapacity:tabConfigs.count];
    for (NSDictionary *config in tabConfigs) {
        SCSkeletonPlaceholderVC *vc = [[SCSkeletonPlaceholderVC alloc] init];
        vc.pageTitle = config[@"title"];
        vc.subtitleText = @"第 2 阶段空导航骨架\n第 3 阶段将替换为真实 Spotify 界面";
        if ([config[@"title"] isEqualToString:@"主页"]) {
            vc.actionTitle = @"退出返回登录骨架";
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
    appearance.backgroundColor = [UIColor colorWithRed:12.0/255.0 green:12.0/255.0 blue:12.0/255.0 alpha:0.96];

    UIColor *normalColor = [UIColor colorWithRed:179.0/255.0 green:179.0/255.0 blue:179.0/255.0 alpha:1.0];
    appearance.stackedLayoutAppearance.normal.iconColor = normalColor;
    appearance.stackedLayoutAppearance.normal.titleTextAttributes = @{NSForegroundColorAttributeName: normalColor};
    appearance.stackedLayoutAppearance.selected.iconColor = [UIColor whiteColor];
    appearance.stackedLayoutAppearance.selected.titleTextAttributes = @{NSForegroundColorAttributeName: [UIColor whiteColor]};

    tabBar.standardAppearance = appearance;
    tabBar.scrollEdgeAppearance = appearance;
    tabBar.tintColor = [UIColor whiteColor];
}

- (void)switchRootViewController:(UIViewController *)rootViewController animated:(BOOL)animated {
    if (!animated) {
        self.window.rootViewController = rootViewController;
        return;
    }

    // 淡入淡出过渡切换根控制器，避免切换登录/主页时画面生硬闪烁
    [UIView transitionWithView:self.window
                      duration:0.25
                       options:UIViewAnimationOptionTransitionCrossDissolve
                    animations:^{
                        self.window.rootViewController = rootViewController;
                    }
                    completion:nil];
}

@end
