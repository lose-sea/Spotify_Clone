//
//  SCMusicService.h
//  SpotifyClone
//
//  架构定位：Services 网络服务层 - 核心音乐业务聚合服务。
//  职责：
//  1. 使用 dispatch_group 并发聚合首页首屏推荐与上拉分页分区数据。
//  2. 实时拉取单曲播放链接（/song/url/v1），解析 VIP 试听区间并自动升级 HTTPS（禁止持久化过期 URL）。
//  3. 拉取歌单详情（/playlist/detail + /playlist/track/all 组合规避未登录 10 首截断）、专辑详情、艺人三路并发详情。
//  4. 后台解析 LRC 原文/翻译歌词及浏览分类数据。
//  调用方：Home / Detail / Search / Player / Download 等上层模块；被调用方：SCNetworkManager、YYModel、SCLyricParser。
//

#import <Foundation/Foundation.h>
#import "../Models/SCSongModel.h"
#import "../Models/SCAlbumModel.h"
#import "../Models/SCArtistModel.h"
#import "../Models/SCPlaylistModel.h"
#import "../Models/SCRadioModel.h"
#import "../Models/SCLyricModel.h"

NS_ASSUME_NONNULL_BEGIN

#pragma mark - Home Feed Data Payloads

/// 首页首屏并发聚合的数据载体（对应首页 6 个核心内容模块）
@interface SCHomeFeedPayload : NSObject
/// 顶部 2x3 快捷跳转歌单（取推荐歌单前 6 个）
@property (nonatomic, copy) NSArray<SCPlaylistModel *> *quickPlaylists;
/// 推荐新歌列表（「开始收听」&「为你推荐的热播歌曲」）
@property (nonatomic, copy) NSArray<SCSongModel *> *listenSongs;
/// 更多推荐歌单横向列表（取推荐歌单第 7 个起）
@property (nonatomic, copy) NSArray<SCPlaylistModel *> *recommendedPlaylists;
/// 热门艺人圆形头像横向列表（「你最爱的艺人」）
@property (nonatomic, copy) NSArray<SCArtistModel *> *topArtists;
/// 新碟上架横向列表（「收录你喜爱歌曲的专辑」）
@property (nonatomic, copy) NSArray<SCAlbumModel *> *latestAlbums;
/// 官方音乐榜单列表
@property (nonatomic, copy) NSArray<SCPlaylistModel *> *topLists;
@end

/// 首页上拉分页“更多发现”分区的渲染样式枚举
typedef NS_ENUM(NSInteger, SCHomeMoreSectionStyle) {
    SCHomeMoreSectionStylePlaylist = 0, // 横向方形歌单卡片（SCHomeTagMediaCardCell）
    SCHomeMoreSectionStyleAlbum,        // 横向方形专辑卡片（SCHomeTagMediaCardCell，带专辑/EP标签）
    SCHomeMoreSectionStyleArtist,       // 横向正圆艺人卡片（SCHomeArtistCircleCell）
    SCHomeMoreSectionStyleRadio         // 横向方形播客/有声书卡片（SCHomeTagMediaCardCell，带分类标签）
};

/// 首页上拉分页加载的单个动态分区模型
@interface SCHomeMoreSection : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, assign) SCHomeMoreSectionStyle style;
@property (nonatomic, copy) NSArray *items;
@end



#pragma mark - SCMusicService

@interface SCMusicService : NSObject

/// 使用 dispatch_group 并发拉取首页全部真实推荐模块（歌单、新歌、热门歌手、新碟、排行榜）
/// @note 允许部分接口失败时的优雅降级：仅当 5 个接口全部失败时才通过 error 回调报错
+ (void)fetchHomeFeedWithCompletion:(void (^)(SCHomeFeedPayload * _Nullable payload, NSError * _Nullable error))completion;

/// 首页上拉分页加载更多分区（filterIndex: 0=全部[最多6页], 1=音乐[最多4页], 3=播客[最多3页], 4=有声书[最多2页]）
/// @note 内部通过预分配槽位数组 + @synchronized 保证异步并发响应后分区顺序严格稳定
+ (void)fetchHomeMoreSectionsForPage:(NSInteger)page
                         filterIndex:(NSInteger)filterIndex
                          completion:(void (^)(NSArray<SCHomeMoreSection *> * _Nullable sections,
                                               BOOL hasMore,
                                               NSError * _Nullable error))completion;

/// 并发拉取首页「播客」或「有声书」频道首屏推荐分区与顶部快捷入口
+ (void)fetchRadioFeedForAudiobook:(BOOL)isAudiobook
                        completion:(void (^)(NSArray<SCRadioModel *> * _Nullable shortcutRadios,
                                             NSArray<SCHomeMoreSection *> * _Nullable sections,
                                             NSError * _Nullable error))completion;

/// 并发获取电台/播客/有声书详情（/dj/detail）与分页节目列表（/dj/program）
+ (void)fetchRadioDetailWithId:(NSString *)radioId
                         limit:(NSInteger)limit
                        offset:(NSInteger)offset
                    completion:(void (^)(SCRadioModel * _Nullable radio,
                                         NSArray<SCSongModel *> * _Nullable episodes,
                                         BOOL hasMore,
                                         NSInteger totalCount,
                                         NSError * _Nullable error))completion;

/// 分页拉取电台/播客/有声书节目分集列表（/dj/program），每期映射为 SCSongModel 直接复用播放器
+ (void)fetchRadioProgramsWithId:(NSString *)radioId
                           limit:(NSInteger)limit
                          offset:(NSInteger)offset
                      completion:(void (^)(NSArray<SCSongModel *> * _Nullable episodes,
                                           BOOL hasMore,
                                           NSInteger totalCount,
                                           NSError * _Nullable error))completion;

/// 实时拉取单曲播放地址（/song/url/v1），解析试听区间并自动升级 HTTPS
/// @note 播放链接带有 CDN 时效签名，严禁写入 WCDB 持久化，每次播放在线歌曲或发起下载前必须实时获取
/// @param songId 歌曲唯一 ID
/// @param completion 主线程回调：urlString（空则表示无权限）、isTrial（是否试听版）、trialEndSeconds（试听结束秒数）
+ (void)fetchPlayableURLForSongId:(NSString *)songId
                       completion:(void (^)(NSString * _Nullable urlString, BOOL isTrial, NSTimeInterval trialEndSeconds, NSError * _Nullable error))completion;

/// 并发获取歌单头信息（/playlist/detail）与分页歌曲（/playlist/track/all，规避未登录 10 首截断）
+ (void)fetchPlaylistDetailWithId:(NSString *)playlistId
                       completion:(void (^)(SCPlaylistModel * _Nullable playlist, NSArray<SCSongModel *> * _Nullable songs, NSError * _Nullable error))completion;

/// 分页拉取歌单曲目列表（/playlist/track/all）
+ (void)fetchPlaylistTracksWithId:(NSString *)playlistId
                            limit:(NSInteger)limit
                           offset:(NSInteger)offset
                       completion:(void (^)(NSArray<SCSongModel *> * _Nullable songs, NSError * _Nullable error))completion;

/// 获取专辑详情与曲目（/album），并对缺少单曲封面的曲目自动回退使用专辑封面
+ (void)fetchAlbumDetailWithId:(NSString *)albumId
                    completion:(void (^)(SCAlbumModel * _Nullable album, NSArray<SCSongModel *> * _Nullable songs, NSError * _Nullable error))completion;

/// 三路并发获取艺人详情、热门歌曲、专辑列表与简介（/artists + /artist/album + /artist/desc）
+ (void)fetchArtistDetailWithId:(NSString *)artistId
                     completion:(void (^)(SCArtistModel * _Nullable artist,
                                          NSArray<SCSongModel *> * _Nullable hotSongs,
                                          NSArray<SCAlbumModel *> * _Nullable albums,
                                          NSString * _Nullable fullDesc,
                                          NSError * _Nullable error))completion;

/// 获取并在后台高优先级队列解析 LRC 歌词（/lyric），解析完成后切回主线程回调
+ (void)fetchLyricForSongId:(NSString *)songId
                 completion:(void (^)(SCLyricModel * _Nullable lyric, NSError * _Nullable error))completion;

/// 获取歌单分类列表（/playlist/catlist）与按分类拉取精选歌单（/top/playlist）
+ (void)fetchBrowseCategoriesWithCompletion:(void (^)(NSArray<NSString *> * _Nullable categories, NSError * _Nullable error))completion;
+ (void)fetchPlaylistsByCategory:(NSString *)category
                           limit:(NSInteger)limit
                      completion:(void (^)(NSArray<SCPlaylistModel *> * _Nullable playlists, NSError * _Nullable error))completion;

@end

NS_ASSUME_NONNULL_END
