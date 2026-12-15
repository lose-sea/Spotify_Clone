//
//  SCLyricParser.m
//  SpotifyClone
//

//  【架构定位】Models 模型层 - LRC 歌词正则解析、时间轴排序与双语合并实现。
//

#import "SCLyricParser.h"

@implementation SCLyricParser

/// 分别解析原文 LRC 与翻译 LRC，并通过 0.1 秒精度量化键将译文挂载到对应原文行上
+ (SCLyricModel *)parseWithSongId:(NSString *)songId
                         lrcText:(nullable NSString *)lrcText
                translatedLrcText:(nullable NSString *)tlyricText {
    SCLyricModel *model = [[SCLyricModel alloc] init];
    model.songId = songId ?: @"";

    NSArray<SCLyricLine *> *mainLines = [self parseRawLrc:lrcText];
    if (tlyricText.length > 0 && mainLines.count > 0) {
        NSArray<SCLyricLine *> *transLines = [self parseRawLrc:tlyricText];
        NSMutableDictionary<NSNumber *, NSString *> *transMap = [NSMutableDictionary dictionaryWithCapacity:transLines.count];
        // 为什么用 llround(timestamp * 10.0) 做 Key，而不用原始 double？
        // 因为浮点数直接作为字典 Key 存在精度误差，且网易云原文与翻译歌词的时间戳常有几十毫秒的微小偏差（如 .23 vs .25），
        // 量化到 100ms（0.1 秒）桶内匹配可显著提高双语对齐命中率
        for (SCLyricLine *line in transLines) {
            NSInteger key = (NSInteger)llround(line.timestamp * 10.0);
            transMap[@(key)] = line.text;
        }
        for (SCLyricLine *line in mainLines) {
            NSInteger key = (NSInteger)llround(line.timestamp * 10.0);
            line.translatedText = transMap[@(key)];
        }
    }

    model.lines = mainLines;
    return model;
}



/// 解析单份原始 LRC 文本：支持单行多标签（如 "[00:12.34][01:05.67]副歌"）并按时间戳升序排列
+ (NSArray<SCLyricLine *> *)parseRawLrc:(nullable NSString *)rawText {
    if (rawText.length == 0) {
        return @[];
    }

    // 正则拆解：\[(\d{1,2}):(\d{2})(?:\.(\d{1,3}))?\]
    // - 捕获组 1：1~2 位分钟数
    // - 捕获组 2：2 位秒数
    // - (?:...)?：非捕获可选分组，匹配小数点后的 1~3 位毫秒/厘秒（部分歌词没有小数部分也能兼容）
    NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:@"\\[(\\d{1,2}):(\\d{2})(?:\\.(\\d{1,3}))?\\]"       // 正则表达式
                                                                           options:0        // 匹配选项,0表示默认选项
                                                                             error:nil];    // 错误输出指针
    NSMutableArray<SCLyricLine *> *parsed = [NSMutableArray array];
    // [NSCharacterSet newlineCharacterSet] 获取系统内置的换行字符集
    // componentsSeparatedByCharactersInSet NSString的分割方式,只要遇到字符集合里的任意一个换行字符就切一刀,切出来的每一句都按顺序装进 NSArray<NSString *> 返回
    NSArray<NSString *> *rows = [rawText componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]];

    for (NSString *row in rows) {
        // 把匹配到的所有的时间标签都放进 matches
        NSArray<NSTextCheckingResult *> *matches = [regex matchesInString:row options:0 range:NSMakeRange(0, row.length)];
        if (matches.count == 0) {
            continue;
        }
        NSTextCheckingResult *lastMatch = matches.lastObject;
        // range.location  最后一个时间标签开始的下标
        // + lastMatch.length  副歌词开始的下标
        NSUInteger textStart = lastMatch.range.location + lastMatch.range.length;
        NSString *lyricText = textStart < row.length ? [[row substringFromIndex:textStart] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] : @"";
        if (lyricText.length == 0) {
            continue;
        }

        // 遍历该行所有时间标签（兼容同一句歌词在副歌重复处共用多个时间标签的 LRC 语法），为每个时间戳拆出独立的 SCLyricLine
        for (NSTextCheckingResult *match in matches) {
            NSInteger minutes = [[row substringWithRange:[match rangeAtIndex:1]] integerValue];
            NSInteger seconds = [[row substringWithRange:[match rangeAtIndex:2]] integerValue];
            double fraction = 0.0;
            NSRange fracRange = [match rangeAtIndex:3];
            if (fracRange.location != NSNotFound) {
                NSString *fracStr = [row substringWithRange:fracRange];
                // 必须按小数位数分别除 10/100/1000（例如 .5 是 0.5 秒而非 0.005 秒，.50 是 0.50 秒）
                if (fracStr.length == 1) fraction = fracStr.doubleValue / 10.0;
                else if (fracStr.length == 2) fraction = fracStr.doubleValue / 100.0;
                else fraction = fracStr.doubleValue / 1000.0;
            }
            SCLyricLine *line = [[SCLyricLine alloc] init];
            line.timestamp = minutes * 60.0 + seconds + fraction;
            line.text = lyricText;
            [parsed addObject:line];
        }
    }

    // 展开多时间戳后顺序可能乱序，必须按 timestamp 严格升序排序，保证 SCLyricModel 二分查找的正确性
    [parsed sortUsingComparator:^NSComparisonResult(SCLyricLine *a, SCLyricLine *b) {
        if (a.timestamp < b.timestamp) return NSOrderedAscending;
        if (a.timestamp > b.timestamp) return NSOrderedDescending;
        return NSOrderedSame;
    }];

    return [parsed copy];
}

@end
