//
//  SCRemoteCommandManager.m
//  SpotifyClone
//
//  【锁屏控制与 NowPlaying 信息实现】
//  核心知识点：
//  1. MPRemoteCommandCenter 由系统单例持有，addTargetWithHandler: 会长期强引用回调 Block，
//     因此 Block 内部必须使用 weakSelf，避免循环引用或释放后访问野指针。
//  2. MPNowPlayingInfoPropertyPlaybackRate 传 1.0/0.0 后，iOS 系统会根据 ElapsedPlaybackTime 与
//     PlaybackRate 自动推算锁屏进度条的每秒走动，无需 App 每 0.25s 频繁刷新锁屏字典。
//  3. 专辑封面（MPMediaItemArtwork）需异步下载，且必须缓存最近一次 URL 与 Artwork：
//     - 避免暂停/Seek 时重复下载同一张封面；
//     - 下载完成后需比对 lastArtworkURL 是否仍为当前曲目封面，防止切歌竞态导致“封面张冠李戴”。
////

#import "SCRemoteCommandManager.h"
#import "../Utils/SCURLHelper.h"
#import <MediaPlayer/MediaPlayer.h>
#import <SDWebImage/SDWebImage.h>

@interface SCRemoteCommandManager ()
/// 上一次已请求或已缓存的封面原图 URL，用于缓存命中判断与异步回调竞态校验
@property (nonatomic, copy, nullable) NSString *lastArtworkURL;
/// 已生成的锁屏封面对象缓存（避免频繁创建 MPMediaItemArtwork 与重复下载）
@property (nonatomic, strong, nullable) MPMediaItemArtwork *cachedArtwork;
@end

@implementation SCRemoteCommandManager

/// 注册系统远程媒体控制命令（锁屏界面、控制中心、AirPods 单击/双击、CarPlay 等）
- (void)setupRemoteCommands {
    MPRemoteCommandCenter *center = [MPRemoteCommandCenter sharedCommandCenter];
    __weak typeof(self) weakSelf = self;

    [center.playCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent * _Nonnull event) {
        if (weakSelf.onPlay) weakSelf.onPlay();
        return MPRemoteCommandHandlerStatusSuccess;
    }];
    [center.pauseCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent * _Nonnull event) {
        if (weakSelf.onPause) weakSelf.onPause();
        return MPRemoteCommandHandlerStatusSuccess;
    }];
    // 有线耳机中控按键或部分蓝牙耳机单击会触发 togglePlayPauseCommand
    [center.togglePlayPauseCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent * _Nonnull event) {
        if (weakSelf.onTogglePlayPause) weakSelf.onTogglePlayPause();
        return MPRemoteCommandHandlerStatusSuccess;
    }];
    [center.nextTrackCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent * _Nonnull event) {
        if (weakSelf.onNext) weakSelf.onNext();
        return MPRemoteCommandHandlerStatusSuccess;
    }];
    [center.previousTrackCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent * _Nonnull event) {
        if (weakSelf.onPrevious) weakSelf.onPrevious();
        return MPRemoteCommandHandlerStatusSuccess;
    }];
    // 响应锁屏/控制中心进度条拖拽，需校验 event 类型以安全读取 positionTime
    [center.changePlaybackPositionCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent * _Nonnull event) {
        if ([event isKindOfClass:[MPChangePlaybackPositionCommandEvent class]] && weakSelf.onSeek) {
            weakSelf.onSeek(((MPChangePlaybackPositionCommandEvent *)event).positionTime);
        }
        return MPRemoteCommandHandlerStatusSuccess;
    }];
}

/// 刷新锁屏与控制中心的“正在播放”信息字典
- (void)updateNowPlayingSong:(nullable SCSongModel *)song
                 currentTime:(NSTimeInterval)currentTime
                    duration:(NSTimeInterval)duration
                   isPlaying:(BOOL)isPlaying {
    if (!song) {
        // 无曲目时清空系统 NowPlaying 卡片
        [MPNowPlayingInfoCenter defaultCenter].nowPlayingInfo = nil;
        return;
    }

    NSMutableDictionary *info = [NSMutableDictionary dictionary];
    info[MPMediaItemPropertyTitle] = song.name ?: @"";
    info[MPMediaItemPropertyArtist] = song.artistName ?: @"";
    info[MPMediaItemPropertyAlbumTitle] = song.albumName ?: @"";
    info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = @(MAX(0, currentTime));
    info[MPMediaItemPropertyPlaybackDuration] = @(MAX(0, duration));
    // 播放速率：1.0 表示系统自动推进锁屏进度条；0.0 表示暂停定格
    info[MPNowPlayingInfoPropertyPlaybackRate] = @(isPlaying ? 1.0 : 0.0);

    if (self.cachedArtwork && [self.lastArtworkURL isEqualToString:song.coverURL]) {
        // 命中内存封面缓存，直接附带到本次 info 字典，防止异步刷新前锁屏封面闪烁消失
        info[MPMediaItemPropertyArtwork] = self.cachedArtwork;
    } else if (song.coverURL.length > 0 && ![self.lastArtworkURL isEqualToString:song.coverURL]) {
        // 切换到新封面：先记录目标 URL 并清空旧封面，再通过 SDWebImage 异步加载 400px 尺寸图片
        self.lastArtworkURL = song.coverURL;
        self.cachedArtwork = nil;
        NSURL *url = [SCURLHelper imageURLWithString:song.coverURL size:400];
        __weak typeof(self) weakSelf = self;
        [[SDWebImageManager sharedManager] loadImageWithURL:url options:0 progress:nil completed:^(UIImage * _Nullable image, NSData * _Nullable data, NSError * _Nullable error, SDImageCacheType cacheType, BOOL finished, NSURL * _Nullable imageURL) {
            // 竞态防护：若下载完成时已切到另一首歌（lastArtworkURL 已变更），则丢弃过期封面
            if (!image || ![weakSelf.lastArtworkURL isEqualToString:song.coverURL]) return;
            weakSelf.cachedArtwork = [[MPMediaItemArtwork alloc] initWithBoundsSize:image.size requestHandler:^UIImage * _Nonnull(CGSize size) {
                return image;
            }];
            // 在现有 nowPlayingInfo 基础上增量补齐封面字段并重新赋值触发系统刷新
            NSMutableDictionary *updated = [[MPNowPlayingInfoCenter defaultCenter].nowPlayingInfo mutableCopy] ?: [NSMutableDictionary dictionary];
            updated[MPMediaItemPropertyArtwork] = weakSelf.cachedArtwork;
            [MPNowPlayingInfoCenter defaultCenter].nowPlayingInfo = updated;
        }];
    }

    // 先同步写入文字与进度信息，保证锁屏卡片立即显示歌名与进度（封面随后异步补齐）
    [MPNowPlayingInfoCenter defaultCenter].nowPlayingInfo = info;
}

@end
