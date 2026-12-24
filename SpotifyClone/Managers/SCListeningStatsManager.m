//
//  SCListeningStatsManager.m
//  SpotifyClone
//
//  按 userId 隔离的真实收听统计实现（NSUserDefaults JSON 存储，只保留稳定曲目与艺人元数据）。
//

#import "SCListeningStatsManager.h"
#import "SCUserManager.h"
#import <QuartzCore/QuartzCore.h>
#import <UIKit/UIKit.h>

NSNotificationName const SCListeningStatsDidUpdateNotification = @"SCListeningStatsDidUpdateNotification";

static NSInteger const kSCStatsMaxDailyBuckets = 45;
static NSTimeInterval const kSCStatsPersistInterval = 8.0;
static NSTimeInterval const kSCStatsNotifyInterval = 3.0;
static NSTimeInterval const kSCStatsDuplicatePlayGuard = 4.0;
static NSTimeInterval const kSCStatsMinDelta = 0.05;
static NSTimeInterval const kSCStatsMaxDelta = 3.5;

@implementation SCListeningChartPoint
@end

@implementation SCListeningTopTrackItem
@end

@implementation SCListeningTopArtistItem
@end

@implementation SCListeningStatsSnapshot
@end

@interface SCListeningStatsManager ()

@property (nonatomic, copy) NSString *activeUserId;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSMutableDictionary *> *dailyBuckets;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSMutableDictionary *> *hourlyBuckets;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSMutableDictionary *> *trackBuckets;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSMutableDictionary *> *artistBuckets;

@property (nonatomic, copy, nullable) NSString *lastSessionId;
@property (nonatomic, copy, nullable) NSString *lastPlayedSongId;
@property (nonatomic, assign) NSTimeInterval lastPlayRecordedAt;

@property (nonatomic, assign) NSTimeInterval lastTickTimestamp;
@property (nonatomic, assign) NSTimeInterval lastPersistTimestamp;
@property (nonatomic, assign) NSTimeInterval lastNotifyTimestamp;
@property (nonatomic, assign) BOOL dirty;

@property (nonatomic, strong) NSDateFormatter *dayKeyFormatter;
@property (nonatomic, strong) NSDateFormatter *shortDayFormatter;
@property (nonatomic, strong) NSDateFormatter *detailDayFormatter;

@end

@implementation SCListeningStatsManager

+ (instancetype)sharedManager {
    static SCListeningStatsManager *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[SCListeningStatsManager alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _dailyBuckets = [NSMutableDictionary dictionary];
        _hourlyBuckets = [NSMutableDictionary dictionary];
        _trackBuckets = [NSMutableDictionary dictionary];
        _artistBuckets = [NSMutableDictionary dictionary];

        _dayKeyFormatter = [[NSDateFormatter alloc] init];
        _dayKeyFormatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        _dayKeyFormatter.dateFormat = @"yyyy-MM-dd";

        _shortDayFormatter = [[NSDateFormatter alloc] init];
        _shortDayFormatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        _shortDayFormatter.dateFormat = @"MM/dd";

        _detailDayFormatter = [[NSDateFormatter alloc] init];
        _detailDayFormatter.locale = [NSLocale localeWithLocaleIdentifier:@"zh_CN"];
        _detailDayFormatter.dateFormat = @"M月d日";

        _activeUserId = [self resolveCurrentUserId];
        [self loadFromDefaultsForUserId:_activeUserId];

        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(handleUserDidChange:)
                                                     name:SCUserDidChangeNotification
                                                   object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(handleWillResignActive:)
                                                     name:UIApplicationWillResignActiveNotification
                                                   object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

#pragma mark - Public API

- (void)reloadForCurrentUser {
    [self runOnMain:^{
        [self reloadInternalAndNotify:YES];
    }];
}

- (void)recordSongPlay:(SCSongModel *)song sessionId:(nullable NSString *)sessionId {
    if (!song || song.songId.length == 0) return;
    [self runOnMain:^{
        [self ensureActiveUserMatchesCurrent];

        NSTimeInterval nowWall = [[NSDate date] timeIntervalSince1970];
        if (sessionId.length > 0) {
            if ([sessionId isEqualToString:self.lastSessionId]) {
                return;
            }
        } else if ([song.songId isEqualToString:self.lastPlayedSongId] &&
                   (nowWall - self.lastPlayRecordedAt) < kSCStatsDuplicatePlayGuard) {
            return;
        }

        self.lastSessionId = sessionId;
        self.lastPlayedSongId = song.songId;
        self.lastPlayRecordedAt = nowWall;
        self.lastTickTimestamp = 0;

        NSDate *now = [NSDate date];
        NSString *dayKey = [self.dayKeyFormatter stringFromDate:now];
        NSString *hourKey = [self hourKeyForDate:now];

        NSMutableDictionary *dayBucket = [self bucketForKey:dayKey inMap:self.dailyBuckets];
        dayBucket[@"plays"] = @([dayBucket[@"plays"] integerValue] + 1);

        NSMutableDictionary *hourBucket = [self bucketForKey:hourKey inMap:self.hourlyBuckets];
        hourBucket[@"plays"] = @([hourBucket[@"plays"] integerValue] + 1);

        NSMutableDictionary *trackBucket = [self trackBucketForSong:song];
        trackBucket[@"playCount"] = @([trackBucket[@"playCount"] integerValue] + 1);
        trackBucket[@"lastPlayedAt"] = @(nowWall);
        trackBucket[@"song"] = [self safeDictionaryFromSong:song];

        NSMutableDictionary *artistBucket = [self artistBucketForSong:song];
        if (artistBucket) {
            artistBucket[@"playCount"] = @([artistBucket[@"playCount"] integerValue] + 1);
            artistBucket[@"lastPlayedAt"] = @(nowWall);
        }

        [self trimDailyBucketsIfNeeded];
        self.dirty = YES;
        [self persistIfNeededForce:YES];
        [self postUpdateNotificationForce:YES];
    }];
}

- (void)recordPlaybackProgressForSong:(nullable SCSongModel *)song isPlaying:(BOOL)isPlaying {
    [self runOnMain:^{
        [self ensureActiveUserMatchesCurrent];

        if (!song || song.songId.length == 0 || !isPlaying) {
            self.lastTickTimestamp = 0;
            [self persistIfNeededForce:YES];
            return;
        }

        CFTimeInterval nowMono = CACurrentMediaTime();
        if (self.lastTickTimestamp <= 0) {
            self.lastTickTimestamp = nowMono;
            return;
        }

        NSTimeInterval delta = nowMono - self.lastTickTimestamp;
        self.lastTickTimestamp = nowMono;
        if (delta <= kSCStatsMinDelta || delta > kSCStatsMaxDelta) {
            return;
        }

        NSDate *now = [NSDate date];
        NSTimeInterval nowWall = [now timeIntervalSince1970];
        NSString *dayKey = [self.dayKeyFormatter stringFromDate:now];
        NSString *hourKey = [self hourKeyForDate:now];

        NSMutableDictionary *dayBucket = [self bucketForKey:dayKey inMap:self.dailyBuckets];
        dayBucket[@"seconds"] = @([dayBucket[@"seconds"] doubleValue] + delta);

        NSMutableDictionary *hourBucket = [self bucketForKey:hourKey inMap:self.hourlyBuckets];
        hourBucket[@"seconds"] = @([hourBucket[@"seconds"] doubleValue] + delta);

        NSMutableDictionary *trackBucket = [self trackBucketForSong:song];
        trackBucket[@"totalSeconds"] = @([trackBucket[@"totalSeconds"] doubleValue] + delta);
        trackBucket[@"lastPlayedAt"] = @(nowWall);

        NSMutableDictionary *artistBucket = [self artistBucketForSong:song];
        if (artistBucket) {
            artistBucket[@"totalSeconds"] = @([artistBucket[@"totalSeconds"] doubleValue] + delta);
            artistBucket[@"lastPlayedAt"] = @(nowWall);
        }

        self.dirty = YES;
        [self persistIfNeededForce:NO];
        [self postUpdateNotificationForce:NO];
    }];
}

- (SCListeningStatsSnapshot *)currentSnapshot {
    [self ensureActiveUserMatchesCurrent];

    SCListeningStatsSnapshot *snapshot = [[SCListeningStatsSnapshot alloc] init];

    __block double totalSeconds = 0;
    __block NSInteger totalPlays = 0;
    __block NSInteger activeDays = 0;
    [self.dailyBuckets enumerateKeysAndObjectsUsingBlock:^(__unused NSString *key, NSMutableDictionary *obj, __unused BOOL *stop) {
        double sec = [obj[@"seconds"] doubleValue];
        NSInteger plays = [obj[@"plays"] integerValue];
        totalSeconds += sec;
        totalPlays += plays;
        if (sec > 0 || plays > 0) {
            activeDays += 1;
        }
    }];

    snapshot.totalMinutes = totalSeconds / 60.0;
    snapshot.totalPlayCount = totalPlays;
    snapshot.activeDaysCount = activeDays;

    // 1. 曲线数据点
    snapshot.points7Days = [self buildDailyPointsForDays:7];
    snapshot.points14Days = [self buildDailyPointsForDays:14];
    snapshot.pointsHourly = [self buildHourlySlotPoints];

    // 2. 24 小时柱状分布与时段占比
    NSMutableArray<NSNumber *> *hourlyMins = [NSMutableArray arrayWithCapacity:24];
    NSMutableArray<NSNumber *> *hourlyPlays = [NSMutableArray arrayWithCapacity:24];
    double periodWeights[4] = {0, 0, 0, 0}; // 清晨(5-10) 午后(11-16) 傍晚(17-21) 深夜(22-4)
    double totalWeight = 0;

    NSInteger peakHour = -1;
    double peakScore = 0;

    for (NSInteger h = 0; h < 24; h++) {
        NSString *key = [NSString stringWithFormat:@"%ld", (long)h];
        NSDictionary *bucket = self.hourlyBuckets[key];
        double sec = [bucket[@"seconds"] doubleValue];
        NSInteger plays = [bucket[@"plays"] integerValue];
        double mins = sec / 60.0;
        [hourlyMins addObject:@(mins)];
        [hourlyPlays addObject:@(plays)];

        // 时长优先，若刚点播尚未累积时长则用播放次数作为辅助权重
        double score = (sec > 0) ? sec : (plays * 15.0);
        if (score > peakScore) {
            peakScore = score;
            peakHour = h;
        }
        NSInteger pIdx = [self periodIndexForHour:h];
        periodWeights[pIdx] += score;
        totalWeight += score;
    }

    snapshot.hourlyMinutes24 = [hourlyMins copy];
    snapshot.hourlyPlays24 = [hourlyPlays copy];
    snapshot.peakHour = peakHour;

    if (totalWeight <= 0) {
        snapshot.dominantPeriodIndex = -1;
        snapshot.periodShares = @[@0, @0, @0, @0];
        snapshot.personaTitle = @"暂无记录";
        snapshot.personaSummary = @"开始听歌后，这里会真实记录你的收听轨迹";
    } else {
        NSInteger shares[4] = {0, 0, 0, 0};
        double remainders[4] = {0, 0, 0, 0};
        NSInteger sum = 0;
        NSInteger dominantIdx = 0;
        double maxWeight = -1;

        for (NSInteger i = 0; i < 4; i++) {
            double raw = (periodWeights[i] / totalWeight) * 100.0;
            shares[i] = (NSInteger)floor(raw);
            remainders[i] = raw - shares[i];
            sum += shares[i];
            if (periodWeights[i] > maxWeight) {
                maxWeight = periodWeights[i];
                dominantIdx = i;
            }
        }
        NSInteger diff = 100 - sum;
        while (diff > 0) {
            NSInteger bestIdx = 0;
            double bestRem = -1;
            for (NSInteger i = 0; i < 4; i++) {
                if (remainders[i] > bestRem) {
                    bestRem = remainders[i];
                    bestIdx = i;
                }
            }
            shares[bestIdx] += 1;
            remainders[bestIdx] = -1;
            diff -= 1;
        }

        snapshot.dominantPeriodIndex = dominantIdx;
        snapshot.periodShares = @[@(shares[0]), @(shares[1]), @(shares[2]), @(shares[3])];

        NSArray<NSString *> *titles = @[@"清晨偏多", @"午后偏多", @"傍晚偏多", @"深夜偏多"];
        NSArray<NSString *> *descs = @[
            @"清晨唤醒耳朵，习惯用音乐开启一天",
            @"午后旋律常伴，享受专注与惬意时光",
            @"傍晚放松时刻，用节奏切换生活状态",
            @"深夜听歌较多，偏爱静谧的独处氛围"
        ];
        snapshot.personaTitle = titles[dominantIdx];
        snapshot.personaSummary = descs[dominantIdx];
    }

    // 3. 单曲排行 Top 5
    NSMutableArray<SCListeningTopTrackItem *> *trackItems = [NSMutableArray array];
    [self.trackBuckets enumerateKeysAndObjectsUsingBlock:^(__unused NSString *key, NSMutableDictionary *obj, __unused BOOL *stop) {
        SCSongModel *song = [self songFromSafeDictionary:obj[@"song"]];
        if (!song || song.songId.length == 0) return;
        SCListeningTopTrackItem *item = [[SCListeningTopTrackItem alloc] init];
        item.song = song;
        item.playCount = [obj[@"playCount"] integerValue];
        item.totalSeconds = [obj[@"totalSeconds"] doubleValue];
        item.lastPlayedAt = [obj[@"lastPlayedAt"] doubleValue];
        if (item.playCount > 0 || item.totalSeconds > 0) {
            [trackItems addObject:item];
        }
    }];
    [trackItems sortUsingComparator:^NSComparisonResult(SCListeningTopTrackItem *a, SCListeningTopTrackItem *b) {
        if (a.playCount != b.playCount) return a.playCount > b.playCount ? NSOrderedAscending : NSOrderedDescending;
        if (fabs(a.totalSeconds - b.totalSeconds) > 0.01) return a.totalSeconds > b.totalSeconds ? NSOrderedAscending : NSOrderedDescending;
        if (a.lastPlayedAt != b.lastPlayedAt) return a.lastPlayedAt > b.lastPlayedAt ? NSOrderedAscending : NSOrderedDescending;
        return NSOrderedSame;
    }];
    snapshot.topTracks = trackItems.count > 5 ? [trackItems subarrayWithRange:NSMakeRange(0, 5)] : [trackItems copy];

    // 4. 常听歌手 Top 6（缺失头像时从 Top 单曲封面兜底）
    NSMutableArray<SCListeningTopArtistItem *> *artistItems = [NSMutableArray array];
    [self.artistBuckets enumerateKeysAndObjectsUsingBlock:^(__unused NSString *key, NSMutableDictionary *obj, __unused BOOL *stop) {
        NSString *name = [obj[@"artistName"] isKindOfClass:[NSString class]] ? obj[@"artistName"] : @"";
        if (name.length == 0) return;
        SCListeningTopArtistItem *item = [[SCListeningTopArtistItem alloc] init];
        item.artistId = [obj[@"artistId"] isKindOfClass:[NSString class]] ? obj[@"artistId"] : @"";
        item.artistName = name;
        NSString *avatar = [obj[@"avatarURL"] isKindOfClass:[NSString class]] ? obj[@"avatarURL"] : @"";
        item.avatarURL = avatar.length > 0 ? avatar : nil;
        item.playCount = [obj[@"playCount"] integerValue];
        item.totalSeconds = [obj[@"totalSeconds"] doubleValue];
        item.lastPlayedAt = [obj[@"lastPlayedAt"] doubleValue];
        if (item.playCount > 0 || item.totalSeconds > 0) {
            [artistItems addObject:item];
        }
    }];
    [artistItems sortUsingComparator:^NSComparisonResult(SCListeningTopArtistItem *a, SCListeningTopArtistItem *b) {
        if (fabs(a.totalSeconds - b.totalSeconds) > 0.01) return a.totalSeconds > b.totalSeconds ? NSOrderedAscending : NSOrderedDescending;
        if (a.playCount != b.playCount) return a.playCount > b.playCount ? NSOrderedAscending : NSOrderedDescending;
        if (a.lastPlayedAt != b.lastPlayedAt) return a.lastPlayedAt > b.lastPlayedAt ? NSOrderedAscending : NSOrderedDescending;
        return NSOrderedSame;
    }];
    NSArray<SCListeningTopArtistItem *> *topArtists = artistItems.count > 6 ? [artistItems subarrayWithRange:NSMakeRange(0, 6)] : [artistItems copy];
    for (SCListeningTopArtistItem *artistItem in topArtists) {
        if (artistItem.avatarURL.length > 0) continue;
        for (SCListeningTopTrackItem *trackItem in trackItems) {
            NSString *primaryArtist = [self primaryArtistNameFromString:trackItem.song.artistName];
            BOOL sameId = (artistItem.artistId.length > 0 && [artistItem.artistId isEqualToString:trackItem.song.artistId]);
            BOOL sameName = ([artistItem.artistName isEqualToString:primaryArtist]);
            if ((sameId || sameName) && trackItem.song.coverURL.length > 0) {
                artistItem.avatarURL = trackItem.song.coverURL;
                break;
            }
        }
    }
    snapshot.topArtists = topArtists;

    return snapshot;
}

- (void)clearCurrentUserStats {
    [self runOnMain:^{
        [self ensureActiveUserMatchesCurrent];
        [self.dailyBuckets removeAllObjects];
        [self.hourlyBuckets removeAllObjects];
        [self.trackBuckets removeAllObjects];
        [self.artistBuckets removeAllObjects];
        self.lastSessionId = nil;
        self.lastPlayedSongId = nil;
        self.lastPlayRecordedAt = 0;
        self.lastTickTimestamp = 0;
        self.dirty = NO;

        NSString *key = [self storageKeyForUserId:self.activeUserId];
        [[NSUserDefaults standardUserDefaults] removeObjectForKey:key];
        [self postUpdateNotificationForce:YES];
    }];
}

#pragma mark - Notifications

- (void)handleUserDidChange:(NSNotification *)note {
    [self runOnMain:^{
        [self reloadInternalAndNotify:YES];
    }];
}

- (void)handleWillResignActive:(NSNotification *)note {
    [self runOnMain:^{
        self.lastTickTimestamp = 0;
        [self persistIfNeededForce:YES];
    }];
}

#pragma mark - Internal Helpers

- (void)runOnMain:(dispatch_block_t)block {
    if (!block) return;
    if ([NSThread isMainThread]) {
        block();
    } else {
        dispatch_async(dispatch_get_main_queue(), block);
    }
}

- (NSString *)resolveCurrentUserId {
    NSString *uid = [SCUserManager sharedManager].currentUser.userId;
    return uid.length > 0 ? uid : SCGuestUserId;
}

- (NSString *)storageKeyForUserId:(NSString *)userId {
    NSString *safeUid = userId.length > 0 ? userId : SCGuestUserId;
    return [NSString stringWithFormat:@"sc_listening_stats_v1_%@", safeUid];
}

- (void)ensureActiveUserMatchesCurrent {
    NSString *currentUid = [self resolveCurrentUserId];
    if (![currentUid isEqualToString:self.activeUserId]) {
        [self reloadInternalAndNotify:NO];
    }
}

- (void)reloadInternalAndNotify:(BOOL)shouldNotify {
    [self persistIfNeededForce:YES];
    self.lastTickTimestamp = 0;
    self.lastSessionId = nil;
    self.lastPlayedSongId = nil;
    self.lastPlayRecordedAt = 0;
    self.activeUserId = [self resolveCurrentUserId];
    [self loadFromDefaultsForUserId:self.activeUserId];
    if (shouldNotify) {
        [self postUpdateNotificationForce:YES];
    }
}

- (void)loadFromDefaultsForUserId:(NSString *)userId {
    [self.dailyBuckets removeAllObjects];
    [self.hourlyBuckets removeAllObjects];
    [self.trackBuckets removeAllObjects];
    [self.artistBuckets removeAllObjects];
    self.dirty = NO;

    NSData *data = [[NSUserDefaults standardUserDefaults] dataForKey:[self storageKeyForUserId:userId]];
    if (![data isKindOfClass:[NSData class]] || data.length == 0) return;

    NSError *error = nil;
    id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:&error];
    if (error || ![json isKindOfClass:[NSDictionary class]]) return;
    NSDictionary *root = (NSDictionary *)json;

    [self mergeMutableBucketsFromSource:root[@"dailyBuckets"] into:self.dailyBuckets];
    [self mergeMutableBucketsFromSource:root[@"hourlyBuckets"] into:self.hourlyBuckets];
    [self mergeMutableBucketsFromSource:root[@"trackBuckets"] into:self.trackBuckets];
    [self mergeMutableBucketsFromSource:root[@"artistBuckets"] into:self.artistBuckets];
}

- (void)mergeMutableBucketsFromSource:(id)source into:(NSMutableDictionary<NSString *, NSMutableDictionary *> *)target {
    if (![source isKindOfClass:[NSDictionary class]]) return;
    [(NSDictionary *)source enumerateKeysAndObjectsUsingBlock:^(id key, id obj, __unused BOOL *stop) {
        if ([key isKindOfClass:[NSString class]] && [obj isKindOfClass:[NSDictionary class]]) {
            target[key] = [(NSDictionary *)obj mutableCopy];
        }
    }];
}

- (void)persistIfNeededForce:(BOOL)force {
    if (!self.dirty) return;
    CFTimeInterval now = CACurrentMediaTime();
    if (!force && (now - self.lastPersistTimestamp) < kSCStatsPersistInterval) {
        return;
    }

    NSDictionary *payload = @{
        @"version": @1,
        @"dailyBuckets": self.dailyBuckets ?: @{},
        @"hourlyBuckets": self.hourlyBuckets ?: @{},
        @"trackBuckets": self.trackBuckets ?: @{},
        @"artistBuckets": self.artistBuckets ?: @{}
    };
    if (![NSJSONSerialization isValidJSONObject:payload]) {
        return;
    }

    NSError *error = nil;
    NSData *data = [NSJSONSerialization dataWithJSONObject:payload options:0 error:&error];
    if (error || !data) return;

    [[NSUserDefaults standardUserDefaults] setObject:data forKey:[self storageKeyForUserId:self.activeUserId]];
    self.lastPersistTimestamp = now;
    self.dirty = NO;
}

- (void)postUpdateNotificationForce:(BOOL)force {
    CFTimeInterval now = CACurrentMediaTime();
    if (!force && (now - self.lastNotifyTimestamp) < kSCStatsNotifyInterval) {
        return;
    }
    self.lastNotifyTimestamp = now;
    [[NSNotificationCenter defaultCenter] postNotificationName:SCListeningStatsDidUpdateNotification object:self];
}

- (NSMutableDictionary *)bucketForKey:(NSString *)key inMap:(NSMutableDictionary<NSString *, NSMutableDictionary *> *)map {
    NSMutableDictionary *bucket = map[key];
    if (!bucket) {
        bucket = [@{@"seconds": @0.0, @"plays": @0} mutableCopy];
        map[key] = bucket;
    }
    return bucket;
}

- (NSMutableDictionary *)trackBucketForSong:(SCSongModel *)song {
    NSMutableDictionary *bucket = self.trackBuckets[song.songId];
    if (!bucket) {
        bucket = [@{
            @"playCount": @0,
            @"totalSeconds": @0.0,
            @"lastPlayedAt": @0.0,
            @"song": [self safeDictionaryFromSong:song]
        } mutableCopy];
        self.trackBuckets[song.songId] = bucket;
    }
    return bucket;
}

- (nullable NSMutableDictionary *)artistBucketForSong:(SCSongModel *)song {
    NSString *primaryName = [self primaryArtistNameFromString:song.artistName];
    NSString *artistId = song.artistId ?: @"";
    if (primaryName.length == 0 && artistId.length == 0) return nil;

    NSString *key = artistId.length > 0 ? artistId : [NSString stringWithFormat:@"name:%@", primaryName];
    NSMutableDictionary *bucket = self.artistBuckets[key];
    if (!bucket) {
        bucket = [@{
            @"artistId": artistId,
            @"artistName": primaryName.length > 0 ? primaryName : @"未知歌手",
            @"avatarURL": song.coverURL ?: @"",
            @"playCount": @0,
            @"totalSeconds": @0.0,
            @"lastPlayedAt": @0.0
        } mutableCopy];
        self.artistBuckets[key] = bucket;
    } else if (((NSString *)bucket[@"avatarURL"]).length == 0 && song.coverURL.length > 0) {
        bucket[@"avatarURL"] = song.coverURL;
    }
    return bucket;
}

/// 仅序列化稳定元数据，绝不保存会过期的 playURL / isTrial / trialEndSeconds
- (NSDictionary *)safeDictionaryFromSong:(SCSongModel *)song {
    return @{
        @"songId": song.songId ?: @"",
        @"name": song.name ?: @"",
        @"artistId": song.artistId ?: @"",
        @"artistName": song.artistName ?: @"",
        @"albumId": song.albumId ?: @"",
        @"albumName": song.albumName ?: @"",
        @"coverURL": song.coverURL ?: @"",
        @"durationMs": @(song.durationMs),
        @"fee": @(song.fee)
    };
}

- (nullable SCSongModel *)songFromSafeDictionary:(id)raw {
    if (![raw isKindOfClass:[NSDictionary class]]) return nil;
    NSDictionary *dict = (NSDictionary *)raw;
    NSString *songId = [dict[@"songId"] isKindOfClass:[NSString class]] ? dict[@"songId"] : @"";
    if (songId.length == 0) return nil;

    SCSongModel *song = [[SCSongModel alloc] init];
    song.songId = songId;
    song.name = [dict[@"name"] isKindOfClass:[NSString class]] ? dict[@"name"] : @"";
    song.artistId = [dict[@"artistId"] isKindOfClass:[NSString class]] ? dict[@"artistId"] : @"";
    song.artistName = [dict[@"artistName"] isKindOfClass:[NSString class]] ? dict[@"artistName"] : @"";
    song.albumId = [dict[@"albumId"] isKindOfClass:[NSString class]] ? dict[@"albumId"] : @"";
    song.albumName = [dict[@"albumName"] isKindOfClass:[NSString class]] ? dict[@"albumName"] : @"";
    song.coverURL = [dict[@"coverURL"] isKindOfClass:[NSString class]] ? dict[@"coverURL"] : @"";
    song.durationMs = [dict[@"durationMs"] integerValue];
    song.fee = [dict[@"fee"] integerValue];
    return song;
}

- (NSString *)primaryArtistNameFromString:(nullable NSString *)artistName {
    if (artistName.length == 0) return @"";
    NSArray<NSString *> *parts = [artistName componentsSeparatedByString:@" / "];
    NSString *first = parts.firstObject ?: artistName;
    return [first stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

- (NSString *)hourKeyForDate:(NSDate *)date {
    NSInteger hour = [[NSCalendar currentCalendar] component:NSCalendarUnitHour fromDate:date];
    return [NSString stringWithFormat:@"%ld", (long)hour];
}

- (NSInteger)periodIndexForHour:(NSInteger)hour {
    if (hour >= 5 && hour <= 10) return 0; // 清晨
    if (hour >= 11 && hour <= 16) return 1; // 午后
    if (hour >= 17 && hour <= 21) return 2; // 傍晚
    return 3; // 深夜 (22-23, 0-4)
}

- (void)trimDailyBucketsIfNeeded {
    if (self.dailyBuckets.count <= kSCStatsMaxDailyBuckets) return;
    NSArray<NSString *> *sortedKeys = [[self.dailyBuckets allKeys] sortedArrayUsingSelector:@selector(compare:)];
    NSInteger removeCount = (NSInteger)sortedKeys.count - kSCStatsMaxDailyBuckets;
    for (NSInteger i = 0; i < removeCount; i++) {
        [self.dailyBuckets removeObjectForKey:sortedKeys[i]];
    }
}

- (NSArray<SCListeningChartPoint *> *)buildDailyPointsForDays:(NSInteger)days {
    NSCalendar *calendar = [NSCalendar currentCalendar];
    NSDate *today = [NSDate date];
    NSMutableArray<SCListeningChartPoint *> *points = [NSMutableArray arrayWithCapacity:days];

    for (NSInteger offset = days - 1; offset >= 0; offset--) {
        NSDate *date = [calendar dateByAddingUnit:NSCalendarUnitDay value:-offset toDate:today options:0] ?: today;
        NSString *key = [self.dayKeyFormatter stringFromDate:date];
        NSDictionary *bucket = self.dailyBuckets[key];
        BOOL isToday = (offset == 0);

        SCListeningChartPoint *pt = [[SCListeningChartPoint alloc] init];
        pt.label = isToday ? @"今天" : [self.shortDayFormatter stringFromDate:date];
        pt.detailLabel = isToday
            ? [NSString stringWithFormat:@"%@ · 今天", [self.detailDayFormatter stringFromDate:date]]
            : [self.detailDayFormatter stringFromDate:date];
        pt.minutes = [bucket[@"seconds"] doubleValue] / 60.0;
        pt.playCount = [bucket[@"plays"] integerValue];
        pt.isHighlighted = isToday;
        [points addObject:pt];
    }
    return [points copy];
}

- (NSArray<SCListeningChartPoint *> *)buildHourlySlotPoints {
    NSInteger currentHour = [[NSCalendar currentCalendar] component:NSCalendarUnitHour fromDate:[NSDate date]];
    NSInteger currentSlot = currentHour / 2;
    NSMutableArray<SCListeningChartPoint *> *points = [NSMutableArray arrayWithCapacity:12];

    for (NSInteger slot = 0; slot < 12; slot++) {
        NSInteger startHour = slot * 2;
        NSInteger endHour = startHour + 2;
        double secSum = 0;
        NSInteger playSum = 0;
        for (NSInteger h = startHour; h < endHour; h++) {
            NSDictionary *bucket = self.hourlyBuckets[[NSString stringWithFormat:@"%ld", (long)h]];
            secSum += [bucket[@"seconds"] doubleValue];
            playSum += [bucket[@"plays"] integerValue];
        }

        SCListeningChartPoint *pt = [[SCListeningChartPoint alloc] init];
        pt.label = [NSString stringWithFormat:@"%02ldh", (long)startHour];
        pt.detailLabel = [NSString stringWithFormat:@"%02ld:00 - %02ld:00", (long)startHour, (long)endHour];
        pt.minutes = secSum / 60.0;
        pt.playCount = playSum;
        pt.isHighlighted = (slot == currentSlot);
        [points addObject:pt];
    }
    return [points copy];
}

@end
