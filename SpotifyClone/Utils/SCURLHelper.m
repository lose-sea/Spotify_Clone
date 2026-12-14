//
//  SCURLHelper.m
//  SpotifyClone
//

#import "SCURLHelper.h"

@implementation SCURLHelper

// 将 http:// 改为 https://
// 网易云接口经常返回 http:// 开头的链接，苹果 iOS 默认会拦截不安全的 http 请求，必须改成 https://
+ (nullable NSString *)httpsURLStringFromString:(nullable NSString *)urlString {
    if (urlString.length == 0) {
        return nil;
    }
    if ([urlString hasPrefix:@"http://"]) {
        return [@"https://" stringByAppendingString:[urlString substringFromIndex:7]];
    }
    return urlString;
}

// 为请求添加参数,使网易云服务器返回小图
+ (nullable NSURL *)imageURLWithString:(nullable NSString *)urlString size:(NSInteger)pixelSize {
    NSString *https = [self httpsURLStringFromString:urlString];
    if (https.length == 0) {
        return nil;
    }
    if (pixelSize > 0 && [https containsString:@"music.126.net"] && ![https containsString:@"param="]) {
        NSString *sep = [https containsString:@"?"] ? @"&" : @"?";
        https = [NSString stringWithFormat:@"%@%@param=%ldy%ld", https, sep, (long)pixelSize, (long)pixelSize];
    }
    return [NSURL URLWithString:https];
}

// 将毫秒转换为分: 秒
+ (NSString *)formatMilliseconds:(NSInteger)milliseconds {
    if (milliseconds <= 0) {
        return @"0:00";
    }
    return [self formatSeconds:(milliseconds / 1000.0)];
}


// 将秒转换为 分: 秒
+ (NSString *)formatSeconds:(NSTimeInterval)seconds {
    if (isnan(seconds) || isinf(seconds) || seconds < 0) {
        return @"0:00";
    }
    NSInteger total = (NSInteger)floor(seconds);
    NSInteger mins = total / 60;
    NSInteger secs = total % 60;
    return [NSString stringWithFormat:@"%ld:%02ld", (long)mins, (long)secs];
}


// 将超长的播放量缩写成  万 / 亿
+ (NSString *)formatPlayCount:(long long)playCount {
    if (playCount >= 100000000) {
        return [NSString stringWithFormat:@"%.1f亿", playCount / 100000000.0];
    }
    if (playCount >= 10000) {
        return [NSString stringWithFormat:@"%lld万", playCount / 10000];
    }
    return [NSString stringWithFormat:@"%lld", MAX(0, playCount)];
}

@end
