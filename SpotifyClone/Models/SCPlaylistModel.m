//
//  SCPlaylistModel.m
//  SpotifyClone
//

//  【架构定位】Models 模型层 - 歌单 YYModel 字段映射与清洗实现。
//

#import "SCPlaylistModel.h"
#import "../Utils/SCURLHelper.h"

@implementation SCPlaylistModel

/// YYModel 字段名映射：
/// - coverURL：歌单详情/搜索返回 coverImgUrl，推荐歌单返回 picUrl，使用数组按顺序兜底
/// - desc：详情返回 description，推荐接口返回 copywriter（推荐语）
+ (NSDictionary<NSString *, id> *)modelCustomPropertyMapper {
    return @{
        @"playlistId": @"id",
        @"coverURL": @[@"coverImgUrl", @"picUrl"],
        @"desc": @[@"description", @"copywriter"]
    };
}

/// YYModel 自动赋值后的二次加工：提取创建者昵称、清洗封面 HTTPS、补充默认值与有效性校验
- (BOOL)modelCustomTransformFromDictionary:(NSDictionary *)dic {
    if (self.playlistId.length == 0 && dic[@"id"]) {
        self.playlistId = [NSString stringWithFormat:@"%@", dic[@"id"]];
    }
    // 网易云把创建者信息包在嵌套字典 creator 里，先做类型安全检查再读取 nickname
    NSDictionary *creator = [dic[@"creator"] isKindOfClass:[NSDictionary class]] ? dic[@"creator"] : nil;
    if (creator && [creator[@"nickname"] isKindOfClass:[NSString class]]) {
        self.creatorName = creator[@"nickname"];
    }
    self.coverURL = [SCURLHelper httpsURLStringFromString:self.coverURL] ?: @"";
    if (self.creatorName.length == 0) self.creatorName = @"SpotifyClone 精选";
    if (self.desc.length == 0) self.desc = @"";
    if (self.userId.length == 0) self.userId = @"";
    return self.playlistId.length > 0 && self.name.length > 0;
}

@end
