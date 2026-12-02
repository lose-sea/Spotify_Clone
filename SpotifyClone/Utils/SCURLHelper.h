//
//  SCURLHelper.h
//  SpotifyClone
//
//  网易云资源 URL 规范化（http -> https、?param=WxH 裁剪）与常用时长/播放量格式化工具。
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface SCURLHelper : NSObject

/// 将 http:// 升级为 https://（实测 *.music.126.net 图片与音频 CDN 均支持 HTTP/2 HTTPS）
+ (nullable NSString *)httpsURLStringFromString:(nullable NSString *)urlString;

/// 为网易云封面图升级 HTTPS 并拼接 ?param=宽y高 裁剪参数（如 200x200 省流 94%）
+ (nullable NSURL *)imageURLWithString:(nullable NSString *)urlString size:(NSInteger)pixelSize;

/// 毫秒转 mm:ss 格式（如 231586 -> @"3:51"）
+ (NSString *)formatMilliseconds:(NSInteger)milliseconds;

/// 秒数转 mm:ss 格式（如 95.2 -> @"1:35"）
+ (NSString *)formatSeconds:(NSTimeInterval)seconds;

/// 播放量缩写（如 44972404 -> @"4497万"）
+ (NSString *)formatPlayCount:(long long)playCount;

@end

NS_ASSUME_NONNULL_END
