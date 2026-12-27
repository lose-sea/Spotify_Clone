//
//  SCSocialManager.m
//  SpotifyClone
//

#import "SCSocialManager.h"
#import "SCUserManager.h"
#import "SCMusicPlayerManager.h"
#import "../Services/SCSocialAPIClient.h"
#import "../Services/SCRealtimeClient.h"
#import "../Utils/SCToast.h"

NSNotificationName const SCSocialStateDidUpdateNotification = @"SCSocialStateDidUpdateNotification";
NSNotificationName const SCSocialMessageDidReceiveNotification = @"SCSocialMessageDidReceiveNotification";
NSNotificationName const SCSocialRoomDidUpdateNotification = @"SCSocialRoomDidUpdateNotification";
NSNotificationName const SCSocialRoomChatDidReceiveNotification = @"SCSocialRoomChatDidReceiveNotification";

static NSString *const kSCSocialAccessTokenKey = @"com.spotifyclone.social.accessToken";
static NSString *const kSCSocialRefreshTokenKey = @"com.spotifyclone.social.refreshToken";
static NSString *const kSCSocialAccountTokensKey = @"com.spotifyclone.social.accountTokens";
static NSString *const kSCSocialIncognitoKey = @"com.spotifyclone.social.incognito";

@interface SCSocialManager ()
@property (nonatomic, assign, readwrite, getter=isCloudSessionActive) BOOL cloudSessionActive;
@property (nonatomic, strong, readwrite, nullable) SCSocialUser *meProfile;
@property (nonatomic, copy, readwrite) NSArray<SCSocialUser *> *friends;
@property (nonatomic, copy, readwrite) NSArray<SCSocialUser *> *following;
@property (nonatomic, copy, readwrite) NSArray<SCSocialUser *> *followers;
@property (nonatomic, copy, readwrite) NSArray<SCSocialUser *> *activityFeed;
@property (nonatomic, copy, readwrite) NSArray<SCSocialConversation *> *conversations;
@property (nonatomic, copy, readwrite) NSArray<SCSocialRoom *> *rooms;
@property (nonatomic, assign, readwrite) NSInteger totalUnreadCount;
@property (nonatomic, assign, readwrite) BOOL incognitoListening;

@property (nonatomic, strong, readwrite, nullable) SCSocialRoom *activeRoom;
@property (nonatomic, copy, readwrite) NSArray<SCSocialMessage *> *activeRoomMessages;

@property (nonatomic, assign) BOOL isApplyingRemoteRoomState;
@property (nonatomic, assign) NSTimeInterval pendingSeekSeconds;
@property (nonatomic, copy, nullable) NSString *pendingSeekSongId;
@property (nonatomic, assign) int64_t lastAutoEndedStateVersion;
@property (nonatomic, strong, nullable) NSTimer *driftTimer;
@property (nonatomic, strong, nullable) NSTimer *nowPlayingDebounceTimer;
@property (nonatomic, copy, nullable) NSString *activeLocalUserId;
@property (nonatomic, assign) NSUInteger sessionEpoch;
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
        _activityFeed = @[];
        _conversations = @[];
        _rooms = @[];
        _activeRoomMessages = @[];
        _lastAutoEndedStateVersion = -1;
        _incognitoListening = [[NSUserDefaults standardUserDefaults] boolForKey:kSCSocialIncognitoKey];

        __weak typeof(self) weakSelf = self;
        [SCSocialAPIClient sharedClient].onTokensUpdated = ^(NSString *accessToken, NSString *refreshToken) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            NSString *uid = strongSelf.activeLocalUserId ?: [SCUserManager sharedManager].currentUser.userId;
            [strongSelf saveTokens:accessToken refresh:refreshToken forLocalUserId:uid];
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
    }
    return self;
}

- (void)dealloc {
    [self.driftTimer invalidate];
    [self.nowPlayingDebounceTimer invalidate];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (BOOL)isRealtimeConnected {
    return [SCRealtimeClient sharedClient].isConnected;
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

- (nullable NSString *)resolvedLocalUserIdForAuthJSON:(NSDictionary *)authJSON {
    NSDictionary *uDict = [authJSON[@"user"] isKindOfClass:[NSDictionary class]] ? authJSON[@"user"] : nil;
    NSString *username = [uDict[@"username"] isKindOfClass:[NSString class]] ? uDict[@"username"] : nil;
    if (username.length > 0) {
        return [NSString stringWithFormat:@"u_%@", username.lowercaseString];
    }
    return [SCUserManager sharedManager].currentUser.userId;
}

- (void)saveTokens:(NSString *)access refresh:(NSString *)refresh forLocalUserId:(nullable NSString *)localUserId {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    if (localUserId.length > 0) {
        NSDictionary *existing = [ud dictionaryForKey:kSCSocialAccountTokensKey];
        NSMutableDictionary *map = [existing isKindOfClass:[NSDictionary class]] ? [existing mutableCopy] : [NSMutableDictionary dictionary];
        map[localUserId] = @{
            @"accessToken": access ?: @"",
            @"refreshToken": refresh ?: @""
        };
        [ud setObject:map forKey:kSCSocialAccountTokensKey];
    }
    [ud setObject:access forKey:kSCSocialAccessTokenKey];
    [ud setObject:refresh forKey:kSCSocialRefreshTokenKey];
    [SCSocialAPIClient sharedClient].accessToken = access;
    [SCSocialAPIClient sharedClient].refreshToken = refresh;
}

- (nullable NSDictionary<NSString *, NSString *> *)storedTokensForLocalUserId:(nullable NSString *)localUserId usedLegacy:(BOOL * _Nullable)usedLegacy {
    if (usedLegacy) *usedLegacy = NO;
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSDictionary *map = [ud dictionaryForKey:kSCSocialAccountTokensKey];
    if (localUserId.length > 0 && [map isKindOfClass:[NSDictionary class]]) {
        NSDictionary *entry = map[localUserId];
        if ([entry isKindOfClass:[NSDictionary class]]) {
            NSString *access = [entry[@"accessToken"] isKindOfClass:[NSString class]] ? entry[@"accessToken"] : @"";
            NSString *refresh = [entry[@"refreshToken"] isKindOfClass:[NSString class]] ? entry[@"refreshToken"] : @"";
            if (access.length > 0) {
                return @{@"accessToken": access, @"refreshToken": refresh};
            }
        }
        // 已启用按账号分桶存储时不再借用旧版全局 Key，避免串用其他账号的 Token
        return nil;
    }
    NSString *legacyAccess = [ud stringForKey:kSCSocialAccessTokenKey];
    if (legacyAccess.length > 0) {
        if (usedLegacy) *usedLegacy = YES;
        NSString *legacyRefresh = [ud stringForKey:kSCSocialRefreshTokenKey] ?: @"";
        return @{@"accessToken": legacyAccess, @"refreshToken": legacyRefresh};
    }
    return nil;
}

- (void)removeStoredTokensForLocalUserId:(nullable NSString *)localUserId {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    if (localUserId.length > 0) {
        NSDictionary *existing = [ud dictionaryForKey:kSCSocialAccountTokensKey];
        if ([existing isKindOfClass:[NSDictionary class]] && existing[localUserId]) {
            NSMutableDictionary *map = [existing mutableCopy];
            [map removeObjectForKey:localUserId];
            [ud setObject:map forKey:kSCSocialAccountTokensKey];
        }
    }
    [ud removeObjectForKey:kSCSocialAccessTokenKey];
    [ud removeObjectForKey:kSCSocialRefreshTokenKey];
    [SCSocialAPIClient sharedClient].accessToken = nil;
    [SCSocialAPIClient sharedClient].refreshToken = nil;
}

/// 重置当前进程内的实时连接与社交缓存（不撤销原账号服务端 Refresh Token，供切换账号与重新登录复用）
- (void)resetActiveSessionState {
    self.sessionEpoch += 1;
    [self stopDriftTimer];
    [self.nowPlayingDebounceTimer invalidate];
    self.nowPlayingDebounceTimer = nil;
    self.pendingSeekSongId = nil;
    self.lastAutoEndedStateVersion = -1;

    if (self.activeRoom) {
        [[SCRealtimeClient sharedClient] sendEvent:@"room.unsubscribe" data:@{@"roomId": @(self.activeRoom.roomId)}];
    }
    [[SCRealtimeClient sharedClient] disconnect];
    [SCSocialAPIClient sharedClient].accessToken = nil;
    [SCSocialAPIClient sharedClient].refreshToken = nil;

    self.cloudSessionActive = NO;
    self.meProfile = nil;
    self.friends = @[];
    self.following = @[];
    self.followers = @[];
    self.activityFeed = @[];
    self.conversations = @[];
    self.rooms = @[];
    self.activeRoom = nil;
    self.activeRoomMessages = @[];
    self.totalUnreadCount = 0;
}

- (void)adoptAuthResponse:(NSDictionary *)authJSON {
    NSString *access = authJSON[@"accessToken"];
    NSString *refresh = authJSON[@"refreshToken"];
    if (![access isKindOfClass:[NSString class]] || access.length == 0) return;

    [self resetActiveSessionState];
    NSString *localUserId = [self resolvedLocalUserIdForAuthJSON:authJSON];
    self.activeLocalUserId = localUserId;
    [self saveTokens:access refresh:(refresh ?: @"") forLocalUserId:localUserId];
    SCSocialUser *me = [SCSocialUser fromDictionary:authJSON[@"user"]];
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
    [self resetActiveSessionState];
    self.activeLocalUserId = user.userId;

    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    if (!user || user.isGuest || user.userId.length == 0) {
        [ud removeObjectForKey:kSCSocialAccessTokenKey];
        [ud removeObjectForKey:kSCSocialRefreshTokenKey];
        [self postStateUpdated];
        return;
    }

    BOOL usedLegacy = NO;
    NSDictionary<NSString *, NSString *> *tokens = [self storedTokensForLocalUserId:user.userId usedLegacy:&usedLegacy];
    NSString *access = tokens[@"accessToken"];
    NSString *refresh = tokens[@"refreshToken"] ?: @"";
    if (access.length == 0) {
        [ud removeObjectForKey:kSCSocialAccessTokenKey];
        [ud removeObjectForKey:kSCSocialRefreshTokenKey];
        [self postStateUpdated];
        return;
    }

    [SCSocialAPIClient sharedClient].accessToken = access;
    [SCSocialAPIClient sharedClient].refreshToken = refresh;
    NSUInteger epoch = self.sessionEpoch;
    NSString *targetUserId = user.userId;

    __weak typeof(self) weakSelf = self;
    [[SCSocialAPIClient sharedClient] fetchMeWithCompletion:^(SCSocialUser * _Nullable me, NSError * _Nullable error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || strongSelf.sessionEpoch != epoch) return;
        if (error || !me) {
            strongSelf.cloudSessionActive = NO;
            [strongSelf postStateUpdated];
            return;
        }
        // 兼容旧版单 Key 迁移时校验云端用户名归属，防止将其他账号的旧 Token 绑定到当前用户
        if (usedLegacy && me.username.length > 0) {
            NSString *cloudLocalId = [NSString stringWithFormat:@"u_%@", me.username.lowercaseString];
            if (![cloudLocalId isEqualToString:targetUserId]) {
                [SCSocialAPIClient sharedClient].accessToken = nil;
                [SCSocialAPIClient sharedClient].refreshToken = nil;
                strongSelf.cloudSessionActive = NO;
                [strongSelf postStateUpdated];
                return;
            }
        }
        NSString *latestAccess = [SCSocialAPIClient sharedClient].accessToken ?: access;
        NSString *latestRefresh = [SCSocialAPIClient sharedClient].refreshToken ?: refresh;
        [strongSelf saveTokens:latestAccess refresh:latestRefresh forLocalUserId:targetUserId];
        strongSelf.meProfile = me;
        strongSelf.cloudSessionActive = YES;
        [[SCRealtimeClient sharedClient] connectWithAccessToken:latestAccess];
        [strongSelf refreshAllDataWithCompletion:nil];
        [strongSelf postStateUpdated];
    }];
}

- (void)reconnectCloudSessionWithCompletion:(nullable void (^)(BOOL ok))completion {
    NSString *localUserId = self.activeLocalUserId ?: [SCUserManager sharedManager].currentUser.userId;
    NSDictionary<NSString *, NSString *> *tokens = [self storedTokensForLocalUserId:localUserId usedLegacy:NULL];
    NSString *access = tokens[@"accessToken"];
    NSString *refresh = tokens[@"refreshToken"] ?: @"";
    if (access.length == 0) {
        if (completion) completion(NO);
        return;
    }
    [SCSocialAPIClient sharedClient].accessToken = access;
    [SCSocialAPIClient sharedClient].refreshToken = refresh;
    NSUInteger epoch = self.sessionEpoch;
    __weak typeof(self) weakSelf = self;
    [[SCSocialAPIClient sharedClient] fetchMeWithCompletion:^(SCSocialUser * _Nullable me, NSError * _Nullable error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || strongSelf.sessionEpoch != epoch) {
            if (completion) completion(NO);
            return;
        }
        if (error || !me) {
            strongSelf.cloudSessionActive = NO;
            [strongSelf postStateUpdated];
            if (completion) completion(NO);
            return;
        }
        strongSelf.meProfile = me;
        strongSelf.cloudSessionActive = YES;
        [[SCRealtimeClient sharedClient] connectWithAccessToken:[SCSocialAPIClient sharedClient].accessToken ?: access];
        [strongSelf refreshAllDataWithCompletion:^{
            if (completion) completion(YES);
        }];
    }];
}

- (void)logoutCloudSession {
    NSString *uid = self.activeLocalUserId ?: [SCUserManager sharedManager].currentUser.userId;
    NSString *rt = [SCSocialAPIClient sharedClient].refreshToken;
    if (rt.length == 0 && uid.length > 0) {
        rt = [self storedTokensForLocalUserId:uid usedLegacy:NULL][@"refreshToken"];
    }
    if (self.activeRoom) {
        [[SCSocialAPIClient sharedClient] leaveRoomWithId:self.activeRoom.roomId completion:nil];
    }
    if (rt.length > 0) {
        [[SCSocialAPIClient sharedClient] logoutWithRefreshToken:rt completion:nil];
    }
    [self resetActiveSessionState];
    [self removeStoredTokensForLocalUserId:uid];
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
    [self refreshFriendsAndActivityWithCompletion:^{ dispatch_group_leave(g); }];
    dispatch_group_enter(g);
    [self refreshConversationsWithCompletion:^{ dispatch_group_leave(g); }];
    dispatch_group_enter(g);
    [self refreshRoomsWithCompletion:^{ dispatch_group_leave(g); }];

    dispatch_group_notify(g, dispatch_get_main_queue(), ^{
        [self postStateUpdated];
        if (completion) completion();
    });
}

- (void)refreshFriendsAndActivityWithCompletion:(nullable dispatch_block_t)completion {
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
    dispatch_group_enter(g);
    [api fetchActivityWithCompletion:^(NSArray<SCSocialUser *> *users, __unused NSError *e) {
        if (users) self.activityFeed = users;
        dispatch_group_leave(g);
    }];

    dispatch_group_notify(g, dispatch_get_main_queue(), ^{
        [self postStateUpdated];
        if (completion) completion();
    });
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

#pragma mark - Status & Privacy

- (void)setIncognitoListening:(BOOL)incognito {
    _incognitoListening = incognito;
    [[NSUserDefaults standardUserDefaults] setBool:incognito forKey:kSCSocialIncognitoKey];
    [self scheduleNowPlayingReport];
    [self postStateUpdated];
}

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

#pragma mark - Now Playing Reporting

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

    if (!self.cloudSessionActive || self.isApplyingRemoteRoomState) return;
    [self scheduleNowPlayingReport];
}

- (void)scheduleNowPlayingReport {
    [self.nowPlayingDebounceTimer invalidate];
    __weak typeof(self) weakSelf = self;
    self.nowPlayingDebounceTimer = [NSTimer scheduledTimerWithTimeInterval:0.8 repeats:NO block:^(__unused NSTimer *t) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || !strongSelf.cloudSessionActive) return;
        SCMusicPlayerManager *player = [SCMusicPlayerManager sharedManager];
        SCSocialTrack *tr = player.currentSong ? [SCSocialTrack fromSongModel:player.currentSong] : nil;
        [[SCSocialAPIClient sharedClient] reportNowPlayingTrack:tr
                                                      isPlaying:player.isPlaying
                                                     positionMs:(int64_t)(player.currentTime * 1000.0)
                                                      incognito:strongSelf.incognitoListening
                                                     completion:nil];
    }];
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

- (void)handleRealtimeStateChange {
    [self postStateUpdated];
    if ([SCRealtimeClient sharedClient].isConnected && self.activeRoom) {
        [[SCRealtimeClient sharedClient] sendEvent:@"room.subscribe" data:@{@"roomId": @(self.activeRoom.roomId)}];
        __weak typeof(self) weakSelf = self;
        [[SCSocialAPIClient sharedClient] fetchRoomWithId:self.activeRoom.roomId completion:^(SCSocialRoom *room, NSError *err) {
            if (room && !err) {
                weakSelf.activeRoom = room;
                [weakSelf applyRemoteRoomPlayback:room];
                [[NSNotificationCenter defaultCenter] postNotificationName:SCSocialRoomDidUpdateNotification object:room];
            }
        }];
    }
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
    } else if ([event isEqualToString:@"social.now_playing"] || [event isEqualToString:@"social.status"] || [event isEqualToString:@"social.follow"]) {
        [self refreshFriendsAndActivityWithCompletion:nil];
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
