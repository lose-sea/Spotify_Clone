//
//  SCPlaylistDetailViewController.h
//  SpotifyClone
//
//  歌单详情页（对照实机截图 57dfb081...jpg / 3a0960bb...jpg）：
//  统一承接：1) 网易云在线歌单  2) 本地 WCDB 自建歌单  3)「我喜欢的歌曲」收藏列表
//

#import <UIKit/UIKit.h>
#import "../../Models/SCPlaylistModel.h"

NS_ASSUME_NONNULL_BEGIN

@interface SCPlaylistDetailViewController : UIViewController

/// 打开网易云在线歌单或本地自建歌单
- (instancetype)initWithPlaylist:(SCPlaylistModel *)playlist;

/// 打开「我喜欢的歌曲」系统歌单
+ (instancetype)likedSongsController;

@end

NS_ASSUME_NONNULL_END
