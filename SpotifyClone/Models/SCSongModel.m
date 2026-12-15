//
//  SCSongModel.m
//  SpotifyClone
//

//  【架构定位】Models 模型层 - 歌曲 YYModel 多接口结构兼容与清洗实现。
//

#import "SCSongModel.h"
#import "../Utils/SCURLHelper.h"

@implementation SCSongModel


// YYModel 协议方法:
// +modelCustomPropertyMapper
// -modelCustomTransformFromDictionary: 

// 解决“后端 JSON 键名和 OC 属性名不一致”的问题
+ (NSDictionary<NSString *, id> *)modelCustomPropertyMapper {
    return @{
        @"songId": @"id",   // 将JSON数据中的id映射到Model的songId
        @"durationMs": @[@"dt", @"duration"]    // 多 key 备选,按照顺序取第一个有值的key
    };
}

// YYModel 自动完成基础映射之后，会自动回调这个方法
// 作用: 在常规自动赋值之后, 进行二次加工或者数据合法性校验
// 教学重点：网易云不同接口返回的歌曲 JSON 结构差异很大：
// - /cloudsearch、/song/detail、/playlist/track/all：歌手在 ar 数组，专辑在 al 字典，时长在 dt
// - /personalized/newsong（首页推荐新歌）：歌手和专辑嵌套在 dic[@"song"] 内，且键名为 artists / album / duration，封面在外层 picUrl
- (BOOL)modelCustomTransformFromDictionary:(NSDictionary *)dic {
    // 若 JSON 中的 id 为 NSNumber 且未自动转字符串，兜底格式化为 NSString
    if (self.songId.length == 0 && dic[@"id"]) {
        self.songId = [NSString stringWithFormat:@"%@", dic[@"id"]];
    }

    // 1) 兼容 /personalized/newsong 外层嵌套的 song 字段
    NSDictionary *nestedSong = [dic[@"song"] isKindOfClass:[NSDictionary class]] ? dic[@"song"] : nil;
    if (nestedSong) {
        if (self.durationMs <= 0 && [nestedSong[@"duration"] respondsToSelector:@selector(integerValue)]) {
            // 取出歌曲的持续时间
            self.durationMs = [nestedSong[@"duration"] integerValue];
        }
        if ([nestedSong[@"fee"] respondsToSelector:@selector(integerValue)]) {
            self.fee = [nestedSong[@"fee"] integerValue];
        }
    }

    // 2) 解析歌手列表（兼容 ar 与 artists；支持多位合唱艺人拼接为 "周杰伦 / 费玉清"）
    NSArray *artists = dic[@"ar"];
    
    if (![artists isKindOfClass:[NSArray class]]) {
        artists = dic[@"artists"];
    }
    
    if (![artists isKindOfClass:[NSArray class]] && nestedSong) {
        artists = nestedSong[@"artists"];
    }
    
    if ([artists isKindOfClass:[NSArray class]] && artists.count > 0) {
        NSMutableArray<NSString *> *names = [NSMutableArray array];
        for (NSDictionary *ar in artists) {
            if (![ar isKindOfClass:[NSDictionary class]]) continue;
            // 取第一位有效歌手的 ID 作为主歌手 ID（用于跳转到歌手详情页）
            if (self.artistId.length == 0 && ar[@"id"]) {
                self.artistId = [NSString stringWithFormat:@"%@", ar[@"id"]];
            }
            NSString *n = ar[@"name"];
            if ([n isKindOfClass:[NSString class]] && n.length > 0) {
                [names addObject:n];
            }
        }
        if (names.count > 0) {
            self.artistName = [names componentsJoinedByString:@" / "];
        }
    }

    // 3) 解析专辑与封面（兼容 al、album 与外层 picUrl）
    NSDictionary *album = [dic[@"al"] isKindOfClass:[NSDictionary class]] ? dic[@"al"] : nil;
    if (!album && [dic[@"album"] isKindOfClass:[NSDictionary class]]) {
        album = dic[@"album"];
    }
    if (!album && nestedSong && [nestedSong[@"album"] isKindOfClass:[NSDictionary class]]) {
        album = nestedSong[@"album"];
    }
    
    if (album) {
        if (album[@"id"]) {
            self.albumId = [NSString stringWithFormat:@"%@", album[@"id"]];
        }
        if ([album[@"name"] isKindOfClass:[NSString class]]) {
            self.albumName = album[@"name"];
        }
        if ([album[@"picUrl"] isKindOfClass:[NSString class]] && [album[@"picUrl"] length] > 0) {
            self.coverURL = [SCURLHelper httpsURLStringFromString:album[@"picUrl"]];
        }
    }
    
    // 若专辑内无封面（如 /personalized/newsong），回退读取最外层的 picUrl
    if (self.coverURL.length == 0 && [dic[@"picUrl"] isKindOfClass:[NSString class]]) {
        self.coverURL = [SCURLHelper httpsURLStringFromString:dic[@"picUrl"]];
    }

    // 兜底空字符串防止入库 WCDB 或展示 UI 时遇到 nil
    if (self.artistName.length == 0) self.artistName = @"未知艺人";
    if (self.albumName.length == 0) self.albumName = @"";
    if (self.artistId.length == 0) self.artistId = @"";
    if (self.albumId.length == 0) self.albumId = @"";
    if (self.coverURL.length == 0) self.coverURL = @"";

    // 返回 YES 表示该 JSON 对象合法有效；返回 NO 时 YYModel 会自动跳过该条目
    return self.songId.length > 0 && self.name.length > 0;
}

@end
