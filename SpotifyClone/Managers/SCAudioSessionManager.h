//
//  SCAudioSessionManager.h
//  SpotifyClone
//
//  负责 AVAudioSession 后台播放配置、来电中断处理与拔出耳机自动暂停。
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface SCAudioSessionManager : NSObject

@property (nonatomic, copy, nullable) dispatch_block_t onShouldPause;
@property (nonatomic, copy, nullable) dispatch_block_t onShouldResume;

- (void)configurePlaybackSession;

@end

NS_ASSUME_NONNULL_END
