//
//  SCArtistModel.m
//  SpotifyClone
//

#import "SCArtistModel.h"
#import "../Utils/SCURLHelper.h"

@implementation SCArtistModel

+ (NSDictionary<NSString *, id> *)modelCustomPropertyMapper {
    return @{
        @"artistId": @"id",
        @"avatarURL": @[@"picUrl", @"img1v1Url"],
        @"musicCount": @"musicSize",
        @"albumCount": @"albumSize"
    };
}

- (BOOL)modelCustomTransformFromDictionary:(NSDictionary *)dic {
    if (self.artistId.length == 0 && dic[@"id"]) {
        self.artistId = [NSString stringWithFormat:@"%@", dic[@"id"]];
    }
    self.avatarURL = [SCURLHelper httpsURLStringFromString:self.avatarURL] ?: @"";
    if (self.briefDesc.length == 0) self.briefDesc = @"";
    return self.artistId.length > 0 && self.name.length > 0;
}

@end
