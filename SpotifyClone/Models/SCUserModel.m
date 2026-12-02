//
//  SCUserModel.m
//  SpotifyClone
//

#import "SCUserModel.h"

@implementation SCUserModel

- (NSString *)avatarInitial {
    if (self.isGuest) {
        return @"G";
    }
    NSString *source = self.nickname.length > 0 ? self.nickname : self.email;
    if (source.length == 0) {
        return @"U";
    }
    return [[source substringToIndex:1] uppercaseString];
}

@end
