//
//  SCPlaylistModel.h
//  SpotifyClone
//
//  歌单模型（同时承载网易云在线歌单与用户本地 WCDB 自建歌单）。
//

#import <Foundation/Foundation.h>
#import <YYModel/YYModel.h>

NS_ASSUME_NONNULL_BEGIN

@interface SCPlaylistModel : NSObject <YYModel>

@property (nonatomic, copy) NSString *playlistId;
@property (nonatomic, copy) NSString *userId;       // 本地自建歌单归属 userId；在线歌单为空
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *coverURL;
@property (nonatomic, copy) NSString *desc;
@property (nonatomic, copy) NSString *creatorName;
@property (nonatomic, assign) long long playCount;
@property (nonatomic, assign) NSInteger trackCount;
@property (nonatomic, assign) BOOL isUserCreated;       // 是否是本地自建的歌单
@property (nonatomic, assign) NSTimeInterval updatedAt;

@end

NS_ASSUME_NONNULL_END
