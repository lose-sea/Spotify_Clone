//
//  SCSocialManager.h
//  SpotifyClone
//
//  全局社交状态中枢 + 一起听实时同步引擎：
//  统一协调 SCSocialAPIClient、SCRealtimeClient、SCMusicPlayerManager。
//

#import <Foundation/Foundation.h>
#import "../Models/SCSocialModels.h"
#import "../Models/SCUserModel.h"

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSNotificationName const SCSocialStateDidUpdateNotification;
FOUNDATION_EXPORT NSNotificationName const SCSocialPresenceDidChangeNotification;
FOUNDATION_EXPORT NSNotificationName const SCSocialMessageDidReceiveNotification;
FOUNDATION_EXPORT NSNotificationName const SCSocialRoomDidUpdateNotification;
FOUNDATION_EXPORT NSNotificationName const SCSocialRoomChatDidReceiveNotification;

@interface SCSocialManager : NSObject

+ (instancetype)sharedManager;

@property (nonatomic, assign, readonly, getter=isCloudSessionActive) BOOL cloudSessionActive;
@property (nonatomic, assign, readonly, getter=isRealtimeConnected) BOOL realtimeConnected;

@property (nonatomic, strong, readonly, nullable) SCSocialUser *meProfile;
@property (nonatomic, copy, readonly) NSArray<SCSocialUser *> *friends;
@property (nonatomic, copy, readonly) NSArray<SCSocialUser *> *following;
@property (nonatomic, copy, readonly) NSArray<SCSocialUser *> *followers;
@property (nonatomic, copy, readonly) NSArray<SCSocialConversation *> *conversations;
@property (nonatomic, copy, readonly) NSArray<SCSocialRoom *> *rooms;
@property (nonatomic, assign, readonly) NSInteger totalUnreadCount;
@property (nonatomic, assign, readonly) NSInteger unreadFollowerCount;
@property (nonatomic, assign, readonly) BOOL hasSocialRedDot;

#pragma mark - Active Listen Together Room
@property (nonatomic, strong, readonly, nullable) SCSocialRoom *activeRoom;
@property (nonatomic, copy, readonly) NSArray<SCSocialMessage *> *activeRoomMessages;
@property (nonatomic, assign, readonly) BOOL isActiveRoomHost;
@property (nonatomic, assign, readonly) BOOL canControlActiveRoom;

#pragma mark - Session Lifecycle
- (void)adoptAuthResponse:(NSDictionary *)authJSON;
- (void)restoreSessionForUser:(nullable SCUserModel *)user;
- (void)switchSessionForUser:(nullable SCUserModel *)user;
- (void)reconnectCloudSessionWithCompletion:(nullable void (^)(BOOL ok))completion;
- (void)logoutCloudSession;

#pragma mark - Data Refresh
- (void)refreshAllDataWithCompletion:(nullable dispatch_block_t)completion;
- (void)refreshFriendsWithCompletion:(nullable dispatch_block_t)completion;
- (void)refreshConversationsWithCompletion:(nullable dispatch_block_t)completion;
- (void)refreshRoomsWithCompletion:(nullable dispatch_block_t)completion;
- (void)markFollowersSeen;

#pragma mark - Status
- (void)updateStatusEmoji:(NSString *)emoji text:(NSString *)text isBusy:(BOOL)isBusy completion:(nullable void (^)(BOOL ok, NSString * _Nullable errorMessage))completion;
- (void)clearStatusWithCompletion:(nullable void (^)(BOOL ok))completion;

#pragma mark - Share & Invite Helpers
- (void)shareSong:(SCSongModel *)song toFriendId:(int64_t)friendId completion:(nullable void (^)(BOOL ok, NSString * _Nullable errorMessage))completion;
- (void)inviteFriendId:(int64_t)friendId toActiveRoomWithCompletion:(nullable void (^)(BOOL ok, NSString * _Nullable errorMessage))completion;

#pragma mark - Listen Together Commands
- (void)createAndJoinRoomNamed:(NSString *)name
                       privacy:(NSString *)privacy
                   controlMode:(NSString *)controlMode
                  initialTrack:(nullable SCSongModel *)initialSong
                    completion:(void (^)(SCSocialRoom * _Nullable room, NSError * _Nullable error))completion;

- (void)joinRoomWithId:(int64_t)roomId
            inviteCode:(nullable NSString *)inviteCode
            completion:(void (^)(SCSocialRoom * _Nullable room, NSError * _Nullable error))completion;

/// 进房或返回已加入的房间时，用房间当前曲目接管本机播放。
- (void)syncActiveRoomPlayback;
- (void)leaveActiveRoomWithCompletion:(nullable dispatch_block_t)completion;
- (void)roomSwitchToSong:(SCSongModel *)song completion:(nullable void (^)(NSError * _Nullable error))completion;
- (void)roomTogglePlayPauseWithCompletion:(nullable void (^)(NSError * _Nullable error))completion;
- (void)roomSeekToSeconds:(NSTimeInterval)seconds completion:(nullable void (^)(NSError * _Nullable error))completion;
- (void)roomNextTrackWithCompletion:(nullable void (^)(NSError * _Nullable error))completion;
- (void)roomAddSongToQueue:(SCSongModel *)song completion:(nullable void (^)(NSError * _Nullable error))completion;
- (void)roomRemoveQueueItemId:(int64_t)itemId completion:(nullable void (^)(NSError * _Nullable error))completion;
- (void)roomUpdateControlMode:(NSString *)controlMode completion:(nullable void (^)(NSError * _Nullable error))completion;
- (void)roomSendChatText:(NSString *)text completion:(nullable void (^)(NSError * _Nullable error))completion;

/// 基于服务器时钟偏移推算当前房间理论播放进度（秒）
- (NSTimeInterval)expectedActiveRoomPositionSeconds;
/// 当前一起听曲目的真实可播时长（秒）：VIP 试听歌曲以实际试听片段时长（通常 30 秒）为上限，而非完整歌曲元数据时长
- (NSTimeInterval)effectiveActiveRoomDurationSeconds;

@end

NS_ASSUME_NONNULL_END
