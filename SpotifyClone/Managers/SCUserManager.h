//
//  SCUserManager.h
//  SpotifyClone
//
//  本地用户会话与认证管理器：
//  - 邮箱注册（随机盐 + SHA-256 哈希存 WCDB，默认取邮箱前缀作昵称）
//  - 邮箱登录校验
//  - 游客模式（固定 userId = @"guest"，退出后保留数据，下次游客登录自动恢复）
//

#import <Foundation/Foundation.h>
#import "../Models/SCUserModel.h"

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSNotificationName const SCUserDidChangeNotification;
FOUNDATION_EXPORT NSString *const SCGuestUserId;

@interface SCUserManager : NSObject

+ (instancetype)sharedManager;

@property (nonatomic, strong, readonly, nullable) SCUserModel *currentUser;
@property (nonatomic, assign, readonly) BOOL isLoggedIn;

/// 启动时恢复上次登录会话（异步查询 WCDB 后回调）
- (void)restoreSessionWithCompletion:(void (^)(BOOL loggedIn))completion;

/// 注册邮箱账号并自动登录
- (void)registerWithEmail:(NSString *)email
                 password:(NSString *)password
               completion:(void (^)(SCUserModel * _Nullable user, NSString * _Nullable errorMessage))completion;

/// 邮箱 + 密码本地登录
- (void)loginWithEmail:(NSString *)email
              password:(NSString *)password
            completion:(void (^)(SCUserModel * _Nullable user, NSString * _Nullable errorMessage))completion;

/// 以固定游客身份进入（保留并恢复历史游客数据）
- (void)loginAsGuestWithCompletion:(void (^)(SCUserModel *user))completion;

/// 修改当前用户昵称并写回 WCDB
- (void)updateNickname:(NSString *)nickname completion:(nullable void (^)(BOOL ok))completion;

/// 退出登录（仅清登录态，不删本地用户或游客数据）
- (void)logout;

@end

NS_ASSUME_NONNULL_END
