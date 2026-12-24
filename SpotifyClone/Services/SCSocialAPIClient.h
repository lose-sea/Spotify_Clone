//
//  SCSocialAPIClient.h
//  SpotifyClone
//
//  对接根目录 Server/ Go 社交后端的 REST 客户端（带 JWT 自动续签）。
//

#import <Foundation/Foundation.h>
#import "../Models/SCSocialModels.h"

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSErrorDomain const SCSocialAPIErrorDomain;
FOUNDATION_EXPORT NSString *const SCSocialDefaultBaseURL;

@interface SCSocialAPIClient : NSObject

+ (instancetype)sharedClient;

@property (class, nonatomic, copy) NSString *baseURLString;
@property (nonatomic, copy, nullable) NSString *accessToken;
@property (nonatomic, copy, nullable) NSString *refreshToken;
@property (nonatomic, copy, nullable) void (^onTokensUpdated)(NSString *accessToken, NSString *refreshToken);

#pragma mark - Auth
- (void)registerWithUsername:(NSString *)username
                    password:(NSString *)password
                       email:(nullable NSString *)email
                    nickname:(nullable NSString *)nickname
                  completion:(void (^)(NSDictionary * _Nullable json, NSError * _Nullable error))completion;

- (void)loginWithAccount:(NSString *)account
                password:(NSString *)password
              completion:(void (^)(NSDictionary * _Nullable json, NSError * _Nullable error))completion;

- (void)demoLoginWithCompletion:(void (^)(NSDictionary * _Nullable json, NSError * _Nullable error))completion;

- (void)logoutWithRefreshToken:(nullable NSString *)refreshToken
                    completion:(nullable dispatch_block_t)completion;

#pragma mark - Users & Social
- (void)fetchMeWithCompletion:(void (^)(SCSocialUser * _Nullable user, NSError * _Nullable error))completion;
- (void)searchUsersWithQuery:(NSString *)query
                  completion:(void (^)(NSArray<SCSocialUser *> * _Nullable users, NSError * _Nullable error))completion;
- (void)followUserId:(int64_t)userId
          completion:(void (^)(BOOL isFollowing, BOOL isFriend, NSString * _Nullable message, NSError * _Nullable error))completion;
- (void)unfollowUserId:(int64_t)userId
            completion:(void (^)(BOOL success, NSError * _Nullable error))completion;
- (void)fetchFriendsWithCompletion:(void (^)(NSArray<SCSocialUser *> * _Nullable users, NSError * _Nullable error))completion;
- (void)fetchFollowingWithCompletion:(void (^)(NSArray<SCSocialUser *> * _Nullable users, NSError * _Nullable error))completion;
- (void)fetchFollowersWithCompletion:(void (^)(NSArray<SCSocialUser *> * _Nullable users, NSError * _Nullable error))completion;
- (void)fetchActivityWithCompletion:(void (^)(NSArray<SCSocialUser *> * _Nullable users, NSError * _Nullable error))completion;
- (void)blockUserId:(int64_t)userId completion:(void (^)(BOOL success, NSError * _Nullable error))completion;

#pragma mark - Status & Now Playing
- (void)updateStatusEmoji:(NSString *)emoji
                     text:(NSString *)text
                   isBusy:(BOOL)isBusy
               completion:(void (^)(SCSocialStatus * _Nullable status, NSError * _Nullable error))completion;
- (void)clearStatusWithCompletion:(void (^)(BOOL success, NSError * _Nullable error))completion;
- (void)reportNowPlayingTrack:(nullable SCSocialTrack *)track
                    isPlaying:(BOOL)isPlaying
                   positionMs:(int64_t)positionMs
                    incognito:(BOOL)incognito
                   completion:(nullable void (^)(NSError * _Nullable error))completion;

#pragma mark - Direct Messages
- (void)fetchConversationsWithCompletion:(void (^)(NSArray<SCSocialConversation *> * _Nullable conversations, NSInteger totalUnread, NSError * _Nullable error))completion;
- (void)openConversationWithPeerId:(int64_t)peerId
                        completion:(void (^)(SCSocialConversation * _Nullable conversation, NSError * _Nullable error))completion;
- (void)fetchMessagesForConversationId:(int64_t)conversationId
                            completion:(void (^)(NSArray<SCSocialMessage *> * _Nullable messages, NSError * _Nullable error))completion;
- (void)sendMessageToConversationId:(int64_t)conversationId
                        clientMsgId:(NSString *)clientMsgId
                               type:(NSString *)type
                               body:(NSString *)body
                            payload:(nullable NSDictionary *)payload
                         completion:(void (^)(SCSocialMessage * _Nullable message, NSError * _Nullable error))completion;
- (void)markConversationRead:(int64_t)conversationId
           lastReadMessageId:(int64_t)lastReadMessageId
                  completion:(nullable void (^)(NSError * _Nullable error))completion;

#pragma mark - Listen Together Rooms
- (void)fetchRoomsWithCompletion:(void (^)(NSArray<SCSocialRoom *> * _Nullable rooms, NSError * _Nullable error))completion;
- (void)fetchRoomWithId:(int64_t)roomId
             completion:(void (^)(SCSocialRoom * _Nullable room, NSError * _Nullable error))completion;
- (void)createRoomWithName:(NSString *)name
                   privacy:(NSString *)privacy
               controlMode:(NSString *)controlMode
              initialTrack:(nullable SCSocialTrack *)initialTrack
                completion:(void (^)(SCSocialRoom * _Nullable room, NSError * _Nullable error))completion;
- (void)joinRoomWithId:(int64_t)roomId
            inviteCode:(nullable NSString *)inviteCode
            completion:(void (^)(SCSocialRoom * _Nullable room, NSError * _Nullable error))completion;
- (void)leaveRoomWithId:(int64_t)roomId
             completion:(nullable void (^)(BOOL closed, NSError * _Nullable error))completion;
- (void)sendRoomPlayback:(int64_t)roomId
                  action:(NSString *)action
                   track:(nullable SCSocialTrack *)track
              positionMs:(int64_t)positionMs
         expectedVersion:(int64_t)expectedVersion
              completion:(void (^)(SCSocialRoom * _Nullable room, NSError * _Nullable error))completion;
- (void)updateRoomSettings:(int64_t)roomId
               controlMode:(nullable NSString *)controlMode
                   privacy:(nullable NSString *)privacy
                completion:(void (^)(SCSocialRoom * _Nullable room, NSError * _Nullable error))completion;
- (void)addTrackToRoomQueue:(int64_t)roomId
                      track:(SCSocialTrack *)track
                 completion:(void (^)(SCSocialRoom * _Nullable room, NSError * _Nullable error))completion;
- (void)removeQueueItem:(int64_t)itemId
               fromRoom:(int64_t)roomId
             completion:(void (^)(SCSocialRoom * _Nullable room, NSError * _Nullable error))completion;
- (void)fetchRoomMessages:(int64_t)roomId
               completion:(void (^)(NSArray<SCSocialMessage *> * _Nullable messages, NSError * _Nullable error))completion;
- (void)sendRoomMessage:(int64_t)roomId
            clientMsgId:(NSString *)clientMsgId
                   body:(NSString *)body
             completion:(void (^)(SCSocialMessage * _Nullable message, NSError * _Nullable error))completion;

@end

NS_ASSUME_NONNULL_END
