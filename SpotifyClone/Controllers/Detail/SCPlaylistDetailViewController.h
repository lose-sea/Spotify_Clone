//
//  SCPlaylistDetailViewController.h
//  SpotifyClone
//
//  歌单详情页控制器（对照实机截图 57dfb081...jpg / 3a0960bb...jpg）：
//  在架构中属于 Detail ViewController 层，统一承接三种歌单形态：
//  1) 网易云在线歌单（SCMusicService 远程拉取 + 封面主色动态渐变 + 收藏至音乐库）
//  2) 本地 WCDB 自建歌单（SCLibraryManager 读写 + 自建头部模板 + 11 项管理半屏菜单 + 「推荐的歌曲」一键加入）
//  3) 「我喜欢的歌曲」系统歌单（基于 WCDB 收藏表聚合，独立紫色心形渐变头部）
//

#import <UIKit/UIKit.h>
#import "../../Models/SCPlaylistModel.h"

NS_ASSUME_NONNULL_BEGIN

/// 歌单详情页控制器
@interface SCPlaylistDetailViewController : UIViewController

/// 打开网易云在线歌单或本地自建歌单
/// @param playlist 歌单模型（通过 playlist.isUserCreated 区分自建歌单与在线歌单）
- (instancetype)initWithPlaylist:(SCPlaylistModel *)playlist;

/// 工厂方法：创建并打开「我喜欢的歌曲」系统歌单详情页
+ (instancetype)likedSongsController;

@end

NS_ASSUME_NONNULL_END
