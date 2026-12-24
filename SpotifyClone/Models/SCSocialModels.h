//
//  SCSocialModels.h
//  SpotifyClone
//
//  Go 社交后端（Server/）统一数据模型：
//  好友、心情状态、正在听动态、私信会话、富媒体消息、一起听房间与共享点歌队列。
//

#import <Foundation/Foundation.h>
#import "SCSongModel.h"

NS_ASSUME_NONNULL_BEGIN

@interface SCSocialTrack : NSObject
@property (nonatomic, copy) NSString *songId;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *artistId;
@property (nonatomic, copy) NSString *artistName;
@property (nonatomic, copy) NSString *albumId;
@property (nonatomic, copy) NSString *albumName;
@property (nonatomic, copy) NSString *coverURL;
@property (nonatomic, assign) NSInteger durationMs;

+ (nullable instancetype)fromDictionary:(nullable NSDictionary *)dict;
+ (instancetype)fromSongModel:(SCSongModel *)song;
- (NSDictionary *)toDictionary;
- (SCSongModel *)toSongModel;
@end

@interface SCSocialStatus : NSObject
@property (nonatomic, copy) NSString *emoji;
@property (nonatomic, copy) NSString *text;
@property (nonatomic, assign) BOOL isBusy;
@property (nonatomic, assign) int64_t updatedAtMs;

+ (nullable instancetype)fromDictionary:(nullable NSDictionary *)dict;
@end

@interface SCSocialNowPlaying : NSObject
@property (nonatomic, strong, nullable) SCSocialTrack *track;
@property (nonatomic, assign) BOOL isPlaying;
@property (nonatomic, assign) int64_t positionMs;
@property (nonatomic, copy) NSString *visibility;
@property (nonatomic, assign) BOOL incognito;
@property (nonatomic, assign) int64_t updatedAtMs;

+ (nullable instancetype)fromDictionary:(nullable NSDictionary *)dict;
@end

@interface SCSocialUser : NSObject
@property (nonatomic, assign) int64_t userId;
@property (nonatomic, copy) NSString *username;
@property (nonatomic, copy) NSString *nickname;
@property (nonatomic, copy, nullable) NSString *email;
@property (nonatomic, copy) NSString *bio;
@property (nonatomic, assign) BOOL isOnline;
@property (nonatomic, assign) BOOL isFollowing;
@property (nonatomic, assign) BOOL isFollowedBy;
@property (nonatomic, assign) BOOL isFriend;
@property (nonatomic, assign) BOOL isBlocked;
@property (nonatomic, assign) NSInteger followerCount;
@property (nonatomic, assign) NSInteger followingCount;
@property (nonatomic, assign) NSInteger friendCount;
@property (nonatomic, strong, nullable) SCSocialStatus *status;
@property (nonatomic, strong, nullable) SCSocialNowPlaying *nowPlaying;
@property (nonatomic, assign) int64_t lastSeenMs;

- (NSString *)avatarInitial;
+ (nullable instancetype)fromDictionary:(nullable NSDictionary *)dict;
@end

@interface SCSocialMessage : NSObject
@property (nonatomic, assign) int64_t messageId;
@property (nonatomic, assign) int64_t conversationId;
@property (nonatomic, assign) int64_t roomId;
@property (nonatomic, copy) NSString *clientMsgId;
@property (nonatomic, assign) int64_t senderId;
@property (nonatomic, copy) NSString *senderName;
@property (nonatomic, copy) NSString *senderUsername;
@property (nonatomic, copy) NSString *type; // text | track_share | room_invite | system
@property (nonatomic, copy) NSString *body;
@property (nonatomic, copy, nullable) NSDictionary *payload;
@property (nonatomic, assign) int64_t createdAtMs;

- (nullable SCSocialTrack *)sharedTrack;
- (nullable NSString *)invitedRoomInviteCode;
- (nullable NSString *)invitedRoomName;
- (int64_t)invitedRoomId;
+ (nullable instancetype)fromDictionary:(nullable NSDictionary *)dict;
@end

@interface SCSocialConversation : NSObject
@property (nonatomic, assign) int64_t conversationId;
@property (nonatomic, strong) SCSocialUser *peer;
@property (nonatomic, strong, nullable) SCSocialMessage *lastMessage;
@property (nonatomic, assign) NSInteger unreadCount;
@property (nonatomic, assign) int64_t updatedAtMs;

+ (nullable instancetype)fromDictionary:(nullable NSDictionary *)dict;
@end

@interface SCSocialRoomMember : NSObject
@property (nonatomic, assign) int64_t userId;
@property (nonatomic, copy) NSString *username;
@property (nonatomic, copy) NSString *nickname;
@property (nonatomic, assign) BOOL isHost;
@property (nonatomic, assign) BOOL isOnline;
@property (nonatomic, assign) int64_t joinedAtMs;

- (NSString *)avatarInitial;
+ (nullable instancetype)fromDictionary:(nullable NSDictionary *)dict;
@end

@interface SCSocialRoomQueueItem : NSObject
@property (nonatomic, assign) int64_t itemId;
@property (nonatomic, strong) SCSocialTrack *track;
@property (nonatomic, assign) int64_t addedById;
@property (nonatomic, copy) NSString *addedByName;
@property (nonatomic, assign) int64_t createdAtMs;

+ (nullable instancetype)fromDictionary:(nullable NSDictionary *)dict;
@end

@interface SCSocialRoom : NSObject
@property (nonatomic, assign) int64_t roomId;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *inviteCode;
@property (nonatomic, copy) NSString *privacy;     // public | friends | private
@property (nonatomic, copy) NSString *controlMode; // host_only | everyone
@property (nonatomic, assign) int64_t hostUserId;
@property (nonatomic, copy) NSString *hostName;
@property (nonatomic, strong, nullable) SCSocialTrack *currentTrack;
@property (nonatomic, assign) BOOL isPlaying;
@property (nonatomic, assign) int64_t positionMs;
@property (nonatomic, assign) int64_t stateVersion;
@property (nonatomic, assign) int64_t updatedAtMs;
@property (nonatomic, assign) NSInteger memberCount;
@property (nonatomic, copy) NSArray<SCSocialRoomMember *> *members;
@property (nonatomic, copy) NSArray<SCSocialRoomQueueItem *> *queue;
@property (nonatomic, assign) BOOL isClosed;

+ (nullable instancetype)fromDictionary:(nullable NSDictionary *)dict;
@end

NS_ASSUME_NONNULL_END
