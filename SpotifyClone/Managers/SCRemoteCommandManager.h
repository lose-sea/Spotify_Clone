//
//  SCRemoteCommandManager.h
//  SpotifyClone
//
//  锁屏媒体信息（MPNowPlayingInfoCenter）与耳机/控制中心远程播控（MPRemoteCommandCenter）。
//

#import <Foundation/Foundation.h>
#import "../Models/SCSongModel.h"

NS_ASSUME_NONNULL_BEGIN

@interface SCRemoteCommandManager : NSObject

@property (nonatomic, copy, nullable) dispatch_block_t onPlay;
@property (nonatomic, copy, nullable) dispatch_block_t onPause;
@property (nonatomic, copy, nullable) dispatch_block_t onTogglePlayPause;
@property (nonatomic, copy, nullable) dispatch_block_t onNext;
@property (nonatomic, copy, nullable) dispatch_block_t onPrevious;
@property (nonatomic, copy, nullable) void (^onSeek)(NSTimeInterval targetTime);

- (void)setupRemoteCommands;
- (void)updateNowPlayingSong:(nullable SCSongModel *)song
                 currentTime:(NSTimeInterval)currentTime
                    duration:(NSTimeInterval)duration
                   isPlaying:(BOOL)isPlaying;

@end

NS_ASSUME_NONNULL_END
