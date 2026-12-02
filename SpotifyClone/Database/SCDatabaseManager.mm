//
//  SCDatabaseManager.mm
//  SpotifyClone
//
//  WCDB.objc 2.1.16 Objective-C++ ORM 绑定与 10 张核心表持久化实现。
//  将所有 WCDB C++ 宏集中隔离在本 .mm 文件中，保持其余业务代码为纯粹 Objective-C (.m)。
//

#import "SCDatabaseManager.h"
#import <WCDBObjc/WCDBObjc.h>

static NSString *const kSCTableUsers          = @"sc_users";
static NSString *const kSCTableSongs          = @"sc_songs";
static NSString *const kSCTableAlbums         = @"sc_albums";
static NSString *const kSCTableArtists        = @"sc_artists";
static NSString *const kSCTablePlaylists      = @"sc_playlists";
static NSString *const kSCTablePlaylistSongs  = @"sc_playlist_songs";
static NSString *const kSCTableSearchHistory  = @"sc_search_history";
static NSString *const kSCTableDownloads      = @"sc_downloads";
static NSString *const kSCTableFavorites      = @"sc_favorites";
static NSString *const kSCTablePlayHistory    = @"sc_play_history";

static NSString *const kSCDBSchemaVersionKey  = @"com.spotifyclone.db.schemaVersion";
static const NSInteger kSCCurrentSchemaVersion = 1;

#pragma mark - WCDB ORM Bindings (10 Tables)

@interface SCUserModel (WCTTableCoding) <WCTTableCoding>
WCDB_PROPERTY(userId)
WCDB_PROPERTY(email)
WCDB_PROPERTY(nickname)
WCDB_PROPERTY(passwordHash)
WCDB_PROPERTY(salt)
WCDB_PROPERTY(isGuest)
WCDB_PROPERTY(createdAt)
@end

@implementation SCUserModel (WCTTableCoding)
WCDB_IMPLEMENTATION(SCUserModel)
WCDB_SYNTHESIZE(userId)
WCDB_SYNTHESIZE(email)
WCDB_SYNTHESIZE(nickname)
WCDB_SYNTHESIZE(passwordHash)
WCDB_SYNTHESIZE(salt)
WCDB_SYNTHESIZE(isGuest)
WCDB_SYNTHESIZE(createdAt)
WCDB_PRIMARY(userId)
WCDB_INDEX("_idx_email", email)
@end

// 注意：仅持久化稳定歌曲元数据，严禁绑定 playURL / isTrial 等过期瞬态字段
@interface SCSongModel (WCTTableCoding) <WCTTableCoding>
WCDB_PROPERTY(songId)
WCDB_PROPERTY(name)
WCDB_PROPERTY(artistId)
WCDB_PROPERTY(artistName)
WCDB_PROPERTY(albumId)
WCDB_PROPERTY(albumName)
WCDB_PROPERTY(coverURL)
WCDB_PROPERTY(durationMs)
WCDB_PROPERTY(fee)
@end

@implementation SCSongModel (WCTTableCoding)
WCDB_IMPLEMENTATION(SCSongModel)
WCDB_SYNTHESIZE(songId)
WCDB_SYNTHESIZE(name)
WCDB_SYNTHESIZE(artistId)
WCDB_SYNTHESIZE(artistName)
WCDB_SYNTHESIZE(albumId)
WCDB_SYNTHESIZE(albumName)
WCDB_SYNTHESIZE(coverURL)
WCDB_SYNTHESIZE(durationMs)
WCDB_SYNTHESIZE(fee)
WCDB_PRIMARY(songId)
@end

@interface SCAlbumModel (WCTTableCoding) <WCTTableCoding>
WCDB_PROPERTY(albumId)
WCDB_PROPERTY(name)
WCDB_PROPERTY(artistId)
WCDB_PROPERTY(artistName)
WCDB_PROPERTY(coverURL)
WCDB_PROPERTY(desc)
WCDB_PROPERTY(publishTime)
WCDB_PROPERTY(songCount)
@end

@implementation SCAlbumModel (WCTTableCoding)
WCDB_IMPLEMENTATION(SCAlbumModel)
WCDB_SYNTHESIZE(albumId)
WCDB_SYNTHESIZE(name)
WCDB_SYNTHESIZE(artistId)
WCDB_SYNTHESIZE(artistName)
WCDB_SYNTHESIZE(coverURL)
WCDB_SYNTHESIZE(desc)
WCDB_SYNTHESIZE(publishTime)
WCDB_SYNTHESIZE(songCount)
WCDB_PRIMARY(albumId)
@end

@interface SCArtistModel (WCTTableCoding) <WCTTableCoding>
WCDB_PROPERTY(artistId)
WCDB_PROPERTY(name)
WCDB_PROPERTY(avatarURL)
WCDB_PROPERTY(briefDesc)
WCDB_PROPERTY(musicCount)
WCDB_PROPERTY(albumCount)
@end

@implementation SCArtistModel (WCTTableCoding)
WCDB_IMPLEMENTATION(SCArtistModel)
WCDB_SYNTHESIZE(artistId)
WCDB_SYNTHESIZE(name)
WCDB_SYNTHESIZE(avatarURL)
WCDB_SYNTHESIZE(briefDesc)
WCDB_SYNTHESIZE(musicCount)
WCDB_SYNTHESIZE(albumCount)
WCDB_PRIMARY(artistId)
@end

@interface SCPlaylistModel (WCTTableCoding) <WCTTableCoding>
WCDB_PROPERTY(playlistId)
WCDB_PROPERTY(userId)
WCDB_PROPERTY(name)
WCDB_PROPERTY(coverURL)
WCDB_PROPERTY(desc)
WCDB_PROPERTY(creatorName)
WCDB_PROPERTY(playCount)
WCDB_PROPERTY(trackCount)
WCDB_PROPERTY(isUserCreated)
WCDB_PROPERTY(updatedAt)
@end

@implementation SCPlaylistModel (WCTTableCoding)
WCDB_IMPLEMENTATION(SCPlaylistModel)
WCDB_SYNTHESIZE(playlistId)
WCDB_SYNTHESIZE(userId)
WCDB_SYNTHESIZE(name)
WCDB_SYNTHESIZE(coverURL)
WCDB_SYNTHESIZE(desc)
WCDB_SYNTHESIZE(creatorName)
WCDB_SYNTHESIZE(playCount)
WCDB_SYNTHESIZE(trackCount)
WCDB_SYNTHESIZE(isUserCreated)
WCDB_SYNTHESIZE(updatedAt)
WCDB_PRIMARY(playlistId)
WCDB_INDEX("_idx_user", userId)
@end

@interface SCPlaylistSongRecord (WCTTableCoding) <WCTTableCoding>
WCDB_PROPERTY(recordKey)
WCDB_PROPERTY(playlistId)
WCDB_PROPERTY(songId)
WCDB_PROPERTY(addedAt)
@end

@implementation SCPlaylistSongRecord (WCTTableCoding)
WCDB_IMPLEMENTATION(SCPlaylistSongRecord)
WCDB_SYNTHESIZE(recordKey)
WCDB_SYNTHESIZE(playlistId)
WCDB_SYNTHESIZE(songId)
WCDB_SYNTHESIZE(addedAt)
WCDB_PRIMARY(recordKey)
WCDB_INDEX("_idx_playlist", playlistId)
@end

@interface SCFavoriteRecord (WCTTableCoding) <WCTTableCoding>
WCDB_PROPERTY(recordKey)
WCDB_PROPERTY(userId)
WCDB_PROPERTY(targetType)
WCDB_PROPERTY(targetId)
WCDB_PROPERTY(title)
WCDB_PROPERTY(subtitle)
WCDB_PROPERTY(coverURL)
WCDB_PROPERTY(createdAt)
@end

@implementation SCFavoriteRecord (WCTTableCoding)
WCDB_IMPLEMENTATION(SCFavoriteRecord)
WCDB_SYNTHESIZE(recordKey)
WCDB_SYNTHESIZE(userId)
WCDB_SYNTHESIZE(targetType)
WCDB_SYNTHESIZE(targetId)
WCDB_SYNTHESIZE(title)
WCDB_SYNTHESIZE(subtitle)
WCDB_SYNTHESIZE(coverURL)
WCDB_SYNTHESIZE(createdAt)
WCDB_PRIMARY(recordKey)
WCDB_INDEX("_idx_fav_user", userId)
@end

@interface SCPlayHistoryRecord (WCTTableCoding) <WCTTableCoding>
WCDB_PROPERTY(recordKey)
WCDB_PROPERTY(userId)
WCDB_PROPERTY(songId)
WCDB_PROPERTY(playedAt)
@end

@implementation SCPlayHistoryRecord (WCTTableCoding)
WCDB_IMPLEMENTATION(SCPlayHistoryRecord)
WCDB_SYNTHESIZE(recordKey)
WCDB_SYNTHESIZE(userId)
WCDB_SYNTHESIZE(songId)
WCDB_SYNTHESIZE(playedAt)
WCDB_PRIMARY(recordKey)
WCDB_INDEX("_idx_play_user", userId)
@end

@interface SCSearchHistoryRecord (WCTTableCoding) <WCTTableCoding>
WCDB_PROPERTY(recordKey)
WCDB_PROPERTY(userId)
WCDB_PROPERTY(keyword)
WCDB_PROPERTY(searchedAt)
@end

@implementation SCSearchHistoryRecord (WCTTableCoding)
WCDB_IMPLEMENTATION(SCSearchHistoryRecord)
WCDB_SYNTHESIZE(recordKey)
WCDB_SYNTHESIZE(userId)
WCDB_SYNTHESIZE(keyword)
WCDB_SYNTHESIZE(searchedAt)
WCDB_PRIMARY(recordKey)
WCDB_INDEX("_idx_search_user", userId)
@end

@interface SCDownloadModel (WCTTableCoding) <WCTTableCoding>
WCDB_PROPERTY(recordKey)
WCDB_PROPERTY(userId)
WCDB_PROPERTY(songId)
WCDB_PROPERTY(songName)
WCDB_PROPERTY(artistName)
WCDB_PROPERTY(coverURL)
WCDB_PROPERTY(relativePath)
WCDB_PROPERTY(status)
WCDB_PROPERTY(progress)
WCDB_PROPERTY(fileSize)
WCDB_PROPERTY(updatedAt)
@end

@implementation SCDownloadModel (WCTTableCoding)
WCDB_IMPLEMENTATION(SCDownloadModel)
WCDB_SYNTHESIZE(recordKey)
WCDB_SYNTHESIZE(userId)
WCDB_SYNTHESIZE(songId)
WCDB_SYNTHESIZE(songName)
WCDB_SYNTHESIZE(artistName)
WCDB_SYNTHESIZE(coverURL)
WCDB_SYNTHESIZE(relativePath)
WCDB_SYNTHESIZE(status)
WCDB_SYNTHESIZE(progress)
WCDB_SYNTHESIZE(fileSize)
WCDB_SYNTHESIZE(updatedAt)
WCDB_PRIMARY(recordKey)
WCDB_INDEX("_idx_dl_user", userId)
WCDB_INDEX("_idx_dl_song", songId)
@end

#pragma mark - SCDatabaseManager

@interface SCDatabaseManager ()

@property (nonatomic, strong) WCTDatabase *database;
@property (nonatomic, strong) dispatch_queue_t dbQueue;

@end

@implementation SCDatabaseManager

+ (instancetype)sharedManager {
    static SCDatabaseManager *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[SCDatabaseManager alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _dbQueue = dispatch_queue_create("com.spotifyclone.wcdb.serial", DISPATCH_QUEUE_SERIAL);
        [self setupDatabase];
    }
    return self;
}

- (void)setupDatabase {
    dispatch_sync(self.dbQueue, ^{
        if (self.database) return;

        NSString *docsDir = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
        NSString *dbPath = [docsDir stringByAppendingPathComponent:@"SpotifyClone.wcdb.sqlite"];
        self.database = [[WCTDatabase alloc] initWithPath:dbPath];

        [self.database createTable:kSCTableUsers withClass:SCUserModel.class];
        [self.database createTable:kSCTableSongs withClass:SCSongModel.class];
        [self.database createTable:kSCTableAlbums withClass:SCAlbumModel.class];
        [self.database createTable:kSCTableArtists withClass:SCArtistModel.class];
        [self.database createTable:kSCTablePlaylists withClass:SCPlaylistModel.class];
        [self.database createTable:kSCTablePlaylistSongs withClass:SCPlaylistSongRecord.class];
        [self.database createTable:kSCTableSearchHistory withClass:SCSearchHistoryRecord.class];
        [self.database createTable:kSCTableDownloads withClass:SCDownloadModel.class];
        [self.database createTable:kSCTableFavorites withClass:SCFavoriteRecord.class];
        [self.database createTable:kSCTablePlayHistory withClass:SCPlayHistoryRecord.class];

        // 版本迁移记录（WCDB 的 createTable 原生支持新增字段无损自动补列）
        NSInteger savedVersion = [[NSUserDefaults standardUserDefaults] integerForKey:kSCDBSchemaVersionKey];
        if (savedVersion < kSCCurrentSchemaVersion) {
            [[NSUserDefaults standardUserDefaults] setInteger:kSCCurrentSchemaVersion forKey:kSCDBSchemaVersionKey];
        }
    });
}

#pragma mark - User

- (void)saveUser:(SCUserModel *)user completion:(void (^)(BOOL))completion {
    dispatch_async(self.dbQueue, ^{
        BOOL ok = [self.database insertOrReplaceObject:user intoTable:kSCTableUsers];
        if (completion) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(ok); });
        }
    });
}

- (void)fetchUserById:(NSString *)userId completion:(void (^)(SCUserModel * _Nullable))completion {
    dispatch_async(self.dbQueue, ^{
        SCUserModel *user = [self.database getObjectOfClass:SCUserModel.class
                                                  fromTable:kSCTableUsers
                                                      where:SCUserModel.userId == userId];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(user);
        });
    });
}

- (void)fetchUserByEmail:(NSString *)email completion:(void (^)(SCUserModel * _Nullable))completion {
    NSString *lower = email.lowercaseString ?: @"";
    dispatch_async(self.dbQueue, ^{
        SCUserModel *user = [self.database getObjectOfClass:SCUserModel.class
                                                  fromTable:kSCTableUsers
                                                      where:SCUserModel.email == lower];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(user);
        });
    });
}

#pragma mark - Shared Songs

- (void)saveSong:(SCSongModel *)song {
    if (!song || song.songId.length == 0) return;
    dispatch_async(self.dbQueue, ^{
        [self.database insertOrReplaceObject:song intoTable:kSCTableSongs];
    });
}

- (void)saveSongs:(NSArray<SCSongModel *> *)songs {
    if (songs.count == 0) return;
    dispatch_async(self.dbQueue, ^{
        [self.database insertOrReplaceObjects:songs intoTable:kSCTableSongs];
    });
}

- (void)fetchSongsByIds:(NSArray<NSString *> *)songIds completion:(void (^)(NSArray<SCSongModel *> *))completion {
    if (songIds.count == 0) {
        dispatch_async(dispatch_get_main_queue(), ^{ if (completion) completion(@[]); });
        return;
    }
    dispatch_async(self.dbQueue, ^{
        NSArray<SCSongModel *> *all = [self.database getObjectsOfClass:SCSongModel.class
                                                             fromTable:kSCTableSongs
                                                                 where:SCSongModel.songId.in(songIds)] ?: @[];
        NSMutableDictionary<NSString *, SCSongModel *> *map = [NSMutableDictionary dictionaryWithCapacity:all.count];
        for (SCSongModel *s in all) {
            if (s.songId) map[s.songId] = s;
        }
        NSMutableArray<SCSongModel *> *ordered = [NSMutableArray arrayWithCapacity:songIds.count];
        for (NSString *sid in songIds) {
            if (map[sid]) [ordered addObject:map[sid]];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(ordered);
        });
    });
}

#pragma mark - Favorites

- (void)saveFavorite:(SCFavoriteRecord *)record completion:(void (^)(BOOL))completion {
    dispatch_async(self.dbQueue, ^{
        BOOL ok = [self.database insertOrReplaceObject:record intoTable:kSCTableFavorites];
        if (completion) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(ok); });
        }
    });
}

- (void)deleteFavoriteForUser:(NSString *)userId type:(SCFavoriteTargetType)type targetId:(NSString *)targetId completion:(void (^)(BOOL))completion {
    NSString *key = [NSString stringWithFormat:@"%@_%ld_%@", userId, (long)type, targetId];
    dispatch_async(self.dbQueue, ^{
        BOOL ok = [self.database deleteFromTable:kSCTableFavorites where:SCFavoriteRecord.recordKey == key];
        if (completion) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(ok); });
        }
    });
}

- (void)fetchFavoritesForUser:(NSString *)userId type:(SCFavoriteTargetType)type completion:(void (^)(NSArray<SCFavoriteRecord *> *))completion {
    dispatch_async(self.dbQueue, ^{
        NSArray<SCFavoriteRecord *> *list = [self.database getObjectsOfClass:SCFavoriteRecord.class
                                                                   fromTable:kSCTableFavorites
                                                                       where:SCFavoriteRecord.userId == userId && SCFavoriteRecord.targetType == type
                                                                      orders:SCFavoriteRecord.createdAt.asOrder(WCTOrderedDescending)] ?: @[];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(list);
        });
    });
}

#pragma mark - Custom Playlists

- (void)savePlaylist:(SCPlaylistModel *)playlist completion:(void (^)(BOOL))completion {
    dispatch_async(self.dbQueue, ^{
        BOOL ok = [self.database insertOrReplaceObject:playlist intoTable:kSCTablePlaylists];
        if (completion) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(ok); });
        }
    });
}

- (void)deletePlaylistWithId:(NSString *)playlistId completion:(void (^)(BOOL))completion {
    dispatch_async(self.dbQueue, ^{
        [self.database deleteFromTable:kSCTablePlaylistSongs where:SCPlaylistSongRecord.playlistId == playlistId];
        BOOL ok = [self.database deleteFromTable:kSCTablePlaylists where:SCPlaylistModel.playlistId == playlistId];
        if (completion) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(ok); });
        }
    });
}

- (void)fetchUserPlaylists:(NSString *)userId completion:(void (^)(NSArray<SCPlaylistModel *> *))completion {
    dispatch_async(self.dbQueue, ^{
        NSArray<SCPlaylistModel *> *list = [self.database getObjectsOfClass:SCPlaylistModel.class
                                                                  fromTable:kSCTablePlaylists
                                                                      where:SCPlaylistModel.userId == userId && SCPlaylistModel.isUserCreated == YES
                                                                     orders:SCPlaylistModel.updatedAt.asOrder(WCTOrderedDescending)] ?: @[];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(list);
        });
    });
}

- (void)addSong:(SCSongModel *)song toPlaylistId:(NSString *)playlistId completion:(void (^)(BOOL))completion {
    dispatch_async(self.dbQueue, ^{
        [self.database insertOrReplaceObject:song intoTable:kSCTableSongs];
        SCPlaylistSongRecord *rec = [[SCPlaylistSongRecord alloc] init];
        rec.recordKey = [NSString stringWithFormat:@"%@_%@", playlistId, song.songId];
        rec.playlistId = playlistId;
        rec.songId = song.songId;
        rec.addedAt = [[NSDate date] timeIntervalSince1970];
        BOOL ok = [self.database insertOrReplaceObject:rec intoTable:kSCTablePlaylistSongs];

        // 同步刷新歌单曲目数与封面
        NSArray *allRows = [self.database getObjectsOfClass:SCPlaylistSongRecord.class
                                                  fromTable:kSCTablePlaylistSongs
                                                      where:SCPlaylistSongRecord.playlistId == playlistId] ?: @[];
        SCPlaylistModel *pl = [self.database getObjectOfClass:SCPlaylistModel.class
                                                    fromTable:kSCTablePlaylists
                                                        where:SCPlaylistModel.playlistId == playlistId];
        if (pl) {
            pl.trackCount = (NSInteger)allRows.count;
            if (pl.coverURL.length == 0 && song.coverURL.length > 0) {
                pl.coverURL = song.coverURL;
            }
            pl.updatedAt = [[NSDate date] timeIntervalSince1970];
            [self.database insertOrReplaceObject:pl intoTable:kSCTablePlaylists];
        }
        if (completion) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(ok); });
        }
    });
}

- (void)removeSongId:(NSString *)songId fromPlaylistId:(NSString *)playlistId completion:(void (^)(BOOL))completion {
    NSString *key = [NSString stringWithFormat:@"%@_%@", playlistId, songId];
    dispatch_async(self.dbQueue, ^{
        BOOL ok = [self.database deleteFromTable:kSCTablePlaylistSongs where:SCPlaylistSongRecord.recordKey == key];
        NSArray *allRows = [self.database getObjectsOfClass:SCPlaylistSongRecord.class
                                                  fromTable:kSCTablePlaylistSongs
                                                      where:SCPlaylistSongRecord.playlistId == playlistId] ?: @[];
        SCPlaylistModel *pl = [self.database getObjectOfClass:SCPlaylistModel.class
                                                    fromTable:kSCTablePlaylists
                                                        where:SCPlaylistModel.playlistId == playlistId];
        if (pl) {
            pl.trackCount = (NSInteger)allRows.count;
            pl.updatedAt = [[NSDate date] timeIntervalSince1970];
            [self.database insertOrReplaceObject:pl intoTable:kSCTablePlaylists];
        }
        if (completion) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(ok); });
        }
    });
}

- (void)fetchSongsInPlaylistId:(NSString *)playlistId completion:(void (^)(NSArray<SCSongModel *> *))completion {
    dispatch_async(self.dbQueue, ^{
        NSArray<SCPlaylistSongRecord *> *rows = [self.database getObjectsOfClass:SCPlaylistSongRecord.class
                                                                       fromTable:kSCTablePlaylistSongs
                                                                           where:SCPlaylistSongRecord.playlistId == playlistId
                                                                          orders:SCPlaylistSongRecord.addedAt.asOrder(WCTOrderedDescending)] ?: @[];
        NSMutableArray<NSString *> *ids = [NSMutableArray arrayWithCapacity:rows.count];
        for (SCPlaylistSongRecord *r in rows) {
            if (r.songId) [ids addObject:r.songId];
        }
        if (ids.count == 0) {
            dispatch_async(dispatch_get_main_queue(), ^{ if (completion) completion(@[]); });
            return;
        }
        NSArray<SCSongModel *> *songs = [self.database getObjectsOfClass:SCSongModel.class
                                                               fromTable:kSCTableSongs
                                                                   where:SCSongModel.songId.in(ids)] ?: @[];
        NSMutableDictionary<NSString *, SCSongModel *> *map = [NSMutableDictionary dictionaryWithCapacity:songs.count];
        for (SCSongModel *s in songs) {
            if (s.songId) map[s.songId] = s;
        }
        NSMutableArray<SCSongModel *> *ordered = [NSMutableArray arrayWithCapacity:ids.count];
        for (NSString *sid in ids) {
            if (map[sid]) [ordered addObject:map[sid]];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(ordered);
        });
    });
}

#pragma mark - Play History & Search History

- (void)recordPlayHistoryForUser:(NSString *)userId song:(SCSongModel *)song {
    if (userId.length == 0 || song.songId.length == 0) return;
    dispatch_async(self.dbQueue, ^{
        [self.database insertOrReplaceObject:song intoTable:kSCTableSongs];
        SCPlayHistoryRecord *rec = [[SCPlayHistoryRecord alloc] init];
        rec.recordKey = [NSString stringWithFormat:@"%@_%@", userId, song.songId];
        rec.userId = userId;
        rec.songId = song.songId;
        rec.playedAt = [[NSDate date] timeIntervalSince1970];
        [self.database insertOrReplaceObject:rec intoTable:kSCTablePlayHistory];
    });
}

- (void)fetchPlayHistoryForUser:(NSString *)userId limit:(NSInteger)limit completion:(void (^)(NSArray<SCSongModel *> *))completion {
    dispatch_async(self.dbQueue, ^{
        NSArray<SCPlayHistoryRecord *> *rows = [self.database getObjectsOfClass:SCPlayHistoryRecord.class
                                                                      fromTable:kSCTablePlayHistory
                                                                          where:SCPlayHistoryRecord.userId == userId
                                                                         orders:SCPlayHistoryRecord.playedAt.asOrder(WCTOrderedDescending)
                                                                          limit:limit] ?: @[];
        NSMutableArray<NSString *> *ids = [NSMutableArray arrayWithCapacity:rows.count];
        for (SCPlayHistoryRecord *r in rows) {
            if (r.songId) [ids addObject:r.songId];
        }
        if (ids.count == 0) {
            dispatch_async(dispatch_get_main_queue(), ^{ if (completion) completion(@[]); });
            return;
        }
        NSArray<SCSongModel *> *songs = [self.database getObjectsOfClass:SCSongModel.class
                                                               fromTable:kSCTableSongs
                                                                   where:SCSongModel.songId.in(ids)] ?: @[];
        NSMutableDictionary<NSString *, SCSongModel *> *map = [NSMutableDictionary dictionaryWithCapacity:songs.count];
        for (SCSongModel *s in songs) {
            if (s.songId) map[s.songId] = s;
        }
        NSMutableArray<SCSongModel *> *ordered = [NSMutableArray arrayWithCapacity:ids.count];
        for (NSString *sid in ids) {
            if (map[sid]) [ordered addObject:map[sid]];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(ordered);
        });
    });
}

- (void)saveSearchKeyword:(NSString *)keyword forUser:(NSString *)userId {
    NSString *trimmed = [keyword stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0 || userId.length == 0) return;
    dispatch_async(self.dbQueue, ^{
        SCSearchHistoryRecord *rec = [[SCSearchHistoryRecord alloc] init];
        rec.recordKey = [NSString stringWithFormat:@"%@_%@", userId, trimmed.lowercaseString];
        rec.userId = userId;
        rec.keyword = trimmed;
        rec.searchedAt = [[NSDate date] timeIntervalSince1970];
        [self.database insertOrReplaceObject:rec intoTable:kSCTableSearchHistory];
    });
}

- (void)deleteSearchKeyword:(NSString *)keyword forUser:(NSString *)userId completion:(void (^)(void))completion {
    NSString *key = [NSString stringWithFormat:@"%@_%@", userId, keyword.lowercaseString];
    dispatch_async(self.dbQueue, ^{
        [self.database deleteFromTable:kSCTableSearchHistory where:SCSearchHistoryRecord.recordKey == key];
        if (completion) {
            dispatch_async(dispatch_get_main_queue(), completion);
        }
    });
}

- (void)clearSearchHistoryForUser:(NSString *)userId completion:(void (^)(void))completion {
    dispatch_async(self.dbQueue, ^{
        [self.database deleteFromTable:kSCTableSearchHistory where:SCSearchHistoryRecord.userId == userId];
        if (completion) {
            dispatch_async(dispatch_get_main_queue(), completion);
        }
    });
}

- (void)fetchSearchHistoryForUser:(NSString *)userId limit:(NSInteger)limit completion:(void (^)(NSArray<NSString *> *))completion {
    dispatch_async(self.dbQueue, ^{
        NSArray<SCSearchHistoryRecord *> *rows = [self.database getObjectsOfClass:SCSearchHistoryRecord.class
                                                                        fromTable:kSCTableSearchHistory
                                                                            where:SCSearchHistoryRecord.userId == userId
                                                                           orders:SCSearchHistoryRecord.searchedAt.asOrder(WCTOrderedDescending)
                                                                            limit:limit] ?: @[];
        NSMutableArray<NSString *> *words = [NSMutableArray arrayWithCapacity:rows.count];
        for (SCSearchHistoryRecord *r in rows) {
            if (r.keyword) [words addObject:r.keyword];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(words);
        });
    });
}

#pragma mark - Downloads

- (void)saveDownload:(SCDownloadModel *)model completion:(void (^)(BOOL))completion {
    dispatch_async(self.dbQueue, ^{
        BOOL ok = [self.database insertOrReplaceObject:model intoTable:kSCTableDownloads];
        if (completion) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(ok); });
        }
    });
}

- (void)deleteDownloadForUser:(NSString *)userId songId:(NSString *)songId completion:(void (^)(NSInteger))completion {
    NSString *key = [NSString stringWithFormat:@"%@_%@", userId, songId];
    dispatch_async(self.dbQueue, ^{
        [self.database deleteFromTable:kSCTableDownloads where:SCDownloadModel.recordKey == key];
        NSArray *remaining = [self.database getObjectsOfClass:SCDownloadModel.class
                                                    fromTable:kSCTableDownloads
                                                        where:SCDownloadModel.songId == songId] ?: @[];
        NSInteger count = (NSInteger)remaining.count;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(count);
        });
    });
}

- (void)fetchDownloadsForUser:(NSString *)userId completion:(void (^)(NSArray<SCDownloadModel *> *))completion {
    dispatch_async(self.dbQueue, ^{
        NSArray<SCDownloadModel *> *items = [self.database getObjectsOfClass:SCDownloadModel.class
                                                                   fromTable:kSCTableDownloads
                                                                       where:SCDownloadModel.userId == userId
                                                                      orders:SCDownloadModel.updatedAt.asOrder(WCTOrderedDescending)] ?: @[];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(items);
        });
    });
}

@end
