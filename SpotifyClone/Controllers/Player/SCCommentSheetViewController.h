//
//  SCCommentSheetViewController.h
//  SpotifyClone
//
//  当前歌曲评论底部抽屉：主评论列表 + 回复展开/收起。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface SCCommentSheetViewController : UIViewController

- (instancetype)initWithSongId:(NSString *)songId commentCount:(NSInteger)commentCount;

@end

NS_ASSUME_NONNULL_END
