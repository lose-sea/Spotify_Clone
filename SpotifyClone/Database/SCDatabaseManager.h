//
//  SCDatabaseManager.h
//  SpotifyClone
//
//  架构定位：Database 持久化层 - 基于 WCDB.objc 2.1.16 的多账号本地存储中心（共 10 张表）。
//  核心设计原则：
//  1. 隔离分层：所有 WCDB C++ 宏与 WCTDatabase 操作全部封装在 SCDatabaseManager.mm 内，对外只暴露纯 Objective-C 接口。
//  2. 线程安全：全部数据库读写在专用后台串行 GCD 队列（com.spotifyclone.wcdb.serial）执行，完成回调统一 dispatch 到主线程。
//  3. 多账号隔离与全局共享：
//     - 用户私有表（收藏、自建歌单、播放历史、搜索历史、下载记录）通过 userId 严格隔离（游客固定使用 "guest"）。
//     - 公共元数据表（歌曲 sc_songs、专辑 sc_albums、艺人 sc_artists）与沙盒离线音频文件全局复用，避免多账号重复下载与冗余存储。
//  调用约束：Controller 禁止直接调用本类，必须通过 SCUserManager / SCLibraryManager / SCDownloadManager 访问。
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

/// 全局单例入口（首次创建时会自动初始化串行队列并同步建表）
+ (instancetype)sharedManager;

/// 初始化 SQLite 数据库（Documents/SpotifyClone.wcdb.sqlite）、创建 10 张表并记录版本号
/// @note 使用 dispatch_sync 阻塞等待初始化完成，确保后续任何异步读写操作时数据库句柄已就绪
- (void)setupDatabase;

#pragma mark - User（账号与游客信息，表 sc_users）
/// 新增或覆盖保存用户信息（主线程回调 ok）
- (void)saveUser:(SCUserModel *)user completion:(nullable void (^)(BOOL ok))completion;
/// 根据 userId 查询用户（游客通常为 @"guest"），主线程回调
- (void)fetchUserById:(NSString *)userId completion:(void (^)(SCUserModel * _Nullable user))completion;
/// 按传入 userIds 顺序批量查询本地用户列表（跳过不存在的 ID），主线程回调
- (void)fetchUsersByIds:(NSArray<NSString *> *)userIds completion:(void (^)(NSArray<SCUserModel *> *users))completion;
/// 根据邮箱（内部统一转小写）查询用户，用于登录校验与防重复注册，主线程回调
- (void)fetchUserByEmail:(NSString *)email completion:(void (^)(SCUserModel * _Nullable user))completion;

#pragma mark - Global Shared Metadata (Song / Album / Artist 全局复用元数据)
/// 异步写入单首歌曲基础元数据（仅保存稳定信息，绝不存储会过期的 playURL / isTrial）
- (void)saveSong:(SCSongModel *)song;
/// 异步批量写入歌曲基础元数据（insertOrReplaceObjects 事务级高效批插）
- (void)saveSongs:(NSArray<SCSongModel *> *)songs;
/// 根据 songId 数组批量查询歌曲，并严格按传入 songIds 的顺序重组返回（主线程回调）
- (void)fetchSongsByIds:(NSArray<NSString *> *)songIds completion:(void (^)(NSArray<SCSongModel *> *songs))completion;

#pragma mark - Favorites (User Scoped 按 userId 隔离收藏，表 sc_favorites)
/// 保存一条收藏记录（单曲 / 歌单 / 专辑 / 艺人）
- (void)saveFavorite:(SCFavoriteRecord *)record completion:(nullable void (^)(BOOL ok))completion;
/// 取消收藏：按复合主键 userId_type_targetId 精准删除
- (void)deleteFavoriteForUser:(NSString *)userId type:(SCFavoriteTargetType)type targetId:(NSString *)targetId completion:(nullable void (^)(BOOL ok))completion;
/// 查询指定用户的某类收藏列表（按创建时间倒序排列，主线程回调）
- (void)fetchFavoritesForUser:(NSString *)userId type:(SCFavoriteTargetType)type completion:(void (^)(NSArray<SCFavoriteRecord *> *records))completion;

#pragma mark - Custom Playlists (User Scoped 用户自建歌单与关联曲目)
/// 新建或更新歌单元数据（表 sc_playlists）
- (void)savePlaylist:(SCPlaylistModel *)playlist completion:(nullable void (^)(BOOL ok))completion;
/// 删除自建歌单及其下属的所有歌单-歌曲关联记录（表 sc_playlist_songs + sc_playlists）
- (void)deletePlaylistWithId:(NSString *)playlistId completion:(nullable void (^)(BOOL ok))completion;
/// 拉取指定用户创建的歌单列表（按 updatedAt 倒序，主线程回调）
- (void)fetchUserPlaylists:(NSString *)userId completion:(void (^)(NSArray<SCPlaylistModel *> *playlists))completion;
/// 向歌单添加歌曲：同步更新共享歌曲表 sc_songs、写入关联表 sc_playlist_songs 并刷新歌单曲目数与封面
- (void)addSong:(SCSongModel *)song toPlaylistId:(NSString *)playlistId completion:(nullable void (^)(BOOL ok))completion;
/// 从歌单移除歌曲：删除关联记录并同步刷新歌单曲目数与更新时间
- (void)removeSongId:(NSString *)songId fromPlaylistId:(NSString *)playlistId completion:(nullable void (^)(BOOL ok))completion;
/// 查询歌单内全部歌曲（按加入时间倒序，主线程回调）
- (void)fetchSongsInPlaylistId:(NSString *)playlistId completion:(void (^)(NSArray<SCSongModel *> *songs))completion;

#pragma mark - Play History & Search History (User Scoped 按 userId 隔离历史)
/// 异步记录用户播放历史（同一用户同一首歌以 userId_songId 去重并刷新 playedAt 时间戳）
- (void)recordPlayHistoryForUser:(NSString *)userId song:(SCSongModel *)song;
/// 查询用户最近播放历史（按 playedAt 倒序截取 limit 条，主线程回调）
- (void)fetchPlayHistoryForUser:(NSString *)userId limit:(NSInteger)limit completion:(void (^)(NSArray<SCSongModel *> *songs))completion;

/// 异步保存搜索关键词（自动裁剪空白并按 userId + 小写词去重，保留原始大小写用于展示）
- (void)saveSearchKeyword:(NSString *)keyword forUser:(NSString *)userId;
/// 删除单条搜索历史记录
- (void)deleteSearchKeyword:(NSString *)keyword forUser:(NSString *)userId completion:(nullable void (^)(void))completion;
/// 清空指定用户的全部搜索历史
- (void)clearSearchHistoryForUser:(NSString *)userId completion:(nullable void (^)(void))completion;
/// 查询指定用户最近的搜索关键词列表（按 searchedAt 倒序，主线程回调）
- (void)fetchSearchHistoryForUser:(NSString *)userId limit:(NSInteger)limit completion:(void (^)(NSArray<NSString *> *keywords))completion;

#pragma mark - Downloads (User Scoped Record -> Shared Audio File 下载记录隔离，音频文件全局共享)
/// 保存或更新下载任务记录（表 sc_downloads）
- (void)saveDownload:(SCDownloadModel *)model completion:(nullable void (^)(BOOL ok))completion;
/// 删除指定用户的下载记录，并返回全库中该 songId 仍被多少个账号引用
/// @param completion remainingRefsForSong == 0 时，上层 SCDownloadManager 才可安全删除沙盒中的共享 .mp3 文件
- (void)deleteDownloadForUser:(NSString *)userId songId:(NSString *)songId completion:(void (^)(NSInteger remainingRefsForSong))completion;
/// 查询指定用户的下载列表（按 updatedAt 倒序，主线程回调）
- (void)fetchDownloadsForUser:(NSString *)userId completion:(void (^)(NSArray<SCDownloadModel *> *items))completion;

@end

NS_ASSUME_NONNULL_END
