//
//  SCCommentService.m
//  SpotifyClone
//

#import "SCCommentService.h"
#import "SCNetworkManager.h"
#import <YYModel/YYModel.h>

static NSString *const SCCommentMusicPath = @"/comment/music";

@implementation SCCommentService

+ (void)fetchCommentsForSongId:(NSString *)songId
                         limit:(NSInteger)limit
                        offset:(NSInteger)offset
                    completion:(void (^)(SCCommentPage * _Nullable page, NSError * _Nullable error))completion {
    if (songId.length == 0) {
        NSError *error = [NSError errorWithDomain:@"com.spotifyclone.comment"
                                             code:400
                                         userInfo:@{NSLocalizedDescriptionKey: @"缺少歌曲 ID，无法加载评论"}];
        if (completion) completion(nil, error);
        return;
    }

    NSDictionary *parameters = @{
        @"id": songId,
        @"limit": @(MAX(1, limit)),
        @"offset": @(MAX(0, offset))
    };

    [[SCNetworkManager sharedManager] GET:SCCommentMusicPath
                                parameters:parameters
                                   success:^(NSDictionary *responseObject) {
        NSArray *rawComments = [responseObject[@"comments"] isKindOfClass:[NSArray class]]
            ? responseObject[@"comments"] : @[];
        SCCommentPage *page = [[SCCommentPage alloc] init];
        page.comments = [NSArray yy_modelArrayWithClass:[SCCommentModel class] json:rawComments] ?: @[];
        page.total = [responseObject[@"total"] integerValue];
        page.hasMore = [responseObject[@"more"] boolValue];
        if (completion) completion(page, nil);
    }
                                   failure:^(NSError *error) {
        if (completion) completion(nil, error);
    }];
}

@end
