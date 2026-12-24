//
//  SCChatViewController.h
//  SpotifyClone
//
//  私信会话列表（SCConversationsViewController）与实时聊天页（SCChatViewController）：
//  支持文本气泡、歌曲分享富媒体卡片（点击直接播放）与一起听邀请卡片（点击直接进房）。
//

#import <UIKit/UIKit.h>
#import "../../Models/SCSocialModels.h"

NS_ASSUME_NONNULL_BEGIN

@interface SCConversationsViewController : UIViewController
@end

@interface SCChatViewController : UIViewController
- (instancetype)initWithPeer:(SCSocialUser *)peer conversationId:(int64_t)conversationId;
@end

NS_ASSUME_NONNULL_END
