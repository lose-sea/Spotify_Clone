//
//  SCAlbumModel.m
//  SpotifyClone
//

//  【架构定位】Models 模型层 - 专辑 YYModel 字段映射与多接口结构兼容实现。
//

#import "SCAlbumModel.h"
#import "../Utils/SCURLHelper.h"

@implementation SCAlbumModel

/// YYModel 字段名映射：解决 JSON 键名与 OC 属性名不一致（如 id/picUrl/description/size）
+ (NSDictionary<NSString *, id> *)modelCustomPropertyMapper {
    return @{
        @"albumId": @"id",
        @"coverURL": @"picUrl",
        @"desc": @"description",
        @"songCount": @"size"
    };
}

/// YYModel 自动赋值后的二次清洗与结构兼容回调（返回 NO 会被 YYModel 自动从解析结果数组中丢弃）
- (BOOL)modelCustomTransformFromDictionary:(NSDictionary *)dic {
    // 兜底把数字型 id 强制转为字符串，避免部分场景下类型不匹配
    if (self.albumId.length == 0 && dic[@"id"]) {
        self.albumId = [NSString stringWithFormat:@"%@", dic[@"id"]];
    }
    // 兼容不同接口的歌手结构：详情接口常用单一字典 dic[@"artist"]，搜索接口常用数组 dic[@"artists"]
    NSDictionary *artist = [dic[@"artist"] isKindOfClass:[NSDictionary class]] ? dic[@"artist"] : nil;
    if (!artist && [dic[@"artists"] isKindOfClass:[NSArray class]]) {
        artist = [dic[@"artists"] firstObject];
    }
    if ([artist isKindOfClass:[NSDictionary class]]) {
        if (artist[@"id"]) self.artistId = [NSString stringWithFormat:@"%@", artist[@"id"]];
        if ([artist[@"name"] isKindOfClass:[NSString class]]) self.artistName = artist[@"name"];
    }
    // 统一升级为 HTTPS 并为可空字符串属性补默认值，消除业务层大量 nil 判空负担
    self.coverURL = [SCURLHelper httpsURLStringFromString:self.coverURL] ?: @"";
    if (self.artistName.length == 0) self.artistName = @"未知艺人";
    if (self.artistId.length == 0) self.artistId = @"";
    if (self.desc.length == 0) self.desc = @"";
    // 过滤掉无 id 或无名称的脏数据
    return self.albumId.length > 0 && self.name.length > 0;
}

@end
