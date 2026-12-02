//
//  SCMusicPlayerManager.m
//  SpotifyClone
//

#import "SCMusicPlayerManager.h"
#import "SCAudioSessionManager.h"
#import "SCRemoteCommandManager.h"
#import "SCLibraryManager.h"
#import "SCDownloadManager.h"
#import "../Services/SCMusicService.h"
#import "../Utils/SCToast.h"
#import <AVFoundation/AVFoundation.h>

NSNotificationName const SCPlayerTrackDidChangeNotification    = @"SCPlayerTrackDidChangeNotification";
NSNotificationName const SCPlayerStateDidChangeNotification    = @"SCPlayerStateDidChangeNotification";
NSNotificationName const SCPlayerProgressDidChangeNotification = @"SCPlayerProgressDidChangeNotification";
NSNotificationName const SCPlayerLyricDidUpdateNotification    = @"SCPlayerLyricDidUpdateNotification";

static void *kSCPlayerItemStatusContext = &kSCPlayerItemStatusContext;
static void *kSCPlayerTimeControlContext = &kSCPlayerTimeControlContext;

@interface SCMusicPlayerManager ()

@property (nonatomic, strong) AVPlayer *player;
@property (nonatomic, strong, nullable) AVPlayerItem *observedItem;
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
@property (nonatomic, assign) NSUInteger loadToken;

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
    [self removeObservedItem];
    if (self.timeObserverToken) {
        [self.player removeTimeObserver:self.timeObserverToken];
        self.timeObserverToken = nil;
    }
    @try {
        [self.player removeObserver:self forKeyPath:@"timeControlStatus" context:kSCPlayerTimeControlContext];
    } @catch (__unused NSException *e) {}
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (BOOL)isPlaying {
    return self.state == SCPlaybackStatePlaying;
}

#pragma mark - Setup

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

- (void)setupPlayerObservers {
    [self.player addObserver:self
                  forKeyPath:@"timeControlStatus"
                     options:NSKeyValueObservingOptionNew
                     context:kSCPlayerTimeControlContext];

    __weak typeof(self) weakSelf = self;
    CMTime interval = CMTimeMakeWithSeconds(0.25, NSEC_PER_SEC);
    self.timeObserverToken = [self.player addPeriodicTimeObserverForInterval:interval
                                                                       queue:dispatch_get_main_queue()
                                                                  usingBlock:^(CMTime time) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        NSTimeInterval current = CMTimeGetSeconds(time);
        if (isnan(current) || isinf(current)) current = 0;

        NSTimeInterval itemDuration = CMTimeGetSeconds(strongSelf.player.currentItem.duration);
        if (isnan(itemDuration) || isinf(itemDuration) || itemDuration <= 0) {
            itemDuration = strongSelf.currentSong.durationMs / 1000.0;
        }
        strongSelf.currentTime = current;
        strongSelf.duration = itemDuration;
        [strongSelf postProgressNotification];
    }];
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

- (void)selectQueueIndex:(NSInteger)index {
    SCSongModel *song = [self.queueManager selectSongAtIndex:index];
    if (song) {
        [self loadAndPlaySong:song];
    }
}

- (void)togglePlayPause {
    if (self.isPlaying) {
        [self pause];
    } else if (self.player.currentItem) {
        [self play];
    } else if (self.currentSong) {
        [self loadAndPlaySong:self.currentSong];
    }
}

- (void)play {
    if (!self.player.currentItem) return;
    [self.audioSessionManager configurePlaybackSession];
    [self.player play];
    self.state = SCPlaybackStatePlaying;
    [self postStateNotification];
}

- (void)pause {
    [self.player pause];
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
    if (self.currentTime > 3.0) {
        [self seekToTime:0];
        return;
    }
    SCSongModel *prev = [self.queueManager stepToPreviousSong];
    if (prev) [self loadAndPlaySong:prev];
}

- (void)seekToTime:(NSTimeInterval)seconds {
    if (!self.player.currentItem) return;
    NSTimeInterval clamped = MAX(0, MIN(seconds, MAX(self.duration, 0)));
    CMTime target = CMTimeMakeWithSeconds(clamped, NSEC_PER_SEC);
    __weak typeof(self) weakSelf = self;
    [self.player seekToTime:target toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero completionHandler:^(BOOL finished) {
        weakSelf.currentTime = clamped;
        [weakSelf postProgressNotification];
        [weakSelf updateLockScreen];
    }];
}

- (SCPlayMode)cyclePlayMode {
    SCPlayMode mode = [self.queueManager cyclePlayMode];
    [self postStateNotification];
    return mode;
}

#pragma mark - Loading Core

- (void)loadAndPlaySong:(nullable SCSongModel *)song {
    if (!song) return;
    self.loadToken += 1;
    NSUInteger myToken = self.loadToken;

    [self.player pause];
    [self removeObservedItem];

    self.currentSong = song;
    self.currentLyric = nil;
    self.currentTime = 0;
    self.duration = song.durationMs / 1000.0;
    self.state = SCPlaybackStateLoading;
    self.isPlayingOfflineFile = NO;

    [[SCLibraryManager sharedManager] recordPlaySong:song];
    [self postTrackNotification];
    [self postStateNotification];
    [self postProgressNotification];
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
        if (!strongSelf || strongSelf.loadToken != myToken) return;

        if (error || urlString.length == 0) {
            strongSelf.state = SCPlaybackStateError;
            [strongSelf postStateNotification];
            [SCToast showMessage:error.localizedDescription ?: @"暂无播放权限"];
            return;
        }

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

- (void)startAVPlayerWithURL:(NSURL *)url {
    if (!url) return;
    AVPlayerItem *item = [AVPlayerItem playerItemWithURL:url];
    self.observedItem = item;
    [item addObserver:self forKeyPath:@"status" options:NSKeyValueObservingOptionNew context:kSCPlayerItemStatusContext];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(handleItemDidPlayToEnd:)
                                                 name:AVPlayerItemDidPlayToEndTimeNotification
                                               object:item];
    [self.player replaceCurrentItemWithPlayerItem:item];
    [self play];
}

- (void)fetchLyricsForSong:(SCSongModel *)song token:(NSUInteger)myToken {
    __weak typeof(self) weakSelf = self;
    [SCMusicService fetchLyricForSongId:song.songId completion:^(SCLyricModel * _Nullable lyric, NSError * _Nullable error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || strongSelf.loadToken != myToken) return;
        strongSelf.currentLyric = lyric;
        [[NSNotificationCenter defaultCenter] postNotificationName:SCPlayerLyricDidUpdateNotification object:lyric];
    }];
}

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

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary<NSKeyValueChangeKey,id> *)change context:(void *)context {
    if (context == kSCPlayerItemStatusContext) {
        AVPlayerItem *item = (AVPlayerItem *)object;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (item != self.observedItem) return;
            if (item.status == AVPlayerItemStatusReadyToPlay) {
                NSTimeInterval dur = CMTimeGetSeconds(item.duration);
                if (!isnan(dur) && !isinf(dur) && dur > 0) {
                    self.duration = dur;
                }
                [self updateLockScreen];
            } else if (item.status == AVPlayerItemStatusFailed) {
                self.state = SCPlaybackStateError;
                [self postStateNotification];
                [SCToast showMessage:@"音频加载失败，请重试或切换歌曲"];
            }
        });
    } else if (context == kSCPlayerTimeControlContext) {
        dispatch_async(dispatch_get_main_queue(), ^{
            switch (self.player.timeControlStatus) {
                case AVPlayerTimeControlStatusPlaying:
                    self.state = SCPlaybackStatePlaying;
                    break;
                case AVPlayerTimeControlStatusWaitingToPlayAtSpecifiedRate:
                    if (self.currentSong) self.state = SCPlaybackStateLoading;
                    break;
                case AVPlayerTimeControlStatusPaused:
                    if (self.state == SCPlaybackStatePlaying || self.state == SCPlaybackStateLoading) {
                        self.state = SCPlaybackStatePaused;
                    }
                    break;
            }
            [self postStateNotification];
        });
    } else {
        [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
    }
}

- (void)handleItemDidPlayToEnd:(NSNotification *)notification {
    if (notification.object != self.observedItem) return;
    if (self.queueManager.playMode == SCPlayModeRepeatOne) {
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
