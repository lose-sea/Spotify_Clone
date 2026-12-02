//
//  SCEmailAuthViewController.h
//  SpotifyClone
//
//  邮箱注册页 / 邮箱登录页（严格参考 Spotify截图/login_flow_reference.jpg 图 3）。
//  通过 SCEmailAuthMode 枚举复用同一套极简双输入框视觉结构，避免重复代码。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, SCEmailAuthMode) {
    SCEmailAuthModeLogin = 0,
    SCEmailAuthModeRegister = 1
};

typedef void (^SCEmailAuthSubmitBlock)(NSString *email, NSString *password, SCEmailAuthMode mode);

@interface SCEmailAuthViewController : UIViewController

- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;
- (instancetype)initWithNibName:(nullable NSString *)nibNameOrNil bundle:(nullable NSBundle *)nibBundleOrNil NS_UNAVAILABLE;

/// 指定初始化方法：传入登录或注册模式
- (instancetype)initWithMode:(SCEmailAuthMode)mode NS_DESIGNATED_INITIALIZER;

/// 表单校验通过后触发，由外层 Coordinator/UserService 接管认证与页面跳转
@property (nonatomic, copy, nullable) SCEmailAuthSubmitBlock onAuthSubmit;

@end

NS_ASSUME_NONNULL_END
