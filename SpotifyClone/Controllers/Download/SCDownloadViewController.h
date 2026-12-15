//
//  SCDownloadViewController.h
//  SpotifyClone
//
//  下载管理与离线播放页面（MVC 架构中的 Controller 层）。
//  统一展示当前用户在 WCDB 中记录的所有下载任务与已离线音频：
//  - 实时监听 SCDownloadDidUpdateNotification 刷新下载百分比、状态颜色与文件体积
//  - 支持点击交互：已下载歌曲直接离线秒播、下载中任务暂停、已暂停/失败任务继续或重试
//  - 支持左滑删除离线记录与本地沙盒缓存音频文件，释放存储空间
//
//  主要调用方：侧边抽屉菜单或音乐库“下载内容”入口 push 进入。
//  主要依赖方：SCDownloadManager、SCMusicPlayerManager。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// 离线下载管理与本地播放列表视图控制器。
@interface SCDownloadViewController : UIViewController
@end

NS_ASSUME_NONNULL_END
