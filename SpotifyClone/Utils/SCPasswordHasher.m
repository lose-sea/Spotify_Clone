//
//  SCPasswordHasher.m
//  SpotifyClone
//

#import "SCPasswordHasher.h"
#import <CommonCrypto/CommonDigest.h>
#import <Security/Security.h>

@implementation SCPasswordHasher

+ (NSString *)generateRandomSalt {
    // uint8_t 是“无符号 8 位整数”（取值 0 ~ 255，占 1 个字节）
    uint8_t bytes[16];
    // 苹果 Security 框架的加密级随机数函数
//    kSecRandomDefault：使用系统默认的安全随机数生成器。
//    sizeof(bytes)：要生成多少字节（这里是 16）。
//    bytes：把生成的随机字节直接填进这个数组。
//    status：接收执行状态码。
    int status = SecRandomCopyBytes(kSecRandomDefault, sizeof(bytes), bytes);
    // 如果安全随机函数失败
    if (status != errSecSuccess) {
        for (NSUInteger i = 0; i < sizeof(bytes); i++) {
            bytes[i] = (uint8_t)arc4random_uniform(256);
        }
    }
    // 预分配 32 个字符容量
    NSMutableString *hex = [NSMutableString stringWithCapacity:32];
    for (NSUInteger i = 0; i < sizeof(bytes); i++) {
        // x 表示小写 16 进制
        [hex appendFormat:@"%02x", bytes[i]];
    }
    return [hex copy];
}

+ (NSString *)hashPassword:(NSString *)password withSalt:(NSString *)salt {
    NSString *salted = [NSString stringWithFormat:@"%@:%@", password ?: @"", salt ?: @""];
    // 把 OC 字符串按 UTF-8 编码转成纯二进制数据 NSData，因为底层的加密 C 函数只认字节流，不认 NSString。
    NSData *data = [salted dataUsingEncoding:NSUTF8StringEncoding];
    
//    • CC_SHA256_DIGEST_LENGTH 是系统常量，值为 32（SHA-256 算法的结果固定是 256 位 = 32 字节）。
//    • CC_SHA256(...) 是 CommonCrypto 框架的哈希函数：传入原始数据的内存地址 data.bytes 和长度 (CC_LONG)data.length，算完后把 32 字节的结果写入 digest 数组。
    uint8_t digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes, (CC_LONG)data.length, digest);

    // 把 32 字节的二进制摘要转成 32 * 2 = 64 位的十六进制字符串并返回。
    NSMutableString *hex = [NSMutableString stringWithCapacity:CC_SHA256_DIGEST_LENGTH * 2];
    for (NSUInteger i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) {
        [hex appendFormat:@"%02x", digest[i]];
    }
    return [hex copy];
}

// 判断用户输入的密码是否与之前保存的哈希值匹配。
+ (BOOL)verifyPassword:(NSString *)password salt:(NSString *)salt expectedHash:(NSString *)expectedHash {
    if (expectedHash.length == 0) {
        return NO;
    }
    NSString *computed = [self hashPassword:password withSalt:salt];
    return [computed isEqualToString:expectedHash];
}

@end
