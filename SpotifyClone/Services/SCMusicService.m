//
//  SCMusicService.m
//  SpotifyClone
//

#import "SCMusicService.h"
#import "SCNetworkManager.h"
#import "SCAPIConstants.h"
#import "../Utils/SCURLHelper.h"
#import "../Models/SCLyricParser.h"
#import <YYModel/YYModel.h>

@implementation SCHomeFeedPayload
@end

@implementation SCHomeMoreSection
@end

@implementation SCMusicService

+ (void)fetchHomeFeedWithCompletion:(void (^)(SCHomeFeedPayload * _Nullable, NSError * _Nullable))completion {
    dispatch_group_t group = dispatch_group_create();
    SCHomeFeedPayload *payload = [[SCHomeFeedPayload alloc] init];
    __block NSError *firstError = nil;
    __block NSInteger successCount = 0;

    // 1. 推荐歌单
    dispatch_group_enter(group);
    [[SCNetworkManager sharedManager] GET:SCAPIPathPersonalized parameters:@{@"limit": @14} success:^(NSDictionary *res) {
        NSArray *list = [NSArray yy_modelArrayWithClass:[SCPlaylistModel class] json:res[@"result"]] ?: @[];
        payload.quickPlaylists = list.count > 6 ? [list subarrayWithRange:NSMakeRange(0, 6)] : list;
        payload.recommendedPlaylists = list.count > 6 ? [list subarrayWithRange:NSMakeRange(6, list.count - 6)] : list;
        successCount++;
        dispatch_group_leave(group);
    } failure:^(NSError *error) {
        if (!firstError) firstError = error;
        dispatch_group_leave(group);
    }];

    // 2. 推荐新歌（「开始收听」&「为你推荐的热播歌曲」）
    dispatch_group_enter(group);
    [[SCNetworkManager sharedManager] GET:SCAPIPathPersonalizedNewSong parameters:@{@"limit": @12} success:^(NSDictionary *res) {
        payload.listenSongs = [NSArray yy_modelArrayWithClass:[SCSongModel class] json:res[@"result"]] ?: @[];
        successCount++;
        dispatch_group_leave(group);
    } failure:^(NSError *error) {
        if (!firstError) firstError = error;
        dispatch_group_leave(group);
    }];

    // 3. 热门歌手（「你最爱的艺人」）
    dispatch_group_enter(group);
    [[SCNetworkManager sharedManager] GET:SCAPIPathTopArtists parameters:@{@"limit": @10} success:^(NSDictionary *res) {
        payload.topArtists = [NSArray yy_modelArrayWithClass:[SCArtistModel class] json:res[@"artists"]] ?: @[];
        successCount++;
        dispatch_group_leave(group);
    } failure:^(NSError *error) {
        if (!firstError) firstError = error;
        dispatch_group_leave(group);
    }];

    // 4. 新碟上架（「收录你喜爱歌曲的专辑」）
    dispatch_group_enter(group);
    [[SCNetworkManager sharedManager] GET:SCAPIPathTopAlbum parameters:@{@"limit": @10} success:^(NSDictionary *res) {
        NSArray *raw = [res[@"weekData"] isKindOfClass:[NSArray class]] && [res[@"weekData"] count] > 0 ? res[@"weekData"] : res[@"monthData"];
        NSArray<SCAlbumModel *> *albums = [NSArray yy_modelArrayWithClass:[SCAlbumModel class] json:raw] ?: @[];
        payload.latestAlbums = albums.count > 10 ? [albums subarrayWithRange:NSMakeRange(0, 10)] : albums;
        successCount++;
        dispatch_group_leave(group);
    } failure:^(NSError *error) {
        if (!firstError) firstError = error;
        dispatch_group_leave(group);
    }];

    // 5. 官方榜单
    dispatch_group_enter(group);
    [[SCNetworkManager sharedManager] GET:SCAPIPathToplist parameters:nil success:^(NSDictionary *res) {
        NSArray<SCPlaylistModel *> *lists = [NSArray yy_modelArrayWithClass:[SCPlaylistModel class] json:res[@"list"]] ?: @[];
        payload.topLists = lists.count > 8 ? [lists subarrayWithRange:NSMakeRange(0, 8)] : lists;
        successCount++;
        dispatch_group_leave(group);
    } failure:^(NSError *error) {
        if (!firstError) firstError = error;
        dispatch_group_leave(group);
    }];

    dispatch_group_notify(group, dispatch_get_main_queue(), ^{
        if (successCount == 0 && firstError) {
            if (completion) completion(nil, firstError);
        } else {
            if (completion) completion(payload, nil);
        }
    });
}

+ (void)fetchHomeMoreSectionsForPage:(NSInteger)page
                         filterIndex:(NSInteger)filterIndex
                          completion:(void (^)(NSArray<SCHomeMoreSection *> * _Nullable, BOOL, NSError * _Nullable))completion {
    NSInteger maxPage = 0;
    NSInteger slotCount = 0;
    if (filterIndex == 0) {
        maxPage = 6;
        slotCount = 3;
    } else if (filterIndex == 1) {
        maxPage = 4;
        slotCount = 2;
    }

    if (maxPage == 0 || page < 1 || page > maxPage) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(@[], NO, nil);
        });
        return;
    }

    dispatch_group_t group = dispatch_group_create();
    NSMutableArray *slots = [NSMutableArray arrayWithCapacity:slotCount];
    for (NSInteger i = 0; i < slotCount; i++) {
        [slots addObject:[NSNull null]];
    }
    __block NSError *firstError = nil;
    void (^recordError)(NSError *) = ^(NSError *error) {
        if (!error) return;
        @synchronized (group) {
            if (!firstError) firstError = error;
        }
    };

    void (^loadPlaylistCat)(NSInteger, NSString *, NSString *) = ^(NSInteger idx, NSString *title, NSString *cat) {
        dispatch_group_enter(group);
        NSDictionary *params = @{@"cat": cat, @"order": @"hot", @"limit": @10};
        [[SCNetworkManager sharedManager] GET:SCAPIPathTopPlaylist parameters:params success:^(NSDictionary *res) {
            NSArray<SCPlaylistModel *> *lists = [NSArray yy_modelArrayWithClass:[SCPlaylistModel class] json:res[@"playlists"]] ?: @[];
            if (lists.count > 0) {
                SCHomeMoreSection *sec = [[SCHomeMoreSection alloc] init];
                sec.title = title;
                sec.style = SCHomeMoreSectionStylePlaylist;
                sec.items = lists;
                @synchronized (slots) { slots[idx] = sec; }
            }
            dispatch_group_leave(group);
        } failure:^(NSError *error) {
            recordError(error);
            dispatch_group_leave(group);
        }];
    };

    void (^loadArtists)(NSInteger, NSString *, NSInteger) = ^(NSInteger idx, NSString *title, NSInteger offset) {
        dispatch_group_enter(group);
        NSDictionary *params = @{@"limit": @10, @"offset": @(offset)};
        [[SCNetworkManager sharedManager] GET:SCAPIPathTopArtists parameters:params success:^(NSDictionary *res) {
            NSArray<SCArtistModel *> *artists = [NSArray yy_modelArrayWithClass:[SCArtistModel class] json:res[@"artists"]] ?: @[];
            if (artists.count > 0) {
                SCHomeMoreSection *sec = [[SCHomeMoreSection alloc] init];
                sec.title = title;
                sec.style = SCHomeMoreSectionStyleArtist;
                sec.items = artists;
                @synchronized (slots) { slots[idx] = sec; }
            }
            dispatch_group_leave(group);
        } failure:^(NSError *error) {
            recordError(error);
            dispatch_group_leave(group);
        }];
    };

    void (^loadAlbums)(NSInteger, NSString *, NSString *) = ^(NSInteger idx, NSString *title, NSString *area) {
        dispatch_group_enter(group);
        NSDictionary *params = @{@"area": area ?: @"ALL", @"limit": @10};
        [[SCNetworkManager sharedManager] GET:SCAPIPathTopAlbum parameters:params success:^(NSDictionary *res) {
            NSArray *raw = ([res[@"weekData"] isKindOfClass:[NSArray class]] && [res[@"weekData"] count] > 0)
                ? res[@"weekData"]
                : res[@"monthData"];
            NSArray<SCAlbumModel *> *albums = [NSArray yy_modelArrayWithClass:[SCAlbumModel class] json:raw] ?: @[];
            if (albums.count > 10) {
                albums = [albums subarrayWithRange:NSMakeRange(0, 10)];
            }
            if (albums.count > 0) {
                SCHomeMoreSection *sec = [[SCHomeMoreSection alloc] init];
                sec.title = title;
                sec.style = SCHomeMoreSectionStyleAlbum;
                sec.items = albums;
                @synchronized (slots) { slots[idx] = sec; }
            }
            dispatch_group_leave(group);
        } failure:^(NSError *error) {
            recordError(error);
            dispatch_group_leave(group);
        }];
    };

    void (^loadToplists)(NSInteger, NSString *) = ^(NSInteger idx, NSString *title) {
        dispatch_group_enter(group);
        [[SCNetworkManager sharedManager] GET:SCAPIPathToplist parameters:nil success:^(NSDictionary *res) {
            NSArray<SCPlaylistModel *> *lists = [NSArray yy_modelArrayWithClass:[SCPlaylistModel class] json:res[@"list"]] ?: @[];
            if (lists.count > 10) {
                lists = [lists subarrayWithRange:NSMakeRange(0, 10)];
            }
            if (lists.count > 0) {
                SCHomeMoreSection *sec = [[SCHomeMoreSection alloc] init];
                sec.title = title;
                sec.style = SCHomeMoreSectionStylePlaylist;
                sec.items = lists;
                @synchronized (slots) { slots[idx] = sec; }
            }
            dispatch_group_leave(group);
        } failure:^(NSError *error) {
            recordError(error);
            dispatch_group_leave(group);
        }];
    };

    if (filterIndex == 0) {
        if (page == 1) {
            loadPlaylistCat(0, @"华语金曲精选", @"华语");
            loadPlaylistCat(1, @"流行风向标", @"流行");
            loadToplists(2, @"官方热门榜单");
        } else if (page == 2) {
            loadPlaylistCat(0, @"摇滚与现场能量", @"摇滚");
            loadPlaylistCat(1, @"民谣与温柔时刻", @"民谣");
            loadArtists(2, @"更多实力艺人", 10);
        } else if (page == 3) {
            loadPlaylistCat(0, @"电子节拍空间", @"电子");
            loadPlaylistCat(1, @"轻音乐与专注", @"轻音乐");
            loadAlbums(2, @"华语新碟速递", @"ZH");
        } else if (page == 4) {
            loadPlaylistCat(0, @"欧美流行精选", @"欧美");
            loadPlaylistCat(1, @"影视原声与配乐", @"影视原声");
            loadPlaylistCat(2, @"独立与另类声浪", @"另类/独立");
        } else if (page == 5) {
            loadPlaylistCat(0, @"ACG 与二次元", @"ACG");
            loadPlaylistCat(1, @"说唱与街头节拍", @"说唱");
            loadArtists(2, @"人气歌手榜", 20);
        } else {
            loadPlaylistCat(0, @"治愈系歌单", @"治愈");
            loadPlaylistCat(1, @"夜晚与微醺", @"夜晚");
            loadPlaylistCat(2, @"运动与燃脂", @"运动");
        }
    } else {
        if (page == 1) {
            loadPlaylistCat(0, @"民谣与木吉他", @"民谣");
            loadPlaylistCat(1, @"电子节拍空间", @"电子");
        } else if (page == 2) {
            loadPlaylistCat(0, @"说唱与节奏律动", @"说唱");
            loadAlbums(1, @"欧美新碟速递", @"EA");
        } else if (page == 3) {
            loadPlaylistCat(0, @"古典与器乐演奏", @"古典");
            loadArtists(1, @"人气音乐人", 16);
        } else {
            loadPlaylistCat(0, @"轻音乐与放松", @"轻音乐");
            loadPlaylistCat(1, @"古风国韵精选", @"古风");
        }
    }

    dispatch_group_notify(group, dispatch_get_main_queue(), ^{
        NSMutableArray<SCHomeMoreSection *> *result = [NSMutableArray array];
        for (id obj in slots) {
            if ([obj isKindOfClass:[SCHomeMoreSection class]]) {
                [result addObject:(SCHomeMoreSection *)obj];
            }
        }
        BOOL hasMore = (page < maxPage);
        if (result.count == 0 && firstError) {
            if (completion) completion(nil, hasMore, firstError);
        } else {
            if (completion) completion(result, hasMore, nil);
        }
    });
}

+ (void)fetchPlayableURLForSongId:(NSString *)songId
                       completion:(void (^)(NSString * _Nullable, BOOL, NSTimeInterval, NSError * _Nullable))completion {
    if (songId.length == 0) {
        NSError *err = [NSError errorWithDomain:SCNetworkErrorDomain code:-1 userInfo:@{NSLocalizedDescriptionKey: @"无效歌曲 ID"}];
        if (completion) completion(nil, NO, 0, err);
        return;
    }

    NSDictionary *params = @{
        @"id": songId,
        @"level": @"standard",
        @"timestamp": @((long long)([[NSDate date] timeIntervalSince1970] * 1000))
    };
    [[SCNetworkManager sharedManager] GET:SCAPIPathSongURLV1 parameters:params success:^(NSDictionary *res) {
        NSArray *data = [res[@"data"] isKindOfClass:[NSArray class]] ? res[@"data"] : nil;
        NSDictionary *item = [data.firstObject isKindOfClass:[NSDictionary class]] ? data.firstObject : nil;
        NSString *rawURL = [item[@"url"] isKindOfClass:[NSString class]] ? item[@"url"] : nil;
        NSString *httpsURL = [SCURLHelper httpsURLStringFromString:rawURL];

        if (httpsURL.length == 0) {
            NSError *noAuth = [NSError errorWithDomain:SCNetworkErrorDomain
                                                  code:403
                                              userInfo:@{NSLocalizedDescriptionKey: @"暂无播放权限（VIP 版权受限或已下架）"}];
            if (completion) completion(nil, NO, 0, noAuth);
            return;
        }

        NSDictionary *trialInfo = [item[@"freeTrialInfo"] isKindOfClass:[NSDictionary class]] ? item[@"freeTrialInfo"] : nil;
        BOOL isTrial = (trialInfo != nil);
        NSTimeInterval trialEnd = isTrial ? [trialInfo[@"end"] doubleValue] : 0;
        if (completion) completion(httpsURL, isTrial, trialEnd, nil);
    } failure:^(NSError *error) {
        if (completion) completion(nil, NO, 0, error);
    }];
}

+ (void)fetchPlaylistDetailWithId:(NSString *)playlistId
                       completion:(void (^)(SCPlaylistModel * _Nullable, NSArray<SCSongModel *> * _Nullable, NSError * _Nullable))completion {
    dispatch_group_t group = dispatch_group_create();
    __block SCPlaylistModel *playlist = nil;
    __block NSArray<SCSongModel *> *songs = nil;
    __block NSError *lastError = nil;

    dispatch_group_enter(group);
    [[SCNetworkManager sharedManager] GET:SCAPIPathPlaylistDetail parameters:@{@"id": playlistId} success:^(NSDictionary *res) {
        playlist = [SCPlaylistModel yy_modelWithDictionary:res[@"playlist"]];
        dispatch_group_leave(group);
    } failure:^(NSError *error) {
        lastError = error;
        dispatch_group_leave(group);
    }];

    dispatch_group_enter(group);
    [self fetchPlaylistTracksWithId:playlistId limit:50 offset:0 completion:^(NSArray<SCSongModel *> * _Nullable list, NSError * _Nullable error) {
        songs = list;
        if (error && !lastError) lastError = error;
        dispatch_group_leave(group);
    }];

    dispatch_group_notify(group, dispatch_get_main_queue(), ^{
        if (!playlist && songs.count == 0 && lastError) {
            if (completion) completion(nil, nil, lastError);
        } else {
            if (completion) completion(playlist, songs ?: @[], nil);
        }
    });
}

+ (void)fetchPlaylistTracksWithId:(NSString *)playlistId
                            limit:(NSInteger)limit
                           offset:(NSInteger)offset
                       completion:(void (^)(NSArray<SCSongModel *> * _Nullable, NSError * _Nullable))completion {
    NSDictionary *params = @{@"id": playlistId, @"limit": @(limit), @"offset": @(offset)};
    [[SCNetworkManager sharedManager] GET:SCAPIPathPlaylistTrackAll parameters:params success:^(NSDictionary *res) {
        NSArray<SCSongModel *> *songs = [NSArray yy_modelArrayWithClass:[SCSongModel class] json:res[@"songs"]] ?: @[];
        if (completion) completion(songs, nil);
    } failure:^(NSError *error) {
        if (completion) completion(nil, error);
    }];
}

+ (void)fetchAlbumDetailWithId:(NSString *)albumId
                    completion:(void (^)(SCAlbumModel * _Nullable, NSArray<SCSongModel *> * _Nullable, NSError * _Nullable))completion {
    [[SCNetworkManager sharedManager] GET:SCAPIPathAlbum parameters:@{@"id": albumId} success:^(NSDictionary *res) {
        SCAlbumModel *album = [SCAlbumModel yy_modelWithDictionary:res[@"album"]];
        NSArray<SCSongModel *> *songs = [NSArray yy_modelArrayWithClass:[SCSongModel class] json:res[@"songs"]] ?: @[];
        // 部分专辑曲目自身 al.picUrl 为空，兜底使用专辑封面
        for (SCSongModel *song in songs) {
            if (song.coverURL.length == 0 && album.coverURL.length > 0) {
                song.coverURL = album.coverURL;
            }
        }
        if (completion) completion(album, songs, nil);
    } failure:^(NSError *error) {
        if (completion) completion(nil, nil, error);
    }];
}

+ (void)fetchArtistDetailWithId:(NSString *)artistId
                     completion:(void (^)(SCArtistModel * _Nullable, NSArray<SCSongModel *> * _Nullable, NSArray<SCAlbumModel *> * _Nullable, NSString * _Nullable, NSError * _Nullable))completion {
    dispatch_group_t group = dispatch_group_create();
    __block SCArtistModel *artist = nil;
    __block NSArray<SCSongModel *> *hotSongs = @[];
    __block NSArray<SCAlbumModel *> *albums = @[];
    __block NSString *descText = @"";
    __block NSError *firstErr = nil;

    dispatch_group_enter(group);
    [[SCNetworkManager sharedManager] GET:SCAPIPathArtists parameters:@{@"id": artistId} success:^(NSDictionary *res) {
        artist = [SCArtistModel yy_modelWithDictionary:res[@"artist"]];
        hotSongs = [NSArray yy_modelArrayWithClass:[SCSongModel class] json:res[@"hotSongs"]] ?: @[];
        dispatch_group_leave(group);
    } failure:^(NSError *error) {
        firstErr = error;
        dispatch_group_leave(group);
    }];

    dispatch_group_enter(group);
    [[SCNetworkManager sharedManager] GET:SCAPIPathArtistAlbum parameters:@{@"id": artistId, @"limit": @12, @"offset": @0} success:^(NSDictionary *res) {
        albums = [NSArray yy_modelArrayWithClass:[SCAlbumModel class] json:res[@"hotAlbums"]] ?: @[];
        dispatch_group_leave(group);
    } failure:^(NSError *error) {
        dispatch_group_leave(group);
    }];

    dispatch_group_enter(group);
    [[SCNetworkManager sharedManager] GET:SCAPIPathArtistDesc parameters:@{@"id": artistId} success:^(NSDictionary *res) {
        if ([res[@"briefDesc"] isKindOfClass:[NSString class]]) {
            descText = res[@"briefDesc"];
        }
        dispatch_group_leave(group);
    } failure:^(NSError *error) {
        dispatch_group_leave(group);
    }];

    dispatch_group_notify(group, dispatch_get_main_queue(), ^{
        if (!artist && firstErr) {
            if (completion) completion(nil, nil, nil, nil, firstErr);
        } else {
            if (completion) completion(artist, hotSongs, albums, descText, nil);
        }
    });
}

+ (void)fetchLyricForSongId:(NSString *)songId
                 completion:(void (^)(SCLyricModel * _Nullable, NSError * _Nullable))completion {
    [[SCNetworkManager sharedManager] GET:SCAPIPathLyric parameters:@{@"id": songId} success:^(NSDictionary *res) {
        NSString *lrc = [res[@"lrc"] isKindOfClass:[NSDictionary class]] ? res[@"lrc"][@"lyric"] : nil;
        NSString *tlyric = [res[@"tlyric"] isKindOfClass:[NSDictionary class]] ? res[@"tlyric"][@"lyric"] : nil;
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            SCLyricModel *model = [SCLyricParser parseWithSongId:songId lrcText:lrc translatedLrcText:tlyric];
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(model, nil);
            });
        });
    } failure:^(NSError *error) {
        if (completion) completion(nil, error);
    }];
}

+ (void)fetchBrowseCategoriesWithCompletion:(void (^)(NSArray<NSString *> * _Nullable, NSError * _Nullable))completion {
    [[SCNetworkManager sharedManager] GET:SCAPIPathPlaylistCatlist parameters:nil success:^(NSDictionary *res) {
        NSArray *subs = [res[@"sub"] isKindOfClass:[NSArray class]] ? res[@"sub"] : @[];
        NSMutableArray<NSString *> *names = [NSMutableArray array];
        for (NSDictionary *sub in subs) {
            if ([sub[@"name"] isKindOfClass:[NSString class]]) {
                [names addObject:sub[@"name"]];
                if (names.count >= 16) break;
            }
        }
        if (completion) completion(names, nil);
    } failure:^(NSError *error) {
        if (completion) completion(nil, error);
    }];
}

+ (void)fetchPlaylistsByCategory:(NSString *)category
                           limit:(NSInteger)limit
                      completion:(void (^)(NSArray<SCPlaylistModel *> * _Nullable, NSError * _Nullable))completion {
    NSDictionary *params = @{@"cat": category ?: @"全部", @"limit": @(limit)};
    [[SCNetworkManager sharedManager] GET:SCAPIPathTopPlaylist parameters:params success:^(NSDictionary *res) {
        NSArray<SCPlaylistModel *> *list = [NSArray yy_modelArrayWithClass:[SCPlaylistModel class] json:res[@"playlists"]] ?: @[];
        if (completion) completion(list, nil);
    } failure:^(NSError *error) {
        if (completion) completion(nil, error);
    }];
}

@end
