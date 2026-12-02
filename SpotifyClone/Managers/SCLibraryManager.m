//
//  SCLibraryManager.m
//  SpotifyClone
//

#import "SCLibraryManager.h"
#import "SCUserManager.h"
#import "../Database/SCDatabaseManager.h"

NSNotificationName const SCLibraryDidChangeNotification = @"SCLibraryDidChangeNotification";

@interface SCLibraryManager ()

@property (nonatomic, strong) NSMutableSet<NSString *> *likedSongIds;
@property (nonatomic, strong) NSMutableSet<NSString *> *followedArtistIds;
@property (nonatomic, strong) NSMutableSet<NSString *> *favoritePlaylistIds;
@property (nonatomic, strong) NSMutableSet<NSString *> *favoriteAlbumIds;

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

- (NSString *)activeUserId {
    return [SCUserManager sharedManager].currentUser.userId ?: SCGuestUserId;
}

- (void)reloadForCurrentUser {
    [self.likedSongIds removeAllObjects];
    [self.followedArtistIds removeAllObjects];
    [self.favoritePlaylistIds removeAllObjects];
    [self.favoriteAlbumIds removeAllObjects];

    NSString *uid = [self activeUserId];
    __weak typeof(self) weakSelf = self;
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
}

- (BOOL)isSongLiked:(NSString *)songId { return songId.length > 0 && [self.likedSongIds containsObject:songId]; }
- (BOOL)isArtistFollowed:(NSString *)artistId { return artistId.length > 0 && [self.followedArtistIds containsObject:artistId]; }
- (BOOL)isPlaylistFavorited:(NSString *)playlistId { return playlistId.length > 0 && [self.favoritePlaylistIds containsObject:playlistId]; }
- (BOOL)isAlbumFavorited:(NSString *)albumId { return albumId.length > 0 && [self.favoriteAlbumIds containsObject:albumId]; }

- (void)toggleLikeSong:(SCSongModel *)song completion:(void (^)(BOOL))completion {
    if (!song || song.songId.length == 0) return;
    NSString *uid = [self activeUserId];
    [[SCDatabaseManager sharedManager] saveSong:song];
    if ([self isSongLiked:song.songId]) {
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

- (void)notifyChanged {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:SCLibraryDidChangeNotification object:nil];
    });
}

@end
