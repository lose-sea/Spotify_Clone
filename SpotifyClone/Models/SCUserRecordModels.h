//
//  SCUserRecordModels.h
//  SpotifyClone
//
//  按 userId 隔离的轻量关联/历史记录模型（收藏、歌单-歌曲关系、播放历史、搜索历史）。
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// 给收藏的目标类型编号
typedef NS_ENUM(NSInteger, SCFavoriteTargetType) {
    SCFavoriteTargetSong = 0,       // 歌曲
    SCFavoriteTargetPlaylist = 1,       // 歌单
    SCFavoriteTargetAlbum = 2,      // 专辑
    SCFavoriteTargetArtist = 3      // 艺人
};


// 收藏记录表
@interface SCFavoriteRecord : NSObject
// 复合主键
@property (nonatomic, copy) NSString *recordKey;       // "<userId>_<type>_<targetId>"
@property (nonatomic, copy) NSString *userId;       //
@property (nonatomic, assign) SCFavoriteTargetType targetType;
@property (nonatomic, copy) NSString *targetId;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, copy) NSString *coverURL;
@property (nonatomic, assign) NSTimeInterval createdAt;
@end


// 歌单-歌曲关联表
@interface SCPlaylistSongRecord : NSObject
@property (nonatomic, copy) NSString *recordKey;       // "<playlistId>_<songId>"
@property (nonatomic, copy) NSString *playlistId;
@property (nonatomic, copy) NSString *songId;
@property (nonatomic, assign) NSTimeInterval addedAt;
@end


// 播放历史表
@interface SCPlayHistoryRecord : NSObject
@property (nonatomic, copy) NSString *recordKey;       // "<userId>_<songId>"
@property (nonatomic, copy) NSString *userId;
@property (nonatomic, copy) NSString *songId;
@property (nonatomic, assign) NSTimeInterval playedAt;
@end


// 搜索历史表
@interface SCSearchHistoryRecord : NSObject
@property (nonatomic, copy) NSString *recordKey;       // "<userId>_<keyword>"
@property (nonatomic, copy) NSString *userId;
@property (nonatomic, copy) NSString *keyword;
@property (nonatomic, assign) NSTimeInterval searchedAt;
@end

NS_ASSUME_NONNULL_END
