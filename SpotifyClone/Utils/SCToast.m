//
//  SCToast.m
//  SpotifyClone
//

//  【架构定位】Utils 工具层 - 全局轻提示组件实现。
//  【核心技术点】
//  1. 线程安全：通过 [NSThread isMainThread] 判断，子线程调用时自动 dispatch_async 到主队列执行 UI 操作；
//  2. 多 Scene 适配：遍历 UIApplication.connectedScenes 获取前景激活窗口，避免使用已废弃的 keyWindow 属性；
//  3. 动画与内存安全：使用 tag 去重防止多条重叠；通过 CGAffineTransform 做入场位移动画避免破坏 Auto Layout 约束；
//     通过 __weak + __strong 避免延迟销毁 Block 误操作已被替换移除的旧视图。
//

#import "SCToast.h"
#import "SCTheme.h"
#import <Masonry/Masonry.h>

static const NSInteger kSCToastViewTag = 98765;     // 给弹窗添加唯一标签,防止重叠
static const NSTimeInterval kSCToastDuration = 2.0; // 控制显示 2 秒后消失

@implementation SCToast

+ (void)showMessage:(NSString *)message {
    if (message.length == 0) {
        return;
    }

    
    // 主线程安全保障
    dispatch_block_t task = ^{
        
        // 找到用户当前正在看的窗口
        UIWindow *keyWindow = [self activeKeyWindow];
        if (keyWindow) {
            [self presentMessage:message inView:keyWindow];
        }
    };

    // 如果当前已经在主线程, 立即执行（避免不必要的异步派发延迟一帧）
    if ([NSThread isMainThread]) {
        task();
    } else {
        // 不在主线程,切回主线程调用,杜绝子线程修改 UI 导致的崩溃或界面卡死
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
    
    // 遍历 App 当前连接的所有场景
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        // 过滤掉不是前台激活态或者不是 UIWindowScene 的场景
        if (scene.activationState != UISceneActivationStateForegroundActive ||
            ![scene isKindOfClass:[UIWindowScene class]]) {
            continue;
        }
        
        // 强转为 UIWindowScene 后,遍历 windows 数组
        UIWindowScene *windowScene = (UIWindowScene *)scene;
        for (UIWindow *window in windowScene.windows) {
            // isKeyWindow 是UIWindow的只读属性, 判断当前窗口是不是正在接收键盘等事件的 Key Window
            if (window.isKeyWindow) {
                return window;
            }
        }
        
        
        // 判断当前 windowScene 里是否至少有一个窗口,直接作为兜底返回
        if (windowScene.windows.firstObject) {
            return windowScene.windows.firstObject;
        }
    }
    return nil;
}

/// 在主线程构建 Toast 视图、添加 Masonry 约束并驱动入场/自动淡出动画
+ (void)presentMessage:(NSString *)message inView:(UIView *)containerView {
    // 连续触发提示时先移除旧提示，防止多条 Toast 重叠堆在屏幕上
    UIView *existingToast = [containerView viewWithTag:kSCToastViewTag];
    [existingToast removeFromSuperview];

    UIView *toastView = [[UIView alloc] init];
    toastView.tag = kSCToastViewTag;        // 添加 tag 方便查找
    toastView.backgroundColor = [SCTheme textPrimaryColor];
    toastView.layer.cornerRadius = SCCornerRadiusMedium;
    toastView.layer.shadowColor = [SCTheme pureBlackColor].CGColor;
    toastView.layer.shadowOpacity = 0.35;
    toastView.layer.shadowOffset = CGSizeMake(0, 4.0);
    toastView.layer.shadowRadius = 10.0;
    toastView.alpha = 0.0;
    // 禁用交互穿透：Toast 仅作信息提示，不能遮挡底部 TabBar 或 MiniPlayer 的点击事件
    toastView.userInteractionEnabled = NO;
//    toastView.layer.masksToBounds = YES; // 注意：开启 masksToBounds 会把上面的 layer 阴影也裁剪掉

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
        // 底部预留 72pt 避开 TabBar 区域，并兼容安全区（刘海屏底部 Home Indicator）
        make.bottom.equalTo(containerView.mas_safeAreaLayoutGuideBottom).offset(-72.0);
        make.left.greaterThanOrEqualTo(containerView.mas_safeAreaLayoutGuideLeft).offset(24.0);
        make.right.lessThanOrEqualTo(containerView.mas_safeAreaLayoutGuideRight).offset(-24.0);
    }];
//    transform（形变属性）：可以在不修改 Masonry 约束的前提下，对视图做视觉上的平移、缩放或旋转
    // CGAffineTransformMakeTranslation(0, 10.0)：
//    Translation = 平移；两个参数分别是 (x 轴偏移, y 轴偏移)。
    toastView.transform = CGAffineTransformMakeTranslation(0, 10.0);
    [UIView animateWithDuration:0.22 animations:^{
        toastView.alpha = 1.0;
        toastView.transform = CGAffineTransformIdentity;
    }];

    // 延迟淡出并从父视图移除（弱引用 toastView 防止已被新提示替换后重复操作）
    __weak UIView *weakToast = toastView;
    
    // x从现在开始往后推 kSCToastDuration 秒
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kSCToastDuration * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIView *strongToast = weakToast;
        // 在等待期间被销毁或者从父视图移除,直接移除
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
