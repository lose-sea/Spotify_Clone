//
//  SCLoginWelcomeViewController.h
//  SpotifyClone
//
//  登录欢迎页（严格参考 Spotify截图/login_flow_reference.jpg 图 2）：
//  上半部暗紫演唱会氛围图 + CAGradientLayer 平滑融黑，下方依次展示：
//  绿色「登录」主按钮、描边「免费注册」次按钮、Google / Apple / Facebook 占位图标与底部「以游客身份继续」。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface SCLoginWelcomeViewController : UIViewController

/// 点击「登录」主按钮回调（由 SCAppCoordinator 推入邮箱登录页）
@property (nonatomic, copy, nullable) dispatch_block_t onEmailLoginTap;

/// 点击「免费注册」次按钮回调（由 SCAppCoordinator 推入注册页）
@property (nonatomic, copy, nullable) dispatch_block_t onRegisterTap;

/// 点击底部「以游客身份继续」回调（由 SCAppCoordinator 激活本地游客并进入主界面）
@property (nonatomic, copy, nullable) dispatch_block_t onGuestContinueTap;

@end

NS_ASSUME_NONNULL_END
