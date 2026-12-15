//
//  SCPasswordHasher.h
//  SpotifyClone
//
//  【架构定位】Utils 工具层 - 本地安全密码学工具。
//  基于 CommonCrypto SHA-256 + 随机盐值的本地密码哈希工具，杜绝明文存储密码。
//  【调用方】SCUserManager（注册时生成盐值与摘要存入 WCDB，登录时校验口令）。
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface SCPasswordHasher : NSObject

/// 生成 32 位十六进制随机盐值（16 字节密码学随机数展开为 32 个 hex 字符，防止相同密码生成相同哈希从而抵御彩虹表攻击）
+ (NSString *)generateRandomSalt;

/// 计算 SHA256(password + ":" + salt) 十六进制摘要（返回 64 位小写 hex 字符串，单向不可逆）
+ (NSString *)hashPassword:(NSString *)password withSalt:(NSString *)salt;

/// 校验明文密码与已存储的盐值/摘要是否匹配（使用相同 salt 重新计算摘要后逐字符比对）
+ (BOOL)verifyPassword:(NSString *)password salt:(NSString *)salt expectedHash:(NSString *)expectedHash;

@end

NS_ASSUME_NONNULL_END
