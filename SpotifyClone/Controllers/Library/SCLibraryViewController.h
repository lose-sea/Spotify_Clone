//
//  SCLibraryViewController.h
//  SpotifyClone
//
//  音乐库页（对照实机截图 12ab5531...jpg）：
//  顶部头像 + 音乐库 + 新建歌单(+)，Chip 筛选（全部/歌单/艺人/专辑/已下载），
//  置顶「我喜欢的歌曲」+ 自建歌单 + 收藏歌单/专辑 + 关注艺人 + 离线下载入口。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface SCLibraryViewController : UIViewController

@property (nonatomic, copy, nullable) dispatch_block_t onAvatarTap;

@end

NS_ASSUME_NONNULL_END
