//
//  SCMusicService.h
//  SpotifyClone
//
//  音乐推荐、播放地址实时获取、歌单/专辑/艺人详情与 LRC 歌词业务服务层。
//

#import <Foundation/Foundation.h>
#import "../Models/SCSongModel.h"
#import "../Models/SCAlbumModel.h"
#import "../Models/SCArtistModel.h"
#import "../Models/SCPlaylistModel.h"
#import "../Models/SCLyricModel.h"

NS_ASSUME_NONNULL_BEGIN

@interface SCHomeFeedPayload : NSObject
@property (nonatomic, copy) NSArray<SCPlaylistModel *> *quickPlaylists;
@property (nonatomic, copy) NSArray<SCSongModel *> *listenSongs;
@property (nonatomic, copy) NSArray<SCPlaylistModel *> *recommendedPlaylists;
@property (nonatomic, copy) NSArray<SCArtistModel *> *topArtists;
@property (nonatomic, copy) NSArray<SCAlbumModel *> *latestAlbums;
@property (nonatomic, copy) NSArray<SCPlaylistModel *> *topLists;
@end

typedef NS_ENUM(NSInteger, SCHomeMoreSectionStyle) {
    SCHomeMoreSectionStylePlaylist = 0, // 横向方形歌单卡片（SCHomeTagMediaCardCell）
    SCHomeMoreSectionStyleAlbum,        // 横向方形专辑卡片（SCHomeTagMediaCardCell，带专辑/EP标签）
    SCHomeMoreSectionStyleArtist        // 横向正圆艺人卡片（SCHomeArtistCircleCell）
};

@interface SCHomeMoreSection : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, assign) SCHomeMoreSectionStyle style;
@property (nonatomic, copy) NSArray *items;
@end

@interface SCMusicService : NSObject

/// 并发拉取首页全部真实推荐模块（歌单、新歌、热门歌手、新碟、排行榜）
+ (void)fetchHomeFeedWithCompletion:(void (^)(SCHomeFeedPayload * _Nullable payload, NSError * _Nullable error))completion;

/// 首页上拉分页加载更多分区（filterIndex: 0=全部[最多6页], 1=音乐[最多4页]）
+ (void)fetchHomeMoreSectionsForPage:(NSInteger)page
                         filterIndex:(NSInteger)filterIndex
                          completion:(void (^)(NSArray<SCHomeMoreSection *> * _Nullable sections,
                                               BOOL hasMore,
                                               NSError * _Nullable error))completion;

/// 实时拉取单曲播放地址（/song/url/v1），解析试听区间并自动升级 HTTPS
+ (void)fetchPlayableURLForSongId:(NSString *)songId
                       completion:(void (^)(NSString * _Nullable urlString, BOOL isTrial, NSTimeInterval trialEndSeconds, NSError * _Nullable error))completion;

/// 获取歌单头信息（/playlist/detail）与分页歌曲（/playlist/track/all，规避未登录 10 首截断）
+ (void)fetchPlaylistDetailWithId:(NSString *)playlistId
                       completion:(void (^)(SCPlaylistModel * _Nullable playlist, NSArray<SCSongModel *> * _Nullable songs, NSError * _Nullable error))completion;

+ (void)fetchPlaylistTracksWithId:(NSString *)playlistId
                            limit:(NSInteger)limit
                           offset:(NSInteger)offset
                       completion:(void (^)(NSArray<SCSongModel *> * _Nullable songs, NSError * _Nullable error))completion;

/// 获取专辑详情与曲目（/album）
+ (void)fetchAlbumDetailWithId:(NSString *)albumId
                    completion:(void (^)(SCAlbumModel * _Nullable album, NSArray<SCSongModel *> * _Nullable songs, NSError * _Nullable error))completion;

/// 获取艺人详情、热门歌曲、专辑列表与简介（/artists + /artist/album + /artist/desc）
+ (void)fetchArtistDetailWithId:(NSString *)artistId
                     completion:(void (^)(SCArtistModel * _Nullable artist,
                                          NSArray<SCSongModel *> * _Nullable hotSongs,
                                          NSArray<SCAlbumModel *> * _Nullable albums,
                                          NSString * _Nullable fullDesc,
                                          NSError * _Nullable error))completion;

/// 获取并后台解析 LRC 歌词（/lyric）
+ (void)fetchLyricForSongId:(NSString *)songId
                 completion:(void (^)(SCLyricModel * _Nullable lyric, NSError * _Nullable error))completion;

/// 获取歌单分类列表（/playlist/catlist）与按分类拉取精选歌单（/top/playlist）
+ (void)fetchBrowseCategoriesWithCompletion:(void (^)(NSArray<NSString *> * _Nullable categories, NSError * _Nullable error))completion;
+ (void)fetchPlaylistsByCategory:(NSString *)category
                           limit:(NSInteger)limit
                      completion:(void (^)(NSArray<SCPlaylistModel *> * _Nullable playlists, NSError * _Nullable error))completion;

@end

NS_ASSUME_NONNULL_END
