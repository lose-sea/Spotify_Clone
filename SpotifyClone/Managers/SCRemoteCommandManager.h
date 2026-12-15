//
//  SCRemoteCommandManager.h
//  SpotifyClone
//
//  【架构层：Manager 业务管理层（播放器子模块）】
//  职责：锁屏媒体信息展示（MPNowPlayingInfoCenter）与耳机/控制中心/锁屏远程播控（MPRemoteCommandCenter）。
//  调用关系：由 SCMusicPlayerManager 持有并在初始化时注册远程控制命令，
//            在切歌、播放状态变化或 Seek 时调用 updateNowPlayingSong:... 刷新系统锁屏卡片。
//

#import <Foundation/Foundation.h>
#import "../Models/SCSongModel.h"

NS_ASSUME_NONNULL_BEGIN

@interface SCRemoteCommandManager : NSObject

/// 远程播控回调 Block（copy 修饰防止栈 Block 释放失效；由 SCMusicPlayerManager 以 weakSelf 绑定）
@property (nonatomic, copy, nullable) dispatch_block_t onPlay;
@property (nonatomic, copy, nullable) dispatch_block_t onPause;
@property (nonatomic, copy, nullable) dispatch_block_t onTogglePlayPause;
@property (nonatomic, copy, nullable) dispatch_block_t onNext;
@property (nonatomic, copy, nullable) dispatch_block_t onPrevious;
/// 锁屏进度条拖拽回调，参数 targetTime 为目标播放秒数
@property (nonatomic, copy, nullable) void (^onSeek)(NSTimeInterval targetTime);

/// 向系统 MPRemoteCommandCenter 注册播放、暂停、耳机线控、上下曲与进度拖拽响应处理器
- (void)setupRemoteCommands;

/// 同步当前歌曲元信息、进度、播放速率与异步专辑封面到系统 MPNowPlayingInfoCenter
- (void)updateNowPlayingSong:(nullable SCSongModel *)song
                 currentTime:(NSTimeInterval)currentTime
                    duration:(NSTimeInterval)duration
                   isPlaying:(BOOL)isPlaying;

@end

NS_ASSUME_NONNULL_END
