//
//  SCSocialModels.m
//  SpotifyClone
//

#import "SCSocialModels.h"

static NSString *SCString(id val) {
    if ([val isKindOfClass:[NSString class]]) return val;
    if ([val isKindOfClass:[NSNumber class]]) return [(NSNumber *)val stringValue];
    return @"";
}

static int64_t SCInt64(id val) {
    if ([val isKindOfClass:[NSNumber class]]) return [(NSNumber *)val longLongValue];
    if ([val isKindOfClass:[NSString class]]) return [(NSString *)val longLongValue];
    return 0;
}

static BOOL SCBool(id val) {
    if ([val isKindOfClass:[NSNumber class]]) return [(NSNumber *)val boolValue];
    if ([val isKindOfClass:[NSString class]]) return [(NSString *)val boolValue];
    return NO;
}

static NSDictionary *SCDict(id val) {
    return [val isKindOfClass:[NSDictionary class]] ? val : nil;
}

static NSArray *SCArray(id val) {
    return [val isKindOfClass:[NSArray class]] ? val : nil;
}

@implementation SCSocialTrack

+ (nullable instancetype)fromDictionary:(nullable NSDictionary *)dict {
    dict = SCDict(dict);
    if (!dict) return nil;
    NSString *sid = SCString(dict[@"songId"]);
    if (sid.length == 0) return nil;
    SCSocialTrack *t = [[SCSocialTrack alloc] init];
    t.songId = sid;
    t.name = SCString(dict[@"name"]);
    t.artistId = SCString(dict[@"artistId"]);
    t.artistName = SCString(dict[@"artistName"]);
    t.albumId = SCString(dict[@"albumId"]);
    t.albumName = SCString(dict[@"albumName"]);
    t.coverURL = SCString(dict[@"coverURL"]);
    t.durationMs = (NSInteger)SCInt64(dict[@"durationMs"]);
    return t;
}

+ (instancetype)fromSongModel:(SCSongModel *)song {
    SCSocialTrack *t = [[SCSocialTrack alloc] init];
    t.songId = song.songId ?: @"";
    t.name = song.name ?: @"";
    t.artistId = song.artistId ?: @"";
    t.artistName = song.artistName ?: @"";
    t.albumId = song.albumId ?: @"";
    t.albumName = song.albumName ?: @"";
    t.coverURL = song.coverURL ?: @"";
    t.durationMs = song.durationMs;
    return t;
}

- (NSDictionary *)toDictionary {
    return @{
        @"songId": self.songId ?: @"",
        @"name": self.name ?: @"",
        @"artistId": self.artistId ?: @"",
        @"artistName": self.artistName ?: @"",
        @"albumId": self.albumId ?: @"",
        @"albumName": self.albumName ?: @"",
        @"coverURL": self.coverURL ?: @"",
        @"durationMs": @(self.durationMs)
    };
}

- (SCSongModel *)toSongModel {
    SCSongModel *s = [[SCSongModel alloc] init];
    s.songId = self.songId ?: @"";
    s.name = self.name ?: @"";
    s.artistId = self.artistId ?: @"";
    s.artistName = self.artistName ?: @"";
    s.albumId = self.albumId ?: @"";
    s.albumName = self.albumName ?: @"";
    s.coverURL = self.coverURL ?: @"";
    s.durationMs = self.durationMs;
    return s;
}

@end

@implementation SCSocialStatus

+ (nullable instancetype)fromDictionary:(nullable NSDictionary *)dict {
    dict = SCDict(dict);
    if (!dict) return nil;
    SCSocialStatus *s = [[SCSocialStatus alloc] init];
    s.emoji = SCString(dict[@"emoji"]);
    s.text = SCString(dict[@"text"]);
    s.isBusy = SCBool(dict[@"isBusy"]);
    s.updatedAtMs = SCInt64(dict[@"updatedAtMs"]);
    if (s.emoji.length == 0 && s.text.length == 0 && !s.isBusy) return nil;
    return s;
}

@end

@implementation SCSocialNowPlaying

+ (nullable instancetype)fromDictionary:(nullable NSDictionary *)dict {
    dict = SCDict(dict);
    if (!dict) return nil;
    SCSocialNowPlaying *np = [[SCSocialNowPlaying alloc] init];
    np.track = [SCSocialTrack fromDictionary:dict[@"track"]];
    np.isPlaying = SCBool(dict[@"isPlaying"]);
    np.positionMs = SCInt64(dict[@"positionMs"]);
    np.visibility = SCString(dict[@"visibility"]);
    np.incognito = SCBool(dict[@"incognito"]);
    np.updatedAtMs = SCInt64(dict[@"updatedAtMs"]);
    return np;
}

@end

@implementation SCSocialUser

- (NSString *)avatarInitial {
    NSString *src = self.nickname.length > 0 ? self.nickname : self.username;
    if (src.length == 0) return @"U";
    return [[src substringToIndex:1] uppercaseString];
}

+ (nullable instancetype)fromDictionary:(nullable NSDictionary *)dict {
    dict = SCDict(dict);
    if (!dict) return nil;
    int64_t uid = SCInt64(dict[@"userId"]);
    if (uid <= 0) return nil;
    SCSocialUser *u = [[SCSocialUser alloc] init];
    u.userId = uid;
    u.username = SCString(dict[@"username"]);
    u.nickname = SCString(dict[@"nickname"]);
    NSString *email = SCString(dict[@"email"]);
    u.email = email.length > 0 ? email : nil;
    u.bio = SCString(dict[@"bio"]);
    u.isOnline = SCBool(dict[@"isOnline"]);
    u.isFollowing = SCBool(dict[@"isFollowing"]);
    u.isFollowedBy = SCBool(dict[@"isFollowedBy"]);
    u.isFriend = SCBool(dict[@"isFriend"]);
    u.isBlocked = SCBool(dict[@"isBlocked"]);
    u.followerCount = (NSInteger)SCInt64(dict[@"followerCount"]);
    u.followingCount = (NSInteger)SCInt64(dict[@"followingCount"]);
    u.friendCount = (NSInteger)SCInt64(dict[@"friendCount"]);
    u.status = [SCSocialStatus fromDictionary:dict[@"status"]];
    u.nowPlaying = [SCSocialNowPlaying fromDictionary:dict[@"nowPlaying"]];
    u.lastSeenMs = SCInt64(dict[@"lastSeenMs"]);
    return u;
}

@end

@implementation SCSocialMessage

- (nullable SCSocialTrack *)sharedTrack {
    return [SCSocialTrack fromDictionary:self.payload[@"track"]];
}

- (nullable NSString *)invitedRoomInviteCode {
    NSString *code = SCString(self.payload[@"inviteCode"]);
    return code.length > 0 ? code : nil;
}

- (nullable NSString *)invitedRoomName {
    NSString *name = SCString(self.payload[@"roomName"]);
    return name.length > 0 ? name : nil;
}

- (int64_t)invitedRoomId {
    return SCInt64(self.payload[@"roomId"]);
}

+ (nullable instancetype)fromDictionary:(nullable NSDictionary *)dict {
    dict = SCDict(dict);
    if (!dict) return nil;
    SCSocialMessage *m = [[SCSocialMessage alloc] init];
    m.messageId = SCInt64(dict[@"messageId"]);
    m.conversationId = SCInt64(dict[@"conversationId"]);
    m.roomId = SCInt64(dict[@"roomId"]);
    m.clientMsgId = SCString(dict[@"clientMsgId"]);
    m.senderId = SCInt64(dict[@"senderId"]);
    m.senderName = SCString(dict[@"senderName"]);
    m.senderUsername = SCString(dict[@"senderUsername"]);
    NSString *t = SCString(dict[@"type"]);
    m.type = t.length > 0 ? t : @"text";
    m.body = SCString(dict[@"body"]);
    m.payload = SCDict(dict[@"payload"]);
    m.createdAtMs = SCInt64(dict[@"createdAtMs"]);
    return m;
}

@end

@implementation SCSocialConversation

+ (nullable instancetype)fromDictionary:(nullable NSDictionary *)dict {
    dict = SCDict(dict);
    if (!dict) return nil;
    SCSocialUser *peer = [SCSocialUser fromDictionary:dict[@"peer"]];
    if (!peer) return nil;
    SCSocialConversation *c = [[SCSocialConversation alloc] init];
    c.conversationId = SCInt64(dict[@"conversationId"]);
    c.peer = peer;
    c.lastMessage = [SCSocialMessage fromDictionary:dict[@"lastMessage"]];
    c.unreadCount = (NSInteger)SCInt64(dict[@"unreadCount"]);
    c.updatedAtMs = SCInt64(dict[@"updatedAtMs"]);
    return c;
}

@end

@implementation SCSocialRoomMember

- (NSString *)avatarInitial {
    NSString *src = self.nickname.length > 0 ? self.nickname : self.username;
    if (src.length == 0) return @"U";
    return [[src substringToIndex:1] uppercaseString];
}

+ (nullable instancetype)fromDictionary:(nullable NSDictionary *)dict {
    dict = SCDict(dict);
    if (!dict) return nil;
    SCSocialRoomMember *m = [[SCSocialRoomMember alloc] init];
    m.userId = SCInt64(dict[@"userId"]);
    m.username = SCString(dict[@"username"]);
    m.nickname = SCString(dict[@"nickname"]);
    m.isHost = SCBool(dict[@"isHost"]);
    m.isOnline = SCBool(dict[@"isOnline"]);
    m.joinedAtMs = SCInt64(dict[@"joinedAtMs"]);
    return m;
}

@end

@implementation SCSocialRoomQueueItem

+ (nullable instancetype)fromDictionary:(nullable NSDictionary *)dict {
    dict = SCDict(dict);
    if (!dict) return nil;
    SCSocialTrack *tr = [SCSocialTrack fromDictionary:dict[@"track"]];
    if (!tr) return nil;
    SCSocialRoomQueueItem *q = [[SCSocialRoomQueueItem alloc] init];
    q.itemId = SCInt64(dict[@"itemId"]);
    q.track = tr;
    q.addedById = SCInt64(dict[@"addedById"]);
    q.addedByName = SCString(dict[@"addedByName"]);
    q.createdAtMs = SCInt64(dict[@"createdAtMs"]);
    return q;
}

@end

@implementation SCSocialRoom

+ (nullable instancetype)fromDictionary:(nullable NSDictionary *)dict {
    dict = SCDict(dict);
    if (!dict) return nil;
    int64_t rid = SCInt64(dict[@"roomId"]);
    if (rid <= 0) return nil;
    SCSocialRoom *r = [[SCSocialRoom alloc] init];
    r.roomId = rid;
    r.name = SCString(dict[@"name"]);
    r.inviteCode = SCString(dict[@"inviteCode"]);
    NSString *priv = SCString(dict[@"privacy"]);
    r.privacy = priv.length > 0 ? priv : @"public";
    NSString *ctrl = SCString(dict[@"controlMode"]);
    r.controlMode = ctrl.length > 0 ? ctrl : @"everyone";
    r.hostUserId = SCInt64(dict[@"hostUserId"]);
    r.hostName = SCString(dict[@"hostName"]);
    r.currentTrack = [SCSocialTrack fromDictionary:dict[@"currentTrack"]];
    r.isPlaying = SCBool(dict[@"isPlaying"]);
    r.positionMs = SCInt64(dict[@"positionMs"]);
    r.stateVersion = SCInt64(dict[@"stateVersion"]);
    r.updatedAtMs = SCInt64(dict[@"updatedAtMs"]);
    r.memberCount = (NSInteger)SCInt64(dict[@"memberCount"]);
    r.isClosed = SCBool(dict[@"isClosed"]);

    NSMutableArray<SCSocialRoomMember *> *members = [NSMutableArray array];
    for (NSDictionary *md in SCArray(dict[@"members"])) {
        SCSocialRoomMember *m = [SCSocialRoomMember fromDictionary:md];
        if (m) [members addObject:m];
    }
    r.members = members;

    NSMutableArray<SCSocialRoomQueueItem *> *queue = [NSMutableArray array];
    for (NSDictionary *qd in SCArray(dict[@"queue"])) {
        SCSocialRoomQueueItem *q = [SCSocialRoomQueueItem fromDictionary:qd];
        if (q) [queue addObject:q];
    }
    r.queue = queue;
    return r;
}

@end
