//
//  SCSongModel.m
//  SpotifyClone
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

// YYModel 完成自动映射之后,会自动回调这个方法
// 作用: 在常规自动赋值之后, 进行二次加工或者数据合法性校验,
- (BOOL)modelCustomTransformFromDictionary:(NSDictionary *)dic {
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

    // 2) 解析歌手列表（兼容 ar 与 artists）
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
    
    if (self.coverURL.length == 0 && [dic[@"picUrl"] isKindOfClass:[NSString class]]) {
        self.coverURL = [SCURLHelper httpsURLStringFromString:dic[@"picUrl"]];
    }

    if (self.artistName.length == 0) self.artistName = @"未知艺人";
    if (self.albumName.length == 0) self.albumName = @"";
    if (self.artistId.length == 0) self.artistId = @"";
    if (self.albumId.length == 0) self.albumId = @"";
    if (self.coverURL.length == 0) self.coverURL = @"";

    return self.songId.length > 0 && self.name.length > 0;
}

@end
