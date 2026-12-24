//
//  SCMusicService.m
//  SpotifyClone
//
//  核心音乐业务服务实现：
//  - 首页多路并发聚合与有序分页拼装（dispatch_group + 槽位保序 + 线程安全同步）
//  - 播放地址实时签名获取（防过期 URL 持久化、ATS HTTPS 自动升级、VIP 试听区间解析）
//  - 歌单全量曲目双接口组合（解决未登录 10 首截断）、专辑与艺人三路详情聚合
//  - LRC 歌词后台解析（避免主线程正则/字符串拆分引发卡顿）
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

#pragma mark - Home Feed Aggregation (dispatch_group)

/// 并发拉取首页首屏 5 个数据源，并在全部返回后统一于主线程汇总回调
/// 教学要点：
/// 1. 每次发起异步请求前必须配对调用 dispatch_group_enter(group)，并在 success 和 failure 两条路径都保证调用 dispatch_group_leave(group)，否则 notify 永不触发。
/// 2. 采用“部分成功容错”策略（successCount > 0 即认为可渲染），避免单一非关键模块接口波动导致整页白屏。
+ (void)fetchHomeFeedWithCompletion:(void (^)(SCHomeFeedPayload * _Nullable, NSError * _Nullable))completion {
    dispatch_group_t group = dispatch_group_create();
    SCHomeFeedPayload *payload = [[SCHomeFeedPayload alloc] init];
    __block NSError *firstError = nil;
    __block NSInteger successCount = 0;

    // 1. 推荐歌单：一次拉取 14 条，前 6 条分配给顶部 2x3 快捷网格，其余分配给横向推荐歌单区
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

    // 4. 新碟上架（「收录你喜爱歌曲的专辑」）：优先读取本周新碟 weekData，若为空则回退月榜 monthData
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

    // 5. 官方榜单（截取前 8 张榜单控制首页横向/网格密度）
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

    // 5 个并发请求全部 leave 后，在主线程统一汇总结果
    dispatch_group_notify(group, dispatch_get_main_queue(), ^{
        if (successCount == 0 && firstError) {
            if (completion) completion(nil, firstError);
        } else {
            if (completion) completion(payload, nil);
        }
    });
}

#pragma mark - Home Pagination (More Sections)

+ (void)fetchHomeMoreSectionsForPage:(NSInteger)page    // 要加载的页码
                         filterIndex:(NSInteger)filterIndex // 顶部筛选标签(全部,音乐)
                        // 异步完成回调
                        // 1. 本页成功拉回的分区列表, 每个 SCHomeSection 中包含 标题title, 卡片样式和具体数据数组
                        // 2. 告知首页是否还有下一页, 为 NO 时停止下滑加载
                        // 3. 当本页所有的请求全部失败之后传出错误
                        completion:(void (^)(NSArray<SCHomeMoreSection *> * _Nullable, BOOL, NSError * _Nullable))completion {
    // 依据顶部 Chip 筛选条件限制最大页数与每页并发分区数（0=全部，1=音乐，3=播客，4=有声书）
    NSInteger maxPage = 0;
    NSInteger slotCount = 0;
    // 按页码编排各主题分区，覆盖多元曲风与卡片形态
    if (filterIndex == 0) {
        maxPage = 6;
        slotCount = 3;
    } else if (filterIndex == 1) {
        maxPage = 4;
        slotCount = 2;
    } else if (filterIndex == 3) {
        maxPage = 3;
        slotCount = 2;
    } else if (filterIndex == 4) {
        maxPage = 2;
        slotCount = 2;
    }

    if (maxPage == 0 || page < 1 || page > maxPage) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(@[], NO, nil);
        });
        return;
    }

    dispatch_group_t group = dispatch_group_create();
    // 教学要点（槽位占位保序）：
    // 并发请求返回顺序是不确定的；预先用 [NSNull null] 占好 slotCount 个位置，
    // 每个请求只写回属于自己的 idx 槽位，最后过滤掉 NSNull，即可保证分区渲染顺序与配置完全一致。
    NSMutableArray *slots = [NSMutableArray arrayWithCapacity:slotCount];
    for (NSInteger i = 0; i < slotCount; i++) {
        [slots addObject:[NSNull null]];
    }
    __block NSError *firstError = nil;
    // 使用 @synchronized 对共享变量加锁，防止未来网络回调队列变动导致的多线程写入竞争
    // 保证同一时刻只有一个线程能进入大括号
    void (^recordError)(NSError *) = ^(NSError *error) {
        if (!error) return;
        @synchronized (group) {
            if (!firstError) firstError = error;
        }
    };

    // 局部辅助 Block 1：按分类拉取热门歌单分区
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

    // 局部辅助 Block 2：按偏移量分页拉取热门艺人分区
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

    // 局部辅助 Block 3：按地区（ZH/EA/ALL）拉取新碟分区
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

    // 局部辅助 Block 4：拉取官方榜单分区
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

    // 局部辅助 Block 5：按电台接口拉取播客/有声书分区
    void (^loadRadios)(NSInteger, NSString *, NSString *, NSDictionary *, NSString *) = ^(NSInteger idx, NSString *title, NSString *path, NSDictionary *params, NSString *listKey) {
        dispatch_group_enter(group);
        [[SCNetworkManager sharedManager] GET:path parameters:params success:^(NSDictionary *res) {
            NSArray<SCRadioModel *> *radios = [NSArray yy_modelArrayWithClass:[SCRadioModel class] json:res[listKey]] ?: @[];
            if (radios.count > 10) {
                radios = [radios subarrayWithRange:NSMakeRange(0, 10)];
            }
            if (radios.count > 0) {
                SCHomeMoreSection *sec = [[SCHomeMoreSection alloc] init];
                sec.title = title;
                sec.style = SCHomeMoreSectionStyleRadio;
                sec.items = radios;
                @synchronized (slots) { slots[idx] = sec; }
            }
            dispatch_group_leave(group);
        } failure:^(NSError *error) {
            recordError(error);
            dispatch_group_leave(group);
        }];
    };

    // 按页码编排各主题分区，覆盖多元曲风与卡片形态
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
    } else if (filterIndex == 1) {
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
    } else if (filterIndex == 3) {
        if (page == 1) {
            loadRadios(0, @"脱口秀精选", SCAPIPathDJRadioHot, @{@"cateId": @8, @"limit": @10}, @"djRadios");
            loadRadios(1, @"情感电台", SCAPIPathDJRadioHot, @{@"cateId": @3, @"limit": @10}, @"djRadios");
        } else if (page == 2) {
            loadRadios(0, @"知识与成长", SCAPIPathDJRadioHot, @{@"cateId": @11, @"limit": @10}, @"djRadios");
            loadRadios(1, @"生活方式", SCAPIPathDJRadioHot, @{@"cateId": @6, @"limit": @10}, @"djRadios");
        } else {
            loadRadios(0, @"娱乐与影视", SCAPIPathDJRadioHot, @{@"cateId": @5, @"limit": @10}, @"djRadios");
            loadRadios(1, @"创作翻唱电台", SCAPIPathDJRadioHot, @{@"cateId": @2001, @"limit": @10}, @"djRadios");
        }
    } else if (filterIndex == 4) {
        if (page == 1) {
            loadRadios(0, @"悬疑与故事", SCAPIPathDJRecommendType, @{@"type": @3080097}, @"djRadios");
            loadRadios(1, @"广播剧专区", SCAPIPathDJRadioHot, @{@"cateId": @3088097, @"limit": @10}, @"djRadios");
        } else {
            loadRadios(0, @"更多热门有声书", SCAPIPathDJRadioHot, @{@"cateId": @10001, @"limit": @12, @"offset": @12}, @"djRadios");
            loadRadios(1, @"知识书单", SCAPIPathDJRadioHot, @{@"cateId": @11, @"limit": @10}, @"djRadios");
        }
    }

    dispatch_group_notify(group, dispatch_get_main_queue(), ^{
        // 抽取所有成功填充的分区，自动跳过失败留空的 NSNull 槽位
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

#pragma mark - Podcast & Audiobook (DJ Radio)

+ (void)fetchRadioFeedForAudiobook:(BOOL)isAudiobook
                        completion:(void (^)(NSArray<SCRadioModel *> * _Nullable,
                                             NSArray<SCHomeMoreSection *> * _Nullable,
                                             NSError * _Nullable))completion {
    dispatch_group_t group = dispatch_group_create();
    const NSInteger slotCount = 4;
    NSMutableArray *slots = [NSMutableArray arrayWithCapacity:slotCount];
    for (NSInteger i = 0; i < slotCount; i++) {
        [slots addObject:[NSNull null]];
    }
    __block NSArray<SCRadioModel *> *shortcuts = @[];
    __block NSError *firstError = nil;

    void (^recordError)(NSError *) = ^(NSError *error) {
        if (!error) return;
        @synchronized (group) {
            if (!firstError) firstError = error;
        }
    };

    void (^loadSlot)(NSInteger, NSString *, NSString *, NSDictionary *, NSString *, BOOL) = ^(NSInteger idx,
                                                                                              NSString *title,
                                                                                              NSString *path,
                                                                                              NSDictionary *params,
                                                                                              NSString *listKey,
                                                                                              BOOL captureShortcuts) {
        dispatch_group_enter(group);
        [[SCNetworkManager sharedManager] GET:path parameters:params success:^(NSDictionary *res) {
            NSArray<SCRadioModel *> *radios = [NSArray yy_modelArrayWithClass:[SCRadioModel class] json:res[listKey]] ?: @[];
            if (captureShortcuts && radios.count > 0) {
                NSArray<SCRadioModel *> *picked = radios.count > 6 ? [radios subarrayWithRange:NSMakeRange(0, 6)] : radios;
                @synchronized (group) {
                    shortcuts = picked;
                }
            }
            if (radios.count > 10) {
                radios = [radios subarrayWithRange:NSMakeRange(0, 10)];
            }
            if (radios.count > 0) {
                SCHomeMoreSection *sec = [[SCHomeMoreSection alloc] init];
                sec.title = title;
                sec.style = SCHomeMoreSectionStyleRadio;
                sec.items = radios;
                @synchronized (slots) { slots[idx] = sec; }
            }
            dispatch_group_leave(group);
        } failure:^(NSError *error) {
            recordError(error);
            dispatch_group_leave(group);
        }];
    };

    if (isAudiobook) {
        loadSlot(0, @"热门有声书", SCAPIPathDJRadioHot, @{@"cateId": @10001, @"limit": @12, @"offset": @0}, @"djRadios", YES);
        loadSlot(1, @"编辑精选有声书", SCAPIPathDJRecommendType, @{@"type": @10001}, @"djRadios", NO);
        loadSlot(2, @"人文历史", SCAPIPathDJRecommendType, @{@"type": @3080098}, @"djRadios", NO);
        loadSlot(3, @"文学出版", SCAPIPathDJRecommendType, @{@"type": @3148096}, @"djRadios", NO);
    } else {
        loadSlot(0, @"热门播客", SCAPIPathDJHot, @{@"limit": @12}, @"djRadios", YES);
        loadSlot(1, @"精选推荐播客", SCAPIPathDJRecommend, nil, @"djRadios", NO);
        loadSlot(2, @"热门播客榜", SCAPIPathDJToplist, @{@"type": @"hot", @"limit": @10}, @"toplist", NO);
        loadSlot(3, @"音乐播客", SCAPIPathDJRadioHot, @{@"cateId": @2, @"limit": @10}, @"djRadios", NO);
    }

    dispatch_group_notify(group, dispatch_get_main_queue(), ^{
        NSMutableArray<SCHomeMoreSection *> *sections = [NSMutableArray array];
        for (id obj in slots) {
            if ([obj isKindOfClass:[SCHomeMoreSection class]]) {
                [sections addObject:(SCHomeMoreSection *)obj];
            }
        }
        if (sections.count == 0 && firstError) {
            if (completion) completion(nil, nil, firstError);
        } else {
            if (completion) completion(shortcuts, sections, nil);
        }
    });
}

+ (void)fetchRadioDetailWithId:(NSString *)radioId
                         limit:(NSInteger)limit
                        offset:(NSInteger)offset
                    completion:(void (^)(SCRadioModel * _Nullable,
                                         NSArray<SCSongModel *> * _Nullable,
                                         BOOL,
                                         NSInteger,
                                         NSError * _Nullable))completion {
    if (radioId.length == 0) {
        NSError *err = [NSError errorWithDomain:SCNetworkErrorDomain code:-1 userInfo:@{NSLocalizedDescriptionKey: @"无效节目 ID"}];
        if (completion) completion(nil, nil, NO, 0, err);
        return;
    }

    dispatch_group_t group = dispatch_group_create();
    __block SCRadioModel *radio = nil;
    __block NSArray<SCSongModel *> *episodes = @[];
    __block BOOL hasMore = NO;
    __block NSInteger totalCount = 0;
    __block NSError *lastError = nil;

    dispatch_group_enter(group);
    [[SCNetworkManager sharedManager] GET:SCAPIPathDJDetail parameters:@{@"rid": radioId} success:^(NSDictionary *res) {
        if ([res[@"data"] isKindOfClass:[NSDictionary class]]) {
            radio = [SCRadioModel yy_modelWithDictionary:res[@"data"]];
        }
        dispatch_group_leave(group);
    } failure:^(NSError *error) {
        lastError = error;
        dispatch_group_leave(group);
    }];

    dispatch_group_enter(group);
    [self fetchRadioProgramsWithId:radioId
                             limit:limit
                            offset:offset
                        completion:^(NSArray<SCSongModel *> * _Nullable list, BOOL more, NSInteger count, NSError * _Nullable error) {
        episodes = list ?: @[];
        hasMore = more;
        totalCount = count;
        if (error && !lastError) lastError = error;
        dispatch_group_leave(group);
    }];

    dispatch_group_notify(group, dispatch_get_main_queue(), ^{
        if (!radio && episodes.count == 0 && lastError) {
            if (completion) completion(nil, nil, NO, 0, lastError);
            return;
        }
        // 为缺少封面的分集回退使用节目主封面，缺少专辑名时补充节目标题
        if (radio) {
            for (SCSongModel *ep in episodes) {
                if (ep.coverURL.length == 0 && radio.coverURL.length > 0) {
                    ep.coverURL = radio.coverURL;
                }
                if (ep.albumName.length == 0 && radio.name.length > 0) {
                    ep.albumName = radio.name;
                }
            }
        }
        if (completion) completion(radio, episodes, hasMore, totalCount, nil);
    });
}

+ (void)fetchRadioProgramsWithId:(NSString *)radioId
                           limit:(NSInteger)limit
                          offset:(NSInteger)offset
                      completion:(void (^)(NSArray<SCSongModel *> * _Nullable,
                                           BOOL,
                                           NSInteger,
                                           NSError * _Nullable))completion {
    if (radioId.length == 0) {
        NSError *err = [NSError errorWithDomain:SCNetworkErrorDomain code:-1 userInfo:@{NSLocalizedDescriptionKey: @"无效节目 ID"}];
        if (completion) completion(nil, NO, 0, err);
        return;
    }

    NSDictionary *params = @{@"rid": radioId, @"limit": @(limit), @"offset": @(offset)};
    [[SCNetworkManager sharedManager] GET:SCAPIPathDJProgram parameters:params success:^(NSDictionary *res) {
        NSArray *rawPrograms = [res[@"programs"] isKindOfClass:[NSArray class]] ? res[@"programs"] : @[];
        BOOL more = [res[@"more"] boolValue];
        NSInteger count = [res[@"count"] integerValue];

        NSMutableArray<SCSongModel *> *episodes = [NSMutableArray arrayWithCapacity:rawPrograms.count];
        for (id obj in rawPrograms) {
            if (![obj isKindOfClass:[NSDictionary class]]) continue;
            NSDictionary *prog = (NSDictionary *)obj;
            NSDictionary *mainSong = [prog[@"mainSong"] isKindOfClass:[NSDictionary class]] ? prog[@"mainSong"] : nil;
            id rawId = mainSong[@"id"] ?: prog[@"mainTrackId"];
            if (!rawId || rawId == [NSNull null]) continue;
            NSString *songId = [NSString stringWithFormat:@"%@", rawId];
            if (songId.length == 0 || [songId isEqualToString:@"0"]) continue;

            NSDictionary *dj = [prog[@"dj"] isKindOfClass:[NSDictionary class]] ? prog[@"dj"] : nil;
            NSDictionary *progRadio = [prog[@"radio"] isKindOfClass:[NSDictionary class]] ? prog[@"radio"] : nil;
            NSDictionary *songAlbum = [mainSong[@"album"] isKindOfClass:[NSDictionary class]] ? mainSong[@"album"] : nil;

            SCSongModel *ep = [[SCSongModel alloc] init];
            ep.songId = songId;
            NSString *name = [prog[@"name"] isKindOfClass:[NSString class]] ? prog[@"name"] : nil;
            if (name.length == 0 && [mainSong[@"name"] isKindOfClass:[NSString class]]) {
                name = mainSong[@"name"];
            }
            ep.name = name.length > 0 ? name : @"未命名节目";

            NSString *djName = [dj[@"nickname"] isKindOfClass:[NSString class]] ? dj[@"nickname"] : nil;
            NSString *radioName = [progRadio[@"name"] isKindOfClass:[NSString class]] ? progRadio[@"name"] : nil;
            ep.artistName = djName.length > 0 ? djName : (radioName.length > 0 ? radioName : @"播客主播");
            if (dj[@"userId"] && dj[@"userId"] != [NSNull null]) {
                ep.artistId = [NSString stringWithFormat:@"%@", dj[@"userId"]];
            } else {
                ep.artistId = @"";
            }
            ep.albumId = radioId;
            ep.albumName = radioName ?: @"";

            NSString *rawCover = [prog[@"coverUrl"] isKindOfClass:[NSString class]] ? prog[@"coverUrl"] : nil;
            if (rawCover.length == 0 && [songAlbum[@"picUrl"] isKindOfClass:[NSString class]]) {
                rawCover = songAlbum[@"picUrl"];
            }
            ep.coverURL = [SCURLHelper httpsURLStringFromString:rawCover] ?: @"";

            NSInteger dur = [prog[@"duration"] integerValue];
            if (dur <= 0) {
                dur = [mainSong[@"duration"] integerValue];
            }
            ep.durationMs = dur;
            ep.fee = [mainSong[@"fee"] integerValue];

            [episodes addObject:ep];
        }
        if (completion) completion(episodes, more, count, nil);
    } failure:^(NSError *error) {
        if (completion) completion(nil, NO, 0, error);
    }];
}

#pragma mark - Playable Song URL (/song/url/v1)

/// 实时拉取单曲播放地址
/// 架构原则：音频 CDN 链接包含时效签名，过期即失效（403），因此绝不能将此 URL 存入数据库；每次播放/下载均须实时调用本接口。
+ (void)fetchPlayableURLForSongId:(NSString *)songId
                       completion:(void (^)(NSString * _Nullable, BOOL, NSTimeInterval, NSError * _Nullable))completion {
    if (songId.length == 0) {
        NSError *err = [NSError errorWithDomain:SCNetworkErrorDomain code:-1 userInfo:@{NSLocalizedDescriptionKey: @"无效歌曲 ID"}];
        if (completion) completion(nil, NO, 0, err);
        return;
    }

    // 附带毫秒时间戳防止命中过期缓存，level=standard 请求标准音质流
    NSDictionary *params = @{
        @"id": songId,
        @"level": @"standard",
        @"timestamp": @((long long)([[NSDate date] timeIntervalSince1970] * 1000))
    };
    [[SCNetworkManager sharedManager] GET:SCAPIPathSongURLV1 parameters:params success:^(NSDictionary *res) {
        NSArray *data = [res[@"data"] isKindOfClass:[NSArray class]] ? res[@"data"] : nil;
        NSDictionary *item = [data.firstObject isKindOfClass:[NSDictionary class]] ? data.firstObject : nil;
        NSString *rawURL = [item[@"url"] isKindOfClass:[NSString class]] ? item[@"url"] : nil;
        // iOS ATS 要求默认走 HTTPS，将服务端可能下发的 http:// 音频地址安全升级为 https://
        NSString *httpsURL = [SCURLHelper httpsURLStringFromString:rawURL];

        // 即使接口返回 code=200，无版权或未开放试听的歌曲 url 字段也可能为 null/空字符串
        if (httpsURL.length == 0) {
            NSError *noAuth = [NSError errorWithDomain:SCNetworkErrorDomain
                                                  code:403
                                              userInfo:@{NSLocalizedDescriptionKey: @"暂无播放权限（VIP 版权受限或已下架）"}];
            if (completion) completion(nil, NO, 0, noAuth);
            return;
        }

        // 若存在 freeTrialInfo 字典，说明该音频为 VIP 30 秒试听片段，记录试听结束秒数供播放器展示「试听版」标识
        NSDictionary *trialInfo = [item[@"freeTrialInfo"] isKindOfClass:[NSDictionary class]] ? item[@"freeTrialInfo"] : nil;
        BOOL isTrial = (trialInfo != nil);
        NSTimeInterval trialEnd = isTrial ? [trialInfo[@"end"] doubleValue] : 0;
        if (completion) completion(httpsURL, isTrial, trialEnd, nil);
    } failure:^(NSError *error) {
        if (completion) completion(nil, NO, 0, error);
    }];
}

#pragma mark - Playlist Detail & Tracks (/playlist/detail + /playlist/track/all)

/// 双接口并发获取歌单详情与曲目：
/// 网易云 /playlist/detail 在未登录状态下常只返回前 10 首 tracks；
/// 因此拆出专门的 /playlist/track/all 并发拉取最多 50 首完整曲目，彻底规避未登录截断问题。
+ (void)fetchPlaylistDetailWithId:(NSString *)playlistId
                       completion:(void (^)(SCPlaylistModel * _Nullable, NSArray<SCSongModel *> * _Nullable, NSError * _Nullable))completion {
    dispatch_group_t group = dispatch_group_create();
    __block SCPlaylistModel *playlist = nil;
    __block NSArray<SCSongModel *> *songs = nil;
    __block NSError *lastError = nil;

    // 路 1：获取歌单头部信息（标题、封面、简介、创建者等）
    dispatch_group_enter(group);
    [[SCNetworkManager sharedManager] GET:SCAPIPathPlaylistDetail parameters:@{@"id": playlistId} success:^(NSDictionary *res) {
        playlist = [SCPlaylistModel yy_modelWithDictionary:res[@"playlist"]];
        dispatch_group_leave(group);
    } failure:^(NSError *error) {
        lastError = error;
        dispatch_group_leave(group);
    }];

    // 路 2：获取歌单曲目列表（规避 /playlist/detail 10 首截断）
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

#pragma mark - Album Detail (/album)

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

#pragma mark - Artist Detail (3-Way Concurrent Aggregation)

/// 三路并发聚合艺人主页数据：
/// 1. /artists：艺人核心资料 + 热门单曲（主数据源，决定页面能否展示）
/// 2. /artist/album：艺人专辑列表（次要数据源，失败时静默降级为空数组）
/// 3. /artist/desc：艺人详细简介（次要数据源，失败时静默降级为空字符串）
+ (void)fetchArtistDetailWithId:(NSString *)artistId
                     completion:(void (^)(SCArtistModel * _Nullable, NSArray<SCSongModel *> * _Nullable, NSArray<SCAlbumModel *> * _Nullable, NSString * _Nullable, NSError * _Nullable))completion {
    dispatch_group_t group = dispatch_group_create();
    __block SCArtistModel *artist = nil;
    __block NSArray<SCSongModel *> *hotSongs = @[];
    __block NSArray<SCAlbumModel *> *albums = @[];
    __block NSString *descText = @"";
    __block NSError *firstErr = nil;

    // 路 1：艺人信息与热门歌曲
    dispatch_group_enter(group);
    [[SCNetworkManager sharedManager] GET:SCAPIPathArtists parameters:@{@"id": artistId} success:^(NSDictionary *res) {
        artist = [SCArtistModel yy_modelWithDictionary:res[@"artist"]];
        hotSongs = [NSArray yy_modelArrayWithClass:[SCSongModel class] json:res[@"hotSongs"]] ?: @[];
        dispatch_group_leave(group);
    } failure:^(NSError *error) {
        firstErr = error;
        dispatch_group_leave(group);
    }];

    // 路 2：艺人专辑列表（限前 12 张）
    dispatch_group_enter(group);
    [[SCNetworkManager sharedManager] GET:SCAPIPathArtistAlbum parameters:@{@"id": artistId, @"limit": @12, @"offset": @0} success:^(NSDictionary *res) {
        albums = [NSArray yy_modelArrayWithClass:[SCAlbumModel class] json:res[@"hotAlbums"]] ?: @[];
        dispatch_group_leave(group);
    } failure:^(NSError *error) {
        // 专辑列表失败不阻塞主信息展示
        dispatch_group_leave(group);
    }];

    // 路 3：艺人详尽简介
    dispatch_group_enter(group);
    [[SCNetworkManager sharedManager] GET:SCAPIPathArtistDesc parameters:@{@"id": artistId} success:^(NSDictionary *res) {
        if ([res[@"briefDesc"] isKindOfClass:[NSString class]]) {
            descText = res[@"briefDesc"];
        }
        dispatch_group_leave(group);
    } failure:^(NSError *error) {
        // 简介失败不阻塞主信息展示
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

#pragma mark - Lyrics (/lyric)

+ (void)fetchLyricForSongId:(NSString *)songId
                 completion:(void (^)(SCLyricModel * _Nullable, NSError * _Nullable))completion {
    [[SCNetworkManager sharedManager] GET:SCAPIPathLyric parameters:@{@"id": songId} success:^(NSDictionary *res) {
        NSString *lrc = [res[@"lrc"] isKindOfClass:[NSDictionary class]] ? res[@"lrc"][@"lyric"] : nil;
        NSString *tlyric = [res[@"tlyric"] isKindOfClass:[NSDictionary class]] ? res[@"tlyric"][@"lyric"] : nil;
        // LRC 正则匹配与时间轴排序属于文本密集计算，切到用户发起高优先级后台队列解析后再回主线程渲染，避免主线程掉帧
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

#pragma mark - Browse Categories

+ (void)fetchBrowseCategoriesWithCompletion:(void (^)(NSArray<NSString *> * _Nullable, NSError * _Nullable))completion {
    [[SCNetworkManager sharedManager] GET:SCAPIPathPlaylistCatlist parameters:nil success:^(NSDictionary *res) {
        NSArray *subs = [res[@"sub"] isKindOfClass:[NSArray class]] ? res[@"sub"] : @[];
        NSMutableArray<NSString *> *names = [NSMutableArray array];
        for (NSDictionary *sub in subs) {
            if ([sub[@"name"] isKindOfClass:[NSString class]]) {
                [names addObject:sub[@"name"]];
                // 截取前 16 个分类以匹配搜索页 2 列彩色浏览网格数量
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
