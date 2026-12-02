//
//  SCDatabaseManager.h
//  SpotifyClone
//
//  基于 WCDB.objc 2.1.16 的多账号持久化中心（共 10 张表）：
//  - 严格后台串行队列执行数据库读写，回调自动切回主线程，绝不阻塞 UI。
//  - Controller 禁止直接调用本类，必须通过 SCUserManager / SCLibraryManager / SCDownloadManager 访问。
//

#import <Foundation/Foundation.h>
#import "../Models/SCUserModel.h"
#import "../Models/SCSongModel.h"
#import "../Models/SCAlbumModel.h"
#import "../Models/SCArtistModel.h"
#import "../Models/SCPlaylistModel.h"
#import "../Models/SCDownloadModel.h"
#import "../Models/SCUserRecordModels.h"

NS_ASSUME_NONNULL_BEGIN

@interface SCDatabaseManager : NSObject

+ (instancetype)sharedManager;

/// 初始化数据库与 10 张表及版本迁移
- (void)setupDatabase;

#pragma mark - User
- (void)saveUser:(SCUserModel *)user completion:(nullable void (^)(BOOL ok))completion;
- (void)fetchUserById:(NSString *)userId completion:(void (^)(SCUserModel * _Nullable user))completion;
- (void)fetchUserByEmail:(NSString *)email completion:(void (^)(SCUserModel * _Nullable user))completion;

#pragma mark - Global Shared Metadata (Song / Album / Artist)
- (void)saveSong:(SCSongModel *)song;
- (void)saveSongs:(NSArray<SCSongModel *> *)songs;
- (void)fetchSongsByIds:(NSArray<NSString *> *)songIds completion:(void (^)(NSArray<SCSongModel *> *songs))completion;

#pragma mark - Favorites (User Scoped)
- (void)saveFavorite:(SCFavoriteRecord *)record completion:(nullable void (^)(BOOL ok))completion;
- (void)deleteFavoriteForUser:(NSString *)userId type:(SCFavoriteTargetType)type targetId:(NSString *)targetId completion:(nullable void (^)(BOOL ok))completion;
- (void)fetchFavoritesForUser:(NSString *)userId type:(SCFavoriteTargetType)type completion:(void (^)(NSArray<SCFavoriteRecord *> *records))completion;

#pragma mark - Custom Playlists (User Scoped)
- (void)savePlaylist:(SCPlaylistModel *)playlist completion:(nullable void (^)(BOOL ok))completion;
- (void)deletePlaylistWithId:(NSString *)playlistId completion:(nullable void (^)(BOOL ok))completion;
- (void)fetchUserPlaylists:(NSString *)userId completion:(void (^)(NSArray<SCPlaylistModel *> *playlists))completion;
- (void)addSong:(SCSongModel *)song toPlaylistId:(NSString *)playlistId completion:(nullable void (^)(BOOL ok))completion;
- (void)removeSongId:(NSString *)songId fromPlaylistId:(NSString *)playlistId completion:(nullable void (^)(BOOL ok))completion;
- (void)fetchSongsInPlaylistId:(NSString *)playlistId completion:(void (^)(NSArray<SCSongModel *> *songs))completion;

#pragma mark - Play History & Search History (User Scoped)
- (void)recordPlayHistoryForUser:(NSString *)userId song:(SCSongModel *)song;
- (void)fetchPlayHistoryForUser:(NSString *)userId limit:(NSInteger)limit completion:(void (^)(NSArray<SCSongModel *> *songs))completion;

- (void)saveSearchKeyword:(NSString *)keyword forUser:(NSString *)userId;
- (void)deleteSearchKeyword:(NSString *)keyword forUser:(NSString *)userId completion:(nullable void (^)(void))completion;
- (void)clearSearchHistoryForUser:(NSString *)userId completion:(nullable void (^)(void))completion;
- (void)fetchSearchHistoryForUser:(NSString *)userId limit:(NSInteger)limit completion:(void (^)(NSArray<NSString *> *keywords))completion;

#pragma mark - Downloads (User Scoped Record -> Shared Audio File)
- (void)saveDownload:(SCDownloadModel *)model completion:(nullable void (^)(BOOL ok))completion;
- (void)deleteDownloadForUser:(NSString *)userId songId:(NSString *)songId completion:(void (^)(NSInteger remainingRefsForSong))completion;
- (void)fetchDownloadsForUser:(NSString *)userId completion:(void (^)(NSArray<SCDownloadModel *> *items))completion;

@end

NS_ASSUME_NONNULL_END
