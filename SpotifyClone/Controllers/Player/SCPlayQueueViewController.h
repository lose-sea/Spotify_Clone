//
//  SCPlayQueueViewController.h
//  SpotifyClone
//
//  当前播放队列管理页面（MVC 架构中的 Controller 层）。
//  以底部弹窗（Sheet / Modal）形式展示 SCMusicPlayerManager 维护的播放队列：
//  - 展示队列内所有歌曲及当前正在播放的高亮状态、离线缓存标识
//  - 支持点击队列中任意歌曲立即切歌播放
//  - 支持左滑删除队列中的单首歌曲
//
//  主要调用方：SCFullPlayerViewController（点击队列图标）、SCMiniPlayerView（如有入口）。
//  主要依赖方：SCMusicPlayerManager（SCPlayerQueueManager）、SCDownloadManager、SCSongTableViewCell。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// 当前播放队列列表视图控制器，支持点击切歌与左滑移出队列。
@interface SCPlayQueueViewController : UIViewController
@end

NS_ASSUME_NONNULL_END
