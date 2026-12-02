//
//  SCSearchService.h
//  SpotifyClone
//
//  基于 /cloudsearch、/search/suggest、/search/hot/detail 的真实搜索服务（支持请求取消与分页）。
//

#import <Foundation/Foundation.h>
#import "../Models/SCSongModel.h"
#import "../Models/SCAlbumModel.h"
#import "../Models/SCArtistModel.h"
#import "../Models/SCPlaylistModel.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, SCSearchType) {
    SCSearchTypeSong     = 1,
    SCSearchTypeAlbum    = 10,
    SCSearchTypeArtist   = 100,
    SCSearchTypePlaylist = 1000
};

@interface SCSearchService : NSObject

- (void)cancelCurrentSearch;

- (void)searchWithKeyword:(NSString *)keyword
                     type:(SCSearchType)type
                    limit:(NSInteger)limit
                   offset:(NSInteger)offset
               completion:(void (^)(NSArray * _Nullable items, BOOL hasMore, NSError * _Nullable error))completion;

- (void)fetchSuggestionsForKeyword:(NSString *)keyword
                        completion:(void (^)(NSArray<NSString *> * _Nullable suggestions, NSError * _Nullable error))completion;

+ (void)fetchHotSearchWordsWithCompletion:(void (^)(NSArray<NSString *> * _Nullable hotWords, NSError * _Nullable error))completion;

@end

NS_ASSUME_NONNULL_END
