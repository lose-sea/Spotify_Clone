//
//  SCURLHelper.h
//  SpotifyClone
//
//  【架构定位】Utils 工具层 - 媒体资源 URL 清洗与展示文本格式化工具。
//  网易云资源 URL 规范化（http -> https、?param=WxH 裁剪）与常用时长/播放量格式化工具。
//  【调用方】Models（YYModel 清洗封面图 URL）、Views/Cells（SDWebImage 加载封面、时长/播放量文案展示）、Player/Downloader。
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface SCURLHelper : NSObject

/// 将 http:// 升级为 https://（实测 *.music.126.net 图片与音频 CDN 均支持 HTTP/2 HTTPS，满足 iOS ATS 安全策略）
+ (nullable NSString *)httpsURLStringFromString:(nullable NSString *)urlString;

/// 为网易云封面图升级 HTTPS 并拼接 ?param=宽y高 裁剪参数（如 200x200 省流 94%，注意网易云参数分隔符是字母 y 而非 x）
/// @param urlString 原始图片 URL 字符串
/// @param pixelSize 目标正方形像素边长（传 <= 0 则只做 HTTPS 升级不拼接裁剪参数）
+ (nullable NSURL *)imageURLWithString:(nullable NSString *)urlString size:(NSInteger)pixelSize;

/// 毫秒转 mm:ss 格式（如 231586 -> @"3:51"）
+ (NSString *)formatMilliseconds:(NSInteger)milliseconds;

/// 秒数转 mm:ss 格式（如 95.2 -> @"1:35"）
+ (NSString *)formatSeconds:(NSTimeInterval)seconds;

/// 播放量缩写（如 44972404 -> @"4497万"，123000000 -> @"1.2亿"）
+ (NSString *)formatPlayCount:(long long)playCount;

@end

NS_ASSUME_NONNULL_END
