//
//  SCPasswordHasher.m
//  SpotifyClone
//

//  【架构定位】Utils 工具层 - SHA-256 加盐哈希实现。
//  【核心原理】
//  1. 注册时为每位用户单独生成 128-bit 高熵随机盐（Salt），即使两个用户设置相同密码，最终哈希摘要也完全不同；
//  2. 使用不可逆的单向散列算法 SHA-256 对「密码 + 盐」计算 256-bit 摘要存入本地 WCDB；
//  3. 登录验证时不解密（也无法解密），而是用库中取出的 salt 对用户输入密码做同样哈希后对比摘要是否一致。
//

#import "SCPasswordHasher.h"
#import <CommonCrypto/CommonDigest.h>
#import <Security/Security.h>

@implementation SCPasswordHasher

/// 生成 16 字节（128 bit）安全随机盐并编码为 32 位小写十六进制字符串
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
        // 极端情况下系统熵池/随机数接口异常时的兜底：退化为 arc4random_uniform 生成伪随机字节
        for (NSUInteger i = 0; i < sizeof(bytes); i++) {
            bytes[i] = (uint8_t)arc4random_uniform(256);
        }
    }
    // 预分配 32 个字符容量（1 个字节 = 2 个十六进制字符，提前分配内存避免循环扩容）
    NSMutableString *hex = [NSMutableString stringWithCapacity:32];
    for (NSUInteger i = 0; i < sizeof(bytes); i++) {
        // x 表示小写 16 进制，02 表示不足两位前面补 0（如 0x0A -> @"0a"）
        [hex appendFormat:@"%02x", bytes[i]];
    }
    return [hex copy];
}

/// 拼接 password 与 salt 并计算 SHA-256 摘要
+ (NSString *)hashPassword:(NSString *)password withSalt:(NSString *)salt {
    // 使用 ":" 分隔密码和盐，避免边界拼接歧义（例如 "ab"+"c" 与 "a"+"bc" 产生相同输入）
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
