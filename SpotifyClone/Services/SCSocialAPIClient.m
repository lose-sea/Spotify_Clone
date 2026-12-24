//
//  SCSocialAPIClient.m
//  SpotifyClone
//

#import "SCSocialAPIClient.h"

NSErrorDomain const SCSocialAPIErrorDomain = @"com.spotifyclone.social.api";
NSString *const SCSocialDefaultBaseURL = @"http://localhost:8080";
static NSString *const kSCSocialBaseURLDefaultsKey = @"com.spotifyclone.social.baseURL";

@interface SCSocialAPIClient ()
@property (nonatomic, strong) NSURLSession *session;
@end

@implementation SCSocialAPIClient

+ (instancetype)sharedClient {
    static SCSocialAPIClient *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[SCSocialAPIClient alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration defaultSessionConfiguration];
        cfg.timeoutIntervalForRequest = 8.0;
        cfg.timeoutIntervalForResource = 12.0;
        _session = [NSURLSession sessionWithConfiguration:cfg];
    }
    return self;
}

+ (NSString *)baseURLString {
    NSString *saved = [[NSUserDefaults standardUserDefaults] stringForKey:kSCSocialBaseURLDefaultsKey];
    saved = [saved stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (saved.length > 0) {
        while ([saved hasSuffix:@"/"]) saved = [saved substringToIndex:saved.length - 1];
        return saved;
    }
    return SCSocialDefaultBaseURL;
}

+ (void)setBaseURLString:(NSString *)baseURLString {
    NSString *trimmed = [baseURLString stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    while ([trimmed hasSuffix:@"/"]) trimmed = [trimmed substringToIndex:trimmed.length - 1];
    if (trimmed.length == 0) {
        [[NSUserDefaults standardUserDefaults] removeObjectForKey:kSCSocialBaseURLDefaultsKey];
    } else {
        [[NSUserDefaults standardUserDefaults] setObject:trimmed forKey:kSCSocialBaseURLDefaultsKey];
    }
}

#pragma mark - Core Request Engine

- (void)requestMethod:(NSString *)method
                 path:(NSString *)path
                 body:(nullable NSDictionary *)body
                 auth:(BOOL)requiresAuth
           allowRetry:(BOOL)allowRetry
           completion:(void (^)(NSDictionary * _Nullable json, NSError * _Nullable error))completion {
    NSString *urlStr = [NSString stringWithFormat:@"%@%@", [SCSocialAPIClient baseURLString], path];
    NSURL *url = [NSURL URLWithString:urlStr];
    if (!url) {
        NSError *err = [NSError errorWithDomain:SCSocialAPIErrorDomain code:-1 userInfo:@{NSLocalizedDescriptionKey: @"无效的社交服务地址"}];
        if (completion) dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, err); });
        return;
    }

    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.HTTPMethod = method;
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    if (requiresAuth && self.accessToken.length > 0) {
        [req setValue:[NSString stringWithFormat:@"Bearer %@", self.accessToken] forHTTPHeaderField:@"Authorization"];
    }
    if (body) {
        req.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:nil];
    }

    __weak typeof(self) weakSelf = self;
    NSURLSessionDataTask *task = [self.session dataTaskWithRequest:req completionHandler:^(NSData * _Nullable data, NSURLResponse * _Nullable response, NSError * _Nullable error) {
        if (error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(nil, error);
            });
            return;
        }
        NSHTTPURLResponse *httpResp = (NSHTTPURLResponse *)response;
        NSInteger status = httpResp.statusCode;

        NSDictionary *json = nil;
        if (data.length > 0) {
            id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            if ([obj isKindOfClass:[NSDictionary class]]) json = obj;
        }

        if (status == 401 && requiresAuth && allowRetry && weakSelf.refreshToken.length > 0) {
            [weakSelf attemptRefreshWithCompletion:^(BOOL ok) {
                if (ok) {
                    [weakSelf requestMethod:method path:path body:body auth:YES allowRetry:NO completion:completion];
                } else {
                    NSError *authErr = [NSError errorWithDomain:SCSocialAPIErrorDomain code:401 userInfo:@{NSLocalizedDescriptionKey: @"登录状态已过期，请重新登录"}];
                    dispatch_async(dispatch_get_main_queue(), ^{ if (completion) completion(nil, authErr); });
                }
            }];
            return;
        }

        if (status < 200 || status >= 300) {
            NSString *msg = [json[@"error"] isKindOfClass:[NSString class]] ? json[@"error"] : [NSString stringWithFormat:@"请求失败 (%ld)", (long)status];
            NSError *apiErr = [NSError errorWithDomain:SCSocialAPIErrorDomain code:status userInfo:@{NSLocalizedDescriptionKey: msg}];
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(nil, apiErr);
            });
            return;
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(json ?: @{}, nil);
        });
    }];
    [task resume];
}

- (void)attemptRefreshWithCompletion:(void (^)(BOOL ok))completion {
    NSString *rt = self.refreshToken ?: @"";
    if (rt.length == 0) { completion(NO); return; }
    __weak typeof(self) weakSelf = self;
    [self requestMethod:@"POST" path:@"/api/v1/auth/refresh" body:@{@"refreshToken": rt} auth:NO allowRetry:NO completion:^(NSDictionary * _Nullable json, NSError * _Nullable error) {
        if (error || !json[@"accessToken"]) {
            completion(NO);
            return;
        }
        NSString *newAccess = json[@"accessToken"];
        NSString *newRefresh = json[@"refreshToken"] ?: rt;
        weakSelf.accessToken = newAccess;
        weakSelf.refreshToken = newRefresh;
        if (weakSelf.onTokensUpdated) weakSelf.onTokensUpdated(newAccess, newRefresh);
        completion(YES);
    }];
}

#pragma mark - Auth

- (void)registerWithUsername:(NSString *)username
                    password:(NSString *)password
                       email:(nullable NSString *)email
                    nickname:(nullable NSString *)nickname
                  completion:(void (^)(NSDictionary * _Nullable, NSError * _Nullable))completion {
    NSMutableDictionary *body = [@{@"username": username ?: @"", @"password": password ?: @""} mutableCopy];
    if (email.length > 0) body[@"email"] = email;
    if (nickname.length > 0) body[@"nickname"] = nickname;
    [self requestMethod:@"POST" path:@"/api/v1/auth/register" body:body auth:NO allowRetry:NO completion:completion];
}

- (void)loginWithAccount:(NSString *)account
                password:(NSString *)password
              completion:(void (^)(NSDictionary * _Nullable, NSError * _Nullable))completion {
    [self requestMethod:@"POST" path:@"/api/v1/auth/login" body:@{@"account": account ?: @"", @"password": password ?: @""} auth:NO allowRetry:NO completion:completion];
}

- (void)demoLoginWithCompletion:(void (^)(NSDictionary * _Nullable, NSError * _Nullable))completion {
    [self requestMethod:@"POST" path:@"/api/v1/auth/demo" body:@{} auth:NO allowRetry:NO completion:completion];
}

- (void)logoutWithRefreshToken:(nullable NSString *)refreshToken completion:(nullable dispatch_block_t)completion {
    NSDictionary *body = refreshToken.length > 0 ? @{@"refreshToken": refreshToken} : @{};
    [self requestMethod:@"POST" path:@"/api/v1/auth/logout" body:body auth:NO allowRetry:NO completion:^(__unused NSDictionary *json, __unused NSError *error) {
        if (completion) completion();
    }];
}

#pragma mark - Users & Social

- (NSArray<SCSocialUser *> *)parseUsers:(id)raw {
    NSMutableArray<SCSocialUser *> *out = [NSMutableArray array];
    if ([raw isKindOfClass:[NSArray class]]) {
        for (NSDictionary *d in raw) {
            SCSocialUser *u = [SCSocialUser fromDictionary:d];
            if (u) [out addObject:u];
        }
    }
    return out;
}

- (void)fetchMeWithCompletion:(void (^)(SCSocialUser * _Nullable, NSError * _Nullable))completion {
    [self requestMethod:@"GET" path:@"/api/v1/users/me" body:nil auth:YES allowRetry:YES completion:^(NSDictionary *json, NSError *error) {
        if (completion) completion(error ? nil : [SCSocialUser fromDictionary:json], error);
    }];
}

- (void)searchUsersWithQuery:(NSString *)query completion:(void (^)(NSArray<SCSocialUser *> * _Nullable, NSError * _Nullable))completion {
    NSString *encoded = [query stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]] ?: @"";
    NSString *path = [NSString stringWithFormat:@"/api/v1/users/search?q=%@", encoded];
    __weak typeof(self) weakSelf = self;
    [self requestMethod:@"GET" path:path body:nil auth:YES allowRetry:YES completion:^(NSDictionary *json, NSError *error) {
        if (completion) completion(error ? nil : [weakSelf parseUsers:json[@"users"]], error);
    }];
}

- (void)followUserId:(int64_t)userId completion:(void (^)(BOOL, BOOL, NSString * _Nullable, NSError * _Nullable))completion {
    NSString *path = [NSString stringWithFormat:@"/api/v1/social/follow/%lld", userId];
    [self requestMethod:@"POST" path:path body:@{} auth:YES allowRetry:YES completion:^(NSDictionary *json, NSError *error) {
        if (error) {
            if (completion) completion(NO, NO, nil, error);
            return;
        }
        BOOL following = [json[@"isFollowing"] boolValue];
        BOOL isFriend = [json[@"isFriend"] boolValue];
        NSString *msg = [json[@"message"] isKindOfClass:[NSString class]] ? json[@"message"] : nil;
        if (completion) completion(following, isFriend, msg, nil);
    }];
}

- (void)unfollowUserId:(int64_t)userId completion:(void (^)(BOOL, NSError * _Nullable))completion {
    NSString *path = [NSString stringWithFormat:@"/api/v1/social/follow/%lld", userId];
    [self requestMethod:@"DELETE" path:path body:nil auth:YES allowRetry:YES completion:^(__unused NSDictionary *json, NSError *error) {
        if (completion) completion(error == nil, error);
    }];
}

- (void)fetchFriendsWithCompletion:(void (^)(NSArray<SCSocialUser *> * _Nullable, NSError * _Nullable))completion {
    __weak typeof(self) weakSelf = self;
    [self requestMethod:@"GET" path:@"/api/v1/social/friends" body:nil auth:YES allowRetry:YES completion:^(NSDictionary *json, NSError *error) {
        if (completion) completion(error ? nil : [weakSelf parseUsers:json[@"users"]], error);
    }];
}

- (void)fetchFollowingWithCompletion:(void (^)(NSArray<SCSocialUser *> * _Nullable, NSError * _Nullable))completion {
    __weak typeof(self) weakSelf = self;
    [self requestMethod:@"GET" path:@"/api/v1/social/following" body:nil auth:YES allowRetry:YES completion:^(NSDictionary *json, NSError *error) {
        if (completion) completion(error ? nil : [weakSelf parseUsers:json[@"users"]], error);
    }];
}

- (void)fetchFollowersWithCompletion:(void (^)(NSArray<SCSocialUser *> * _Nullable, NSError * _Nullable))completion {
    __weak typeof(self) weakSelf = self;
    [self requestMethod:@"GET" path:@"/api/v1/social/followers" body:nil auth:YES allowRetry:YES completion:^(NSDictionary *json, NSError *error) {
        if (completion) completion(error ? nil : [weakSelf parseUsers:json[@"users"]], error);
    }];
}

- (void)fetchActivityWithCompletion:(void (^)(NSArray<SCSocialUser *> * _Nullable, NSError * _Nullable))completion {
    __weak typeof(self) weakSelf = self;
    [self requestMethod:@"GET" path:@"/api/v1/social/activity" body:nil auth:YES allowRetry:YES completion:^(NSDictionary *json, NSError *error) {
        if (completion) completion(error ? nil : [weakSelf parseUsers:json[@"users"]], error);
    }];
}

- (void)blockUserId:(int64_t)userId completion:(void (^)(BOOL, NSError * _Nullable))completion {
    NSString *path = [NSString stringWithFormat:@"/api/v1/social/block/%lld", userId];
    [self requestMethod:@"POST" path:path body:@{} auth:YES allowRetry:YES completion:^(__unused NSDictionary *json, NSError *error) {
        if (completion) completion(error == nil, error);
    }];
}

#pragma mark - Status & Now Playing

- (void)updateStatusEmoji:(NSString *)emoji text:(NSString *)text isBusy:(BOOL)isBusy completion:(void (^)(SCSocialStatus * _Nullable, NSError * _Nullable))completion {
    NSDictionary *body = @{@"emoji": emoji ?: @"", @"text": text ?: @"", @"isBusy": @(isBusy)};
    [self requestMethod:@"PUT" path:@"/api/v1/status" body:body auth:YES allowRetry:YES completion:^(NSDictionary *json, NSError *error) {
        if (completion) completion(error ? nil : [SCSocialStatus fromDictionary:json], error);
    }];
}

- (void)clearStatusWithCompletion:(void (^)(BOOL, NSError * _Nullable))completion {
    [self requestMethod:@"DELETE" path:@"/api/v1/status" body:nil auth:YES allowRetry:YES completion:^(__unused NSDictionary *json, NSError *error) {
        if (completion) completion(error == nil, error);
    }];
}

- (void)reportNowPlayingTrack:(nullable SCSocialTrack *)track isPlaying:(BOOL)isPlaying positionMs:(int64_t)positionMs incognito:(BOOL)incognito completion:(nullable void (^)(NSError * _Nullable))completion {
    NSMutableDictionary *body = [@{
        @"isPlaying": @(isPlaying),
        @"positionMs": @(positionMs),
        @"visibility": @"friends",
        @"incognito": @(incognito)
    } mutableCopy];
    if (track) body[@"track"] = [track toDictionary];
    [self requestMethod:@"PUT" path:@"/api/v1/now-playing" body:body auth:YES allowRetry:YES completion:^(__unused NSDictionary *json, NSError *error) {
        if (completion) completion(error);
    }];
}

#pragma mark - Direct Messages

- (void)fetchConversationsWithCompletion:(void (^)(NSArray<SCSocialConversation *> * _Nullable, NSInteger, NSError * _Nullable))completion {
    [self requestMethod:@"GET" path:@"/api/v1/dm/conversations" body:nil auth:YES allowRetry:YES completion:^(NSDictionary *json, NSError *error) {
        if (error) {
            if (completion) completion(nil, 0, error);
            return;
        }
        NSMutableArray<SCSocialConversation *> *list = [NSMutableArray array];
        for (NSDictionary *d in json[@"conversations"]) {
            SCSocialConversation *c = [SCSocialConversation fromDictionary:d];
            if (c) [list addObject:c];
        }
        NSInteger totalUnread = [json[@"totalUnread"] integerValue];
        if (completion) completion(list, totalUnread, nil);
    }];
}

- (void)openConversationWithPeerId:(int64_t)peerId completion:(void (^)(SCSocialConversation * _Nullable, NSError * _Nullable))completion {
    [self requestMethod:@"POST" path:@"/api/v1/dm/conversations" body:@{@"peerId": @(peerId)} auth:YES allowRetry:YES completion:^(NSDictionary *json, NSError *error) {
        if (completion) completion(error ? nil : [SCSocialConversation fromDictionary:json], error);
    }];
}

- (void)fetchMessagesForConversationId:(int64_t)conversationId completion:(void (^)(NSArray<SCSocialMessage *> * _Nullable, NSError * _Nullable))completion {
    NSString *path = [NSString stringWithFormat:@"/api/v1/dm/conversations/%lld/messages", conversationId];
    [self requestMethod:@"GET" path:path body:nil auth:YES allowRetry:YES completion:^(NSDictionary *json, NSError *error) {
        if (error) { if (completion) completion(nil, error); return; }
        NSMutableArray<SCSocialMessage *> *list = [NSMutableArray array];
        for (NSDictionary *d in json[@"messages"]) {
            SCSocialMessage *m = [SCSocialMessage fromDictionary:d];
            if (m) [list addObject:m];
        }
        if (completion) completion(list, nil);
    }];
}

- (void)sendMessageToConversationId:(int64_t)conversationId
                        clientMsgId:(NSString *)clientMsgId
                               type:(NSString *)type
                               body:(NSString *)body
                            payload:(nullable NSDictionary *)payload
                         completion:(void (^)(SCSocialMessage * _Nullable, NSError * _Nullable))completion {
    NSString *path = [NSString stringWithFormat:@"/api/v1/dm/conversations/%lld/messages", conversationId];
    NSMutableDictionary *dict = [@{
        @"clientMsgId": clientMsgId ?: NSUUID.UUID.UUIDString,
        @"type": type ?: @"text",
        @"body": body ?: @""
    } mutableCopy];
    if (payload) dict[@"payload"] = payload;
    [self requestMethod:@"POST" path:path body:dict auth:YES allowRetry:YES completion:^(NSDictionary *json, NSError *error) {
        if (completion) completion(error ? nil : [SCSocialMessage fromDictionary:json], error);
    }];
}

- (void)markConversationRead:(int64_t)conversationId lastReadMessageId:(int64_t)lastReadMessageId completion:(nullable void (^)(NSError * _Nullable))completion {
    NSString *path = [NSString stringWithFormat:@"/api/v1/dm/conversations/%lld/read", conversationId];
    [self requestMethod:@"POST" path:path body:@{@"lastReadMessageId": @(lastReadMessageId)} auth:YES allowRetry:YES completion:^(__unused NSDictionary *json, NSError *error) {
        if (completion) completion(error);
    }];
}

#pragma mark - Listen Together Rooms

- (void)fetchRoomsWithCompletion:(void (^)(NSArray<SCSocialRoom *> * _Nullable, NSError * _Nullable))completion {
    [self requestMethod:@"GET" path:@"/api/v1/rooms" body:nil auth:YES allowRetry:YES completion:^(NSDictionary *json, NSError *error) {
        if (error) { if (completion) completion(nil, error); return; }
        NSMutableArray<SCSocialRoom *> *list = [NSMutableArray array];
        for (NSDictionary *d in json[@"rooms"]) {
            SCSocialRoom *r = [SCSocialRoom fromDictionary:d];
            if (r) [list addObject:r];
        }
        if (completion) completion(list, nil);
    }];
}

- (void)fetchRoomWithId:(int64_t)roomId completion:(void (^)(SCSocialRoom * _Nullable, NSError * _Nullable))completion {
    NSString *path = [NSString stringWithFormat:@"/api/v1/rooms/%lld", roomId];
    [self requestMethod:@"GET" path:path body:nil auth:YES allowRetry:YES completion:^(NSDictionary *json, NSError *error) {
        if (completion) completion(error ? nil : [SCSocialRoom fromDictionary:json], error);
    }];
}

- (void)createRoomWithName:(NSString *)name privacy:(NSString *)privacy controlMode:(NSString *)controlMode initialTrack:(nullable SCSocialTrack *)initialTrack completion:(void (^)(SCSocialRoom * _Nullable, NSError * _Nullable))completion {
    NSMutableDictionary *body = [@{
        @"name": name ?: @"一起听音乐房",
        @"privacy": privacy ?: @"public",
        @"controlMode": controlMode ?: @"everyone"
    } mutableCopy];
    if (initialTrack) body[@"initialTrack"] = [initialTrack toDictionary];
    [self requestMethod:@"POST" path:@"/api/v1/rooms" body:body auth:YES allowRetry:YES completion:^(NSDictionary *json, NSError *error) {
        if (completion) completion(error ? nil : [SCSocialRoom fromDictionary:json], error);
    }];
}

- (void)joinRoomWithId:(int64_t)roomId inviteCode:(nullable NSString *)inviteCode completion:(void (^)(SCSocialRoom * _Nullable, NSError * _Nullable))completion {
    NSMutableDictionary *body = [NSMutableDictionary dictionary];
    if (roomId > 0) body[@"roomId"] = @(roomId);
    if (inviteCode.length > 0) body[@"inviteCode"] = inviteCode;
    [self requestMethod:@"POST" path:@"/api/v1/rooms/join" body:body auth:YES allowRetry:YES completion:^(NSDictionary *json, NSError *error) {
        if (completion) completion(error ? nil : [SCSocialRoom fromDictionary:json], error);
    }];
}

- (void)leaveRoomWithId:(int64_t)roomId completion:(nullable void (^)(BOOL, NSError * _Nullable))completion {
    NSString *path = [NSString stringWithFormat:@"/api/v1/rooms/%lld/leave", roomId];
    [self requestMethod:@"POST" path:path body:@{} auth:YES allowRetry:YES completion:^(NSDictionary *json, NSError *error) {
        if (completion) completion([json[@"closed"] boolValue], error);
    }];
}

- (void)sendRoomPlayback:(int64_t)roomId action:(NSString *)action track:(nullable SCSocialTrack *)track positionMs:(int64_t)positionMs expectedVersion:(int64_t)expectedVersion completion:(void (^)(SCSocialRoom * _Nullable, NSError * _Nullable))completion {
    NSString *path = [NSString stringWithFormat:@"/api/v1/rooms/%lld/playback", roomId];
    NSMutableDictionary *body = [@{
        @"action": action ?: @"play",
        @"positionMs": @(positionMs),
        @"expectedVersion": @(expectedVersion)
    } mutableCopy];
    if (track) body[@"track"] = [track toDictionary];
    [self requestMethod:@"POST" path:path body:body auth:YES allowRetry:YES completion:^(NSDictionary *json, NSError *error) {
        if (completion) completion(error ? nil : [SCSocialRoom fromDictionary:json], error);
    }];
}

- (void)updateRoomSettings:(int64_t)roomId controlMode:(nullable NSString *)controlMode privacy:(nullable NSString *)privacy completion:(void (^)(SCSocialRoom * _Nullable, NSError * _Nullable))completion {
    NSString *path = [NSString stringWithFormat:@"/api/v1/rooms/%lld/settings", roomId];
    NSMutableDictionary *body = [NSMutableDictionary dictionary];
    if (controlMode.length > 0) body[@"controlMode"] = controlMode;
    if (privacy.length > 0) body[@"privacy"] = privacy;
    [self requestMethod:@"PATCH" path:path body:body auth:YES allowRetry:YES completion:^(NSDictionary *json, NSError *error) {
        if (completion) completion(error ? nil : [SCSocialRoom fromDictionary:json], error);
    }];
}

- (void)addTrackToRoomQueue:(int64_t)roomId track:(SCSocialTrack *)track completion:(void (^)(SCSocialRoom * _Nullable, NSError * _Nullable))completion {
    NSString *path = [NSString stringWithFormat:@"/api/v1/rooms/%lld/queue", roomId];
    [self requestMethod:@"POST" path:path body:@{@"track": [track toDictionary]} auth:YES allowRetry:YES completion:^(NSDictionary *json, NSError *error) {
        if (completion) completion(error ? nil : [SCSocialRoom fromDictionary:json[@"room"]], error);
    }];
}

- (void)removeQueueItem:(int64_t)itemId fromRoom:(int64_t)roomId completion:(void (^)(SCSocialRoom * _Nullable, NSError * _Nullable))completion {
    NSString *path = [NSString stringWithFormat:@"/api/v1/rooms/%lld/queue/%lld", roomId, itemId];
    [self requestMethod:@"DELETE" path:path body:nil auth:YES allowRetry:YES completion:^(NSDictionary *json, NSError *error) {
        if (completion) completion(error ? nil : [SCSocialRoom fromDictionary:json[@"room"]], error);
    }];
}

- (void)fetchRoomMessages:(int64_t)roomId completion:(void (^)(NSArray<SCSocialMessage *> * _Nullable, NSError * _Nullable))completion {
    NSString *path = [NSString stringWithFormat:@"/api/v1/rooms/%lld/messages", roomId];
    [self requestMethod:@"GET" path:path body:nil auth:YES allowRetry:YES completion:^(NSDictionary *json, NSError *error) {
        if (error) { if (completion) completion(nil, error); return; }
        NSMutableArray<SCSocialMessage *> *list = [NSMutableArray array];
        for (NSDictionary *d in json[@"messages"]) {
            SCSocialMessage *m = [SCSocialMessage fromDictionary:d];
            if (m) [list addObject:m];
        }
        if (completion) completion(list, nil);
    }];
}

- (void)sendRoomMessage:(int64_t)roomId clientMsgId:(NSString *)clientMsgId body:(NSString *)body completion:(void (^)(SCSocialMessage * _Nullable, NSError * _Nullable))completion {
    NSString *path = [NSString stringWithFormat:@"/api/v1/rooms/%lld/messages", roomId];
    NSDictionary *dict = @{
        @"clientMsgId": clientMsgId ?: NSUUID.UUID.UUIDString,
        @"type": @"text",
        @"body": body ?: @""
    };
    [self requestMethod:@"POST" path:path body:dict auth:YES allowRetry:YES completion:^(NSDictionary *json, NSError *error) {
        if (completion) completion(error ? nil : [SCSocialMessage fromDictionary:json], error);
    }];
}

@end
