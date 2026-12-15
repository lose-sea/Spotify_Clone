//
//  SCURLHelper.m
//  SpotifyClone
//

//  【架构定位】Utils 工具层 - URL 协议升级、CDN 缩略图裁剪及播放数值格式化实现。
//

#import "SCURLHelper.h"

@implementation SCURLHelper

// 将 http:// 改为 https://
// 网易云接口经常返回 http:// 开头的链接，苹果 iOS 默认（ATS，App Transport Security）会拦截不安全的 http 请求，必须改成 https://
+ (nullable NSString *)httpsURLStringFromString:(nullable NSString *)urlString {
    if (urlString.length == 0) {
        return nil;
    }
    if ([urlString hasPrefix:@"http://"]) {
        // 去掉前 7 个字符 @"http://"，替换为 @"https://"
        return [@"https://" stringByAppendingString:[urlString substringFromIndex:7]];
    }
    return urlString;
}

// 为请求添加参数,使网易云服务器返回小图
// 原因：网易云原图动辄 2000x2000 以上（数 MB），列表缩略图只需 160~300px，直接请求原图会浪费流量、拖慢解码并导致内存暴涨
+ (nullable NSURL *)imageURLWithString:(nullable NSString *)urlString size:(NSInteger)pixelSize {
    NSString *https = [self httpsURLStringFromString:urlString];
    if (https.length == 0) {
        return nil;
    }
    // 仅对网易云图床（music.126.net）且尚未携带 param= 的链接追加 ?param=WyH 裁剪参数
    if (pixelSize > 0 && [https containsString:@"music.126.net"] && ![https containsString:@"param="]) {
        // 兼容原本已带 query 参数（含 ?）的 URL，避免拼出两个问号导致 URL 非法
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
    // 必须防御 NaN（AVPlayerItem 未加载完成时 CMTimeGetSeconds 常返回 kCMTimeIndefinite -> NaN）与无穷大，否则强转 NSInteger 会产生未定义行为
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
