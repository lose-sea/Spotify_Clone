//
//  SCMiniPlayerView.h
//  SpotifyClone
//
//  【架构定位】：View 层（全局悬浮迷你播放器组件）
//  - 所属模块：Views/Player
//  - 调用关系：挂载于 SCMainTabBarController 底部 TabBar 上方，内部监听 SCMusicPlayerManager 与 SCLibraryManager 发出的 NSNotification 实时刷新曲目、封面主色、播放状态、收藏图标与底部细进度条；点击整条区域时通过 onExpandTap 回调展开全屏播放器（SCFullPlayerViewController）。
//
//  悬浮在底部 TabBar 上方 6pt 的全局迷你播放器（对照实机截图 180e48df...jpg）。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// 全局迷你播放器视图（无当前曲目时自动隐藏，切歌时根据封面提取暗色主色调平滑过渡背景）
@interface SCMiniPlayerView : UIView

/// 点击整条迷你播放器时展开完整播放器（copy 修饰保证堆区持有回调 Block）
@property (nonatomic, copy, nullable) dispatch_block_t onExpandTap;

/// 外部临时抑制显示（如在私聊页、一起听房间页隐藏迷你播放器；避免切歌/状态通知误将其重新显示）
@property (nonatomic, assign) BOOL suppressed;

/// 同步最新播放状态与歌曲（在初始化以及收到切歌、播放状态变化、曲库收藏变更通知时在主线程调用）
- (void)syncWithPlayer;

@end

NS_ASSUME_NONNULL_END
