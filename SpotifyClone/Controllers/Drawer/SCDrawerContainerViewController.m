//
//  SCDrawerContainerViewController.m
//  SpotifyClone
//

#import "SCDrawerContainerViewController.h"
#import "../../Utils/SCTheme.h"
#import <Masonry/Masonry.h>

@interface SCDrawerContainerViewController () <UIGestureRecognizerDelegate>

@property (nonatomic, strong, readwrite) UIViewController *mainViewController;
@property (nonatomic, strong, readwrite) SCSideDrawerViewController *drawerViewController;
@property (nonatomic, assign, readwrite) BOOL isDrawerOpen;

@property (nonatomic, strong) UIView *dimOverlayView;
@property (nonatomic, strong) MASConstraint *drawerLeftConstraint;
@property (nonatomic, assign) CGFloat drawerWidth;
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

- (UIStatusBarStyle)preferredStatusBarStyle {
    return UIStatusBarStyleLightContent;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme backgroundColor];
    self.drawerWidth = floor(CGRectGetWidth(UIScreen.mainScreen.bounds) * 0.82);

    // 1. 嵌入主 TabBar 容器
    [self addChildViewController:self.mainViewController];
    [self.view addSubview:self.mainViewController.view];
    [self.mainViewController.view mas_makeConstraints:^(MASConstraintMaker *make) {
        make.edges.equalTo(self.view);
    }];
    [self.mainViewController didMoveToParentViewController:self];

    // 2. 遮罩层（初始隐藏，打开抽屉时渐变至 60% 黑）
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

    // 3. 嵌入左侧抽屉控制器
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

- (void)openDrawerAnimated:(BOOL)animated {
    self.isDrawerOpen = YES;
    [self.drawerViewController refreshUserInfo];
    self.dimOverlayView.hidden = NO;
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

- (void)toggleDrawer {
    if (self.isDrawerOpen) {
        [self closeDrawerAnimated:YES];
    } else {
        [self openDrawerAnimated:YES];
    }
}

- (void)handleDimTap {
    [self closeDrawerAnimated:YES];
}

#pragma mark - Pan Gesture & Conflict Handling

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer {
    if (![gestureRecognizer isKindOfClass:[UIPanGestureRecognizer class]]) return YES;
    UIPanGestureRecognizer *pan = (UIPanGestureRecognizer *)gestureRecognizer;
    CGPoint velocity = [pan velocityInView:self.view];
    // 忽略纵向为主的滚动手势，保证垂直列表顺畅
    if (fabs(velocity.y) > fabs(velocity.x)) {
        return NO;
    }
    if (self.isDrawerOpen) {
        return velocity.x < 0;
    }
    // 抽屉关闭时，仅屏幕左边缘 28pt 内右滑才触发抽屉，不抢夺首页横向 CollectionView 滑动
    CGPoint startPoint = [pan locationInView:self.view];
    return startPoint.x <= 28.0 && velocity.x > 0;
}

- (void)handlePanGesture:(UIPanGestureRecognizer *)pan {
    CGPoint translation = [pan translationInView:self.view];
    if (pan.state == UIGestureRecognizerStateBegan) {
        self.panStartLeftOffset = self.isDrawerOpen ? 0.0 : -self.drawerWidth;
        self.dimOverlayView.hidden = NO;
    } else if (pan.state == UIGestureRecognizerStateChanged) {
        CGFloat nextOffset = MAX(-self.drawerWidth, MIN(0.0, self.panStartLeftOffset + translation.x));
        CGFloat progress = (nextOffset + self.drawerWidth) / self.drawerWidth;
        self.drawerLeftConstraint.mas_equalTo(nextOffset);
        self.dimOverlayView.alpha = progress;
        [self.view layoutIfNeeded];
    } else if (pan.state == UIGestureRecognizerStateEnded || pan.state == UIGestureRecognizerStateCancelled) {
        CGFloat velocityX = [pan velocityInView:self.view].x;
        CGFloat currentOffset = MAX(-self.drawerWidth, MIN(0.0, self.panStartLeftOffset + translation.x));
        BOOL shouldOpen = (velocityX > 300.0) || (velocityX >= -300.0 && currentOffset > -self.drawerWidth * 0.5);
        if (shouldOpen) {
            [self openDrawerAnimated:YES];
        } else {
            [self closeDrawerAnimated:YES];
        }
    }
}

@end
