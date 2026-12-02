//
//  SCPasswordHasher.h
//  SpotifyClone
//
//  基于 CommonCrypto SHA-256 + 随机盐值的本地密码哈希工具，杜绝明文存储密码。
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface SCPasswordHasher : NSObject

/// 生成 32 位十六进制随机盐值
+ (NSString *)generateRandomSalt;

/// 计算 SHA256(password + ":" + salt) 十六进制摘要
+ (NSString *)hashPassword:(NSString *)password withSalt:(NSString *)salt;

/// 校验明文密码与已存储的盐值/摘要是否匹配
+ (BOOL)verifyPassword:(NSString *)password salt:(NSString *)salt expectedHash:(NSString *)expectedHash;

@end

NS_ASSUME_NONNULL_END
