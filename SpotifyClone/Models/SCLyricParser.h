//
//  SCLyricParser.h
//  SpotifyClone
//
//  标准 LRC 歌词解析器（支持 [mm:ss.SS] / [mm:ss.SSS] 及同一行多时间戳，并合并翻译歌词）。
//

//  【架构定位】Models 模型层 - LRC 歌词文本解析器。
//  标准 LRC 歌词解析器（支持 [mm:ss.SS] / [mm:ss.SSS] 及同一行多时间戳，并合并翻译歌词）。
//  【调用方】SCMusicService / 播放器在拉取 /lyric 接口返回后调用本类生成 SCLyricModel。
//

#import <Foundation/Foundation.h>
#import "SCLyricModel.h"

NS_ASSUME_NONNULL_BEGIN

@interface SCLyricParser : NSObject

/// 将原始 LRC 字符串与翻译 LRC 字符串解析合并为有序的 SCLyricModel
/// @param songId 关联歌曲 ID
/// @param lrcText 网易云 lrc.lyric 原文歌词字符串
/// @param tlyricText 网易云 tlyric.lyric 中文翻译歌词字符串（可为 nil）
+ (SCLyricModel *)parseWithSongId:(NSString *)songId
                         lrcText:(nullable NSString *)lrcText
                translatedLrcText:(nullable NSString *)tlyricText;

@end

NS_ASSUME_NONNULL_END
