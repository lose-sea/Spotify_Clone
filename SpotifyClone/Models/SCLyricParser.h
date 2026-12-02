//
//  SCLyricParser.h
//  SpotifyClone
//
//  标准 LRC 歌词解析器（支持 [mm:ss.SS] / [mm:ss.SSS] 及同一行多时间戳，并合并翻译歌词）。
//

#import <Foundation/Foundation.h>
#import "SCLyricModel.h"

NS_ASSUME_NONNULL_BEGIN

@interface SCLyricParser : NSObject

+ (SCLyricModel *)parseWithSongId:(NSString *)songId
                         lrcText:(nullable NSString *)lrcText
                translatedLrcText:(nullable NSString *)tlyricText;

@end

NS_ASSUME_NONNULL_END
