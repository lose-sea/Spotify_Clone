//
//  SCMainTabBarController.m
//  SpotifyClone
//
//  主页、搜索、音乐库、社交各自持有导航栈；迷你播放器由主容器统一托管。
//  新建歌单保留在音乐库右上角，不再拦截底部 Tab 的选中事件。
//

#import "SCMainTabBarController.h"
#import "../Social/SCSocialViewController.h"
#import "../Social/SCChatViewController.h"
#import "../Social/SCListenRoomViewController.h"
#import "../../App/SCNavigationController.h"
#import "../Home/SCHomeViewController.h"
#import "../Search/SCSearchViewController.h"
#import "../Library/SCLibraryViewController.h"
#import "../Player/SCFullPlayerViewController.h"
#import "../../Utils/SCTheme.h"
#import "../../Views/Player/SCMiniPlayerView.h"
#import "../../Managers/SCSocialManager.h"
#import "../../Managers/SCUserManager.h"
#import <Masonry/Masonry.h>

@interface SCMainTabBarController () <UITabBarControllerDelegate>

/// 全局常驻底部悬浮迷你播放器（位于 TabBar 正上方 6pt，不随子 Tab 切换销毁）
@property (nonatomic, strong) SCMiniPlayerView *miniPlayerView;
/// 底部「社交」TabItem（用于动态切换带红点图标）
@property (nonatomic, strong) UITabBarItem *socialTabBarItem;

@end

@implementation SCMainTabBarController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.delegate = self;
    [self configureDarkTabBar];
    [self setupChildTabs];
    [self setupMiniPlayer];
    [self updateMiniPlayerVisibility];
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(updateSocialTabRedDot) name:SCSocialStateDidUpdateNotification object:nil];
    [nc addObserver:self selector:@selector(updateSocialTabRedDot) name:SCUserDidChangeNotification object:nil];
    [self updateSocialTabRedDot];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

/// 配置深色不透明 TabBar 外观（iOS 15+ 需同时设置 standardAppearance 与 scrollEdgeAppearance）
- (void)configureDarkTabBar {
    UITabBarAppearance *appearance = [[UITabBarAppearance alloc] init];
    [appearance configureWithOpaqueBackground];
    appearance.backgroundColor = [SCTheme colorWithHex:0x0C0C0C alpha:0.96];

    UIColor *normal = [SCTheme textSecondaryColor];
    UIColor *selected = [SCTheme textPrimaryColor];
    appearance.stackedLayoutAppearance.normal.iconColor = normal;
    appearance.stackedLayoutAppearance.normal.titleTextAttributes = @{NSForegroundColorAttributeName: normal};
    appearance.stackedLayoutAppearance.selected.iconColor = selected;
    appearance.stackedLayoutAppearance.selected.titleTextAttributes = @{NSForegroundColorAttributeName: selected};

    self.tabBar.standardAppearance = appearance;
    // scrollEdgeAppearance 确保列表滚动到底部边缘时 TabBar 仍保持深色不透明质感而非系统默认透明
    self.tabBar.scrollEdgeAppearance = appearance;
    self.tabBar.tintColor = selected;
}

/// 初始化 4 个 Tab 子控制器并统一注入左上角头像打开抽屉的回调
- (void)setupChildTabs {
    // 使用 weakSelf 打破 self -> viewControllers -> childVC -> openDrawer -> self 的引用环
    __weak typeof(self) weakSelf = self;
    dispatch_block_t openDrawer = ^{
        if (weakSelf.onRequestOpenDrawer) weakSelf.onRequestOpenDrawer();
    };

    SCHomeViewController *homeVC = [[SCHomeViewController alloc] init];
    homeVC.onAvatarTap = openDrawer;

    SCSearchViewController *searchVC = [[SCSearchViewController alloc] init];
    searchVC.onAvatarTap = openDrawer;

    SCLibraryViewController *libraryVC = [[SCLibraryViewController alloc] init];
    libraryVC.onAvatarTap = openDrawer;

    SCSocialViewController *socialVC = [SCSocialViewController new];
    socialVC.onAvatarTap = openDrawer;

    UINavigationController *socialNav = [self wrapNav:socialVC title:@"社交" icon:@"person.2" selectedIcon:@"person.2.fill"];
    self.socialTabBarItem = socialNav.tabBarItem;

    self.viewControllers = @[
        [self wrapNav:homeVC title:@"主页" icon:@"house" selectedIcon:@"house.fill"],
        [self wrapNav:searchVC title:@"搜索" icon:@"magnifyingglass" selectedIcon:@"magnifyingglass"],
        [self wrapNav:libraryVC title:@"音乐库" icon:@"books.vertical" selectedIcon:@"books.vertical.fill"],
        socialNav
    ];
}

- (void)updateSocialTabRedDot {
    if (!self.socialTabBarItem) return;
    BOOL showDot = [SCSocialManager sharedManager].hasSocialRedDot;
    if (!showDot) {
        self.socialTabBarItem.image = [UIImage systemImageNamed:@"person.2"];
        self.socialTabBarItem.selectedImage = [UIImage systemImageNamed:@"person.2.fill"];
        return;
    }
    self.socialTabBarItem.image = [self tabIconWithDot:@"person.2" tintColor:[SCTheme textSecondaryColor]];
    self.socialTabBarItem.selectedImage = [self tabIconWithDot:@"person.2.fill" tintColor:[SCTheme textPrimaryColor]];
}

- (UIImage *)tabIconWithDot:(NSString *)symbolName tintColor:(UIColor *)tintColor {
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:20.0 weight:UIImageSymbolWeightRegular];
    UIImage *base = [[UIImage systemImageNamed:symbolName withConfiguration:cfg] imageWithTintColor:tintColor renderingMode:UIImageRenderingModeAlwaysOriginal];
    CGSize iconSize = base.size;
    CGSize canvasSize = CGSizeMake(MAX(iconSize.width + 8.0, 30.0), MAX(iconSize.height + 4.0, 26.0));
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:canvasSize];
    UIImage *rendered = [renderer imageWithActions:^(UIGraphicsImageRendererContext * _Nonnull ctx) {
        CGRect iconRect = CGRectMake((canvasSize.width - iconSize.width) * 0.5,
                                     (canvasSize.height - iconSize.height) * 0.5,
                                     iconSize.width,
                                     iconSize.height);
        [base drawInRect:iconRect];
        CGFloat dotSize = 8.0;
        CGRect dotRect = CGRectMake(CGRectGetMaxX(iconRect) - 2.0,
                                    MAX(0.0, CGRectGetMinY(iconRect) - 2.0),
                                    dotSize,
                                    dotSize);
        [[SCTheme errorColor] setFill];
        [[UIBezierPath bezierPathWithOvalInRect:dotRect] fill];
    }];
    return [rendered imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
}

/// 包装子控制器为 SCNavigationController，并隐藏系统原生导航栏以使用各页面自定义 Spotify 顶栏（同时保留侧滑返回）
- (UINavigationController *)wrapNav:(UIViewController *)vc title:(NSString *)title icon:(NSString *)icon selectedIcon:(NSString *)selectedIcon {
    SCNavigationController *nav = [[SCNavigationController alloc] initWithRootViewController:vc];
    nav.navigationBarHidden = YES;
    nav.tabBarItem = [[UITabBarItem alloc] initWithTitle:title
                                                   image:[UIImage systemImageNamed:icon]
                                           selectedImage:[UIImage systemImageNamed:selectedIcon]];
    __weak typeof(self) weakSelf = self;
    nav.onTopViewControllerChange = ^(__unused UIViewController * _Nullable topVC) {
        [weakSelf updateMiniPlayerVisibility];
    };
    return nav;
}

/// 在 UITabBarController.view 上创建并约束悬浮迷你播放器，点击弹出完整播放器弹窗
- (void)setupMiniPlayer {
    _miniPlayerView = [[SCMiniPlayerView alloc] init];
    __weak typeof(self) weakSelf = self;
    _miniPlayerView.onExpandTap = ^{
        SCFullPlayerViewController *fullVC = [[SCFullPlayerViewController alloc] init];
        fullVC.modalPresentationStyle = UIModalPresentationPageSheet;
        [weakSelf presentViewController:fullVC animated:YES completion:nil];
    };
    // 直接添加到 TabBarController 根视图而非某个子页面，从而跨 Tab 切换始终常驻显示
    [self.view addSubview:_miniPlayerView];

    [_miniPlayerView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(self.view).offset(8.0);
        make.right.equalTo(self.view).offset(-8.0);
        make.bottom.equalTo(self.tabBar.mas_top).offset(-6.0);
        make.height.mas_equalTo(SCMiniPlayerHeight);
    }];
}

- (void)setSelectedIndex:(NSUInteger)selectedIndex {
    [super setSelectedIndex:selectedIndex];
    [self updateMiniPlayerVisibility];
}

- (void)tabBarController:(UITabBarController *)tabBarController didSelectViewController:(UIViewController *)viewController {
    [self updateMiniPlayerVisibility];
}

- (void)updateMiniPlayerVisibility {
    UIViewController *selected = self.selectedViewController;
    UIViewController *topVC = [selected isKindOfClass:[UINavigationController class]]
        ? ((UINavigationController *)selected).topViewController
        : selected;
    BOOL shouldHide = [topVC isKindOfClass:[SCChatViewController class]] ||
                      [topVC isKindOfClass:[SCListenRoomViewController class]];
    self.miniPlayerView.suppressed = shouldHide;
}

/// 将指定二级页面推入当前正在激活的 Tab 导航栈中
- (void)pushViewControllerInActiveTab:(UIViewController *)viewController {
    if ([self.selectedViewController isKindOfClass:[UINavigationController class]]) {
        [(UINavigationController *)self.selectedViewController pushViewController:viewController animated:YES];
    }
}

@end
