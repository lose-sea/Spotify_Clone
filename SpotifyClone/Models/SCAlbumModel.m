//
//  SCAlbumModel.m
//  SpotifyClone
//

#import "SCAlbumModel.h"
#import "../Utils/SCURLHelper.h"

@implementation SCAlbumModel

+ (NSDictionary<NSString *, id> *)modelCustomPropertyMapper {
    return @{
        @"albumId": @"id",
        @"coverURL": @"picUrl",
        @"desc": @"description",
        @"songCount": @"size"
    };
}

- (BOOL)modelCustomTransformFromDictionary:(NSDictionary *)dic {
    if (self.albumId.length == 0 && dic[@"id"]) {
        self.albumId = [NSString stringWithFormat:@"%@", dic[@"id"]];
    }
    NSDictionary *artist = [dic[@"artist"] isKindOfClass:[NSDictionary class]] ? dic[@"artist"] : nil;
    if (!artist && [dic[@"artists"] isKindOfClass:[NSArray class]]) {
        artist = [dic[@"artists"] firstObject];
    }
    if ([artist isKindOfClass:[NSDictionary class]]) {
        if (artist[@"id"]) self.artistId = [NSString stringWithFormat:@"%@", artist[@"id"]];
        if ([artist[@"name"] isKindOfClass:[NSString class]]) self.artistName = artist[@"name"];
    }
    self.coverURL = [SCURLHelper httpsURLStringFromString:self.coverURL] ?: @"";
    if (self.artistName.length == 0) self.artistName = @"未知艺人";
    if (self.artistId.length == 0) self.artistId = @"";
    if (self.desc.length == 0) self.desc = @"";
    return self.albumId.length > 0 && self.name.length > 0;
}

@end
