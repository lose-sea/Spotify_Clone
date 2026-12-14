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

@property (nonatomic, copy) NSString *songId;   // 歌曲唯一 ID (数据库主键)
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *artistId; // 主歌手 ID
@property (nonatomic, copy) NSString *artistName;   // 歌手名字
@property (nonatomic, copy) NSString *albumId;      // 专辑 ID
@property (nonatomic, copy) NSString *albumName;     // 专辑名称
@property (nonatomic, copy) NSString *coverURL;     // 专辑封面图链接
@property (nonatomic, assign) NSInteger durationMs;     // 歌曲总时长
@property (nonatomic, assign) NSInteger fee;        // 网易云版权/收费标识：0 免费、1 VIP 曲目、4 付费专辑、8 低音质免费

#pragma mark - 运行时瞬态字段（不入库）

@property (nonatomic, copy, nullable) NSString *playURL;    // 播放前请求回来的真实音频流地址
@property (nonatomic, assign) BOOL isTrial;             // 标记拿到的音频是否是 VIP 试听片段
@property (nonatomic, assign) NSTimeInterval trialEndSeconds;       // 试听片段的结束时间点   

@end

NS_ASSUME_NONNULL_END
