//
//  SCArtistModel.m
//  SpotifyClone
//

//  【架构定位】Models 模型层 - 艺人 YYModel 字段映射与清洗实现。
//

#import "SCArtistModel.h"
#import "../Utils/SCURLHelper.h"

@implementation SCArtistModel

/// YYModel 字段映射：支持多候选 key 数组（先读 picUrl，若为空再读 img1v1Url 方形头像兜底）
+ (NSDictionary<NSString *, id> *)modelCustomPropertyMapper {
    return @{
        @"artistId": @"id",
        @"avatarURL": @[@"picUrl", @"img1v1Url"],
        @"musicCount": @"musicSize",
        @"albumCount": @"albumSize"
    };
}

/// YYModel 数据清洗与有效性校验（确保 ID、头像 HTTPS 与简介非空）
- (BOOL)modelCustomTransformFromDictionary:(NSDictionary *)dic {
    if (self.artistId.length == 0 && dic[@"id"]) {
        self.artistId = [NSString stringWithFormat:@"%@", dic[@"id"]];
    }
    self.avatarURL = [SCURLHelper httpsURLStringFromString:self.avatarURL] ?: @"";
    if (self.briefDesc.length == 0) self.briefDesc = @"";
    return self.artistId.length > 0 && self.name.length > 0;
}

@end
