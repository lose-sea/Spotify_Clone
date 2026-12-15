//
//  SCLyricModel.h
//  SpotifyClone
//

//  【架构定位】Models 模型层 - 结构化歌词数据模型。
//  【核心职责】承载单行歌词（时间戳 + 原文 + 可选译文）及整首歌的有序歌词数组，提供 O(log N) 二分查找当前歌词行能力。
//  【调用方】SCLyricParser 负责构造，SCFullPlayerViewController / 歌词卡片 View 负责读取并同步滚动高亮。
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN


// 单行歌词
@interface SCLyricLine : NSObject
// NSTimeInterval 事Foundation框架用来表示时间长度的时间戳的类型,本质是 double
@property (nonatomic, assign) NSTimeInterval timestamp; // 这句歌词什么时候开始唱（单位：秒）
@property (nonatomic, copy) NSString *text;     // 原歌词正文
@property (nonatomic, copy, nullable) NSString *translatedText;     // 对应的翻译歌词,没有翻译就是nil

@end


// 整首歌词
@interface SCLyricModel : NSObject

@property (nonatomic, copy) NSString *songId;   // 归属哪首歌
@property (nonatomic, copy) NSArray<SCLyricLine *> *lines;  // 严格从小到大排好序的所有歌词行（二分查找的前提条件）

/// 二分查找给定播放时间对应的当前歌词行下标（无匹配返回 NSNotFound）
/// @param currentTime 当前播放器进度（秒）
- (NSInteger)lineIndexForTime:(NSTimeInterval)currentTime;

@end

NS_ASSUME_NONNULL_END
