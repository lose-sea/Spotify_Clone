//
//  SCFullPlayerViewController.h
//  SpotifyClone
//
//  完整播放器页面（MVC 架构中的 Controller 层）。
//  对照实机长截图（cfab4950...jpg & 78d3dd5c...jpg），提供沉浸式全屏播放体验：
//  - 顶部来源栏（播放来源 + 专辑/歌手名 + 收起与更多菜单）
//  - 335pt 正方形大封面（加载完成后提取封面主色驱动全屏渐变背景与歌词卡片配色）
//  - 单行实时歌词预览、歌名/歌手/试听或离线状态徽标、红心收藏按钮
//  - 可拖拽进度条（通过 isDraggingSlider 防止拖动期间被播放器进度通知回弹打架）
//  - 5 键主控栏（随机、上一曲、播放/暂停、下一曲、单曲循环）与次级工具栏（下载、分享、队列）
//  - 底部可滚动「歌词预览」卡片（点击跳转全屏实时滚动歌词页 SCLyricViewController）
//
//  主要调用方：SCMainTabBarController / SCMiniPlayerView（点击底部迷你播放条模态弹出）。
//  主要依赖方：SCMusicPlayerManager、SCLibraryManager、SCDownloadManager、
//             SCLyricViewController、SCPlayQueueViewController。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// 全屏沉浸式音乐播放器视图控制器，通常以模态形式展示。
@interface SCFullPlayerViewController : UIViewController
@end

NS_ASSUME_NONNULL_END
