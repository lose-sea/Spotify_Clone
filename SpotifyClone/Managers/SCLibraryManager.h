//
//  SCLibraryManager.h
//  SpotifyClone
//
//  【架构层：Manager 业务管理层】
//  职责：音乐库、收藏/喜欢、自建歌单、播放历史与搜索历史的业务协调器。
//  核心设计：
//  - 内存索引缓存 + WCDB 异步落盘：使用 NSMutableSet 在内存中维护当前用户的喜欢/收藏 ID 集合，
//    让列表 Cell 与播放器实现 O(1) 同步查询；写操作先更新内存索引再异步写入 WCDB，避免阻塞主线程。
//  - 多账号数据隔离：所有读写均绑定 activeUserId（正式账号或固定 guest 游客 ID），
//    并监听 SCUserDidChangeNotification 在登录/切换账号/退出时自动重载内存索引。
//  调用关系：被首页、搜索页、音乐库、歌单详情、播放器、抽屉等 VC/Manager 调用；向下依赖 SCDatabaseManager 与 SCUserManager。
//

#import <Foundation/Foundation.h>
#import "../Models/SCSongModel.h"
#import "../Models/SCAlbumModel.h"
#import "../Models/SCArtistModel.h"
#import "../Models/SCPlaylistModel.h"
#import "../Models/SCRadioModel.h"
#import "../Models/SCUserRecordModels.h"

NS_ASSUME_NONNULL_BEGIN

/// 收藏状态、自建歌单或当前用户索引发生变化时在主线程派发的通知（音乐库/播放器红心等 UI 监听刷新）
FOUNDATION_EXPORT NSNotificationName const SCLibraryDidChangeNotification;

@interface SCLibraryManager : NSObject

/// 全局单例入口
+ (instancetype)sharedManager;

/// 刷新当前登录用户的内存收藏索引（初始化及监听到 SCUserDidChangeNotification 登录/切换账号时自动触发）
- (void)reloadForCurrentUser;

#pragma mark - 喜欢歌曲 / 收藏歌单专辑 / 关注艺人（内存 O(1) 同步查询 + WCDB 异步落盘）
/// 同步判断歌曲是否已喜欢（直接查内存 NSMutableSet，适合在 cellForItem 中高频调用）
- (BOOL)isSongLiked:(NSString *)songId;
/// 同步判断艺人是否已关注
- (BOOL)isArtistFollowed:(NSString *)artistId;
/// 同步判断歌单是否已收藏
- (BOOL)isPlaylistFavorited:(NSString *)playlistId;
/// 同步判断专辑是否已收藏
- (BOOL)isAlbumFavorited:(NSString *)albumId;
/// 同步判断播客/有声书是否已订阅
- (BOOL)isRadioFavorited:(NSString *)radioId;

/// 切换喜欢歌曲状态（先落盘歌曲元数据到全局表，再增删当前用户的收藏记录，完成后回调最新状态）
- (void)toggleLikeSong:(SCSongModel *)song completion:(nullable void (^)(BOOL isLiked))completion;
/// 切换关注艺人状态
- (void)toggleFollowArtist:(SCArtistModel *)artist completion:(nullable void (^)(BOOL isFollowed))completion;
/// 切换收藏歌单状态
- (void)toggleFavoritePlaylist:(SCPlaylistModel *)playlist completion:(nullable void (^)(BOOL isFavorited))completion;
/// 切换收藏专辑状态
- (void)toggleFavoriteAlbum:(SCAlbumModel *)album completion:(nullable void (^)(BOOL isFavorited))completion;
/// 切换订阅播客/有声书状态
- (void)toggleFavoriteRadio:(SCRadioModel *)radio completion:(nullable void (^)(BOOL isFavorited))completion;

/// 异步获取当前用户喜欢的全部歌曲完整模型列表（先查收藏 ID 再反查全局歌曲表）
- (void)fetchLikedSongsWithCompletion:(void (^)(NSArray<SCSongModel *> *songs))completion;
/// 异步按目标类型（歌曲/艺人/歌单/专辑）获取当前用户的收藏记录列表
- (void)fetchFavoritesByType:(SCFavoriteTargetType)type completion:(void (^)(NSArray<SCFavoriteRecord *> *records))completion;

#pragma mark - 自建歌单 CRUD（按 userId 隔离存储）
/// 创建本地自建歌单（自动去除首尾空白并生成 local_UUID 主键）
- (void)createPlaylistWithName:(NSString *)name completion:(nullable void (^)(SCPlaylistModel * _Nullable playlist))completion;
/// 重命名自建歌单并更新时间戳
- (void)renamePlaylist:(SCPlaylistModel *)playlist toName:(NSString *)newName completion:(nullable void (^)(BOOL ok))completion;
/// 删除指定自建歌单及其关联曲目映射
- (void)deletePlaylistWithId:(NSString *)playlistId completion:(nullable void (^)(BOOL ok))completion;
/// 异步获取当前用户的全部自建歌单
- (void)fetchUserPlaylistsWithCompletion:(void (^)(NSArray<SCPlaylistModel *> *playlists))completion;
/// 将歌曲加入指定自建歌单（同时更新全局歌曲元数据表）
- (void)addSong:(SCSongModel *)song toPlaylistId:(NSString *)playlistId completion:(nullable void (^)(BOOL ok))completion;
/// 从指定自建歌单中移除歌曲
- (void)removeSongId:(NSString *)songId fromPlaylistId:(NSString *)playlistId completion:(nullable void (^)(BOOL ok))completion;
/// 异步获取指定自建歌单内的全部歌曲列表
- (void)fetchSongsInPlaylistId:(NSString *)playlistId completion:(void (^)(NSArray<SCSongModel *> *songs))completion;

#pragma mark - 播放历史 & 搜索历史（按 userId 隔离）
/// 记录当前用户播放过指定歌曲（内部异步写入全局歌曲表与用户播放历史表）
- (void)recordPlaySong:(SCSongModel *)song;
/// 异步获取当前用户最近播放的歌曲列表（按播放时间倒序，限制返回条数）
- (void)fetchPlayHistoryWithLimit:(NSInteger)limit completion:(void (^)(NSArray<SCSongModel *> *songs))completion;

/// 保存一条搜索关键词（去重并刷新时间戳）
- (void)addSearchKeyword:(NSString *)keyword;
/// 删除单条搜索历史
- (void)deleteSearchKeyword:(NSString *)keyword completion:(nullable void (^)(void))completion;
/// 清空当前用户的全部搜索历史
- (void)clearSearchHistoryWithCompletion:(nullable void (^)(void))completion;
/// 异步获取当前用户最近搜索关键词列表（最多 20 条）
- (void)fetchSearchHistoryWithCompletion:(void (^)(NSArray<NSString *> *keywords))completion;

@end

NS_ASSUME_NONNULL_END
