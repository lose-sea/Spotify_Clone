//
//  SCListenRoomViewController.h
//  SpotifyClone
//
//  一起听大厅（SCRoomsLobbyViewController）与实时同步房间（SCListenRoomViewController）：
//  - 大厅支持浏览公开/好友房间、创建房间、邀请码进房（如 SPOT26）
//  - 房间支持成员头像条、房主权限切换、毫秒级对时同步播放、拖拽 Seek、内置搜歌点歌、共享队列与房内聊天
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface SCRoomsLobbyViewController : UIViewController
@end

@interface SCListenRoomViewController : UIViewController
/// 仅在发起进房的页面仍可见时打开房间；请求期间已离开则退订本次加入的房间。
+ (void)showJoinedRoomWithId:(int64_t)roomId from:(nullable UIViewController *)source;
@end

NS_ASSUME_NONNULL_END
