//
//  SCSocialManager.m
//  SpotifyClone
//

#import "SCSocialManager.h"
#import "SCMusicPlayerManager.h"
#import "../Services/SCSocialAPIClient.h"
#import "../Services/SCRealtimeClient.h"
#import "../Utils/SCToast.h"
#import <UIKit/UIKit.h>

NSNotificationName const SCSocialStateDidUpdateNotification = @"SCSocialStateDidUpdateNotification";
NSNotificationName const SCSocialPresenceDidChangeNotification = @"SCSocialPresenceDidChangeNotification";
NSNotificationName const SCSocialMessageDidReceiveNotification = @"SCSocialMessageDidReceiveNotification";
NSNotificationName const SCSocialRoomDidUpdateNotification = @"SCSocialRoomDidUpdateNotification";
NSNotificationName const SCSocialRoomChatDidReceiveNotification = @"SCSocialRoomChatDidReceiveNotification";

static NSString *const kSCSocialAccessTokenKey = @"com.spotifyclone.social.accessToken";
static NSString *const kSCSocialRefreshTokenKey = @"com.spotifyclone.social.refreshToken";
static NSString *const kSCSocialTokenMapKey = @"com.spotifyclone.social.tokenMap";
static NSString *const kSCSocialSeenFollowerIdsMapKey = @"com.spotifyclone.social.seenFollowerIdsMap";

@interface SCSocialManager ()
@property (nonatomic, assign, readwrite, getter=isCloudSessionActive) BOOL cloudSessionActive;
@property (nonatomic, copy, nullable) NSString *activeLocalUserId;
@property (nonatomic, strong, readwrite, nullable) SCSocialUser *meProfile;
@property (nonatomic, copy, readwrite) NSArray<SCSocialUser *> *friends;
@property (nonatomic, copy, readwrite) NSArray<SCSocialUser *> *following;
@property (nonatomic, copy, readwrite) NSArray<SCSocialUser *> *followers;
@property (nonatomic, copy, readwrite) NSArray<SCSocialConversation *> *conversations;
@property (nonatomic, copy, readwrite) NSArray<SCSocialRoom *> *rooms;
@property (nonatomic, assign, readwrite) NSInteger totalUnreadCount;
@property (nonatomic, assign, readwrite) NSInteger unreadFollowerCount;
@property (nonatomic, strong) NSMutableSet<NSNumber *> *pendingNewFollowerIds;

@property (nonatomic, strong, readwrite, nullable) SCSocialRoom *activeRoom;
@property (nonatomic, copy, readwrite) NSArray<SCSocialMessage *> *activeRoomMessages;

@property (nonatomic, assign) BOOL isApplyingRemoteRoomState;
@property (nonatomic, assign) NSTimeInterval pendingSeekSeconds;
@property (nonatomic, copy, nullable) NSString *pendingSeekSongId;
@property (nonatomic, assign) int64_t lastAutoEndedStateVersion;
@property (nonatomic, strong, nullable) NSTimer *driftTimer;
@end

@implementation SCSocialManager

+ (instancetype)sharedManager {
    static SCSocialManager *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[SCSocialManager alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _friends = @[];
        _following = @[];
        _followers = @[];
        _conversations = @[];
        _rooms = @[];
        _activeRoomMessages = @[];
        _lastAutoEndedStateVersion = -1;
        _pendingNewFollowerIds = [NSMutableSet set];

        __weak typeof(self) weakSelf = self;
        [SCSocialAPIClient sharedClient].onTokensUpdated = ^(NSString *accessToken, NSString *refreshToken) {
            [weakSelf saveTokens:accessToken refresh:refreshToken];
        };
        [SCMusicPlayerManager sharedManager].onCurrentTrackDidFinish = ^BOOL(SCSongModel *song) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf || !strongSelf.activeRoom) return NO;
            if (![strongSelf.activeRoom.currentTrack.songId isEqualToString:song.songId]) return NO;
            [strongSelf handleActiveRoomTrackDidReachEnd];
            return YES;
        };

        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        [nc addObserver:self selector:@selector(handleRealtimeEvent:) name:SCRealtimeEventNotification object:nil];
        [nc addObserver:self selector:@selector(handleRealtimeStateChange) name:SCRealtimeConnectionStateDidChangeNotification object:nil];
        [nc addObserver:self selector:@selector(handleLocalPlayerTrackOrStateChange) name:SCPlayerTrackDidChangeNotification object:nil];
        [nc addObserver:self selector:@selector(handleLocalPlayerTrackOrStateChange) name:SCPlayerStateDidChangeNotification object:nil];
        [nc addObserver:self selector:@selector(handleAppWillEnterForeground) name:UIApplicationWillEnterForegroundNotification object:nil];
    }
    return self;
}

- (void)dealloc {
    [self.driftTimer invalidate];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (BOOL)isRealtimeConnected {
    return [SCRealtimeClient sharedClient].isConnected;
}

- (BOOL)hasSocialRedDot {
    return self.cloudSessionActive && (self.totalUnreadCount > 0 || self.unreadFollowerCount > 0);
}

- (BOOL)isActiveRoomHost {
    return self.activeRoom && self.meProfile && self.activeRoom.hostUserId == self.meProfile.userId;
}

- (BOOL)canControlActiveRoom {
    if (!self.activeRoom) return NO;
    if ([self.activeRoom.controlMode isEqualToString:@"everyone"]) return YES;
    return self.isActiveRoomHost;
}

#pragma mark - Token & Session Lifecycle

- (void)saveTokens:(NSString *)access refresh:(NSString *)refresh {
    [self saveTokens:access refresh:refresh forLocalUserId:self.activeLocalUserId];
}

- (void)saveTokens:(NSString *)access refresh:(NSString *)refresh forLocalUserId:(nullable NSString *)localUserId {
    if (access.length == 0) return;
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setObject:access forKey:kSCSocialAccessTokenKey];
    [ud setObject:(refresh ?: @"") forKey:kSCSocialRefreshTokenKey];
    if (localUserId.length > 0) {
        NSDictionary *rawMap = [ud dictionaryForKey:kSCSocialTokenMapKey];
        NSMutableDictionary *map = rawMap ? [rawMap mutableCopy] : [NSMutableDictionary dictionary];
        map[localUserId] = @{@"accessToken": access, @"refreshToken": (refresh ?: @"")};
        [ud setObject:map forKey:kSCSocialTokenMapKey];
    }
    [SCSocialAPIClient sharedClient].accessToken = access;
    [SCSocialAPIClient sharedClient].refreshToken = refresh ?: @"";
}

- (nullable NSDictionary<NSString *, NSString *> *)tokenEntryForLocalUserId:(nullable NSString *)localUserId {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSDictionary *rawMap = [ud dictionaryForKey:kSCSocialTokenMapKey];
    if (localUserId.length > 0 && [rawMap[localUserId] isKindOfClass:[NSDictionary class]]) {
        return rawMap[localUserId];
    }
    // 兼容单账号升级：仅当 tokenMap 为空时才回退读取旧全局键
    if (rawMap.count == 0) {
        NSString *access = [ud stringForKey:kSCSocialAccessTokenKey];
        NSString *refresh = [ud stringForKey:kSCSocialRefreshTokenKey] ?: @"";
        if (access.length > 0) {
            return @{@"accessToken": access, @"refreshToken": refresh};
        }
    }
    return nil;
}

- (void)removeTokensForLocalUserId:(nullable NSString *)localUserId {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    if (localUserId.length > 0) {
        NSDictionary *rawMap = [ud dictionaryForKey:kSCSocialTokenMapKey];
        if (rawMap) {
            NSMutableDictionary *map = [rawMap mutableCopy];
            [map removeObjectForKey:localUserId];
            [ud setObject:map forKey:kSCSocialTokenMapKey];
        }
    }
    [ud removeObjectForKey:kSCSocialAccessTokenKey];
    [ud removeObjectForKey:kSCSocialRefreshTokenKey];
    [SCSocialAPIClient sharedClient].accessToken = nil;
    [SCSocialAPIClient sharedClient].refreshToken = nil;
}

- (void)detachCloudSessionPreservingTokens {
    [self stopDriftTimer];
    if (self.activeRoom) {
        [[SCSocialAPIClient sharedClient] leaveRoomWithId:self.activeRoom.roomId completion:nil];
    }
    [[SCRealtimeClient sharedClient] disconnect];
    [SCSocialAPIClient sharedClient].accessToken = nil;
    [SCSocialAPIClient sharedClient].refreshToken = nil;
    self.cloudSessionActive = NO;
    self.meProfile = nil;
    self.friends = @[];
    self.following = @[];
    self.followers = @[];
    self.conversations = @[];
    self.rooms = @[];
    self.activeRoom = nil;
    self.activeRoomMessages = @[];
    self.totalUnreadCount = 0;
    self.unreadFollowerCount = 0;
    [self.pendingNewFollowerIds removeAllObjects];
}

- (void)adoptAuthResponse:(NSDictionary *)authJSON {
    NSString *access = authJSON[@"accessToken"];
    NSString *refresh = authJSON[@"refreshToken"];
    if (![access isKindOfClass:[NSString class]] || access.length == 0) return;

    SCSocialUser *me = [SCSocialUser fromDictionary:authJSON[@"user"]];
    NSString *localUserId = me.username.length > 0
        ? [NSString stringWithFormat:@"u_%@", me.username.lowercaseString]
        : self.activeLocalUserId;

    // 切走前一个账号时不撤销其 Refresh Token，以便后续一键切回
    [self detachCloudSessionPreservingTokens];
    self.activeLocalUserId = localUserId;
    [self saveTokens:access refresh:(refresh ?: @"") forLocalUserId:localUserId];
    if (me) self.meProfile = me;
    self.cloudSessionActive = YES;
    [[SCRealtimeClient sharedClient] connectWithAccessToken:access];
    [self refreshAllDataWithCompletion:nil];
    [self postStateUpdated];
}

- (void)restoreSessionForUser:(nullable SCUserModel *)user {
    [self switchSessionForUser:user];
}

- (void)switchSessionForUser:(nullable SCUserModel *)user {
    [self detachCloudSessionPreservingTokens];
    if (!user || user.isGuest) {
        self.activeLocalUserId = nil;
        [self postStateUpdated];
        return;
    }

    NSString *expectedUid = user.userId;
    self.activeLocalUserId = expectedUid;
    NSDictionary *entry = [self tokenEntryForLocalUserId:expectedUid];
    NSString *access = entry[@"accessToken"];
    NSString *refresh = entry[@"refreshToken"] ?: @"";

    if (access.length == 0) {
        if ([expectedUid isEqualToString:@"u_demo_spotify"]) {
            __weak typeof(self) weakSelf = self;
            [[SCSocialAPIClient sharedClient] demoLoginWithCompletion:^(NSDictionary * _Nullable json, NSError * _Nullable error) {
                __strong typeof(weakSelf) strongSelf = weakSelf;
                if (!strongSelf || ![strongSelf.activeLocalUserId isEqualToString:expectedUid]) return;
                if (json && !error) {
                    [strongSelf adoptAuthResponse:json];
                } else {
                    [strongSelf postStateUpdated];
                }
            }];
            return;
        }
        [self postStateUpdated];
        return;
    }

    [SCSocialAPIClient sharedClient].accessToken = access;
    [SCSocialAPIClient sharedClient].refreshToken = refresh;

    __weak typeof(self) weakSelf = self;
    [[SCSocialAPIClient sharedClient] fetchMeWithCompletion:^(SCSocialUser * _Nullable me, NSError * _Nullable error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || ![strongSelf.activeLocalUserId isEqualToString:expectedUid]) return;
        NSString *meLocalUid = me.username.length > 0 ? [NSString stringWithFormat:@"u_%@", me.username.lowercaseString] : @"";
        if (error || !me || (meLocalUid.length > 0 && ![meLocalUid isEqualToString:expectedUid])) {
            strongSelf.cloudSessionActive = NO;
            [SCSocialAPIClient sharedClient].accessToken = nil;
            [SCSocialAPIClient sharedClient].refreshToken = nil;
            [strongSelf postStateUpdated];
            return;
        }
        NSString *latestAccess = [SCSocialAPIClient sharedClient].accessToken ?: access;
        NSString *latestRefresh = [SCSocialAPIClient sharedClient].refreshToken ?: refresh;
        [strongSelf saveTokens:latestAccess refresh:latestRefresh forLocalUserId:expectedUid];
        strongSelf.meProfile = me;
        strongSelf.cloudSessionActive = YES;
        [[SCRealtimeClient sharedClient] connectWithAccessToken:latestAccess];
        [strongSelf refreshAllDataWithCompletion:nil];
        [strongSelf postStateUpdated];
    }];
}

- (void)reconnectCloudSessionWithCompletion:(nullable void (^)(BOOL ok))completion {
    NSString *expectedUid = self.activeLocalUserId;
    NSDictionary *entry = [self tokenEntryForLocalUserId:expectedUid];
    NSString *access = entry[@"accessToken"];
    NSString *refresh = entry[@"refreshToken"] ?: @"";
    if (access.length == 0) {
        if (completion) completion(NO);
        return;
    }
    [SCSocialAPIClient sharedClient].accessToken = access;
    [SCSocialAPIClient sharedClient].refreshToken = refresh;
    __weak typeof(self) weakSelf = self;
    [[SCSocialAPIClient sharedClient] fetchMeWithCompletion:^(SCSocialUser * _Nullable me, NSError * _Nullable error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        if (expectedUid.length > 0 && ![strongSelf.activeLocalUserId isEqualToString:expectedUid]) {
            if (completion) completion(NO);
            return;
        }
        if (error || !me) {
            strongSelf.cloudSessionActive = NO;
            [strongSelf postStateUpdated];
            if (completion) completion(NO);
            return;
        }
        NSString *latestAccess = [SCSocialAPIClient sharedClient].accessToken ?: access;
        NSString *latestRefresh = [SCSocialAPIClient sharedClient].refreshToken ?: refresh;
        if (expectedUid.length > 0) {
            [strongSelf saveTokens:latestAccess refresh:latestRefresh forLocalUserId:expectedUid];
        }
        strongSelf.meProfile = me;
        strongSelf.cloudSessionActive = YES;
        [[SCRealtimeClient sharedClient] connectWithAccessToken:latestAccess];
        [strongSelf refreshAllDataWithCompletion:^{
            if (completion) completion(YES);
        }];
    }];
}

- (void)logoutCloudSession {
    NSString *uid = self.activeLocalUserId;
    NSString *rt = [SCSocialAPIClient sharedClient].refreshToken;
    if (rt.length == 0 && uid.length > 0) {
        rt = [self tokenEntryForLocalUserId:uid][@"refreshToken"];
    }
    [self detachCloudSessionPreservingTokens];
    if (rt.length > 0) {
        [[SCSocialAPIClient sharedClient] logoutWithRefreshToken:rt completion:nil];
    }
    [self removeTokensForLocalUserId:uid];
    self.activeLocalUserId = nil;
    [self postStateUpdated];
}

#pragma mark - Refresh

- (void)refreshAllDataWithCompletion:(nullable dispatch_block_t)completion {
    if (!self.cloudSessionActive) {
        if (completion) completion();
        return;
    }
    dispatch_group_t g = dispatch_group_create();
    dispatch_group_enter(g);
    [[SCSocialAPIClient sharedClient] fetchMeWithCompletion:^(SCSocialUser *me, __unused NSError *e) {
        if (me) self.meProfile = me;
        dispatch_group_leave(g);
    }];
    dispatch_group_enter(g);
    [self refreshFriendsWithCompletion:^{ dispatch_group_leave(g); }];
    dispatch_group_enter(g);
    [self refreshConversationsWithCompletion:^{ dispatch_group_leave(g); }];
    dispatch_group_enter(g);
    [self refreshRoomsWithCompletion:^{ dispatch_group_leave(g); }];

    dispatch_group_notify(g, dispatch_get_main_queue(), ^{
        [self postStateUpdated];
        if (completion) completion();
    });
}

- (void)refreshFriendsWithCompletion:(nullable dispatch_block_t)completion {
    if (!self.cloudSessionActive) { if (completion) completion(); return; }
    dispatch_group_t g = dispatch_group_create();
    SCSocialAPIClient *api = [SCSocialAPIClient sharedClient];

    dispatch_group_enter(g);
    [api fetchFriendsWithCompletion:^(NSArray<SCSocialUser *> *users, __unused NSError *e) {
        if (users) self.friends = users;
        dispatch_group_leave(g);
    }];
    dispatch_group_enter(g);
    [api fetchFollowingWithCompletion:^(NSArray<SCSocialUser *> *users, __unused NSError *e) {
        if (users) self.following = users;
        dispatch_group_leave(g);
    }];
    dispatch_group_enter(g);
    [api fetchFollowersWithCompletion:^(NSArray<SCSocialUser *> *users, __unused NSError *e) {
        if (users) self.followers = users;
        dispatch_group_leave(g);
    }];

    dispatch_group_notify(g, dispatch_get_main_queue(), ^{
        if (self.meProfile) {
            self.meProfile.friendCount = (NSInteger)self.friends.count;
            self.meProfile.followingCount = (NSInteger)self.following.count;
            self.meProfile.followerCount = (NSInteger)self.followers.count;
        }
        [self recomputeUnreadFollowers];
        [self postStateUpdated];
        if (completion) completion();
    });
}

- (NSMutableDictionary<NSString *, NSArray<NSNumber *> *> *)mutableSeenFollowerIdsMap {
    NSDictionary *raw = [[NSUserDefaults standardUserDefaults] dictionaryForKey:kSCSocialSeenFollowerIdsMapKey];
    return raw ? [raw mutableCopy] : [NSMutableDictionary dictionary];
}

- (void)recomputeUnreadFollowers {
    NSString *uid = self.activeLocalUserId;
    if (uid.length == 0 || !self.cloudSessionActive) {
        self.unreadFollowerCount = 0;
        return;
    }
    NSMutableDictionary *map = [self mutableSeenFollowerIdsMap];
    NSArray *rawSeen = [map[uid] isKindOfClass:[NSArray class]] ? map[uid] : nil;
    if (!rawSeen) {
        // 该账号首次初始化基线：只把本次实时收到的粉丝视为未读，避免把预置老粉丝误报成新粉丝
        NSMutableArray<NSNumber *> *baseline = [NSMutableArray array];
        for (SCSocialUser *u in self.followers) {
            NSNumber *fid = @(u.userId);
            if (![self.pendingNewFollowerIds containsObject:fid]) {
                [baseline addObject:fid];
            }
        }
        map[uid] = baseline;
        [[NSUserDefaults standardUserDefaults] setObject:map forKey:kSCSocialSeenFollowerIdsMapKey];
        self.unreadFollowerCount = (NSInteger)self.pendingNewFollowerIds.count;
        return;
    }
    NSMutableSet<NSNumber *> *seenSet = [NSMutableSet set];
    for (id obj in rawSeen) {
        if ([obj respondsToSelector:@selector(longLongValue)]) {
            [seenSet addObject:@([obj longLongValue])];
        }
    }
    NSMutableSet<NSNumber *> *unreadSet = [self.pendingNewFollowerIds mutableCopy];
    for (SCSocialUser *u in self.followers) {
        NSNumber *fid = @(u.userId);
        if (![seenSet containsObject:fid]) {
            [unreadSet addObject:fid];
        }
    }
    self.unreadFollowerCount = (NSInteger)unreadSet.count;
}

- (void)markFollowersSeen {
    NSString *uid = self.activeLocalUserId;
    if (uid.length == 0) return;
    NSMutableDictionary *map = [self mutableSeenFollowerIdsMap];
    NSMutableSet<NSNumber *> *seenSet = [NSMutableSet set];
    NSArray *rawSeen = [map[uid] isKindOfClass:[NSArray class]] ? map[uid] : @[];
    for (id obj in rawSeen) {
        if ([obj respondsToSelector:@selector(longLongValue)]) {
            [seenSet addObject:@([obj longLongValue])];
        }
    }
    for (SCSocialUser *u in self.followers) {
        [seenSet addObject:@(u.userId)];
    }
    [seenSet unionSet:self.pendingNewFollowerIds];
    map[uid] = seenSet.allObjects;
    [[NSUserDefaults standardUserDefaults] setObject:map forKey:kSCSocialSeenFollowerIdsMapKey];
    [self.pendingNewFollowerIds removeAllObjects];
    BOOL changed = (self.unreadFollowerCount != 0);
    self.unreadFollowerCount = 0;
    if (changed) {
        [self postStateUpdated];
    }
}

- (void)refreshConversationsWithCompletion:(nullable dispatch_block_t)completion {
    if (!self.cloudSessionActive) { if (completion) completion(); return; }
    [[SCSocialAPIClient sharedClient] fetchConversationsWithCompletion:^(NSArray<SCSocialConversation *> *list, NSInteger totalUnread, __unused NSError *e) {
        if (list) {
            self.conversations = list;
            self.totalUnreadCount = totalUnread;
            [self postStateUpdated];
        }
        if (completion) completion();
    }];
}

- (void)refreshRoomsWithCompletion:(nullable dispatch_block_t)completion {
    if (!self.cloudSessionActive) { if (completion) completion(); return; }
    [[SCSocialAPIClient sharedClient] fetchRoomsWithCompletion:^(NSArray<SCSocialRoom *> *list, __unused NSError *e) {
        if (list) {
            self.rooms = list;
            [self postStateUpdated];
        }
        if (completion) completion();
    }];
}

#pragma mark - Status

- (void)updateStatusEmoji:(NSString *)emoji text:(NSString *)text isBusy:(BOOL)isBusy completion:(nullable void (^)(BOOL, NSString * _Nullable))completion {
    __weak typeof(self) weakSelf = self;
    [[SCSocialAPIClient sharedClient] updateStatusEmoji:emoji text:text isBusy:isBusy completion:^(SCSocialStatus *status, NSError *error) {
        if (error) {
            if (completion) completion(NO, error.localizedDescription);
            return;
        }
        weakSelf.meProfile.status = status;
        [weakSelf postStateUpdated];
        if (completion) completion(YES, nil);
    }];
}

- (void)clearStatusWithCompletion:(nullable void (^)(BOOL))completion {
    __weak typeof(self) weakSelf = self;
    [[SCSocialAPIClient sharedClient] clearStatusWithCompletion:^(BOOL ok, __unused NSError *e) {
        if (ok) {
            weakSelf.meProfile.status = nil;
            [weakSelf postStateUpdated];
        }
        if (completion) completion(ok);
    }];
}

#pragma mark - Share & Invite Helpers

- (void)shareSong:(SCSongModel *)song toFriendId:(int64_t)friendId completion:(nullable void (^)(BOOL, NSString * _Nullable))completion {
    if (!self.cloudSessionActive) {
        if (completion) completion(NO, @"请先连接 Go 社交后端");
        return;
    }
    SCSocialTrack *tr = [SCSocialTrack fromSongModel:song];
    [[SCSocialAPIClient sharedClient] openConversationWithPeerId:friendId completion:^(SCSocialConversation *conv, NSError *err) {
        if (err || !conv) {
            if (completion) completion(NO, err.localizedDescription ?: @"打开会话失败");
            return;
        }
        NSString *body = [NSString stringWithFormat:@"分享了歌曲《%@》", song.name];
        [[SCSocialAPIClient sharedClient] sendMessageToConversationId:conv.conversationId
                                                          clientMsgId:NSUUID.UUID.UUIDString
                                                                 type:@"track_share"
                                                                 body:body
                                                              payload:@{@"track": [tr toDictionary]}
                                                           completion:^(SCSocialMessage *msg, NSError *sendErr) {
            if (sendErr || !msg) {
                if (completion) completion(NO, sendErr.localizedDescription ?: @"分享失败");
                return;
            }
            [self refreshConversationsWithCompletion:nil];
            if (completion) completion(YES, nil);
        }];
    }];
}

- (void)inviteFriendId:(int64_t)friendId toActiveRoomWithCompletion:(nullable void (^)(BOOL, NSString * _Nullable))completion {
    SCSocialRoom *room = self.activeRoom;
    if (!room) {
        if (completion) completion(NO, @"当前不在一起听房间内");
        return;
    }
    [[SCSocialAPIClient sharedClient] openConversationWithPeerId:friendId completion:^(SCSocialConversation *conv, NSError *err) {
        if (err || !conv) {
            if (completion) completion(NO, err.localizedDescription ?: @"打开会话失败");
            return;
        }
        NSString *body = [NSString stringWithFormat:@"邀请你一起听《%@》（邀请码 %@）", room.name, room.inviteCode];
        NSDictionary *payload = @{
            @"roomId": @(room.roomId),
            @"roomName": room.name ?: @"",
            @"inviteCode": room.inviteCode ?: @""
        };
        [[SCSocialAPIClient sharedClient] sendMessageToConversationId:conv.conversationId
                                                          clientMsgId:NSUUID.UUID.UUIDString
                                                                 type:@"room_invite"
                                                                 body:body
                                                              payload:payload
                                                           completion:^(SCSocialMessage *msg, NSError *sendErr) {
            if (sendErr || !msg) {
                if (completion) completion(NO, sendErr.localizedDescription ?: @"发送邀请失败");
                return;
            }
            [self refreshConversationsWithCompletion:nil];
            if (completion) completion(YES, nil);
        }];
    }];
}

#pragma mark - Room Playback Sync Helper

- (void)handleLocalPlayerTrackOrStateChange {
    // 若正在等待远端一起听切歌就绪，趁机补一次精准 Seek
    if (self.pendingSeekSongId.length > 0) {
        SCMusicPlayerManager *player = [SCMusicPlayerManager sharedManager];
        if ([player.currentSong.songId isEqualToString:self.pendingSeekSongId] && player.state == SCPlaybackStatePlaying) {
            NSTimeInterval target = self.pendingSeekSeconds;
            self.pendingSeekSongId = nil;
            if (fabs(player.currentTime - target) >= 0.8) {
                self.isApplyingRemoteRoomState = YES;
                [player seekToTime:target];
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    self.isApplyingRemoteRoomState = NO;
                });
            }
        }
    }
}

#pragma mark - Listen Together Commands

- (void)createAndJoinRoomNamed:(NSString *)name
                       privacy:(NSString *)privacy
                   controlMode:(NSString *)controlMode
                  initialTrack:(nullable SCSongModel *)initialSong
                    completion:(void (^)(SCSocialRoom * _Nullable, NSError * _Nullable))completion {
    SCSocialTrack *tr = initialSong ? [SCSocialTrack fromSongModel:initialSong] : nil;
    __weak typeof(self) weakSelf = self;
    [[SCSocialAPIClient sharedClient] createRoomWithName:name privacy:privacy controlMode:controlMode initialTrack:tr completion:^(SCSocialRoom *room, NSError *err) {
        if (err || !room) {
            if (completion) completion(nil, err);
            return;
        }
        [weakSelf activateRoom:room shouldSyncPlayback:NO];
        if (completion) completion(room, nil);
    }];
}

- (void)joinRoomWithId:(int64_t)roomId
            inviteCode:(nullable NSString *)inviteCode
            completion:(void (^)(SCSocialRoom * _Nullable, NSError * _Nullable))completion {
    __weak typeof(self) weakSelf = self;
    [[SCSocialAPIClient sharedClient] joinRoomWithId:roomId inviteCode:inviteCode completion:^(SCSocialRoom *room, NSError *err) {
        if (err || !room) {
            if (completion) completion(nil, err);
            return;
        }
        [weakSelf activateRoom:room shouldSyncPlayback:YES];
        if (completion) completion(room, nil);
    }];
}

- (void)activateRoom:(SCSocialRoom *)room shouldSyncPlayback:(BOOL)sync {
    self.activeRoom = room;
    self.lastAutoEndedStateVersion = -1;
    [[SCRealtimeClient sharedClient] sendEvent:@"room.subscribe" data:@{@"roomId": @(room.roomId)}];
    [self startDriftTimer];
    [self refreshRoomsWithCompletion:nil];

    __weak typeof(self) weakSelf = self;
    [[SCSocialAPIClient sharedClient] fetchRoomMessages:room.roomId completion:^(NSArray<SCSocialMessage *> *msgs, __unused NSError *e) {
        if (weakSelf.activeRoom.roomId == room.roomId && msgs) {
            weakSelf.activeRoomMessages = msgs;
            [[NSNotificationCenter defaultCenter] postNotificationName:SCSocialRoomChatDidReceiveNotification object:weakSelf];
        }
    }];

    if (sync) {
        [self applyRemoteRoomPlayback:room];
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:SCSocialRoomDidUpdateNotification object:room];
    [self postStateUpdated];
}

- (void)leaveActiveRoomWithCompletion:(nullable dispatch_block_t)completion {
    SCSocialRoom *room = self.activeRoom;
    [self stopDriftTimer];
    self.pendingSeekSongId = nil;
    self.lastAutoEndedStateVersion = -1;
    self.activeRoom = nil;
    self.activeRoomMessages = @[];

    if (room) {
        [[SCRealtimeClient sharedClient] sendEvent:@"room.unsubscribe" data:@{@"roomId": @(room.roomId)}];
        [[SCSocialAPIClient sharedClient] leaveRoomWithId:room.roomId completion:^(__unused BOOL closed, __unused NSError *e) {
            [self refreshRoomsWithCompletion:nil];
            if (completion) completion();
        }];
    } else if (completion) {
        completion();
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:SCSocialRoomDidUpdateNotification object:nil];
    [self postStateUpdated];
}

- (void)roomSwitchToSong:(SCSongModel *)song completion:(nullable void (^)(NSError * _Nullable))completion {
    if (!self.activeRoom) return;
    SCSocialTrack *tr = [SCSocialTrack fromSongModel:song];
    __weak typeof(self) weakSelf = self;
    [[SCSocialAPIClient sharedClient] sendRoomPlayback:self.activeRoom.roomId
                                                action:@"switch_track"
                                                 track:tr
                                            positionMs:0
                                       expectedVersion:self.activeRoom.stateVersion
                                            completion:^(SCSocialRoom *room, NSError *err) {
        if (room) {
            weakSelf.activeRoom = room;
            [weakSelf applyRemoteRoomPlayback:room];
            [[NSNotificationCenter defaultCenter] postNotificationName:SCSocialRoomDidUpdateNotification object:room];
        }
        if (completion) completion(err);
    }];
}

- (void)roomTogglePlayPauseWithCompletion:(nullable void (^)(NSError * _Nullable))completion {
    if (!self.activeRoom) return;
    NSString *action = self.activeRoom.isPlaying ? @"pause" : @"play";
    NSTimeInterval pos = [self expectedActiveRoomPositionSeconds];
    NSTimeInterval maxDur = [self effectiveActiveRoomDurationSeconds];
    if (!self.activeRoom.isPlaying && maxDur > 0 && pos >= maxDur - 0.5) {
        pos = 0;
    }
    int64_t posMs = (int64_t)(MAX(0, pos) * 1000.0);
    __weak typeof(self) weakSelf = self;
    [[SCSocialAPIClient sharedClient] sendRoomPlayback:self.activeRoom.roomId
                                                action:action
                                                 track:nil
                                            positionMs:posMs
                                       expectedVersion:self.activeRoom.stateVersion
                                            completion:^(SCSocialRoom *room, NSError *err) {
        if (room) {
            weakSelf.activeRoom = room;
            [weakSelf applyRemoteRoomPlayback:room];
            [[NSNotificationCenter defaultCenter] postNotificationName:SCSocialRoomDidUpdateNotification object:room];
        }
        if (completion) completion(err);
    }];
}

- (void)roomSeekToSeconds:(NSTimeInterval)seconds completion:(nullable void (^)(NSError * _Nullable))completion {
    if (!self.activeRoom) return;
    NSTimeInterval clamped = MAX(0, seconds);
    NSTimeInterval maxDur = [self effectiveActiveRoomDurationSeconds];
    if (maxDur > 0) {
        clamped = MIN(clamped, maxDur);
    }
    int64_t posMs = (int64_t)(clamped * 1000.0);
    __weak typeof(self) weakSelf = self;
    [[SCSocialAPIClient sharedClient] sendRoomPlayback:self.activeRoom.roomId
                                                action:@"seek"
                                                 track:nil
                                            positionMs:posMs
                                       expectedVersion:self.activeRoom.stateVersion
                                            completion:^(SCSocialRoom *room, NSError *err) {
        if (room) {
            weakSelf.activeRoom = room;
            [weakSelf applyRemoteRoomPlayback:room];
            [[NSNotificationCenter defaultCenter] postNotificationName:SCSocialRoomDidUpdateNotification object:room];
        }
        if (completion) completion(err);
    }];
}

- (void)roomNextTrackWithCompletion:(nullable void (^)(NSError * _Nullable))completion {
    if (!self.activeRoom) return;
    __weak typeof(self) weakSelf = self;
    [[SCSocialAPIClient sharedClient] sendRoomPlayback:self.activeRoom.roomId
                                                action:@"next"
                                                 track:nil
                                            positionMs:0
                                       expectedVersion:self.activeRoom.stateVersion
                                            completion:^(SCSocialRoom *room, NSError *err) {
        if (room) {
            weakSelf.activeRoom = room;
            [weakSelf applyRemoteRoomPlayback:room];
            [[NSNotificationCenter defaultCenter] postNotificationName:SCSocialRoomDidUpdateNotification object:room];
        }
        if (completion) completion(err);
    }];
}

- (void)roomAddSongToQueue:(SCSongModel *)song completion:(nullable void (^)(NSError * _Nullable))completion {
    if (!self.activeRoom) return;
    SCSocialTrack *tr = [SCSocialTrack fromSongModel:song];
    __weak typeof(self) weakSelf = self;
    [[SCSocialAPIClient sharedClient] addTrackToRoomQueue:self.activeRoom.roomId track:tr completion:^(SCSocialRoom *room, NSError *err) {
        if (room) {
            weakSelf.activeRoom = room;
            [[NSNotificationCenter defaultCenter] postNotificationName:SCSocialRoomDidUpdateNotification object:room];
        }
        if (completion) completion(err);
    }];
}

- (void)roomRemoveQueueItemId:(int64_t)itemId completion:(nullable void (^)(NSError * _Nullable))completion {
    if (!self.activeRoom) return;
    __weak typeof(self) weakSelf = self;
    [[SCSocialAPIClient sharedClient] removeQueueItem:itemId fromRoom:self.activeRoom.roomId completion:^(SCSocialRoom *room, NSError *err) {
        if (room) {
            weakSelf.activeRoom = room;
            [[NSNotificationCenter defaultCenter] postNotificationName:SCSocialRoomDidUpdateNotification object:room];
        }
        if (completion) completion(err);
    }];
}

- (void)roomUpdateControlMode:(NSString *)controlMode completion:(nullable void (^)(NSError * _Nullable))completion {
    if (!self.activeRoom) return;
    __weak typeof(self) weakSelf = self;
    [[SCSocialAPIClient sharedClient] updateRoomSettings:self.activeRoom.roomId controlMode:controlMode privacy:nil completion:^(SCSocialRoom *room, NSError *err) {
        if (room) {
            weakSelf.activeRoom = room;
            [[NSNotificationCenter defaultCenter] postNotificationName:SCSocialRoomDidUpdateNotification object:room];
        }
        if (completion) completion(err);
    }];
}

- (void)roomSendChatText:(NSString *)text completion:(nullable void (^)(NSError * _Nullable))completion {
    if (!self.activeRoom) return;
    [[SCSocialAPIClient sharedClient] sendRoomMessage:self.activeRoom.roomId clientMsgId:NSUUID.UUID.UUIDString body:text completion:^(__unused SCSocialMessage *msg, NSError *err) {
        if (completion) completion(err);
    }];
}

#pragma mark - Room Playback Sync Engine

- (NSTimeInterval)effectiveActiveRoomDurationSeconds {
    SCSocialRoom *room = self.activeRoom;
    if (!room || !room.currentTrack) return 0;
    NSTimeInterval metaDur = room.currentTrack.durationMs > 0 ? room.currentTrack.durationMs / 1000.0 : 0;
    SCMusicPlayerManager *player = [SCMusicPlayerManager sharedManager];
    BOOL sameSong = (room.currentTrack.songId.length > 0 && [player.currentSong.songId isEqualToString:room.currentTrack.songId]);
    if (sameSong) {
        if (player.currentSong.isTrial) {
            NSTimeInterval trialCap = player.currentSong.trialEndSeconds > 0 ? player.currentSong.trialEndSeconds : 30.0;
            if (player.duration > 0 && (metaDur <= 0 || player.duration < metaDur - 1.0)) {
                return player.duration;
            }
            return metaDur > 0 ? MIN(metaDur, trialCap) : trialCap;
        }
        if (player.duration > 0) {
            return player.duration;
        }
    }
    return metaDur;
}

- (NSTimeInterval)expectedActiveRoomPositionSeconds {
    SCSocialRoom *room = self.activeRoom;
    if (!room) return 0;
    NSTimeInterval posSec = room.positionMs / 1000.0;
    if (room.isPlaying && room.updatedAtMs > 0) {
        int64_t nowServerMs = [[SCRealtimeClient sharedClient] estimatedServerTimeMs];
        NSTimeInterval deltaSec = MAX(0, (nowServerMs - room.updatedAtMs) / 1000.0);
        posSec += deltaSec;
    }
    NSTimeInterval maxDur = [self effectiveActiveRoomDurationSeconds];
    if (maxDur > 0) {
        posSec = MIN(posSec, maxDur);
    }
    return MAX(0, posSec);
}

- (void)handleActiveRoomTrackDidReachEnd {
    SCSocialRoom *room = self.activeRoom;
    if (!room || !room.isPlaying) return;
    if (self.lastAutoEndedStateVersion == room.stateVersion) return;
    self.lastAutoEndedStateVersion = room.stateVersion;

    if (!self.canControlActiveRoom) return;
    if (room.queue.count > 0) {
        [self roomNextTrackWithCompletion:nil];
        return;
    }
    NSTimeInterval endSec = [self effectiveActiveRoomDurationSeconds];
    int64_t endMs = (int64_t)(MAX(0, endSec) * 1000.0);
    __weak typeof(self) weakSelf = self;
    [[SCSocialAPIClient sharedClient] sendRoomPlayback:room.roomId
                                                action:@"pause"
                                                 track:nil
                                            positionMs:endMs
                                       expectedVersion:room.stateVersion
                                            completion:^(SCSocialRoom *updated, __unused NSError *err) {
        if (updated && weakSelf.activeRoom.roomId == updated.roomId) {
            weakSelf.activeRoom = updated;
            [[NSNotificationCenter defaultCenter] postNotificationName:SCSocialRoomDidUpdateNotification object:updated];
        }
    }];
}

- (void)applyRemoteRoomPlayback:(SCSocialRoom *)room {
    SCSocialTrack *tr = room.currentTrack;
    if (!tr || tr.songId.length == 0) return;

    SCMusicPlayerManager *player = [SCMusicPlayerManager sharedManager];
    NSTimeInterval targetPos = [self expectedActiveRoomPositionSeconds];
    NSTimeInterval maxDur = [self effectiveActiveRoomDurationSeconds];

    self.isApplyingRemoteRoomState = YES;
    BOOL sameSong = [player.currentSong.songId isEqualToString:tr.songId];
    if (!sameSong) {
        self.pendingSeekSongId = tr.songId;
        self.pendingSeekSeconds = targetPos;
        [player playSong:[tr toSongModel]];
    } else if (room.isPlaying && maxDur > 0 && targetPos >= maxDur - 0.25) {
        if (player.isPlaying) {
            [player pause];
        }
        if (self.canControlActiveRoom) {
            [self handleActiveRoomTrackDidReachEnd];
        }
    } else {
        if (fabs(player.currentTime - targetPos) >= 0.8 && player.state != SCPlaybackStateLoading) {
            [player seekToTime:targetPos];
        }
        if (room.isPlaying && !player.isPlaying) {
            [player play];
        } else if (!room.isPlaying && player.isPlaying) {
            [player pause];
        }
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        self.isApplyingRemoteRoomState = NO;
    });
}

- (void)startDriftTimer {
    [self stopDriftTimer];
    __weak typeof(self) weakSelf = self;
    self.driftTimer = [NSTimer scheduledTimerWithTimeInterval:2.0 repeats:YES block:^(__unused NSTimer *t) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || !strongSelf.activeRoom || !strongSelf.activeRoom.isPlaying) return;
        SCSocialTrack *tr = strongSelf.activeRoom.currentTrack;
        SCMusicPlayerManager *player = [SCMusicPlayerManager sharedManager];
        if (!tr || ![player.currentSong.songId isEqualToString:tr.songId]) return;

        NSTimeInterval maxDur = [strongSelf effectiveActiveRoomDurationSeconds];
        NSTimeInterval expected = [strongSelf expectedActiveRoomPositionSeconds];
        if (maxDur > 0 && expected >= maxDur - 0.25) {
            if (strongSelf.canControlActiveRoom) {
                [strongSelf handleActiveRoomTrackDidReachEnd];
            }
            return;
        }
        if (player.state != SCPlaybackStatePlaying) return;

        if (fabs(player.currentTime - expected) >= 0.8) {
            strongSelf.isApplyingRemoteRoomState = YES;
            [player seekToTime:expected];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                strongSelf.isApplyingRemoteRoomState = NO;
            });
        }
    }];
}

- (void)stopDriftTimer {
    [self.driftTimer invalidate];
    self.driftTimer = nil;
}

#pragma mark - Realtime Events

- (void)handleAppWillEnterForeground {
    if (!self.cloudSessionActive) return;
    NSString *access = [SCSocialAPIClient sharedClient].accessToken;
    if (![SCRealtimeClient sharedClient].isConnected && access.length > 0) {
        [[SCRealtimeClient sharedClient] connectWithAccessToken:access];
    }
    [self refreshFriendsWithCompletion:nil];
    [self refreshConversationsWithCompletion:nil];
}

- (void)handleRealtimeStateChange {
    [self postStateUpdated];
    if ([SCRealtimeClient sharedClient].isConnected && self.cloudSessionActive) {
        [self refreshFriendsWithCompletion:nil];
        [self refreshConversationsWithCompletion:nil];
        if (self.activeRoom) {
            [[SCRealtimeClient sharedClient] sendEvent:@"room.subscribe" data:@{@"roomId": @(self.activeRoom.roomId)}];
            __weak typeof(self) weakSelf = self;
            [[SCSocialAPIClient sharedClient] fetchRoomWithId:self.activeRoom.roomId completion:^(SCSocialRoom *room, NSError *err) {
                BOOL stillMember = NO;
                if (room && !err && !room.isClosed) {
                    int64_t myUid = weakSelf.meProfile.userId;
                    if (myUid <= 0) {
                        stillMember = YES;
                    } else {
                        for (SCSocialRoomMember *m in room.members) {
                            if (m.userId == myUid) {
                                stillMember = YES;
                                break;
                            }
                        }
                    }
                }
                if (stillMember) {
                    weakSelf.activeRoom = room;
                    [weakSelf applyRemoteRoomPlayback:room];
                    [[NSNotificationCenter defaultCenter] postNotificationName:SCSocialRoomDidUpdateNotification object:room];
                } else {
                    // 断线期间可能因离线被自动移出房间或房间已关闭
                    [weakSelf stopDriftTimer];
                    weakSelf.activeRoom = nil;
                    weakSelf.activeRoomMessages = @[];
                    [[NSNotificationCenter defaultCenter] postNotificationName:SCSocialRoomDidUpdateNotification object:nil];
                    [weakSelf postStateUpdated];
                    [weakSelf refreshRoomsWithCompletion:nil];
                }
            }];
        }
    }
}

- (void)applyPresenceForUserId:(int64_t)uid isOnline:(BOOL)isOnline lastSeenMs:(int64_t)lastSeenMs {
    if (uid <= 0) return;
    NSArray<NSArray<SCSocialUser *> *> *userLists = @[self.friends, self.following, self.followers];
    for (NSArray<SCSocialUser *> *list in userLists) {
        for (SCSocialUser *u in list) {
            if (u.userId == uid) {
                u.isOnline = isOnline;
                if (lastSeenMs > 0) u.lastSeenMs = lastSeenMs;
            }
        }
    }
    for (SCSocialConversation *conv in self.conversations) {
        if (conv.peer.userId == uid) {
            conv.peer.isOnline = isOnline;
            if (lastSeenMs > 0) conv.peer.lastSeenMs = lastSeenMs;
        }
    }
    BOOL roomHit = NO;
    if (self.activeRoom) {
        for (SCSocialRoomMember *m in self.activeRoom.members) {
            if (m.userId == uid) {
                m.isOnline = isOnline;
                roomHit = YES;
            }
        }
    }
    if (roomHit) {
        [[NSNotificationCenter defaultCenter] postNotificationName:SCSocialRoomDidUpdateNotification object:self.activeRoom];
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:SCSocialPresenceDidChangeNotification
                                                        object:self
                                                      userInfo:@{@"userId": @(uid), @"isOnline": @(isOnline), @"lastSeenMs": @(lastSeenMs)}];
    [self postStateUpdated];
}

- (void)handleRealtimeEvent:(NSNotification *)note {
    NSString *event = note.userInfo[@"event"];
    NSDictionary *data = note.userInfo[@"data"];
    if (!event || ![data isKindOfClass:[NSDictionary class]]) return;

    if ([event isEqualToString:@"dm.message"]) {
        SCSocialMessage *msg = [SCSocialMessage fromDictionary:data];
        if (msg) {
            [[NSNotificationCenter defaultCenter] postNotificationName:SCSocialMessageDidReceiveNotification object:msg];
            [self refreshConversationsWithCompletion:nil];
        }
    } else if ([event isEqualToString:@"social.presence"]) {
        int64_t uid = [data[@"userId"] longLongValue];
        BOOL online = [data[@"isOnline"] boolValue];
        int64_t lastSeenMs = [data[@"lastSeenMs"] longLongValue];
        [self applyPresenceForUserId:uid isOnline:online lastSeenMs:lastSeenMs];
    } else if ([event isEqualToString:@"social.follow"]) {
        int64_t fromUid = [data[@"fromUserId"] longLongValue];
        if (fromUid > 0 && self.activeLocalUserId.length > 0) {
            NSNumber *num = @(fromUid);
            NSMutableDictionary *map = [self mutableSeenFollowerIdsMap];
            NSArray *rawSeen = [map[self.activeLocalUserId] isKindOfClass:[NSArray class]] ? map[self.activeLocalUserId] : nil;
            if (rawSeen) {
                NSMutableArray *updated = [rawSeen mutableCopy];
                [updated removeObject:num];
                map[self.activeLocalUserId] = updated;
                [[NSUserDefaults standardUserDefaults] setObject:map forKey:kSCSocialSeenFollowerIdsMapKey];
            }
            [self.pendingNewFollowerIds addObject:num];
            [self recomputeUnreadFollowers];
            [self postStateUpdated];
        }
        [self refreshFriendsWithCompletion:nil];
    } else if ([event isEqualToString:@"social.status"]) {
        [self refreshFriendsWithCompletion:nil];
    } else if ([event isEqualToString:@"room.state"]) {
        SCSocialRoom *room = [SCSocialRoom fromDictionary:data];
        if (room && self.activeRoom.roomId == room.roomId) {
            self.activeRoom = room;
            [[NSNotificationCenter defaultCenter] postNotificationName:SCSocialRoomDidUpdateNotification object:room];
        }
        [self refreshRoomsWithCompletion:nil];
    } else if ([event isEqualToString:@"room.playback"]) {
        SCSocialRoom *room = [SCSocialRoom fromDictionary:data];
        if (room && self.activeRoom.roomId == room.roomId) {
            self.activeRoom = room;
            [self applyRemoteRoomPlayback:room];
            [[NSNotificationCenter defaultCenter] postNotificationName:SCSocialRoomDidUpdateNotification object:room];
        }
    } else if ([event isEqualToString:@"room.chat"]) {
        SCSocialMessage *msg = [SCSocialMessage fromDictionary:data];
        if (msg && self.activeRoom.roomId == msg.roomId) {
            NSMutableArray *arr = [self.activeRoomMessages mutableCopy];
            BOOL exists = NO;
            for (SCSocialMessage *old in arr) {
                if (old.messageId == msg.messageId) { exists = YES; break; }
            }
            if (!exists) {
                [arr addObject:msg];
                self.activeRoomMessages = arr;
                [[NSNotificationCenter defaultCenter] postNotificationName:SCSocialRoomChatDidReceiveNotification object:msg];
            }
        }
    } else if ([event isEqualToString:@"room.list_updated"]) {
        [self refreshRoomsWithCompletion:nil];
    } else if ([event isEqualToString:@"room.closed"]) {
        int64_t closedID = [data[@"roomId"] longLongValue];
        if (self.activeRoom.roomId == closedID) {
            [self stopDriftTimer];
            self.activeRoom = nil;
            self.activeRoomMessages = @[];
            [SCToast showMessage:@"房间已关闭"];
            [[NSNotificationCenter defaultCenter] postNotificationName:SCSocialRoomDidUpdateNotification object:nil];
        }
        [self refreshRoomsWithCompletion:nil];
    }
}

- (void)postStateUpdated {
    [[NSNotificationCenter defaultCenter] postNotificationName:SCSocialStateDidUpdateNotification object:self];
}

@end
