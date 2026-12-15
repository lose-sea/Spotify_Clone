//
//  SCEmailAuthViewController.h
//  SpotifyClone
//
//  【架构定位】MVC - Controller 层（登录注册模块备用/独立邮箱认证页）
//  【核心功能】邮箱注册页 / 邮箱登录页（严格参考 Spotify截图/login_flow_reference.jpg 图 3）。
//  通过 SCEmailAuthMode 枚举复用同一套极简双输入框视觉结构，避免重复代码，
//  并完成基础格式校验后将凭证透传给上层回调。
//  【调用关系】由外层导航/协调器创建并推入导航栈；表单提交通过 onAuthSubmit Block 通知外层处理认证。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// 邮箱认证页面的业务模式枚举（同一页面复用登录与注册两种交互文案）
typedef NS_ENUM(NSInteger, SCEmailAuthMode) {
    SCEmailAuthModeLogin = 0,     ///< 邮箱登录模式
    SCEmailAuthModeRegister = 1   ///< 邮箱注册模式
};

/// 认证表单校验通过后的提交回调类型
/// @param email 去除首尾空白后的邮箱字符串
/// @param password 用户输入的明文密码（由上层 Service 负责加盐哈希与存储）
/// @param mode 当前所处的登录或注册模式
typedef void (^SCEmailAuthSubmitBlock)(NSString *email, NSString *password, SCEmailAuthMode mode);

@interface SCEmailAuthViewController : UIViewController

/// 禁用无参/Storyboard 初始化方法，强制外部通过指定初始化方法传入明确的 SCEmailAuthMode
- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;
- (instancetype)initWithNibName:(nullable NSString *)nibNameOrNil bundle:(nullable NSBundle *)nibBundleOrNil NS_UNAVAILABLE;

/// 指定初始化方法：传入登录或注册模式
/// @param mode 认证模式（SCEmailAuthModeLogin 或 SCEmailAuthModeRegister）
- (instancetype)initWithMode:(SCEmailAuthMode)mode NS_DESIGNATED_INITIALIZER;

/// 表单校验通过后触发，由外层 Coordinator/UserService 接管认证与页面跳转（copy 修饰以将栈区 Block 安全拷贝至堆区）
@property (nonatomic, copy, nullable) SCEmailAuthSubmitBlock onAuthSubmit;

@end

NS_ASSUME_NONNULL_END
