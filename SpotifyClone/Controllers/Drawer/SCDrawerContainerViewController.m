//
//  SCDrawerContainerViewController.m
//  SpotifyClone
//
//  【架构定位】MVC - Container Controller 层（自定义容器控制器实现）
//  【核心技术点】
//  1. UIKit 父子控制器标准接入流程：addChildViewController -> addSubview -> 约束 -> didMoveToParentViewController
//  2. Masonry 持有 MASConstraint *drawerLeftConstraint 动态更新抽屉 X 偏移，严禁在手势/动画中反复 mas_makeConstraints
//  3. UIPanGestureRecognizer + UIGestureRecognizerDelegate 解决首页横向 CollectionView、二级页侧滑返回与边缘右滑打开抽屉的手势冲突
//  4. 抽屉拖动进度线性驱动半透明遮罩 dimOverlayView.alpha，并在松手时依据速度阈值(±300pt/s)与位移半程自动吸附
//

#import "SCDrawerContainerViewController.h"
#import "../../Utils/SCTheme.h"
#import <Masonry/Masonry.h>

@interface SCDrawerContainerViewController () <UIGestureRecognizerDelegate>

// 对外 readonly 属性在内部扩展中重声明为 readwrite，保证外部只读封装性
@property (nonatomic, strong, readwrite) UIViewController *mainViewController;
@property (nonatomic, strong, readwrite) SCSideDrawerViewController *drawerViewController;
@property (nonatomic, assign, readwrite) BOOL isDrawerOpen;

/// 抽屉展开时覆盖在主界面上方的半透明黑色遮罩（点击可关闭抽屉，alpha 随拖动进度 0~1 实时联动）
@property (nonatomic, strong) UIView *dimOverlayView;
/// 抽屉左边缘相对容器左边缘的动态约束（关闭时为 -drawerWidth，完全展开时为 0）
@property (nonatomic, strong) MASConstraint *drawerLeftConstraint;
/// 抽屉固定宽度（取屏幕宽度的 82% 向下取整，避免非整数像素模糊）
@property (nonatomic, assign) CGFloat drawerWidth;
/// 记录单次拖拽手势开始瞬间抽屉的初始 left 偏移量，用于叠加 translation.x 计算实时位置
@property (nonatomic, assign) CGFloat panStartLeftOffset;

@end

@implementation SCDrawerContainerViewController

- (instancetype)initWithMainViewController:(UIViewController *)mainVC
                      drawerViewController:(SCSideDrawerViewController *)drawerVC {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _mainViewController = mainVC;
        _drawerViewController = drawerVC;
    }
    return self;
}

/// 深色主题容器统一使用浅色状态栏文字，确保抽屉与主界面状态栏一致
- (UIStatusBarStyle)preferredStatusBarStyle {
    return UIStatusBarStyleLightContent;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme backgroundColor];
    self.drawerWidth = floor(CGRectGetWidth(UIScreen.mainScreen.bounds) * 0.82);

    // 1. 嵌入主 TabBar 容器（严格遵循 UIKit 容器生命周期：先 addChild，添加并约束视图，最后 didMoveToParent）
    [self addChildViewController:self.mainViewController];
    [self.view addSubview:self.mainViewController.view];
    [self.mainViewController.view mas_makeConstraints:^(MASConstraintMaker *make) {
        make.edges.equalTo(self.view);
    }];
    [self.mainViewController didMoveToParentViewController:self];

    // 2. 遮罩层（夹在主界面与左侧抽屉之间；初始隐藏，打开抽屉时渐变至主题遮罩色）
    self.dimOverlayView = [[UIView alloc] init];
    self.dimOverlayView.backgroundColor = [SCTheme overlayColor];
    self.dimOverlayView.alpha = 0.0;
    self.dimOverlayView.hidden = YES;
    UITapGestureRecognizer *tapDismiss = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleDimTap)];
    [self.dimOverlayView addGestureRecognizer:tapDismiss];
    [self.view addSubview:self.dimOverlayView];
    [self.dimOverlayView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.edges.equalTo(self.view);
    }];

    // 3. 嵌入左侧抽屉控制器（置于遮罩层之上，初始 left 偏移设为 -drawerWidth 隐藏在屏幕左侧外部）
    [self addChildViewController:self.drawerViewController];
    [self.view addSubview:self.drawerViewController.view];
    [self.drawerViewController.view mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.bottom.equalTo(self.view);
        make.width.mas_equalTo(self.drawerWidth);
        self.drawerLeftConstraint = make.left.equalTo(self.view).offset(-self.drawerWidth);
    }];
    [self.drawerViewController didMoveToParentViewController:self];

    // 4. 拖动手势（抽屉打开时任意左滑关闭；关闭时仅响应屏幕最左侧 28pt 边缘右滑，避免与首页横向滚动冲突）
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePanGesture:)];
    pan.delegate = self;
    [self.view addGestureRecognizer:pan];
}

/// 展开侧边抽屉（同时刷新抽屉内当前用户信息，并使用阻尼弹簧动画同步遮罩渐显）
- (void)openDrawerAnimated:(BOOL)animated {
    self.isDrawerOpen = YES;
    [self.drawerViewController refreshUserInfo];
    self.dimOverlayView.hidden = NO;
    // 更新已保存的 MASConstraint 常数，再通过 layoutIfNeeded 在动画闭包内驱动平移动画
    self.drawerLeftConstraint.mas_equalTo(0.0);

    dispatch_block_t changes = ^{
        self.dimOverlayView.alpha = 1.0;
        [self.view layoutIfNeeded];
    };
    if (animated) {
        [UIView animateWithDuration:0.28 delay:0 usingSpringWithDamping:0.92 initialSpringVelocity:0.4 options:UIViewAnimationOptionCurveEaseOut animations:changes completion:nil];
    } else {
        changes();
    }
}

/// 关闭侧边抽屉（动画结束后检查状态再隐藏 dimOverlayView，避免中途重新打开时被错误隐藏）
- (void)closeDrawerAnimated:(BOOL)animated {
    self.isDrawerOpen = NO;
    self.drawerLeftConstraint.mas_equalTo(-self.drawerWidth);

    dispatch_block_t changes = ^{
        self.dimOverlayView.alpha = 0.0;
        [self.view layoutIfNeeded];
    };
    void (^done)(BOOL) = ^(__unused BOOL finished) {
        if (!self.isDrawerOpen) {
            self.dimOverlayView.hidden = YES;
        }
    };
    if (animated) {
        [UIView animateWithDuration:0.24 animations:changes completion:done];
    } else {
        changes();
        done(YES);
    }
}

/// 切换抽屉开合状态
- (void)toggleDrawer {
    if (self.isDrawerOpen) {
        [self closeDrawerAnimated:YES];
    } else {
        [self openDrawerAnimated:YES];
    }
}

/// 点击半透明黑色遮罩收起抽屉
- (void)handleDimTap {
    [self closeDrawerAnimated:YES];
}

#pragma mark - Pan Gesture & Conflict Handling

/// 判断主界面当前激活导航栈是否处于根控制器（二级及以上页面需将左边缘右滑让位给侧滑返回）
- (BOOL)isMainNavigationAtRoot {
    if ([self.mainViewController isKindOfClass:[UITabBarController class]]) {
        UIViewController *selected = ((UITabBarController *)self.mainViewController).selectedViewController;
        if ([selected isKindOfClass:[UINavigationController class]]) {
            return ((UINavigationController *)selected).viewControllers.count <= 1;
        }
    } else if ([self.mainViewController isKindOfClass:[UINavigationController class]]) {
        return ((UINavigationController *)self.mainViewController).viewControllers.count <= 1;
    }
    return YES;
}

/// 手势识别准入控制（解决与子页面垂直列表、首页横向轮播 CollectionView 及二级页侧滑返回的手势冲突）
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer {
    if (![gestureRecognizer isKindOfClass:[UIPanGestureRecognizer class]]) return YES;
    UIPanGestureRecognizer *pan = (UIPanGestureRecognizer *)gestureRecognizer;
    CGPoint velocity = [pan velocityInView:self.view];
    // 忽略纵向为主的滚动手势，保证内部 UITableView / UICollectionView / UIScrollView 垂直滚动顺畅
    if (fabs(velocity.y) > fabs(velocity.x)) {
        return NO;
    }
    // 抽屉已展开时，屏幕上任意位置向左滑动均可触发关闭
    if (self.isDrawerOpen) {
        return velocity.x < 0;
    }
    // 处于二级及以上页面时，将屏幕左边缘右滑手势让位给 SCNavigationController 的侧滑返回
    if (![self isMainNavigationAtRoot]) {
        return NO;
    }
    // 抽屉关闭且处于一级页面时，仅屏幕左边缘 28pt 内右滑才触发抽屉，不抢夺首页横向 CollectionView 滑动
    CGPoint startPoint = [pan locationInView:self.view];
    return startPoint.x <= 28.0 && velocity.x > 0;
}

/// 抽屉拖拽手势三态状态机：Began 记录起点 -> Changed 1:1 跟手联动遮罩 -> Ended/Cancelled 速度与半程吸附决策
- (void)handlePanGesture:(UIPanGestureRecognizer *)pan {
    CGPoint translation = [pan translationInView:self.view];
    if (pan.state == UIGestureRecognizerStateBegan) {
        self.panStartLeftOffset = self.isDrawerOpen ? 0.0 : -self.drawerWidth;
        // 拖动刚开始即取消隐藏遮罩，保证后续改变 alpha 时可见
        self.dimOverlayView.hidden = NO;
    } else if (pan.state == UIGestureRecognizerStateChanged) {
        // 将抽屉偏移严格钳制在 [-drawerWidth, 0.0] 合法区间内，防止拖出过界露底
        CGFloat nextOffset = MAX(-self.drawerWidth, MIN(0.0, self.panStartLeftOffset + translation.x));
        // 归一化展开进度 progress ∈ [0.0, 1.0]，与遮罩透明度形成 1:1 实时联动
        CGFloat progress = (nextOffset + self.drawerWidth) / self.drawerWidth;
        self.drawerLeftConstraint.mas_equalTo(nextOffset);
        self.dimOverlayView.alpha = progress;
        [self.view layoutIfNeeded];
    } else if (pan.state == UIGestureRecognizerStateEnded || pan.state == UIGestureRecognizerStateCancelled) {
        CGFloat velocityX = [pan velocityInView:self.view].x;
        CGFloat currentOffset = MAX(-self.drawerWidth, MIN(0.0, self.panStartLeftOffset + translation.x));
        // 吸附决策：向右甩动速度 > 300pt/s 直接打开；或未快速左甩(>= -300pt/s)且展开已过半(-drawerWidth * 0.5)则打开，否则弹回关闭
        BOOL shouldOpen = (velocityX > 300.0) || (velocityX >= -300.0 && currentOffset > -self.drawerWidth * 0.5);
        if (shouldOpen) {
            [self openDrawerAnimated:YES];
        } else {
            [self closeDrawerAnimated:YES];
        }
    }
}

@end
