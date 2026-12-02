//
//  SCMiniPlayerView.h
//  SpotifyClone
//
//  悬浮在底部 TabBar 上方 6pt 的全局迷你播放器（对照实机截图 180e48df...jpg）。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface SCMiniPlayerView : UIView

/// 点击整条迷你播放器时展开完整播放器
@property (nonatomic, copy, nullable) dispatch_block_t onExpandTap;

/// 同步最新播放状态与歌曲
- (void)syncWithPlayer;

@end

NS_ASSUME_NONNULL_END
