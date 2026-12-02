//
//  SCRemoteCommandManager.m
//  SpotifyClone
//

#import "SCRemoteCommandManager.h"
#import "../Utils/SCURLHelper.h"
#import <MediaPlayer/MediaPlayer.h>
#import <SDWebImage/SDWebImage.h>

@interface SCRemoteCommandManager ()
@property (nonatomic, copy, nullable) NSString *lastArtworkURL;
@property (nonatomic, strong, nullable) MPMediaItemArtwork *cachedArtwork;
@end

@implementation SCRemoteCommandManager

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
    [center.changePlaybackPositionCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent * _Nonnull event) {
        if ([event isKindOfClass:[MPChangePlaybackPositionCommandEvent class]] && weakSelf.onSeek) {
            weakSelf.onSeek(((MPChangePlaybackPositionCommandEvent *)event).positionTime);
        }
        return MPRemoteCommandHandlerStatusSuccess;
    }];
}

- (void)updateNowPlayingSong:(nullable SCSongModel *)song
                 currentTime:(NSTimeInterval)currentTime
                    duration:(NSTimeInterval)duration
                   isPlaying:(BOOL)isPlaying {
    if (!song) {
        [MPNowPlayingInfoCenter defaultCenter].nowPlayingInfo = nil;
        return;
    }

    NSMutableDictionary *info = [NSMutableDictionary dictionary];
    info[MPMediaItemPropertyTitle] = song.name ?: @"";
    info[MPMediaItemPropertyArtist] = song.artistName ?: @"";
    info[MPMediaItemPropertyAlbumTitle] = song.albumName ?: @"";
    info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = @(MAX(0, currentTime));
    info[MPMediaItemPropertyPlaybackDuration] = @(MAX(0, duration));
    info[MPNowPlayingInfoPropertyPlaybackRate] = @(isPlaying ? 1.0 : 0.0);

    if (self.cachedArtwork && [self.lastArtworkURL isEqualToString:song.coverURL]) {
        info[MPMediaItemPropertyArtwork] = self.cachedArtwork;
    } else if (song.coverURL.length > 0 && ![self.lastArtworkURL isEqualToString:song.coverURL]) {
        self.lastArtworkURL = song.coverURL;
        self.cachedArtwork = nil;
        NSURL *url = [SCURLHelper imageURLWithString:song.coverURL size:400];
        __weak typeof(self) weakSelf = self;
        [[SDWebImageManager sharedManager] loadImageWithURL:url options:0 progress:nil completed:^(UIImage * _Nullable image, NSData * _Nullable data, NSError * _Nullable error, SDImageCacheType cacheType, BOOL finished, NSURL * _Nullable imageURL) {
            if (!image || ![weakSelf.lastArtworkURL isEqualToString:song.coverURL]) return;
            weakSelf.cachedArtwork = [[MPMediaItemArtwork alloc] initWithBoundsSize:image.size requestHandler:^UIImage * _Nonnull(CGSize size) {
                return image;
            }];
            NSMutableDictionary *updated = [[MPNowPlayingInfoCenter defaultCenter].nowPlayingInfo mutableCopy] ?: [NSMutableDictionary dictionary];
            updated[MPMediaItemPropertyArtwork] = weakSelf.cachedArtwork;
            [MPNowPlayingInfoCenter defaultCenter].nowPlayingInfo = updated;
        }];
    }

    [MPNowPlayingInfoCenter defaultCenter].nowPlayingInfo = info;
}

@end
