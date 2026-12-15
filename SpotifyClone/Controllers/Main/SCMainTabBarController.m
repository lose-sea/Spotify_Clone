//
//  SCMainTabBarController.m
//  SpotifyClone
//
//  【架构定位】MVC - Controller 层（主界面 5-Tab 容器实现）
//  【核心技术点】
//  1. iOS 15+ UITabBarAppearance（同时配置 standardAppearance 与 scrollEdgeAppearance 防透明）
//  2. UITabBarControllerDelegate 的 shouldSelectViewController: 拦截第 5 个「创建(+)」Tab
//  3. 悬浮卡片 SCCreateSheetView 弹出期间，TabBar 右端覆盖白底黑 × 圆形关闭按钮并附带缩放旋转动画
//  4. 常驻 SCMiniPlayerView 锚定在 self.tabBar.mas_top 上方，实现跨 Tab 无缝悬浮播放控制
//

#import "SCMainTabBarController.h"
#import "SCPremiumPlaceholderViewController.h"
#import "../../App/SCNavigationController.h"
#import "../Home/SCHomeViewController.h"
#import "../Search/SCSearchViewController.h"
#import "../Library/SCLibraryViewController.h"
#import "../Detail/SCPlaylistDetailViewController.h"
#import "../Player/SCFullPlayerViewController.h"
#import "../../Utils/SCTheme.h"
#import "../../Views/Player/SCMiniPlayerView.h"
#import "../../Views/Common/SCCreateSheetView.h"
#import "../../Views/Common/SCSongTableViewCell.h"
#import <Masonry/Masonry.h>

@interface SCMainTabBarController () <UITabBarControllerDelegate>

/// 全局常驻底部悬浮迷你播放器（位于 TabBar 正上方 6pt，不随子 Tab 切换销毁）
@property (nonatomic, strong) SCMiniPlayerView *miniPlayerView;
/// 当前展示中的创建浮层（使用 weak 修饰，浮层添加到 self.view 后由视图树持有并在 dismiss 时自行移除，避免循环引用）
@property (nonatomic, weak, nullable) SCCreateSheetView *activeCreateSheet;
/// 覆盖在 TabBar 第 5 格位置上的遮罩容器，用于在弹出创建菜单时遮住原「创建(+)」图标
@property (nonatomic, strong, nullable) UIView *createCloseOverlay;
/// 遮罩容器内的白底黑 × 圆形关闭按钮
@property (nonatomic, strong, nullable) UIButton *createCloseButton;

@end

@implementation SCMainTabBarController

- (void)viewDidLoad {
    [super viewDidLoad];
    // 成为自身 delegate 以拦截第 5 个「创建(+)」Tab 的选中事件
    self.delegate = self;
    [self configureDarkTabBar];
    [self setupChildTabs];
    [self setupMiniPlayer];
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

/// 初始化 5 个 Tab 子控制器并统一注入左上角头像打开抽屉的回调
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

    SCPremiumPlaceholderViewController *premiumVC = [[SCPremiumPlaceholderViewController alloc] init];
    premiumVC.onAvatarTap = openDrawer;
    // 第 5 个 Tab 仅作 TabBar 占位按钮使用，点击会被 shouldSelectViewController: 拦截，永远不会真正展示该页面
    UIViewController *createDummyVC = [[UIViewController alloc] init];

    self.viewControllers = @[
        [self wrapNav:homeVC title:@"主页" icon:@"house" selectedIcon:@"house.fill"],
        [self wrapNav:searchVC title:@"搜索" icon:@"magnifyingglass" selectedIcon:@"magnifyingglass"],
        [self wrapNav:libraryVC title:@"音乐库" icon:@"books.vertical" selectedIcon:@"books.vertical.fill"],
        [self wrapNav:premiumVC title:@"Premium" icon:@"waveform.circle" selectedIcon:@"waveform.circle.fill"],
        [self wrapNav:createDummyVC title:@"创建" icon:@"plus" selectedIcon:@"plus"]
    ];
}

/// 包装子控制器为 SCNavigationController，并隐藏系统原生导航栏以使用各页面自定义 Spotify 顶栏（同时保留侧滑返回）
- (UINavigationController *)wrapNav:(UIViewController *)vc title:(NSString *)title icon:(NSString *)icon selectedIcon:(NSString *)selectedIcon {
    SCNavigationController *nav = [[SCNavigationController alloc] initWithRootViewController:vc];
    nav.navigationBarHidden = YES;
    nav.tabBarItem = [[UITabBarItem alloc] initWithTitle:title
                                                   image:[UIImage systemImageNamed:icon]
                                           selectedImage:[UIImage systemImageNamed:selectedIcon]];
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

/// 将指定二级页面推入当前正在激活的 Tab 导航栈中
- (void)pushViewControllerInActiveTab:(UIViewController *)viewController {
    if ([self.selectedViewController isKindOfClass:[UINavigationController class]]) {
        [(UINavigationController *)self.selectedViewController pushViewController:viewController animated:YES];
    }
}

#pragma mark - UITabBarControllerDelegate (拦截第 5 个「创建(+)」Tab)

/// 拦截 Tab 切换：第 5 个「创建(+)」Tab（下标 4）返回 NO 不切页，改为原地弹出/收起悬浮菜单；
/// 点击其他 4 个 Tab 时若创建浮层正处于打开状态，先自动关闭浮层再正常切换页面。
- (BOOL)tabBarController:(UITabBarController *)tabBarController shouldSelectViewController:(UIViewController *)viewController {
    NSUInteger idx = [self.viewControllers indexOfObject:viewController];
    if (idx == 4) {
        [self toggleCreateSheet];
        return NO;
    }
    if (self.activeCreateSheet) {
        [self.activeCreateSheet dismiss];
    }
    return YES;
}

/// 切换「创建」悬浮卡片的展示与收起状态
- (void)toggleCreateSheet {
    if (self.activeCreateSheet) {
        [self.activeCreateSheet dismiss];
        return;
    }
    SCCreateSheetView *sheet = [[SCCreateSheetView alloc] init];
    __weak typeof(self) weakSelf = self;
    sheet.onCreatePlaylistTap = ^{
        [SCSongActionHelper presentCreatePlaylistAlertFromViewController:weakSelf completion:^(SCPlaylistModel * _Nullable created) {
            if (created) {
                SCPlaylistDetailViewController *detail = [[SCPlaylistDetailViewController alloc] initWithPlaylist:created];
                [weakSelf pushViewControllerInActiveTab:detail];
            }
        }];
    };
    sheet.onUnsupportedTap = ^(NSString *featureName) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"「%@」暂未支持", featureName]
                                                                       message:@"当前本地演示版本仅支持创建个人歌单，社交协作功能暂未开放。"
                                                                preferredStyle:UIAlertControllerStyleAlert];
        alert.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
        [alert addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleDefault handler:nil]];
        [weakSelf presentViewController:alert animated:YES completion:nil];
    };
    // 浮层无论是点击空白背景、选项还是关闭按钮收起，均通过 onDismiss 同步还原 TabBar 关闭按钮状态
    sheet.onDismiss = ^{
        [weakSelf setCreateTabCloseButtonVisible:NO];
    };

    [sheet showInView:self.view aboveAnchorView:self.tabBar];
    self.activeCreateSheet = sheet;
    [self setCreateTabCloseButtonVisible:YES];
}

/// 第 5 个「创建(+)」Tab 在弹出菜单时平滑切换为白底黑 × 圆形关闭按钮（1:1 复刻实机截图）
/// @param visible YES 表示覆盖 TabBar 第 5 格并动画变形为白底黑 ×；NO 表示淡出并恢复原「创建(+)」图标
- (void)setCreateTabCloseButtonVisible:(BOOL)visible {
    if (visible) {
        if (!self.createCloseOverlay) {
            UIView *mask = [[UIView alloc] init];
            mask.backgroundColor = [SCTheme colorWithHex:0x0C0C0C alpha:1.0];
            mask.alpha = 0.0;
            [self.view addSubview:mask];

            UIButton *closeBtn = [UIButton buttonWithType:UIButtonTypeSystem];
            closeBtn.backgroundColor = [SCTheme textPrimaryColor];
            closeBtn.layer.cornerRadius = 22.0;
            UIImageSymbolConfiguration *xCfg = [UIImageSymbolConfiguration configurationWithPointSize:18.0 weight:UIImageSymbolWeightMedium];
            [closeBtn setImage:[UIImage systemImageNamed:@"xmark" withConfiguration:xCfg] forState:UIControlStateNormal];
            closeBtn.tintColor = [SCTheme pureBlackColor];
            [closeBtn addTarget:self action:@selector(handleCloseCreateSheet) forControlEvents:UIControlEventTouchUpInside];
            [mask addSubview:closeBtn];

            // 5 个等宽 Tab 中第 5 个恰好占据 TabBar 最右侧 20%（multipliedBy(0.2)）区域
            [mask mas_makeConstraints:^(MASConstraintMaker *make) {
                make.top.equalTo(self.tabBar.mas_top);
                make.right.equalTo(self.tabBar.mas_right);
                make.bottom.equalTo(self.tabBar.mas_bottom);
                make.width.equalTo(self.tabBar.mas_width).multipliedBy(0.2);
            }];
            [closeBtn mas_makeConstraints:^(MASConstraintMaker *make) {
                make.centerX.equalTo(mask);
                make.top.equalTo(mask).offset(3.0);
                make.size.mas_equalTo(CGSizeMake(44.0, 44.0));
            }];

            self.createCloseOverlay = mask;
            self.createCloseButton = closeBtn;
            // 懒加载首次创建后立即强制 layoutIfNeeded，避免后续缩放/旋转动画连带把 frame 从 (0,0) 拉开
            [self.view layoutIfNeeded];
        }

        [self.view bringSubviewToFront:self.createCloseOverlay];
        self.createCloseOverlay.hidden = NO;
        // 初始态设为缩小 0.65 倍 + 逆时针旋转 45°（视觉上接近 + 号），弹簧动画回到正常 × 形态
        self.createCloseButton.transform = CGAffineTransformConcat(CGAffineTransformMakeScale(0.65, 0.65),
                                                                   CGAffineTransformMakeRotation(-M_PI_4));
        [UIView animateWithDuration:0.24
                              delay:0
             usingSpringWithDamping:0.82
              initialSpringVelocity:0.5
                            options:UIViewAnimationOptionCurveEaseOut
                         animations:^{
            self.createCloseOverlay.alpha = 1.0;
            self.createCloseButton.transform = CGAffineTransformIdentity;
        } completion:nil];
    } else if (self.createCloseOverlay) {
        [UIView animateWithDuration:0.18 animations:^{
            self.createCloseOverlay.alpha = 0.0;
            self.createCloseButton.transform = CGAffineTransformConcat(CGAffineTransformMakeScale(0.65, 0.65),
                                                                       CGAffineTransformMakeRotation(-M_PI_4));
        } completion:^(BOOL finished) {
            // 仅当确实没有新打开的浮层时才隐藏，防止用户快速连点造成状态竞态
            if (!self.activeCreateSheet) {
                self.createCloseOverlay.hidden = YES;
            }
        }];
    }
}

/// 点击白底黑 × 按钮手动关闭当前创建浮层
- (void)handleCloseCreateSheet {
    [self.activeCreateSheet dismiss];
}

@end
