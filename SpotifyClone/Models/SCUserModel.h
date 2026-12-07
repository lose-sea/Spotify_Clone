//
//  SCUserModel.h
//  SpotifyClone
//
//  本地用户模型（支持正式邮箱账号与固定 guest 游客账号）。
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface SCUserModel : NSObject

@property (nonatomic, copy) NSString *userId;
@property (nonatomic, copy) NSString *email;
@property (nonatomic, copy) NSString *nickname;
// 加盐哈希后的密码摘要
@property (nonatomic, copy) NSString *passwordHash;
// 随机盐
@property (nonatomic, copy) NSString *salt;
// 标记不是游客账号
@property (nonatomic, assign) BOOL isGuest;
// 账号创建时间戳
@property (nonatomic, assign) NSTimeInterval createdAt;

/// 展示在头像圆标中的首字母（如 "L" / "G"）
- (NSString *)avatarInitial;

@end

NS_ASSUME_NONNULL_END
