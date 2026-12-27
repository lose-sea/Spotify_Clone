//
//  SCMusicPlayerManager.m
//  SpotifyClone
//
//  【AVPlayer 核心状态机与内存/并发安全实现】
//  核心工程知识点：
//  1. KVO 上下文指针（Context）：
//     使用静态变量自身地址（&kSCPlayerItemStatusContext）作为 KVO context，可彻底避免父类或子类
//     监听同名 keyPath 时发生分发冲突。
//  2. AVPlayerItem 安全解绑（observedItem）：
//     每次切歌都会新建 AVPlayerItem；用独立的 observedItem 强引用精确记录当前绑定了 KVO 和
//     播完通知的对象，在下次切歌或 dealloc 时先精准移除旧监听，防止 KVO 悬挂导致崩溃。
//  3. 周期时间观察者与循环引用防护：
//     addPeriodicTimeObserverForInterval: 返回的 timeObserverToken 由 AVPlayer 内部持有，
//     回调 Block 内使用 __weak/__strong 打破 self -> player -> block -> self 强引用环，
//     并在 dealloc 中配对调用 removeTimeObserver:。
//  4. 异步切歌竞态防护（loadToken）：
//     用户连续快速切歌时，上一首歌的 /song/url/v1 或歌词请求可能晚于下一首歌返回；
//     每次 loadSong:whenReady: 自增 loadToken，异步回调校验 token 不一致直接丢弃，杜绝“串音/串歌词”。
//

#import "SCMusicPlayerManager.h"
#import "SCAudioSessionManager.h"
#import "SCRemoteCommandManager.h"
#import "SCLibraryManager.h"
#import "SCListeningStatsManager.h"
#import "SCDownloadManager.h"
#import "../Services/SCMusicService.h"
#import "../Utils/SCToast.h"
#import <AVFoundation/AVFoundation.h>

NSNotificationName const SCPlayerTrackDidChangeNotification    = @"SCPlayerTrackDidChangeNotification";
NSNotificationName const SCPlayerStateDidChangeNotification    = @"SCPlayerStateDidChangeNotification";
NSNotificationName const SCPlayerProgressDidChangeNotification = @"SCPlayerProgressDidChangeNotification";
NSNotificationName const SCPlayerLyricDidUpdateNotification    = @"SCPlayerLyricDidUpdateNotification";

/// KVO 唯一上下文指针：通过自身静态地址区分不同的监听键路径
static void *kSCPlayerItemStatusContext = &kSCPlayerItemStatusContext;
static void *kSCPlayerTimeControlContext = &kSCPlayerTimeControlContext;

@interface SCMusicPlayerManager ()

/// 底层 AVFoundation 播放器实例
@property (nonatomic, strong) AVPlayer *player;
/// 当前已注册 KVO（status）与播完通知的 AVPlayerItem 引用，用于切歌和销毁时精准反注册
@property (nonatomic, strong, nullable) AVPlayerItem *observedItem;
/// addPeriodicTimeObserverForInterval: 返回的不透明令牌，必须在 dealloc 时通过 removeTimeObserver: 释放
@property (nonatomic, strong, nullable) id timeObserverToken;

@property (nonatomic, strong, readwrite) SCPlayerQueueManager *queueManager;
@property (nonatomic, strong) SCAudioSessionManager *audioSessionManager;
@property (nonatomic, strong) SCRemoteCommandManager *remoteCommandManager;

@property (nonatomic, strong, readwrite, nullable) SCSongModel *currentSong;
@property (nonatomic, strong, readwrite, nullable) SCLyricModel *currentLyric;
@property (nonatomic, assign, readwrite) SCPlaybackState state;
@property (nonatomic, assign, readwrite) NSTimeInterval currentTime;
@property (nonatomic, assign, readwrite) NSTimeInterval duration;
@property (nonatomic, assign, readwrite) BOOL isPlayingOfflineFile;
/// 异步加载竞态防护令牌：每次切歌递增，过期请求回调比对不一致即丢弃
@property (nonatomic, assign) NSUInteger loadToken;
/// 同一首歌也可能连续跳转；只有最后一次 seek 可以恢复周期进度广播。
@property (nonatomic, assign) NSUInteger seekToken;
@property (nonatomic, assign) BOOL seeking;
/// 同步播放先准备音频，等 AVPlayerItem 就绪后再按最新房间状态起播，避免暂停中的房间短暂出声。
@property (nonatomic, copy, nullable) dispatch_block_t pendingSyncReady;
@property (nonatomic, assign) BOOL needsPlayRecord;
@property (nonatomic, assign) BOOL deferHistoryUntilPlay;

@end

@implementation SCMusicPlayerManager

+ (instancetype)sharedManager {
    static SCMusicPlayerManager *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[SCMusicPlayerManager alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _queueManager = [[SCPlayerQueueManager alloc] init];
        _audioSessionManager = [[SCAudioSessionManager alloc] init];
        _remoteCommandManager = [[SCRemoteCommandManager alloc] init];
        _player = [[AVPlayer alloc] init];
        _state = SCPlaybackStateIdle;

        [_audioSessionManager configurePlaybackSession];
        [_remoteCommandManager setupRemoteCommands];
        [self bindSubManagers];
        [self setupPlayerObservers];
    }
    return self;
}

- (void)dealloc {
    // 1) 先移除当前 AVPlayerItem 上的 KVO 与播完通知
    [self removeObservedItem];
    // 2) 必须成对释放周期时间观察者，否则 AVPlayer 会持续触发悬空回调
    if (self.timeObserverToken) {
        [self.player removeTimeObserver:self.timeObserverToken];
        self.timeObserverToken = nil;
    }
    // 3) 移除对 AVPlayer.timeControlStatus 的 KVO（@try 兜底防止重复移除抛异常）
    @try {
        [self.player removeObserver:self forKeyPath:@"timeControlStatus" context:kSCPlayerTimeControlContext];
    } @catch (__unused NSException *e) {}
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (BOOL)isPlaying {
    return self.state == SCPlaybackStatePlaying;
}

#pragma mark - Setup

/// 绑定音频会话管理器与锁屏远程命令回调（全部使用 weakSelf 打破 self -> subManager -> block -> self 闭环）
- (void)bindSubManagers {
    __weak typeof(self) weakSelf = self;
    self.audioSessionManager.onShouldPause = ^{ [weakSelf pause]; };
    self.audioSessionManager.onShouldResume = ^{ [weakSelf play]; };

    self.remoteCommandManager.onPlay = ^{ [weakSelf play]; };
    self.remoteCommandManager.onPause = ^{ [weakSelf pause]; };
    self.remoteCommandManager.onTogglePlayPause = ^{ [weakSelf togglePlayPause]; };
    self.remoteCommandManager.onNext = ^{ [weakSelf playNext]; };
    self.remoteCommandManager.onPrevious = ^{ [weakSelf playPrevious]; };
    self.remoteCommandManager.onSeek = ^(NSTimeInterval targetTime) {
        [weakSelf seekToTime:targetTime];
    };
}

/// 注册 AVPlayer 播放控制状态 KVO 与 0.25 秒周期进度观察者
- (void)setupPlayerObservers {
    // timeControlStatus 能真实反映 AVPlayer 当前是在“出声播放”、还是“网络卡顿缓冲中(Waiting)”或“暂停”
    [self.player addObserver:self
                  forKeyPath:@"timeControlStatus"
                     options:NSKeyValueObservingOptionNew
                     context:kSCPlayerTimeControlContext];

    __weak typeof(self) weakSelf = self;
    // 每 0.25s 在主队列回调一次当前进度，兼顾进度条/歌词高亮流畅度与 CPU 功耗
    CMTime interval = CMTimeMakeWithSeconds(0.25, NSEC_PER_SEC);
    self.timeObserverToken = [self.player addPeriodicTimeObserverForInterval:interval
                                                                       queue:dispatch_get_main_queue()
                                                                  usingBlock:^(__unused CMTime time) {
        // 排队的时间样本可能来自跳转前，执行时重新读取当前播放项的时钟。
        [weakSelf syncPlaybackProgress];
    }];
}

/// 定时刷新和跳转完成共用同一个进度来源。无效采样保留上次位置，不让滑块闪回零点。
- (void)syncPlaybackProgress {
    AVPlayerItem *item = self.observedItem;
    if (self.seeking || !item || item != self.player.currentItem) return;
    NSTimeInterval current = CMTimeGetSeconds(item.currentTime);
    if (!isfinite(current)) return;
    NSTimeInterval duration = CMTimeGetSeconds(item.duration);
    if (isfinite(duration) && duration > 0) self.duration = duration;
    self.currentTime = MAX(0, current);
    [[SCListeningStatsManager sharedManager] recordPlaybackProgressForSong:self.currentSong isPlaying:self.isPlaying];
    [self postProgressNotification];
}

#pragma mark - Public Playback API

- (void)playSongs:(NSArray<SCSongModel *> *)songs startIndex:(NSInteger)index {
    if (songs.count == 0) return;
    [self.queueManager setQueue:songs startIndex:index];
    [self loadAndPlaySong:self.queueManager.currentSong];
}

- (void)playSong:(SCSongModel *)song {
    if (!song) return;
    [self playSongs:@[song] startIndex:0];
}

- (void)prepareSynchronizedSong:(nullable SCSongModel *)song whenReady:(dispatch_block_t)whenReady {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self prepareSynchronizedSong:song whenReady:whenReady]; });
        return;
    }
    if (!song) {
        [self.queueManager setQueue:@[] startIndex:0];
        [self loadSong:nil whenReady:nil];
        return;
    }
    BOOL reuse = song.songId.length > 0 && [self.currentSong.songId isEqualToString:song.songId] &&
                 self.state != SCPlaybackStateError && self.observedItem.status != AVPlayerItemStatusFailed;
    // 即便房间与本地恰好同曲，上一首/下一首也不能回到原来的个人歌单。
    [self.queueManager setQueue:@[reuse ? self.currentSong : song] startIndex:0];
    if (!reuse) {
        [self loadSong:song whenReady:whenReady];
        return;
    }
    if (self.observedItem.status == AVPlayerItemStatusReadyToPlay) {
        self.pendingSyncReady = nil;
        whenReady();
    } else {
        // 取链/缓冲期间又收到房间指令：不重复加载，只保留最新一次同步。
        self.pendingSyncReady = whenReady;
        [self.player pause];
    }
}

- (void)selectQueueIndex:(NSInteger)index {
    SCSongModel *song = [self.queueManager selectSongAtIndex:index];
    if (song) {
        [self loadAndPlaySong:song];
    }
}

- (void)togglePlayPause {
    if (self.pendingSyncReady) return;
    if (self.isPlaying) {
        [self pause];
    } else if (self.player.currentItem) {
        [self play];
    } else if (self.currentSong) {
        [self loadAndPlaySong:self.currentSong];
    }
}

- (void)play {
    if (self.pendingSyncReady || !self.player.currentItem || self.player.currentItem != self.observedItem) return;
    // 同步到暂停中的房间时，等首次播放再记录播放历史和次数。
    if (self.needsPlayRecord) {
        self.needsPlayRecord = NO;
        if (self.deferHistoryUntilPlay) {
            [[SCLibraryManager sharedManager] recordPlaySong:self.currentSong];
        }
        [[SCListeningStatsManager sharedManager] recordSongPlay:self.currentSong
                                                      sessionId:[NSString stringWithFormat:@"%lu", (unsigned long)self.loadToken]];
    }
    [self.audioSessionManager configurePlaybackSession];
    [self.player play];
    self.state = SCPlaybackStatePlaying;
    [self postStateNotification];
}

- (void)pause {
    [self.player pause];
    [[SCListeningStatsManager sharedManager] recordPlaybackProgressForSong:self.currentSong isPlaying:NO];
    if (self.state != SCPlaybackStateIdle && self.state != SCPlaybackStateError) {
        self.state = SCPlaybackStatePaused;
        [self postStateNotification];
    }
}

- (void)playNext {
    SCSongModel *next = [self.queueManager advanceToNextSongAutomatic:NO];
    if (next) [self loadAndPlaySong:next];
}

- (void)playPrevious {
    // 播放超过 3 秒按上一曲仅将当前歌曲进度归零；3 秒以内才真正切回队列上一首
    if (self.currentTime > 3.0) {
        [self seekToTime:0];
        return;
    }
    SCSongModel *prev = [self.queueManager stepToPreviousSong];
    if (prev) [self loadAndPlaySong:prev];
}

/// 松手后保留滑块预览位置，等 AVPlayer 完成跳转再让真实进度接管。
- (void)seekToTime:(NSTimeInterval)seconds {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self seekToTime:seconds]; });
        return;
    }
    AVPlayerItem *item = self.observedItem;
    if (!item || item != self.player.currentItem || item.status == AVPlayerItemStatusFailed ||
        !isfinite(seconds) || self.duration <= 0) {
        if (!self.seeking) [self postProgressNotification];
        return;
    }
    NSTimeInterval clamped = MAX(0, MIN(seconds, self.duration));
    CMTime target = CMTimeMakeWithSeconds(clamped, NSEC_PER_SEC);
    self.seeking = YES;
    NSUInteger token = ++self.seekToken;
    __weak typeof(self) weakSelf = self;
    [self.player seekToTime:target toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero completionHandler:^(BOOL finished) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            // 新 seek 会中断上一个。旧回调既不能写进度，也不能提前解除新请求的保护。
            if (!strongSelf || token != strongSelf.seekToken || item != strongSelf.observedItem) return;
            strongSelf.seeking = NO;
            // 即使最新跳转被系统中断，也只恢复实际播放位置，不写入未到达的目标秒数。
            [strongSelf syncPlaybackProgress];
            if (finished) [strongSelf updateLockScreen];
        });
    }];
}

- (SCPlayMode)cyclePlayMode {
    SCPlayMode mode = [self.queueManager cyclePlayMode];
    [self postStateNotification];
    return mode;
}

#pragma mark - Loading Core

- (void)loadAndPlaySong:(nullable SCSongModel *)song {
    if (song) [self loadSong:song whenReady:nil];
}

/// 普通切歌默认自动播放；同步播放会提供就绪回调。空房同样需要作废旧取链与 seek。
- (void)loadSong:(nullable SCSongModel *)song whenReady:(nullable dispatch_block_t)whenReady {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self loadSong:song whenReady:whenReady]; });
        return;
    }
    // 切歌先作废旧跳转，避免旧曲未完成的 seek 挡住新曲进度。
    self.seekToken++;
    self.seeking = NO;
    // 每次切歌递增 loadToken，并由局部常量 myToken 捕获当前请求世代号，防止慢请求覆盖新歌
    self.loadToken += 1;
    NSUInteger myToken = self.loadToken;

    [self.player pause];
    [[SCListeningStatsManager sharedManager] recordPlaybackProgressForSong:nil isPlaying:NO];
    [self removeObservedItem];
    [self.player replaceCurrentItemWithPlayerItem:nil];
    self.pendingSyncReady = whenReady;
    self.needsPlayRecord = (song != nil);
    self.deferHistoryUntilPlay = (whenReady != nil);
    self.currentSong = song;
    self.currentLyric = nil;
    self.currentTime = 0;
    self.duration = song.durationMs / 1000.0;
    self.state = song ? SCPlaybackStateLoading : SCPlaybackStateIdle;
    self.isPlayingOfflineFile = NO;

    if (song && !self.deferHistoryUntilPlay) [[SCLibraryManager sharedManager] recordPlaySong:song];
    [self postTrackNotification];
    [self postStateNotification];
    [self postProgressNotification];
    if (!song) return;
    [self fetchLyricsForSong:song token:myToken];

    // 1) 优先命中本地已下载离线音频（断网也可秒开播放）
    NSURL *localURL = [[SCDownloadManager sharedManager] localAudioURLForSongId:song.songId];
    if (localURL) {
        self.isPlayingOfflineFile = YES;
        song.isTrial = NO;
        [self startAVPlayerWithURL:localURL];
        return;
    }

    // 2) 未下载则实时请求 /song/url/v1 获取最新音频链（绝不复用过期 URL）
    __weak typeof(self) weakSelf = self;
    [SCMusicService fetchPlayableURLForSongId:song.songId completion:^(NSString * _Nullable urlString, BOOL isTrial, NSTimeInterval trialEndSeconds, NSError * _Nullable error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        // 若播放器已释放，或用户在等待接口期间已经切到了另一首歌（loadToken 变更），则直接丢弃过期结果
        if (!strongSelf || strongSelf.loadToken != myToken) return;

        if (error || urlString.length == 0) {
            strongSelf.pendingSyncReady = nil;
            strongSelf.state = SCPlaybackStateError;
            [strongSelf postStateNotification];
            [SCToast showMessage:error.localizedDescription ?: @"暂无播放权限"];
            return;
        }

        // 仅在内存模型记录当次播放链接与 VIP 试听区间信息，不持久化过期 URL 到 WCDB
        song.playURL = urlString;
        song.isTrial = isTrial;
        song.trialEndSeconds = trialEndSeconds;
        if (isTrial) {
            [SCToast showMessage:[NSString stringWithFormat:@"当前为 VIP 试听版（%.0f 秒）", trialEndSeconds > 0 ? trialEndSeconds : 30.0]];
        }
        [strongSelf postTrackNotification];
        [strongSelf startAVPlayerWithURL:[NSURL URLWithString:urlString]];
    }];
}

/// 构造新的 AVPlayerItem，挂载 KVO 与播完通知，并交给 AVPlayer 播放
- (void)startAVPlayerWithURL:(NSURL *)url {
    if (!url) {
        self.pendingSyncReady = nil;
        self.state = SCPlaybackStateError;
        [self postStateNotification];
        [SCToast showMessage:@"音频地址无效，请重试或切换歌曲"];
        return;
    }
    AVPlayerItem *item = [AVPlayerItem playerItemWithURL:url];
    self.observedItem = item;
    [item addObserver:self forKeyPath:@"status" options:NSKeyValueObservingOptionNew context:kSCPlayerItemStatusContext];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(handleItemDidPlayToEnd:)
                                                 name:AVPlayerItemDidPlayToEndTimeNotification
                                               object:item];
    [self.player replaceCurrentItemWithPlayerItem:item];
    if (!self.pendingSyncReady) [self play];
}

/// 异步拉取当前曲目歌词（同样受 loadToken 保护，防止慢请求覆盖新歌歌词）
- (void)fetchLyricsForSong:(SCSongModel *)song token:(NSUInteger)myToken {
    __weak typeof(self) weakSelf = self;
    [SCMusicService fetchLyricForSongId:song.songId completion:^(SCLyricModel * _Nullable lyric, NSError * _Nullable error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || strongSelf.loadToken != myToken) return;
        strongSelf.currentLyric = lyric;
        [[NSNotificationCenter defaultCenter] postNotificationName:SCPlayerLyricDidUpdateNotification object:lyric];
    }];
}

/// 安全解除旧 AVPlayerItem 的 KVO 与通知绑定（切歌与 dealloc 共用）
- (void)removeObservedItem {
    if (!self.observedItem) return;
    @try {
        [self.observedItem removeObserver:self forKeyPath:@"status" context:kSCPlayerItemStatusContext];
    } @catch (__unused NSException *e) {}
    [[NSNotificationCenter defaultCenter] removeObserver:self
                                                    name:AVPlayerItemDidPlayToEndTimeNotification
                                                  object:self.observedItem];
    self.observedItem = nil;
}

#pragma mark - KVO & End Notification

/// 统一处理 AVPlayerItem.status 与 AVPlayer.timeControlStatus KVO 回调
- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary<NSKeyValueChangeKey,id> *)change context:(void *)context {
    if (context == kSCPlayerItemStatusContext) {
        AVPlayerItem *item = (AVPlayerItem *)object;
        // AVPlayer 的 KVO 可能在内部媒体线程触发，切回主线程校验 observedItem 并操作状态与 UI 通知
        dispatch_async(dispatch_get_main_queue(), ^{
            if (item != self.observedItem) return;
            if (item.status == AVPlayerItemStatusReadyToPlay) {
                NSTimeInterval dur = CMTimeGetSeconds(item.duration);
                if (!isnan(dur) && !isinf(dur) && dur > 0) {
                    self.duration = dur;
                }
                dispatch_block_t ready = self.pendingSyncReady;
                if (ready) {
                    self.pendingSyncReady = nil;
                    self.state = SCPlaybackStatePaused;
                    ready();
                    if (self.state == SCPlaybackStatePaused) [self postStateNotification];
                }
                [self updateLockScreen];
            } else if (item.status == AVPlayerItemStatusFailed) {
                self.pendingSyncReady = nil;
                self.state = SCPlaybackStateError;
                [self postStateNotification];
                [SCToast showMessage:@"音频加载失败，请重试或切换歌曲"];
            }
        });
    } else if (context == kSCPlayerTimeControlContext) {
        dispatch_async(dispatch_get_main_queue(), ^{
            // 旧曲暂停产生的回调可能晚于切歌；没有有效播放项时不能覆盖新曲的加载态。
            if (!self.observedItem || self.pendingSyncReady || self.observedItem != self.player.currentItem) return;
            switch (self.player.timeControlStatus) {
                case AVPlayerTimeControlStatusPlaying:
                    self.state = SCPlaybackStatePlaying;
                    break;
                case AVPlayerTimeControlStatusWaitingToPlayAtSpecifiedRate:
                    // 网络缓冲中切为 Loading（仅在已有曲目时有效，防止空闲态误显示菊花）
                    if (self.currentSong) self.state = SCPlaybackStateLoading;
                    break;
                case AVPlayerTimeControlStatusPaused:
                    if (self.state == SCPlaybackStatePlaying || self.state == SCPlaybackStateLoading) {
                        self.state = SCPlaybackStatePaused;
                    }
                    break;
            }
            [[SCListeningStatsManager sharedManager] recordPlaybackProgressForSong:self.currentSong isPlaying:self.isPlaying];
            [self postStateNotification];
        });
    } else {
        // 非本类注册的 KVO context 必须转发给 super，遵守 Cocoa KVO 规范
        [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
    }
}

/// 单曲播放自然结束通知回调：处理外部接管（如一起听房间）、单曲循环或自动推进到队列下一首
- (void)handleItemDidPlayToEnd:(NSNotification *)notification {
    if (notification.object != self.observedItem) return;
    if (self.onCurrentTrackDidFinish && self.currentSong && self.onCurrentTrackDidFinish(self.currentSong)) {
        [self.player pause];
        if (self.duration > 0) {
            self.currentTime = self.duration;
        }
        self.state = SCPlaybackStatePaused;
        [self postStateNotification];
        [self postProgressNotification];
        return;
    }
    if (self.queueManager.playMode == SCPlayModeRepeatOne) {
        // 单曲循环：直接 Seek 到 0 秒并恢复播放，无需重新请求网络接口
        NSString *repeatSessionId = [NSString stringWithFormat:@"%lu_rep_%.0f", (unsigned long)self.loadToken, [[NSDate date] timeIntervalSince1970]];
        [[SCListeningStatsManager sharedManager] recordSongPlay:self.currentSong sessionId:repeatSessionId];
        [self seekToTime:0];
        [self play];
        return;
    }
    SCSongModel *next = [self.queueManager advanceToNextSongAutomatic:YES];
    if (next) {
        [self loadAndPlaySong:next];
    }
}

#pragma mark - Notifications & Lock Screen

- (void)postTrackNotification {
    [[NSNotificationCenter defaultCenter] postNotificationName:SCPlayerTrackDidChangeNotification object:self.currentSong];
    [self updateLockScreen];
}

- (void)postStateNotification {
    [[NSNotificationCenter defaultCenter] postNotificationName:SCPlayerStateDidChangeNotification object:self];
    [self updateLockScreen];
}

- (void)postProgressNotification {
    [[NSNotificationCenter defaultCenter] postNotificationName:SCPlayerProgressDidChangeNotification
                                                        object:self
                                                      userInfo:@{@"currentTime": @(self.currentTime), @"duration": @(self.duration)}];
}

- (void)updateLockScreen {
    [self.remoteCommandManager updateNowPlayingSong:self.currentSong
                                        currentTime:self.currentTime
                                           duration:self.duration
                                          isPlaying:self.isPlaying];
}

@end
