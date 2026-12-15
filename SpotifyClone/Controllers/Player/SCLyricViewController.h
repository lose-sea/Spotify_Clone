//
//  SCLyricViewController.h
//  SpotifyClone
//
//  全屏实时滚动歌词页面（MVC 架构中的 Controller 层）。
//  对照实机截图（eadad1f9...jpg），负责展示与当前播放进度同步的多行 LRC 歌词：
//  - 大字号左对齐高亮当前行，已播行与未播行采用不同透明度区分视觉层级
//  - 自动居中滚动到当前演唱行，并通过 isUserDraggingLyrics 防抖机制在用户手动翻看时暂缓自动回弹
//  - 点击任意歌词行可精确跳转 AVPlayer 播放进度（seekToTime:）
//  - 底部集成进度条、时间显示与播放/暂停控制
//
//  主要调用方：SCFullPlayerViewController（点击歌词预览卡片或“显示歌词”按钮全屏模态弹出）。
//  主要依赖方：SCMusicPlayerManager（订阅进度、切歌、歌词更新通知，并调用 seekToTime: / togglePlayPause）。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// 全屏同步歌词滚动视图控制器，支持原文+译文双语展示、手动滑动防抖与点击歌词跳转播放。
@interface SCLyricViewController : UIViewController
@end

NS_ASSUME_NONNULL_END
