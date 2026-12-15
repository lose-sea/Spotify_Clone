//
//  SCAudioSessionManager.h
//  SpotifyClone
//
//  【架构层：Manager 业务管理层】
//  职责：负责 AVAudioSession 后台播放配置、来电/闹钟等系统音频中断处理与拔出耳机自动暂停。
//  调用关系：由 SCMusicPlayerManager 持有并初始化；通过 Block 回调（onShouldPause / onShouldResume）
//            将系统音频会话事件通知给 SCMusicPlayerManager，从而避免与播放器产生双向强引用。
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface SCAudioSessionManager : NSObject

/// 音频会话被中断（如来电）或输出设备断开（如拔出耳机）时触发，保证在主线程回调，由播放器执行暂停
@property (nonatomic, copy, nullable) dispatch_block_t onShouldPause;
/// 系统音频中断结束且系统建议恢复播放（AVAudioSessionInterruptionOptionShouldResume）时触发，保证在主线程回调
@property (nonatomic, copy, nullable) dispatch_block_t onShouldResume;

/// 在后台串行队列异步配置 AVAudioSession 为后台播放模式并激活会话
- (void)configurePlaybackSession;

@end

NS_ASSUME_NONNULL_END
