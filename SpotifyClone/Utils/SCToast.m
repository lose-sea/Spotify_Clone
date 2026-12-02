//
//  SCToast.m
//  SpotifyClone
//

#import "SCToast.h"
#import "SCTheme.h"
#import <Masonry/Masonry.h>

static const NSInteger kSCToastViewTag = 98765;
static const NSTimeInterval kSCToastDuration = 2.0;

@implementation SCToast

+ (void)showMessage:(NSString *)message {
    if (message.length == 0) {
        return;
    }

    dispatch_block_t task = ^{
        UIWindow *keyWindow = [self activeKeyWindow];
        if (keyWindow) {
            [self presentMessage:message inView:keyWindow];
        }
    };

    if ([NSThread isMainThread]) {
        task();
    } else {
        dispatch_async(dispatch_get_main_queue(), task);
    }
}

+ (void)showMessage:(NSString *)message inView:(UIView *)containerView {
    if (message.length == 0 || !containerView) {
        return;
    }

    dispatch_block_t task = ^{
        [self presentMessage:message inView:containerView];
    };

    if ([NSThread isMainThread]) {
        task();
    } else {
        dispatch_async(dispatch_get_main_queue(), task);
    }
}

#pragma mark - Private

/// 适配 iOS 15+ 多 Scene 架构查找当前前景激活的 UIWindow，避免已废弃的 keyWindow 属性
+ (nullable UIWindow *)activeKeyWindow {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (scene.activationState != UISceneActivationStateForegroundActive ||
            ![scene isKindOfClass:[UIWindowScene class]]) {
            continue;
        }
        UIWindowScene *windowScene = (UIWindowScene *)scene;
        for (UIWindow *window in windowScene.windows) {
            if (window.isKeyWindow) {
                return window;
            }
        }
        if (windowScene.windows.firstObject) {
            return windowScene.windows.firstObject;
        }
    }
    return nil;
}

+ (void)presentMessage:(NSString *)message inView:(UIView *)containerView {
    // 连续触发提示时先移除旧提示，防止多条 Toast 重叠堆在屏幕上
    UIView *existingToast = [containerView viewWithTag:kSCToastViewTag];
    [existingToast removeFromSuperview];

    UIView *toastView = [[UIView alloc] init];
    toastView.tag = kSCToastViewTag;
    toastView.backgroundColor = [SCTheme textPrimaryColor];
    toastView.layer.cornerRadius = SCCornerRadiusMedium;
    toastView.layer.shadowColor = [SCTheme pureBlackColor].CGColor;
    toastView.layer.shadowOpacity = 0.35;
    toastView.layer.shadowOffset = CGSizeMake(0, 4.0);
    toastView.layer.shadowRadius = 10.0;
    toastView.alpha = 0.0;
    toastView.userInteractionEnabled = NO;

    UILabel *label = [[UILabel alloc] init];
    label.text = message;
    label.textColor = [SCTheme backgroundColor];
    label.font = [SCTheme subheadlineBoldFont];
    label.numberOfLines = 2;
    label.textAlignment = NSTextAlignmentCenter;

    [toastView addSubview:label];
    [containerView addSubview:toastView];

    [label mas_makeConstraints:^(MASConstraintMaker *make) {
        make.edges.equalTo(toastView).insets(UIEdgeInsetsMake(12.0, 18.0, 12.0, 18.0));
    }];

    [toastView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.centerX.equalTo(containerView);
        make.bottom.equalTo(containerView.mas_safeAreaLayoutGuideBottom).offset(-72.0);
        make.left.greaterThanOrEqualTo(containerView.mas_safeAreaLayoutGuideLeft).offset(24.0);
        make.right.lessThanOrEqualTo(containerView.mas_safeAreaLayoutGuideRight).offset(-24.0);
    }];

    toastView.transform = CGAffineTransformMakeTranslation(0, 10.0);
    [UIView animateWithDuration:0.22 animations:^{
        toastView.alpha = 1.0;
        toastView.transform = CGAffineTransformIdentity;
    }];

    // 延迟淡出并从父视图移除（弱引用 toastView 防止已被新提示替换后重复操作）
    __weak UIView *weakToast = toastView;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kSCToastDuration * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIView *strongToast = weakToast;
        if (!strongToast || !strongToast.superview) {
            return;
        }
        [UIView animateWithDuration:0.2 animations:^{
            strongToast.alpha = 0.0;
        } completion:^(BOOL finished) {
            [strongToast removeFromSuperview];
        }];
    });
}

@end
