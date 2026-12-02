//
//  SCSearchViewController.h
//  SpotifyClone
//
//  搜索页（对照实机截图 411af25c...jpg & 88c89029...jpg）：
//  - 默认态：2 列彩色浏览分类卡片 + 热搜词
//  - 激活态：WCDB 持久化搜索历史（单条删除 / 清空 / 点击重搜）
//  - 结果态：300ms 防抖 + 自动取消旧请求 + /cloudsearch（歌曲/专辑/艺人/歌单 4 分类 + 分页 + 真实错误态）
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface SCSearchViewController : UIViewController

@property (nonatomic, copy, nullable) dispatch_block_t onAvatarTap;

@end

NS_ASSUME_NONNULL_END
