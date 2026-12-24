//
//  SCFriendsViewController.h
//  SpotifyClone
//
//  好友中心与搜人页面：
//  支持「好友 / 关注中 / 粉丝 / 找朋友」四栏切换、300ms 防抖搜索用户、互关即好友、发起私聊、心情状态与隐身开关。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface SCFriendsViewController : UIViewController

/// 初始选中的分段下标：0=好友 1=关注中 2=粉丝 3=找朋友
@property (nonatomic, assign) NSInteger initialSegmentIndex;

/// 弹出心情状态与隐身收听设置弹窗（供社交首页复用）
+ (void)presentStatusEditorFromViewController:(UIViewController *)vc;

@end

NS_ASSUME_NONNULL_END
