//
//  SCLibraryManager.h
//  SpotifyClone
//
//  音乐库、收藏、自建歌单、播放历史与搜索历史业务协调器（全部按当前登录 userId 在 WCDB 中隔离）。
//

#import <Foundation/Foundation.h>
#import "../Models/SCSongModel.h"
#import "../Models/SCAlbumModel.h"
#import "../Models/SCArtistModel.h"
#import "../Models/SCPlaylistModel.h"
#import "../Models/SCUserRecordModels.h"

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSNotificationName const SCLibraryDidChangeNotification;

@interface SCLibraryManager : NSObject

+ (instancetype)sharedManager;

/// 刷新当前登录用户的内存收藏索引（登录/切换账号时自动触发）
- (void)reloadForCurrentUser;

#pragma mark - 喜欢歌曲 / 收藏歌单专辑 / 关注艺人
- (BOOL)isSongLiked:(NSString *)songId;
- (BOOL)isArtistFollowed:(NSString *)artistId;
- (BOOL)isPlaylistFavorited:(NSString *)playlistId;
- (BOOL)isAlbumFavorited:(NSString *)albumId;

- (void)toggleLikeSong:(SCSongModel *)song completion:(nullable void (^)(BOOL isLiked))completion;
- (void)toggleFollowArtist:(SCArtistModel *)artist completion:(nullable void (^)(BOOL isFollowed))completion;
- (void)toggleFavoritePlaylist:(SCPlaylistModel *)playlist completion:(nullable void (^)(BOOL isFavorited))completion;
- (void)toggleFavoriteAlbum:(SCAlbumModel *)album completion:(nullable void (^)(BOOL isFavorited))completion;

- (void)fetchLikedSongsWithCompletion:(void (^)(NSArray<SCSongModel *> *songs))completion;
- (void)fetchFavoritesByType:(SCFavoriteTargetType)type completion:(void (^)(NSArray<SCFavoriteRecord *> *records))completion;

#pragma mark - 自建歌单 CRUD
- (void)createPlaylistWithName:(NSString *)name completion:(nullable void (^)(SCPlaylistModel * _Nullable playlist))completion;
- (void)renamePlaylist:(SCPlaylistModel *)playlist toName:(NSString *)newName completion:(nullable void (^)(BOOL ok))completion;
- (void)deletePlaylistWithId:(NSString *)playlistId completion:(nullable void (^)(BOOL ok))completion;
- (void)fetchUserPlaylistsWithCompletion:(void (^)(NSArray<SCPlaylistModel *> *playlists))completion;
- (void)addSong:(SCSongModel *)song toPlaylistId:(NSString *)playlistId completion:(nullable void (^)(BOOL ok))completion;
- (void)removeSongId:(NSString *)songId fromPlaylistId:(NSString *)playlistId completion:(nullable void (^)(BOOL ok))completion;
- (void)fetchSongsInPlaylistId:(NSString *)playlistId completion:(void (^)(NSArray<SCSongModel *> *songs))completion;

#pragma mark - 播放历史 & 搜索历史
- (void)recordPlaySong:(SCSongModel *)song;
- (void)fetchPlayHistoryWithLimit:(NSInteger)limit completion:(void (^)(NSArray<SCSongModel *> *songs))completion;

- (void)addSearchKeyword:(NSString *)keyword;
- (void)deleteSearchKeyword:(NSString *)keyword completion:(nullable void (^)(void))completion;
- (void)clearSearchHistoryWithCompletion:(nullable void (^)(void))completion;
- (void)fetchSearchHistoryWithCompletion:(void (^)(NSArray<NSString *> *keywords))completion;

@end

NS_ASSUME_NONNULL_END
