//
//  SCUserRecordModels.h
//  SpotifyClone
//
//  按 userId 隔离的轻量关联/历史记录模型（收藏、歌单-歌曲关系、播放历史、搜索历史）。
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, SCFavoriteTargetType) {
    SCFavoriteTargetSong = 0,
    SCFavoriteTargetPlaylist = 1,
    SCFavoriteTargetAlbum = 2,
    SCFavoriteTargetArtist = 3
};

@interface SCFavoriteRecord : NSObject
@property (nonatomic, copy) NSString *recordKey;       // "<userId>_<type>_<targetId>"
@property (nonatomic, copy) NSString *userId;
@property (nonatomic, assign) SCFavoriteTargetType targetType;
@property (nonatomic, copy) NSString *targetId;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, copy) NSString *coverURL;
@property (nonatomic, assign) NSTimeInterval createdAt;
@end

@interface SCPlaylistSongRecord : NSObject
@property (nonatomic, copy) NSString *recordKey;       // "<playlistId>_<songId>"
@property (nonatomic, copy) NSString *playlistId;
@property (nonatomic, copy) NSString *songId;
@property (nonatomic, assign) NSTimeInterval addedAt;
@end

@interface SCPlayHistoryRecord : NSObject
@property (nonatomic, copy) NSString *recordKey;       // "<userId>_<songId>"
@property (nonatomic, copy) NSString *userId;
@property (nonatomic, copy) NSString *songId;
@property (nonatomic, assign) NSTimeInterval playedAt;
@end

@interface SCSearchHistoryRecord : NSObject
@property (nonatomic, copy) NSString *recordKey;       // "<userId>_<keyword>"
@property (nonatomic, copy) NSString *userId;
@property (nonatomic, copy) NSString *keyword;
@property (nonatomic, assign) NSTimeInterval searchedAt;
@end

NS_ASSUME_NONNULL_END
