//
//  SCCommentModel.m
//  SpotifyClone
//

#import "SCCommentModel.h"

@implementation SCCommentUserModel

+ (NSDictionary<NSString *, id> *)modelCustomPropertyMapper {
    return @{
        @"userId": @"userId",
        @"avatarURL": @"avatarUrl"
    };
}

@end

@implementation SCCommentModel

+ (NSDictionary<NSString *, id> *)modelCustomPropertyMapper {
    return @{
        @"commentId": @"commentId",
        @"likedCount": @"likedCount",
        @"timeText": @"timeStr",
        @"beReplied": @"beReplied"
    };
}

+ (NSDictionary<NSString *, id> *)modelContainerPropertyGenericClass {
    return @{
        @"beReplied": [SCCommentModel class]
    };
}

@end

@implementation SCCommentPage
@end
