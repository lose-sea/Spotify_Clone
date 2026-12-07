//
//  SCLyricModel.h
//  SpotifyClone
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN


// 单行歌词
@interface SCLyricLine : NSObject
// NSTimeInterval 事Foundation框架用来表示时间长度的时间戳的类型,本质是 double
@property (nonatomic, assign) NSTimeInterval timestamp; // 这句歌词什么时候开始唱
@property (nonatomic, copy) NSString *text;     // 原歌词正文
@property (nonatomic, copy, nullable) NSString *translatedText;     // 对应的翻译歌词,没有翻译就是nil

@end


// 整首歌词
@interface SCLyricModel : NSObject

@property (nonatomic, copy) NSString *songId;   // 归属哪首歌
@property (nonatomic, copy) NSArray<SCLyricLine *> *lines;  // 严格从小到大排好序的所有歌词行

/// 二分查找给定播放时间对应的当前歌词行下标（无匹配返回 NSNotFound）
- (NSInteger)lineIndexForTime:(NSTimeInterval)currentTime;

@end

NS_ASSUME_NONNULL_END
