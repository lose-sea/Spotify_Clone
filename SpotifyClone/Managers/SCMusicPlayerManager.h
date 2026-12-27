//
//  SCMusicPlayerManager.h
//  SpotifyClone
//
//  【架构层：Manager 核心播放器中枢】
//  职责：全局唯一 AVPlayer 音频播放控制器。
//  核心能力：
//  1. 离线优先 + 实时取链：播放前先查询 SCDownloadManager 本地沙盒缓存，未命中再调用 SCMusicService 实时拉取播放链；
//  2. KVO 状态机与时间观察：规范管理 AVPlayer.timeControlStatus、AVPlayerItem.status、周期时间观察者与播完通知；
//  3. 并发竞态防护：通过递增 loadToken 丢弃快速切歌产生的过期网络/歌词回调；
//  4. 子系统编排：串联 SCPlayerQueueManager（队列）、SCAudioSessionManager（后台/中断）、
//     SCRemoteCommandManager（锁屏控制）、SCLibraryManager（播放历史）及通知驱动各播放 UI。
//

#import <Foundation/Foundation.h>
#import "SCPlayerQueueManager.h"
#import "../Models/SCSongModel.h"
#import "../Models/SCLyricModel.h"

NS_ASSUME_NONNULL_BEGIN

/// 切歌或获取到新试听元数据时派发（object = 当前 SCSongModel）
FOUNDATION_EXPORT NSNotificationName const SCPlayerTrackDidChangeNotification;
/// 播放状态（Idle/Loading/Playing/Paused/Error）或播放模式变更时派发（object = self）
FOUNDATION_EXPORT NSNotificationName const SCPlayerStateDidChangeNotification;
/// 播放进度周期更新（约每 0.25s）或 Seek 完成时派发（userInfo 含 currentTime / duration）
FOUNDATION_EXPORT NSNotificationName const SCPlayerProgressDidChangeNotification;
/// 歌词异步拉取与解析完成时派发（object = SCLyricModel 或 nil）
FOUNDATION_EXPORT NSNotificationName const SCPlayerLyricDidUpdateNotification;

/// 播放器对外暴露的统一状态机枚举
typedef NS_ENUM(NSInteger, SCPlaybackState) {
    SCPlaybackStateIdle = 0,     // 初始空闲态（尚无加载歌曲）
    SCPlaybackStateLoading = 1,  // 正在请求播放链接或缓冲音频流
    SCPlaybackStatePlaying = 2,  // 正在正常出声播放
    SCPlaybackStatePaused = 3,   // 已暂停（用户暂停、拔出耳机或来电中断）
    SCPlaybackStateError = 4     // 无版权、链接获取失败或 AVPlayerItem 加载异常
};

@interface SCMusicPlayerManager : NSObject

/// 全局唯一播放器单例
+ (instancetype)sharedManager;

/// 播放队列与模式管理器（只读暴露给队列页/UI 查询队列内容与播放模式）
@property (nonatomic, strong, readonly) SCPlayerQueueManager *queueManager;
/// 当前正在加载或播放的歌曲模型
@property (nonatomic, strong, readonly, nullable) SCSongModel *currentSong;
/// 当前歌曲对应的已解析歌词模型（无歌词或加载中时为 nil）
@property (nonatomic, strong, readonly, nullable) SCLyricModel *currentLyric;
/// 当前播放器状态机状态
@property (nonatomic, assign, readonly) SCPlaybackState state;
/// 便捷只读属性：等价于 state == SCPlaybackStatePlaying
@property (nonatomic, assign, readonly) BOOL isPlaying;
/// 当前已播放秒数
@property (nonatomic, assign, readonly) NSTimeInterval currentTime;
/// 当前曲目总时长（秒）；AVPlayer 尚未就绪时先以歌曲元数据 durationMs 兜底
@property (nonatomic, assign, readonly) NSTimeInterval duration;
/// 标记当前播放是否直接命中了沙盒离线文件（供 UI 展示“已下载/离线播放”标识）
@property (nonatomic, assign, readonly) BOOL isPlayingOfflineFile;

/// 当前曲目自然播完时的外部拦截回调（返回 YES 表示由外部接管，例如一起听房间同步切歌或暂停，不再执行本地单曲队列回绕）
@property (nonatomic, copy, nullable) BOOL (^onCurrentTrackDidFinish)(SCSongModel *song);

/// 使用指定歌单/列表替换当前队列并从 startIndex 开始播放
- (void)playSongs:(NSArray<SCSongModel *> *)songs startIndex:(NSInteger)index;
/// 单曲播放（内部将队列重置为仅包含该曲目的单元素列表）
- (void)playSong:(SCSongModel *)song;
/// 一起听接管：立即撤下旧曲并准备单曲，音频就绪后由调用方决定进度和是否播放。传 nil 清空并停止。
- (void)prepareSynchronizedSong:(nullable SCSongModel *)song whenReady:(dispatch_block_t)whenReady;
/// 切换到当前队列中的指定下标曲目并播放
- (void)selectQueueIndex:(NSInteger)index;
/// 播放/暂停一键切换（若尚未构建 PlayerItem 但已有 currentSong，则自动重新加载）
- (void)togglePlayPause;
/// 恢复播放并确保音频会话激活
- (void)play;
/// 暂停播放
- (void)pause;
/// 手动切换下一曲（若为单曲循环模式，手动点击下一曲仍会跳到下一首）
- (void)playNext;
/// 上一曲（符合 Spotify 习惯：当前进度 > 3 秒时先重播本曲开头，<= 3 秒才真正切到上一曲）
- (void)playPrevious;
/// 精确跳转到指定时间点（秒），并同步刷新进度通知与锁屏控制中心
- (void)seekToTime:(NSTimeInterval)seconds;
/// 轮换播放模式（顺序 -> 随机 -> 单曲循环）并返回新模式
- (SCPlayMode)cyclePlayMode;

@end

NS_ASSUME_NONNULL_END
