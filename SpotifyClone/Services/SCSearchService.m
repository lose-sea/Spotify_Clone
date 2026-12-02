//
//  SCSearchService.m
//  SpotifyClone
//

#import "SCSearchService.h"
#import "SCNetworkManager.h"
#import "SCAPIConstants.h"
#import <YYModel/YYModel.h>

@interface SCSearchService ()

@property (nonatomic, weak, nullable) NSURLSessionDataTask *activeSearchTask;
@property (nonatomic, weak, nullable) NSURLSessionDataTask *activeSuggestTask;

@end

@implementation SCSearchService

- (void)cancelCurrentSearch {
    [self.activeSearchTask cancel];
    self.activeSearchTask = nil;
}

- (void)searchWithKeyword:(NSString *)keyword
                     type:(SCSearchType)type
                    limit:(NSInteger)limit
                   offset:(NSInteger)offset
               completion:(void (^)(NSArray * _Nullable, BOOL, NSError * _Nullable))completion {
    [self.activeSearchTask cancel];
    if (keyword.length == 0) {
        if (completion) completion(@[], NO, nil);
        return;
    }

    NSDictionary *params = @{
        @"keywords": keyword,
        @"type": @(type),
        @"limit": @(limit),
        @"offset": @(offset)
    };

    self.activeSearchTask = [[SCNetworkManager sharedManager] GET:SCAPIPathCloudSearch
                                                       parameters:params
                                                          success:^(NSDictionary *res) {
        NSDictionary *result = [res[@"result"] isKindOfClass:[NSDictionary class]] ? res[@"result"] : @{};
        NSArray *items = @[];
        NSInteger totalCount = 0;

        switch (type) {
            case SCSearchTypeSong:
                items = [NSArray yy_modelArrayWithClass:[SCSongModel class] json:result[@"songs"]] ?: @[];
                totalCount = [result[@"songCount"] integerValue];
                break;
            case SCSearchTypeAlbum:
                items = [NSArray yy_modelArrayWithClass:[SCAlbumModel class] json:result[@"albums"]] ?: @[];
                totalCount = [result[@"albumCount"] integerValue];
                break;
            case SCSearchTypeArtist:
                items = [NSArray yy_modelArrayWithClass:[SCArtistModel class] json:result[@"artists"]] ?: @[];
                totalCount = [result[@"artistCount"] integerValue];
                break;
            case SCSearchTypePlaylist:
                items = [NSArray yy_modelArrayWithClass:[SCPlaylistModel class] json:result[@"playlists"]] ?: @[];
                totalCount = [result[@"playlistCount"] integerValue];
                break;
        }

        BOOL hasMore = (offset + (NSInteger)items.count) < totalCount && items.count > 0;
        if (completion) completion(items, hasMore, nil);
    } failure:^(NSError *error) {
        if (error.code == NSURLErrorCancelled) {
            return;
        }
        if (completion) completion(nil, NO, error);
    }];
}

- (void)fetchSuggestionsForKeyword:(NSString *)keyword
                        completion:(void (^)(NSArray<NSString *> * _Nullable, NSError * _Nullable))completion {
    [self.activeSuggestTask cancel];
    if (keyword.length == 0) {
        if (completion) completion(@[], nil);
        return;
    }
    NSDictionary *params = @{@"keywords": keyword, @"type": @"mobile"};
    self.activeSuggestTask = [[SCNetworkManager sharedManager] GET:SCAPIPathSearchSuggest
                                                        parameters:params
                                                           success:^(NSDictionary *res) {
        NSDictionary *result = [res[@"result"] isKindOfClass:[NSDictionary class]] ? res[@"result"] : @{};
        NSArray *matches = [result[@"allMatch"] isKindOfClass:[NSArray class]] ? result[@"allMatch"] : @[];
        NSMutableArray<NSString *> *words = [NSMutableArray array];
        for (NSDictionary *m in matches) {
            if ([m[@"keyword"] isKindOfClass:[NSString class]]) {
                [words addObject:m[@"keyword"]];
            }
        }
        if (completion) completion(words, nil);
    } failure:^(NSError *error) {
        if (error.code == NSURLErrorCancelled) return;
        if (completion) completion(nil, error);
    }];
}

+ (void)fetchHotSearchWordsWithCompletion:(void (^)(NSArray<NSString *> * _Nullable, NSError * _Nullable))completion {
    [[SCNetworkManager sharedManager] GET:SCAPIPathSearchHotDetail parameters:nil success:^(NSDictionary *res) {
        NSArray *data = [res[@"data"] isKindOfClass:[NSArray class]] ? res[@"data"] : @[];
        NSMutableArray<NSString *> *words = [NSMutableArray array];
        for (NSDictionary *item in data) {
            if ([item[@"searchWord"] isKindOfClass:[NSString class]]) {
                [words addObject:item[@"searchWord"]];
                if (words.count >= 12) break;
            }
        }
        if (completion) completion(words, nil);
    } failure:^(NSError *error) {
        if (completion) completion(nil, error);
    }];
}

@end
