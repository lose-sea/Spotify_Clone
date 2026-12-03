//
//  SCMainTabBarController.m
//  SpotifyClone
//

#import "SCMainTabBarController.h"
#import "SCPremiumPlaceholderViewController.h"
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

@property (nonatomic, strong) SCMiniPlayerView *miniPlayerView;
@property (nonatomic, weak, nullable) SCCreateSheetView *activeCreateSheet;

@end

@implementation SCMainTabBarController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.delegate = self;
    [self configureDarkTabBar];
    [self setupChildTabs];
    [self setupMiniPlayer];
}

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
    self.tabBar.scrollEdgeAppearance = appearance;
    self.tabBar.tintColor = selected;
}

- (void)setupChildTabs {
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
    UIViewController *createDummyVC = [[UIViewController alloc] init];

    self.viewControllers = @[
        [self wrapNav:homeVC title:@"主页" icon:@"house" selectedIcon:@"house.fill"],
        [self wrapNav:searchVC title:@"搜索" icon:@"magnifyingglass" selectedIcon:@"magnifyingglass"],
        [self wrapNav:libraryVC title:@"音乐库" icon:@"books.vertical" selectedIcon:@"books.vertical.fill"],
        [self wrapNav:premiumVC title:@"Premium" icon:@"waveform.circle" selectedIcon:@"waveform.circle.fill"],
        [self wrapNav:createDummyVC title:@"创建" icon:@"plus" selectedIcon:@"plus"]
    ];
}

- (UINavigationController *)wrapNav:(UIViewController *)vc title:(NSString *)title icon:(NSString *)icon selectedIcon:(NSString *)selectedIcon {
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    nav.navigationBarHidden = YES;
    nav.tabBarItem = [[UITabBarItem alloc] initWithTitle:title
                                                   image:[UIImage systemImageNamed:icon]
                                           selectedImage:[UIImage systemImageNamed:selectedIcon]];
    return nav;
}

- (void)setupMiniPlayer {
    _miniPlayerView = [[SCMiniPlayerView alloc] init];
    __weak typeof(self) weakSelf = self;
    _miniPlayerView.onExpandTap = ^{
        SCFullPlayerViewController *fullVC = [[SCFullPlayerViewController alloc] init];
        fullVC.modalPresentationStyle = UIModalPresentationPageSheet;
        [weakSelf presentViewController:fullVC animated:YES completion:nil];
    };
    [self.view addSubview:_miniPlayerView];

    [_miniPlayerView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(self.view).offset(8.0);
        make.right.equalTo(self.view).offset(-8.0);
        make.bottom.equalTo(self.tabBar.mas_top).offset(-6.0);
        make.height.mas_equalTo(SCMiniPlayerHeight);
    }];
}

- (void)pushViewControllerInActiveTab:(UIViewController *)viewController {
    if ([self.selectedViewController isKindOfClass:[UINavigationController class]]) {
        [(UINavigationController *)self.selectedViewController pushViewController:viewController animated:YES];
    }
}

#pragma mark - UITabBarControllerDelegate (拦截第 5 个「创建(+)」Tab)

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
    [sheet showInView:self.view aboveBottomOffset:SCTabBarContentHeight];
    self.activeCreateSheet = sheet;
}

@end
