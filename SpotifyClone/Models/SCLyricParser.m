//
//  SCLyricParser.m
//  SpotifyClone
//

#import "SCLyricParser.h"

@implementation SCLyricParser

+ (SCLyricModel *)parseWithSongId:(NSString *)songId
                         lrcText:(nullable NSString *)lrcText
                translatedLrcText:(nullable NSString *)tlyricText {
    SCLyricModel *model = [[SCLyricModel alloc] init];
    model.songId = songId ?: @"";

    NSArray<SCLyricLine *> *mainLines = [self parseRawLrc:lrcText];
    if (tlyricText.length > 0 && mainLines.count > 0) {
        NSArray<SCLyricLine *> *transLines = [self parseRawLrc:tlyricText];
        NSMutableDictionary<NSNumber *, NSString *> *transMap = [NSMutableDictionary dictionaryWithCapacity:transLines.count];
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



+ (NSArray<SCLyricLine *> *)parseRawLrc:(nullable NSString *)rawText {
    if (rawText.length == 0) {
        return @[];
    }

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

        for (NSTextCheckingResult *match in matches) {
            NSInteger minutes = [[row substringWithRange:[match rangeAtIndex:1]] integerValue];
            NSInteger seconds = [[row substringWithRange:[match rangeAtIndex:2]] integerValue];
            double fraction = 0.0;
            NSRange fracRange = [match rangeAtIndex:3];
            if (fracRange.location != NSNotFound) {
                NSString *fracStr = [row substringWithRange:fracRange];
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

    [parsed sortUsingComparator:^NSComparisonResult(SCLyricLine *a, SCLyricLine *b) {
        if (a.timestamp < b.timestamp) return NSOrderedAscending;
        if (a.timestamp > b.timestamp) return NSOrderedDescending;
        return NSOrderedSame;
    }];

    return [parsed copy];
}

@end
