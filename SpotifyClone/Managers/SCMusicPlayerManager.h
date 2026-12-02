//
//  SCMusicPlayerManager.h
//  SpotifyClone
//
//  全局唯一 AVPlayer 音频播放中枢：
//  - 优先命本地已下载离线音频，未命中再实时调用 /song/url/v1 拉取播放链
//  - 规范管理 KVO（status / timeControlStatus）、周期时间观察者与播完通知
//  - 同步刷新歌词、播放历史与锁屏控制中心，并通过通知驱动 MiniPlayer / FullPlayer / Lyric 页
//

#import <Foundation/Foundation.h>
#import "SCPlayerQueueManager.h"
#import "../Models/SCSongModel.h"
#import "../Models/SCLyricModel.h"

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSNotificationName const SCPlayerTrackDidChangeNotification;
FOUNDATION_EXPORT NSNotificationName const SCPlayerStateDidChangeNotification;
FOUNDATION_EXPORT NSNotificationName const SCPlayerProgressDidChangeNotification;
FOUNDATION_EXPORT NSNotificationName const SCPlayerLyricDidUpdateNotification;

typedef NS_ENUM(NSInteger, SCPlaybackState) {
    SCPlaybackStateIdle = 0,
    SCPlaybackStateLoading = 1,
    SCPlaybackStatePlaying = 2,
    SCPlaybackStatePaused = 3,
    SCPlaybackStateError = 4
};

@interface SCMusicPlayerManager : NSObject

+ (instancetype)sharedManager;

@property (nonatomic, strong, readonly) SCPlayerQueueManager *queueManager;
@property (nonatomic, strong, readonly, nullable) SCSongModel *currentSong;
@property (nonatomic, strong, readonly, nullable) SCLyricModel *currentLyric;
@property (nonatomic, assign, readonly) SCPlaybackState state;
@property (nonatomic, assign, readonly) BOOL isPlaying;
@property (nonatomic, assign, readonly) NSTimeInterval currentTime;
@property (nonatomic, assign, readonly) NSTimeInterval duration;
@property (nonatomic, assign, readonly) BOOL isPlayingOfflineFile;

- (void)playSongs:(NSArray<SCSongModel *> *)songs startIndex:(NSInteger)index;
- (void)playSong:(SCSongModel *)song;
- (void)selectQueueIndex:(NSInteger)index;
- (void)togglePlayPause;
- (void)play;
- (void)pause;
- (void)playNext;
- (void)playPrevious;
- (void)seekToTime:(NSTimeInterval)seconds;
- (SCPlayMode)cyclePlayMode;

@end

NS_ASSUME_NONNULL_END
