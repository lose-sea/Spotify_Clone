//
//  SCUserManager.h
//  SpotifyClone
//
//  【架构层：Manager 业务管理层】
//  职责：本地用户会话与认证管理器。
//  核心能力：
//  - 用户名/邮箱注册（每账号独立随机盐 + SHA-256 哈希存入 WCDB，绝不存储明文密码）
//  - 用户名/邮箱登录校验与会话自动恢复（已添加的账号与当前登录态分开保存）
//  - 游客模式（固定 userId = @"guest"，退出仅清登录态、保留游客 WCDB 数据，下次点击可恢复）
//  - 演示账号一键登录（固定 userId = @"u_demo_spotify"）
//  调用关系：被启动页、登录/注册页、侧边抽屉调用；状态变更通过 SCUserDidChangeNotification 通知
//            SCLibraryManager 等模块按新 userId 切换数据隔离域。
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import "../Models/SCUserModel.h"

NS_ASSUME_NONNULL_BEGIN
// FOUNDATION_EXPORT 是苹果 Foundation 框架里定义的一个宏，用来在 .h 头文件中声明全局常量或全局变量
/// 用户登录、切换账号、修改昵称或退出登录时在主线程派发的全局通知（object = 当前 SCUserModel 或 nil）
FOUNDATION_EXPORT NSNotificationName const SCUserDidChangeNotification;
/// 游客模式固定 userId（WCDB 各业务表均以此作为隔离键，退出不删数据）
FOUNDATION_EXPORT NSString *const SCGuestUserId;
/// 本地体验演示账号固定 userId
FOUNDATION_EXPORT NSString *const SCDemoUserId;

@interface SCUserManager : NSObject

/// 全局单例入口
+ (instancetype)sharedManager;

/// 当前已登录（含游客/演示）的用户模型；未登录时为 nil
@property (nonatomic, strong, readonly, nullable) SCUserModel *currentUser;
/// 便捷登录态判断（等价于 currentUser != nil）
@property (nonatomic, assign, readonly) BOOL isLoggedIn;

/// 启动时恢复上次登录会话（读取 NSUserDefaults 中的 userId 后异步查询 WCDB 回调）
- (void)restoreSessionWithCompletion:(void (^)(BOOL loggedIn))completion;

/// 格式校验：用户名（3-20 位英文字母、数字或下划线）与选填邮箱（空字符串合法）
+ (BOOL)isValidUsername:(NSString *)username;
+ (BOOL)isValidEmail:(NSString *)email;

/// 用户名 + 密码 + 选填邮箱注册并自动登录（加盐哈希后存 WCDB，userId 为 u_<小写用户名>）
- (void)registerWithUsername:(NSString *)username
                    password:(NSString *)password
                       email:(nullable NSString *)email
                  completion:(void (^)(SCUserModel * _Nullable user, NSString * _Nullable errorMessage))completion;

/// 用户名 + 密码本地登录（校验随机盐哈希，拦截游客账号冒用）
- (void)loginWithUsername:(NSString *)username
                 password:(NSString *)password
               completion:(void (^)(SCUserModel * _Nullable user, NSString * _Nullable errorMessage))completion;



/// 注册邮箱账号并自动登录（取邮箱前缀作为默认昵称）
- (void)registerWithEmail:(NSString *)email
                 password:(NSString *)password
               completion:(void (^)(SCUserModel * _Nullable user, NSString * _Nullable errorMessage))completion;

/// 邮箱 + 密码本地登录
- (void)loginWithEmail:(NSString *)email
              password:(NSString *)password
            completion:(void (^)(SCUserModel * _Nullable user, NSString * _Nullable errorMessage))completion;

/// 以固定游客身份进入（首次创建 @"guest" 记录，后续直接复用并恢复历史游客数据）
- (void)loginAsGuestWithCompletion:(void (^)(SCUserModel *user))completion;

/// 一键登录本地演示账号（首次自动写入 WCDB，后续直接复用并保留其收藏/歌单/历史数据）
- (void)loginAsDemoAccountWithCompletion:(void (^)(SCUserModel * _Nullable user, NSString * _Nullable errorMessage))completion;

/// 修改当前用户昵称并写回 WCDB，成功后派发 SCUserDidChangeNotification 刷新 UI
- (void)updateNickname:(NSString *)nickname completion:(nullable void (^)(BOOL ok))completion;

/// 读取当前登录用户的自定义头像（按 userId 隔离保存在沙盒 Documents/Avatars/<safeUserId>.jpg，未设置返回 nil）
- (nullable UIImage *)currentUserAvatarImage;

/// 保存或清除（传 nil 恢复默认字母头像）当前用户的自定义头像，完成后在主线程派发 SCUserDidChangeNotification
- (void)updateCurrentUserAvatarImage:(nullable UIImage *)image
                          completion:(nullable void (^)(BOOL ok))completion;

/// 统一将当前用户头像（自定义图片或默认字母+背景色）应用到圆形头像 UIButton（避免 UIButtonTypeSystem 模板着色问题）
+ (void)applyCurrentAvatarToButton:(UIButton *)button
           fallbackBackgroundColor:(nullable UIColor *)fallbackColor;

/// 读取已添加/登录过的本地账号列表（按最近添加顺序，主线程回调）
- (void)fetchSavedAccountsWithCompletion:(void (^)(NSArray<SCUserModel *> *accounts))completion;

/// 设置页仅显示当前账号和可直接切换的账号，不改变本机保存的账号顺序。
- (void)fetchSwitchableAccountsWithCompletion:(void (^)(NSArray<SCUserModel *> *accounts))completion;

/// 读取指定 userId 的自定义头像（当前账号优先命中内存缓存，未设置返回 nil）
- (nullable UIImage *)avatarImageForUserId:(NSString *)userId;

/// 从当前登录会话一键切换到本机已添加且仍有登录授权的账号。
- (void)switchToSavedAccount:(SCUserModel *)targetUser
                  completion:(nullable void (^)(BOOL ok, NSString * _Nullable errorMessage))completion;

/// 用户选择保留快捷切换：断开当前连接并回到登录页，保留各账号的登录授权，不自动进入主页。
- (void)returnToLoginKeepingSavedSessions;

/// 退出当前会话并注销其云端凭证，保留本机账号列表、其他账号的会话和 WCDB 数据。
- (void)logout;

@end

NS_ASSUME_NONNULL_END
