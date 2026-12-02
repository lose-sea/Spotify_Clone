//
//  SCPasswordHasher.m
//  SpotifyClone
//

#import "SCPasswordHasher.h"
#import <CommonCrypto/CommonDigest.h>
#import <Security/Security.h>

@implementation SCPasswordHasher

+ (NSString *)generateRandomSalt {
    uint8_t bytes[16];
    int status = SecRandomCopyBytes(kSecRandomDefault, sizeof(bytes), bytes);
    if (status != errSecSuccess) {
        for (NSUInteger i = 0; i < sizeof(bytes); i++) {
            bytes[i] = (uint8_t)arc4random_uniform(256);
        }
    }
    NSMutableString *hex = [NSMutableString stringWithCapacity:32];
    for (NSUInteger i = 0; i < sizeof(bytes); i++) {
        [hex appendFormat:@"%02x", bytes[i]];
    }
    return [hex copy];
}

+ (NSString *)hashPassword:(NSString *)password withSalt:(NSString *)salt {
    NSString *salted = [NSString stringWithFormat:@"%@:%@", password ?: @"", salt ?: @""];
    NSData *data = [salted dataUsingEncoding:NSUTF8StringEncoding];
    uint8_t digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes, (CC_LONG)data.length, digest);

    NSMutableString *hex = [NSMutableString stringWithCapacity:CC_SHA256_DIGEST_LENGTH * 2];
    for (NSUInteger i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) {
        [hex appendFormat:@"%02x", digest[i]];
    }
    return [hex copy];
}

+ (BOOL)verifyPassword:(NSString *)password salt:(NSString *)salt expectedHash:(NSString *)expectedHash {
    if (expectedHash.length == 0) {
        return NO;
    }
    NSString *computed = [self hashPassword:password withSalt:salt];
    return [computed isEqualToString:expectedHash];
}

@end
