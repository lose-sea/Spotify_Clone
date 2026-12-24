//
//  SCLibraryManager.m
//  SpotifyClone
//
//  【音乐库与用户资产管理实现】
//  核心知识点：
//  1. 内存缓存 + 数据库异步持久化：
//     如果每次渲染歌曲 Cell 的红心图标都去查一次 SQLite，主线程会频繁阻塞；
//     因此本类在内存中维护了 4 个 NSMutableSet，在账号登录/切换时一次性从 WCDB 异步拉取 ID 集合。
//     用户点击喜欢时，立即更新内存 Set（保证 UI 秒级响应），随后再异步写入 WCDB。
//  2. 多账号与游客隔离：
//     activeUserId 始终取当前登录用户的 userId（未登录时兜底为固定游客 ID @"guest"），
//     并构造复合主键 "userId_type_targetId" 写入 WCDB，实现各账号数据完全独立、互不污染。
//

#import "SCLibraryManager.h"
#import "SCUserManager.h"
#import "../Database/SCDatabaseManager.h"

NSNotificationName const SCLibraryDidChangeNotification = @"SCLibraryDidChangeNotification";

@interface SCLibraryManager ()

/// 当前活跃用户的“已喜欢歌曲 ID”内存索引集合（支持 O(1) 同步判断）
@property (nonatomic, strong) NSMutableSet<NSString *> *likedSongIds;
/// 当前活跃用户的“已关注艺人 ID”内存索引集合
@property (nonatomic, strong) NSMutableSet<NSString *> *followedArtistIds;
/// 当前活跃用户的“已收藏歌单 ID”内存索引集合
@property (nonatomic, strong) NSMutableSet<NSString *> *favoritePlaylistIds;
/// 当前活跃用户的“已收藏专辑 ID”内存索引集合
@property (nonatomic, strong) NSMutableSet<NSString *> *favoriteAlbumIds;
/// 当前活跃用户的“已订阅播客/有声书 ID”内存索引集合
@property (nonatomic, strong) NSMutableSet<NSString *> *favoriteRadioIds;

@end

@implementation SCLibraryManager

+ (instancetype)sharedManager {
    static SCLibraryManager *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[SCLibraryManager alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _likedSongIds = [NSMutableSet set];
        _followedArtistIds = [NSMutableSet set];
        _favoritePlaylistIds = [NSMutableSet set];
        _favoriteAlbumIds = [NSMutableSet set];
        _favoriteRadioIds = [NSMutableSet set];
        // 监听账号变更（登录、注册、切换游客/演示账号、退出登录），自动重新加载对应用户的内存索引
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(reloadForCurrentUser)
                                                     name:SCUserDidChangeNotification
                                                   object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

/// 获取当前业务隔离所用的用户标识（未登录态兜底为游客固定 ID）
- (NSString *)activeUserId {
    return [SCUserManager sharedManager].currentUser.userId ?: SCGuestUserId;
}

/// 清空旧账号的内存缓存，并从 WCDB 异步加载当前账号的 4 类收藏索引
- (void)reloadForCurrentUser {
    [self.likedSongIds removeAllObjects];
    [self.followedArtistIds removeAllObjects];
    [self.favoritePlaylistIds removeAllObjects];
    [self.favoriteAlbumIds removeAllObjects];
    [self.favoriteRadioIds removeAllObjects];

    NSString *uid = [self activeUserId];
    __weak typeof(self) weakSelf = self;
    // 注意：SCDatabaseManager 的 completion 均保证在主线程回调，因此直接操作 NSMutableSet 是线程安全的
    [[SCDatabaseManager sharedManager] fetchFavoritesForUser:uid type:SCFavoriteTargetSong completion:^(NSArray<SCFavoriteRecord *> *records) {
        for (SCFavoriteRecord *r in records) [weakSelf.likedSongIds addObject:r.targetId];
        [weakSelf notifyChanged];
    }];
    [[SCDatabaseManager sharedManager] fetchFavoritesForUser:uid type:SCFavoriteTargetArtist completion:^(NSArray<SCFavoriteRecord *> *records) {
        for (SCFavoriteRecord *r in records) [weakSelf.followedArtistIds addObject:r.targetId];
        [weakSelf notifyChanged];
    }];
    [[SCDatabaseManager sharedManager] fetchFavoritesForUser:uid type:SCFavoriteTargetPlaylist completion:^(NSArray<SCFavoriteRecord *> *records) {
        for (SCFavoriteRecord *r in records) [weakSelf.favoritePlaylistIds addObject:r.targetId];
        [weakSelf notifyChanged];
    }];
    [[SCDatabaseManager sharedManager] fetchFavoritesForUser:uid type:SCFavoriteTargetAlbum completion:^(NSArray<SCFavoriteRecord *> *records) {
        for (SCFavoriteRecord *r in records) [weakSelf.favoriteAlbumIds addObject:r.targetId];
        [weakSelf notifyChanged];
    }];
    [[SCDatabaseManager sharedManager] fetchFavoritesForUser:uid type:SCFavoriteTargetRadio completion:^(NSArray<SCFavoriteRecord *> *records) {
        for (SCFavoriteRecord *r in records) [weakSelf.favoriteRadioIds addObject:r.targetId];
        [weakSelf notifyChanged];
    }];
}

#pragma mark - 内存索引同步查询

- (BOOL)isSongLiked:(NSString *)songId { return songId.length > 0 && [self.likedSongIds containsObject:songId]; }
- (BOOL)isArtistFollowed:(NSString *)artistId { return artistId.length > 0 && [self.followedArtistIds containsObject:artistId]; }
- (BOOL)isPlaylistFavorited:(NSString *)playlistId { return playlistId.length > 0 && [self.favoritePlaylistIds containsObject:playlistId]; }
- (BOOL)isAlbumFavorited:(NSString *)albumId { return albumId.length > 0 && [self.favoriteAlbumIds containsObject:albumId]; }
- (BOOL)isRadioFavorited:(NSString *)radioId { return radioId.length > 0 && [self.favoriteRadioIds containsObject:radioId]; }

#pragma mark - 收藏 / 关注写操作（乐观更新内存 + 异步写库）

- (void)toggleLikeSong:(SCSongModel *)song completion:(void (^)(BOOL))completion {
    if (!song || song.songId.length == 0) return;
    NSString *uid = [self activeUserId];
    // 先将歌曲元数据写入全局曲目表，确保后续在“已点赞的歌曲”页能查出完整歌名/歌手/封面
    [[SCDatabaseManager sharedManager] saveSong:song];
    if ([self isSongLiked:song.songId]) {
        // 乐观更新：先从内存移除，再异步删除数据库记录并派发变更通知
        [self.likedSongIds removeObject:song.songId];
        [[SCDatabaseManager sharedManager] deleteFavoriteForUser:uid type:SCFavoriteTargetSong targetId:song.songId completion:^(BOOL ok) {
            [self notifyChanged];
            if (completion) completion(NO);
        }];
    } else {
        [self.likedSongIds addObject:song.songId];
        SCFavoriteRecord *rec = [self buildRecordForUser:uid type:SCFavoriteTargetSong targetId:song.songId title:song.name subtitle:song.artistName cover:song.coverURL];
        [[SCDatabaseManager sharedManager] saveFavorite:rec completion:^(BOOL ok) {
            [self notifyChanged];
            if (completion) completion(YES);
        }];
    }
}

- (void)toggleFollowArtist:(SCArtistModel *)artist completion:(void (^)(BOOL))completion {
    if (!artist || artist.artistId.length == 0) return;
    NSString *uid = [self activeUserId];
    if ([self isArtistFollowed:artist.artistId]) {
        [self.followedArtistIds removeObject:artist.artistId];
        [[SCDatabaseManager sharedManager] deleteFavoriteForUser:uid type:SCFavoriteTargetArtist targetId:artist.artistId completion:^(BOOL ok) {
            [self notifyChanged];
            if (completion) completion(NO);
        }];
    } else {
        [self.followedArtistIds addObject:artist.artistId];
        SCFavoriteRecord *rec = [self buildRecordForUser:uid type:SCFavoriteTargetArtist targetId:artist.artistId title:artist.name subtitle:@"艺人" cover:artist.avatarURL];
        [[SCDatabaseManager sharedManager] saveFavorite:rec completion:^(BOOL ok) {
            [self notifyChanged];
            if (completion) completion(YES);
        }];
    }
}

- (void)toggleFavoritePlaylist:(SCPlaylistModel *)playlist completion:(void (^)(BOOL))completion {
    if (!playlist || playlist.playlistId.length == 0) return;
    NSString *uid = [self activeUserId];
    if ([self isPlaylistFavorited:playlist.playlistId]) {
        [self.favoritePlaylistIds removeObject:playlist.playlistId];
        [[SCDatabaseManager sharedManager] deleteFavoriteForUser:uid type:SCFavoriteTargetPlaylist targetId:playlist.playlistId completion:^(BOOL ok) {
            [self notifyChanged];
            if (completion) completion(NO);
        }];
    } else {
        [self.favoritePlaylistIds addObject:playlist.playlistId];
        SCFavoriteRecord *rec = [self buildRecordForUser:uid type:SCFavoriteTargetPlaylist targetId:playlist.playlistId title:playlist.name subtitle:playlist.creatorName cover:playlist.coverURL];
        [[SCDatabaseManager sharedManager] saveFavorite:rec completion:^(BOOL ok) {
            [self notifyChanged];
            if (completion) completion(YES);
        }];
    }
}

- (void)toggleFavoriteAlbum:(SCAlbumModel *)album completion:(void (^)(BOOL))completion {
    if (!album || album.albumId.length == 0) return;
    NSString *uid = [self activeUserId];
    if ([self isAlbumFavorited:album.albumId]) {
        [self.favoriteAlbumIds removeObject:album.albumId];
        [[SCDatabaseManager sharedManager] deleteFavoriteForUser:uid type:SCFavoriteTargetAlbum targetId:album.albumId completion:^(BOOL ok) {
            [self notifyChanged];
            if (completion) completion(NO);
        }];
    } else {
        [self.favoriteAlbumIds addObject:album.albumId];
        SCFavoriteRecord *rec = [self buildRecordForUser:uid type:SCFavoriteTargetAlbum targetId:album.albumId title:album.name subtitle:album.artistName cover:album.coverURL];
        [[SCDatabaseManager sharedManager] saveFavorite:rec completion:^(BOOL ok) {
            [self notifyChanged];
            if (completion) completion(YES);
        }];
    }
}

- (void)toggleFavoriteRadio:(SCRadioModel *)radio completion:(void (^)(BOOL))completion {
    if (!radio || radio.radioId.length == 0) return;
    NSString *uid = [self activeUserId];
    if ([self isRadioFavorited:radio.radioId]) {
        [self.favoriteRadioIds removeObject:radio.radioId];
        [[SCDatabaseManager sharedManager] deleteFavoriteForUser:uid type:SCFavoriteTargetRadio targetId:radio.radioId completion:^(BOOL ok) {
            [self notifyChanged];
            if (completion) completion(NO);
        }];
    } else {
        [self.favoriteRadioIds addObject:radio.radioId];
        NSString *prefix = [radio isAudiobook] ? @"有声书" : @"播客";
        NSString *creator = radio.creatorName.length > 0 ? radio.creatorName : @"播客主播";
        NSString *subtitle = [NSString stringWithFormat:@"%@ · %@", prefix, creator];
        SCFavoriteRecord *rec = [self buildRecordForUser:uid type:SCFavoriteTargetRadio targetId:radio.radioId title:radio.name subtitle:subtitle cover:radio.coverURL];
        [[SCDatabaseManager sharedManager] saveFavorite:rec completion:^(BOOL ok) {
            [self notifyChanged];
            if (completion) completion(YES);
        }];
    }
}

/// 查询“喜欢的歌曲”详情列表：先从收藏表取出排序后的 songId，再批量反查全局歌曲表
- (void)fetchLikedSongsWithCompletion:(void (^)(NSArray<SCSongModel *> *))completion {
    [[SCDatabaseManager sharedManager] fetchFavoritesForUser:[self activeUserId] type:SCFavoriteTargetSong completion:^(NSArray<SCFavoriteRecord *> *records) {
        NSMutableArray<NSString *> *ids = [NSMutableArray arrayWithCapacity:records.count];
        for (SCFavoriteRecord *r in records) [ids addObject:r.targetId];
        [[SCDatabaseManager sharedManager] fetchSongsByIds:ids completion:completion];
    }];
}

- (void)fetchFavoritesByType:(SCFavoriteTargetType)type completion:(void (^)(NSArray<SCFavoriteRecord *> *))completion {
    [[SCDatabaseManager sharedManager] fetchFavoritesForUser:[self activeUserId] type:type completion:completion];
}

#pragma mark - Custom Playlists

/// 创建自建歌单：校验非空标题，使用 "local_<uuid>" 与在线歌单 ID 区分开，并绑定当前 userId
- (void)createPlaylistWithName:(NSString *)name completion:(void (^)(SCPlaylistModel * _Nullable))completion {
    NSString *trimmed = [name stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) {
        if (completion) completion(nil);
        return;
    }
    SCPlaylistModel *pl = [[SCPlaylistModel alloc] init];
    pl.playlistId = [NSString stringWithFormat:@"local_%@", NSUUID.UUID.UUIDString.lowercaseString];
    pl.userId = [self activeUserId];
    pl.name = trimmed;
    pl.coverURL = @"";
    pl.desc = @"自建歌单";
    pl.creatorName = [SCUserManager sharedManager].currentUser.nickname ?: @"我";
    pl.isUserCreated = YES;
    pl.trackCount = 0;
    pl.updatedAt = [[NSDate date] timeIntervalSince1970];

    __weak typeof(self) weakSelf = self;
    [[SCDatabaseManager sharedManager] savePlaylist:pl completion:^(BOOL ok) {
        [weakSelf notifyChanged];
        if (completion) completion(ok ? pl : nil);
    }];
}

- (void)renamePlaylist:(SCPlaylistModel *)playlist toName:(NSString *)newName completion:(void (^)(BOOL))completion {
    playlist.name = newName;
    playlist.updatedAt = [[NSDate date] timeIntervalSince1970];
    __weak typeof(self) weakSelf = self;
    [[SCDatabaseManager sharedManager] savePlaylist:playlist completion:^(BOOL ok) {
        [weakSelf notifyChanged];
        if (completion) completion(ok);
    }];
}

- (void)deletePlaylistWithId:(NSString *)playlistId completion:(void (^)(BOOL))completion {
    __weak typeof(self) weakSelf = self;
    [[SCDatabaseManager sharedManager] deletePlaylistWithId:playlistId completion:^(BOOL ok) {
        [weakSelf notifyChanged];
        if (completion) completion(ok);
    }];
}

- (void)fetchUserPlaylistsWithCompletion:(void (^)(NSArray<SCPlaylistModel *> *))completion {
    [[SCDatabaseManager sharedManager] fetchUserPlaylists:[self activeUserId] completion:completion];
}

- (void)addSong:(SCSongModel *)song toPlaylistId:(NSString *)playlistId completion:(void (^)(BOOL))completion {
    __weak typeof(self) weakSelf = self;
    [[SCDatabaseManager sharedManager] addSong:song toPlaylistId:playlistId completion:^(BOOL ok) {
        [weakSelf notifyChanged];
        if (completion) completion(ok);
    }];
}

- (void)removeSongId:(NSString *)songId fromPlaylistId:(NSString *)playlistId completion:(void (^)(BOOL))completion {
    __weak typeof(self) weakSelf = self;
    [[SCDatabaseManager sharedManager] removeSongId:songId fromPlaylistId:playlistId completion:^(BOOL ok) {
        [weakSelf notifyChanged];
        if (completion) completion(ok);
    }];
}

- (void)fetchSongsInPlaylistId:(NSString *)playlistId completion:(void (^)(NSArray<SCSongModel *> *))completion {
    [[SCDatabaseManager sharedManager] fetchSongsInPlaylistId:playlistId completion:completion];
}

#pragma mark - History

- (void)recordPlaySong:(SCSongModel *)song {
    [[SCDatabaseManager sharedManager] recordPlayHistoryForUser:[self activeUserId] song:song];
}

- (void)fetchPlayHistoryWithLimit:(NSInteger)limit completion:(void (^)(NSArray<SCSongModel *> *))completion {
    [[SCDatabaseManager sharedManager] fetchPlayHistoryForUser:[self activeUserId] limit:limit completion:completion];
}

- (void)addSearchKeyword:(NSString *)keyword {
    [[SCDatabaseManager sharedManager] saveSearchKeyword:keyword forUser:[self activeUserId]];
}

- (void)deleteSearchKeyword:(NSString *)keyword completion:(void (^)(void))completion {
    [[SCDatabaseManager sharedManager] deleteSearchKeyword:keyword forUser:[self activeUserId] completion:completion];
}

- (void)clearSearchHistoryWithCompletion:(void (^)(void))completion {
    [[SCDatabaseManager sharedManager] clearSearchHistoryForUser:[self activeUserId] completion:completion];
}

- (void)fetchSearchHistoryWithCompletion:(void (^)(NSArray<NSString *> *))completion {
    [[SCDatabaseManager sharedManager] fetchSearchHistoryForUser:[self activeUserId] limit:20 completion:completion];
}

#pragma mark - Helpers

/// 构造收藏记录模型：通过 "userId_type_targetId" 复合主键实现多用户 + 多类型隔离且天然防重复插入
- (SCFavoriteRecord *)buildRecordForUser:(NSString *)uid type:(SCFavoriteTargetType)type targetId:(NSString *)targetId title:(NSString *)title subtitle:(NSString *)subtitle cover:(NSString *)cover {
    SCFavoriteRecord *rec = [[SCFavoriteRecord alloc] init];
    rec.recordKey = [NSString stringWithFormat:@"%@_%ld_%@", uid, (long)type, targetId];
    rec.userId = uid;
    rec.targetType = type;
    rec.targetId = targetId;
    rec.title = title ?: @"";
    rec.subtitle = subtitle ?: @"";
    rec.coverURL = cover ?: @"";
    rec.createdAt = [[NSDate date] timeIntervalSince1970];
    return rec;
}

/// 在主线程发送数据变更通知，确保所有 UI 观察者可安全刷新界面
- (void)notifyChanged {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:SCLibraryDidChangeNotification object:nil];
    });
}

@end
