//
//  SCUserRecordModels.h
//  SpotifyClone
//
//  按 userId 隔离的轻量关联/历史记录模型（收藏、歌单-歌曲关系、播放历史、搜索历史）。
//

//  【架构定位】Models 模型层 - 多账号隔离的用户行为记录模型集合。
//  按 userId 隔离的轻量关联/历史记录模型（收藏、歌单-歌曲关系、播放历史、搜索历史）。
//  【设计要点】通过复合主键 recordKey（如 "<userId>_<songId>"）实现同一设备多账号/游客切换时的数据完全隔离与幂等覆盖写入。
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// 给收藏的目标类型编号（同一张收藏表通过 targetType 统一存储歌曲/歌单/专辑/艺人）
typedef NS_ENUM(NSInteger, SCFavoriteTargetType) {
    SCFavoriteTargetSong = 0,       // 歌曲
    SCFavoriteTargetPlaylist = 1,       // 歌单
    SCFavoriteTargetAlbum = 2,      // 专辑
    SCFavoriteTargetArtist = 3,     // 艺人
    SCFavoriteTargetRadio = 4       // 播客/有声书电台
};


// 收藏记录表
@interface SCFavoriteRecord : NSObject
// 复合主键（保证同一用户对同一资源不会重复插入多条收藏记录）
@property (nonatomic, copy) NSString *recordKey;       // "<userId>_<type>_<targetId>"
@property (nonatomic, copy) NSString *userId;       // 所属用户 ID（@"guest" 或正式账号 UUID）
/// 收藏资源类型（歌曲 / 歌单 / 专辑 / 艺人）
@property (nonatomic, assign) SCFavoriteTargetType targetType;
/// 目标资源 ID（songId / playlistId / albumId / artistId）
@property (nonatomic, copy) NSString *targetId;
/// 冗余标题（用于列表快速渲染，减少多表关联查询）
@property (nonatomic, copy) NSString *title;
/// 冗余副标题（如歌手名 / 创建者名）
@property (nonatomic, copy) NSString *subtitle;
/// 冗余封面图 URL（HTTPS）
@property (nonatomic, copy) NSString *coverURL;
/// 收藏时间戳（用于按收藏时间倒序排列）
@property (nonatomic, assign) NSTimeInterval createdAt;
@end


// 歌单-歌曲关联表（多对多中间表：一首歌可加入多个自建歌单，一个歌单可包含多首歌）
@interface SCPlaylistSongRecord : NSObject
@property (nonatomic, copy) NSString *recordKey;       // "<playlistId>_<songId>"（复合主键，防重复添加同一首歌）
/// 所属本地自建歌单 ID
@property (nonatomic, copy) NSString *playlistId;
/// 关联歌曲 ID（实际歌曲详情从全局 SCSongTable 按 songId 查出）
@property (nonatomic, copy) NSString *songId;
/// 加入歌单的时间戳（用于歌单内曲目排序）
@property (nonatomic, assign) NSTimeInterval addedAt;
@end


// 播放历史表
@interface SCPlayHistoryRecord : NSObject
@property (nonatomic, copy) NSString *recordKey;       // "<userId>_<songId>"（复合主键，重复播放同一首歌时自动 upsert 更新 playedAt）
/// 所属用户 ID
@property (nonatomic, copy) NSString *userId;
/// 播放歌曲 ID
@property (nonatomic, copy) NSString *songId;
/// 最近一次播放时间戳（用于「最近播放」页倒序展示）
@property (nonatomic, assign) NSTimeInterval playedAt;
@end


// 搜索历史表
@interface SCSearchHistoryRecord : NSObject
@property (nonatomic, copy) NSString *recordKey;       // "<userId>_<keyword>"（复合主键，重复搜索相同关键词时自动刷新时间排到最前）
/// 所属用户 ID
@property (nonatomic, copy) NSString *userId;
/// 搜索关键词
@property (nonatomic, copy) NSString *keyword;
/// 最近一次搜索时间戳
@property (nonatomic, assign) NSTimeInterval searchedAt;
@end

NS_ASSUME_NONNULL_END
