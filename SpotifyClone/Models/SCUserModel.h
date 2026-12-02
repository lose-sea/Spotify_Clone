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
@property (nonatomic, copy) NSString *passwordHash;
@property (nonatomic, copy) NSString *salt;
@property (nonatomic, assign) BOOL isGuest;
@property (nonatomic, assign) NSTimeInterval createdAt;

/// 展示在头像圆标中的首字母（如 "L" / "G"）
- (NSString *)avatarInitial;

@end

NS_ASSUME_NONNULL_END
