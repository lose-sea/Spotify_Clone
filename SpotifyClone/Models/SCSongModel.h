//
//  SCSongModel.h
//  SpotifyClone
//
//  歌曲元数据模型（YYModel 兼容 /cloudsearch、/song/detail、/playlist/track/all 与 /personalized/newsong）。
//  注意：playURL / isTrial 属于临时播放态属性，绝不写入 WCDB 数据库（网易云链接 20 分钟过期）。
//

#import <Foundation/Foundation.h>
#import <YYModel/YYModel.h>

NS_ASSUME_NONNULL_BEGIN

@interface SCSongModel : NSObject <YYModel>

@property (nonatomic, copy) NSString *songId;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *artistId;
@property (nonatomic, copy) NSString *artistName;
@property (nonatomic, copy) NSString *albumId;
@property (nonatomic, copy) NSString *albumName;
@property (nonatomic, copy) NSString *coverURL;
@property (nonatomic, assign) NSInteger durationMs;
@property (nonatomic, assign) NSInteger fee;

#pragma mark - 运行时瞬态字段（不入库）

@property (nonatomic, copy, nullable) NSString *playURL;
@property (nonatomic, assign) BOOL isTrial;
@property (nonatomic, assign) NSTimeInterval trialEndSeconds;

@end

NS_ASSUME_NONNULL_END
