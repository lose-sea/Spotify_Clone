//
//  SCLyricModel.h
//  SpotifyClone
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface SCLyricLine : NSObject

@property (nonatomic, assign) NSTimeInterval timestamp; // 秒
@property (nonatomic, copy) NSString *text;
@property (nonatomic, copy, nullable) NSString *translatedText;

@end

@interface SCLyricModel : NSObject

@property (nonatomic, copy) NSString *songId;
@property (nonatomic, copy) NSArray<SCLyricLine *> *lines;

/// 二分查找给定播放时间对应的当前歌词行下标（无匹配返回 NSNotFound）
- (NSInteger)lineIndexForTime:(NSTimeInterval)currentTime;

@end

NS_ASSUME_NONNULL_END
