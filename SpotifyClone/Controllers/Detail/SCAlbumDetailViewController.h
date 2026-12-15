//
//  SCAlbumDetailViewController.h
//  SpotifyClone
//
//  专辑详情页控制器（MVC 架构中的 Detail ViewController 层）：
//  - 职责：展示专辑大图封面、专辑标题/艺人/曲目数元信息、收藏切换、一键播放及专辑曲目列表
//  - 主要调用方：主页、搜索页、艺人详情页、音乐库页通过导航栈 Push 进入
//  - 主要依赖：SCMusicService（拉取专辑详情与曲目）、SCLibraryManager（专辑收藏状态）、
//             SCMusicPlayerManager（播放专辑曲目队列）、SCDownloadManager（离线状态标记）
//

#import <UIKit/UIKit.h>
#import "../../Models/SCAlbumModel.h"

NS_ASSUME_NONNULL_BEGIN

/// 专辑详情页控制器
@interface SCAlbumDetailViewController : UIViewController

/// 使用专辑基础模型初始化控制器（进入页面后异步请求完整曲目列表）
/// @param album 列表页传入的专辑模型（至少包含 albumId）
- (instancetype)initWithAlbum:(SCAlbumModel *)album;

@end

NS_ASSUME_NONNULL_END
