//
//  SCPlaylistModel.m
//  SpotifyClone
//

#import "SCPlaylistModel.h"
#import "../Utils/SCURLHelper.h"

@implementation SCPlaylistModel

+ (NSDictionary<NSString *, id> *)modelCustomPropertyMapper {
    return @{
        @"playlistId": @"id",
        @"coverURL": @[@"coverImgUrl", @"picUrl"],
        @"desc": @[@"description", @"copywriter"]
    };
}

- (BOOL)modelCustomTransformFromDictionary:(NSDictionary *)dic {
    if (self.playlistId.length == 0 && dic[@"id"]) {
        self.playlistId = [NSString stringWithFormat:@"%@", dic[@"id"]];
    }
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
