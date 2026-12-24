//
//  SCListeningStatsManager.h
//  SpotifyClone
//
//  【架构层：Manager 业务管理层】
//  职责：按当前 userId（含游客 guest）隔离的真实收听统计管理器。
//  核心能力：
//  - 记录真实播放次数（带 sessionId 去重与短时间防抖，不伪造时长）
//  - 基于 CACurrentMediaTime() 累计真实播放秒数（节流落盘与通知）
//  - 仅持久化稳定歌曲/艺人元数据，绝不保存会过期的 playURL / isTrial / trialEndSeconds
//  - 汇总生成供界面展示的 SCListeningStatsSnapshot（近 7/14 日、24 小时、时段分布、常听歌手、单曲排行）
//

#import <Foundation/Foundation.h>
#import "../Models/SCSongModel.h"

NS_ASSUME_NONNULL_BEGIN

/// 收听统计数据更新通知（始终在主线程派发）
FOUNDATION_EXPORT NSNotificationName const SCListeningStatsDidUpdateNotification;

/// 听歌曲线时间维度
typedef NS_ENUM(NSInteger, SCListeningChartRange) {
    SCListeningChartRange7Days = 0,   ///< 近 7 日
    SCListeningChartRangeHourly = 1,  ///< 24 小时（每 2 小时聚合一个节点，共 12 点）
    SCListeningChartRange14Days = 2   ///< 近 14 日
};

/// 曲线图表单个采样点
@interface SCListeningChartPoint : NSObject

@property (nonatomic, copy) NSString *label;
@property (nonatomic, copy) NSString *detailLabel;
@property (nonatomic, assign) NSTimeInterval minutes;
@property (nonatomic, assign) NSInteger playCount;
@property (nonatomic, assign) BOOL isHighlighted;

@end

/// 常听单曲排行条目
@interface SCListeningTopTrackItem : NSObject

@property (nonatomic, strong) SCSongModel *song;
@property (nonatomic, assign) NSInteger playCount;
@property (nonatomic, assign) NSTimeInterval totalSeconds;
@property (nonatomic, assign) NSTimeInterval lastPlayedAt;

@end

/// 常听歌手排行条目
@interface SCListeningTopArtistItem : NSObject

@property (nonatomic, copy) NSString *artistId;
@property (nonatomic, copy) NSString *artistName;
@property (nonatomic, copy, nullable) NSString *avatarURL;
@property (nonatomic, assign) NSInteger playCount;
@property (nonatomic, assign) NSTimeInterval totalSeconds;
@property (nonatomic, assign) NSTimeInterval lastPlayedAt;

@end

/// 统计页面只读快照
@interface SCListeningStatsSnapshot : NSObject

@property (nonatomic, assign) NSTimeInterval totalMinutes;
@property (nonatomic, assign) NSInteger totalPlayCount;
@property (nonatomic, assign) NSInteger activeDaysCount;
@property (nonatomic, copy) NSString *personaTitle;
@property (nonatomic, copy) NSString *personaSummary;

@property (nonatomic, copy) NSArray<SCListeningChartPoint *> *points7Days;
@property (nonatomic, copy) NSArray<SCListeningChartPoint *> *pointsHourly;
@property (nonatomic, copy) NSArray<SCListeningChartPoint *> *points14Days;

@property (nonatomic, copy) NSArray<NSNumber *> *hourlyMinutes24;
@property (nonatomic, copy) NSArray<NSNumber *> *hourlyPlays24;
@property (nonatomic, assign) NSInteger peakHour;            ///< 0~23，无数据时为 -1
@property (nonatomic, assign) NSInteger dominantPeriodIndex; ///< 0清晨 1午后 2傍晚 3深夜，无数据时为 -1
@property (nonatomic, copy) NSArray<NSNumber *> *periodShares; ///< 4 个整数百分比，有数据时总和为 100

@property (nonatomic, copy) NSArray<SCListeningTopTrackItem *> *topTracks;   ///< Top 5
@property (nonatomic, copy) NSArray<SCListeningTopArtistItem *> *topArtists; ///< Top 6

@end

@interface SCListeningStatsManager : NSObject

/// 全局单例
+ (instancetype)sharedManager;

/// 按当前登录用户（未登录兜底 guest）重新加载统计数据
- (void)reloadForCurrentUser;

/// 记录一次真实开播（仅在确实开始播放时调用；相同 sessionId 自动去重，绝不伪造时长）
- (void)recordSongPlay:(SCSongModel *)song sessionId:(nullable NSString *)sessionId;

/// 记录播放进度增量（playing 时累计真实秒数，暂停/切歌/后台时传 isPlaying=NO 结算并暂停计时）
- (void)recordPlaybackProgressForSong:(nullable SCSongModel *)song isPlaying:(BOOL)isPlaying;

/// 生成当前用户的收听统计快照
- (SCListeningStatsSnapshot *)currentSnapshot;

/// 清空当前用户的收听统计（不影响其他账号）
- (void)clearCurrentUserStats;

@end

NS_ASSUME_NONNULL_END
