//
//  SCCommentService.m
//  SpotifyClone
//

#import "SCCommentService.h"
#import "SCNetworkManager.h"
#import <YYModel/YYModel.h>

#import "../Managers/SCUserManager.h"

static const NSInteger SCReplyStep = 15;

@interface SCThreadComment ()
@property (nonatomic) NSUInteger pageGeneration;
@end

@implementation SCThreadComment

/// 旧版存的是随系统语言变化的短日期和时间。优先按原系统格式读取，再兼容旧中文记录。
- (NSDate *)legacyLocalDate {
    if (!self.timeText.length) return nil;
    NSDateFormatter *parser = [NSDateFormatter new];
    parser.dateStyle = NSDateFormatterShortStyle;
    parser.timeStyle = NSDateFormatterShortStyle;
    NSDate *date = [parser dateFromString:self.timeText];
    if (date) return date;
    parser.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    parser.dateFormat = @"yyyy/M/d, HH:mm";
    return [parser dateFromString:self.timeText];
}

/// 按本地日历比较自然日，而非相隔是否满 24 小时；跨午夜后重新显示月日。
- (NSString *)displayTimeAtDate:(NSDate *)now {
    if (!self.local) return self.timeText ?: @"";
    if (self.localCreatedAt <= 0) self.localCreatedAt = [self legacyLocalDate].timeIntervalSince1970;
    if (self.localCreatedAt <= 0) return self.timeText ?: @"";
    NSDate *sent = [NSDate dateWithTimeIntervalSince1970:self.localCreatedAt];
    NSCalendar *calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    calendar.timeZone = NSTimeZone.localTimeZone;
    NSDateComponents *parts = [calendar components:NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay |
                               NSCalendarUnitHour | NSCalendarUnitMinute fromDate:sent];
    if ([calendar isDate:sent inSameDayAsDate:now]) {
        return [NSString stringWithFormat:@"%02ld:%02ld", (long)parts.hour, (long)parts.minute];
    }
    NSString *monthDay = [NSString stringWithFormat:@"%ld月%ld日", (long)parts.month, (long)parts.day];
    if (parts.year == [calendar component:NSCalendarUnitYear fromDate:now]) return monthDay;
    return [NSString stringWithFormat:@"%ld年%@", (long)parts.year, monthDay];
}
@end

@implementation SCCommentService {
    NSString *_songId, *_prefix, *_nickname;
}

- (instancetype)initWithSongId:(NSString *)songId {
    if ((self = [super init])) {
        SCUserModel *user = SCUserManager.sharedManager.currentUser;
        _songId = [songId copy];
        _nickname = user.nickname.length ? [user.nickname copy] : @"我";
        _prefix = [NSString stringWithFormat:@"SC.comments.%@.%@.", user.userId ?: NSUUID.UUID.UUIDString, songId];
    }
    return self;
}

// 本机操作独立于服务器返回的赞数，取消时不改动远端记录。
- (BOOL)isLiked:(SCThreadComment *)item {
    return [NSUserDefaults.standardUserDefaults boolForKey:[_prefix stringByAppendingString:item.commentId]];
}
- (void)toggleLike:(SCThreadComment *)item {
    [NSUserDefaults.standardUserDefaults setBool:![self isLiked:item] forKey:[_prefix stringByAppendingString:item.commentId]];
}

- (NSArray *)localItems:(NSString *)key {
    NSArray *items = [NSUserDefaults.standardUserDefaults arrayForKey:key] ?: @[];
    return [NSArray yy_modelArrayWithClass:SCThreadComment.class json:items] ?: @[];
}

/// 本地回复单独保存，不写入网络请求，也不把整棵远端楼层存下来。
- (SCThreadComment *)saveText:(NSString *)text root:(SCThreadComment *)root target:(SCThreadComment *)target {
    NSString *key = [_prefix stringByAppendingFormat:@"posts.%@", root.commentId ?: @"root"];
    NSDictionary *record = @{@"commentId": NSUUID.UUID.UUIDString, @"content": text, @"local": @YES,
        @"user": @{@"nickname": _nickname}, @"replyTo": target != root ? (target.user.nickname ?: @"用户") : @"",
        @"localCreatedAt": @(NSDate.date.timeIntervalSince1970)};
    NSArray *old = [NSUserDefaults.standardUserDefaults arrayForKey:key] ?: @[];
    [NSUserDefaults.standardUserDefaults setObject:[@[record] arrayByAddingObjectsFromArray:old] forKey:key];
    SCThreadComment *post = [SCThreadComment yy_modelWithDictionary:record];
    post.replies = @[];
    if (root) {
        root.replies = [@[post] arrayByAddingObjectsFromArray:root.replies ?: @[]];
        root.visibleCount++;
        root.replyCount++;
    }
    return post;
}

/// 两个读接口的列表都在 data.comments；错误结构不能当作空评论。
- (void)readPath:(NSString *)path params:(NSDictionary *)params completion:(void (^)(NSDictionary *, NSError *))done {
    [SCNetworkManager.sharedManager GET:path parameters:params success:^(NSDictionary *response) {
        NSDictionary *data = response[@"data"];
        if (![data isKindOfClass:NSDictionary.class] || ![data[@"comments"] isKindOfClass:NSArray.class]) {
            done(nil, [NSError errorWithDomain:@"SCComment" code:1 userInfo:@{NSLocalizedDescriptionKey:@"评论数据格式异常"}]);
        } else done(data, nil);
    } failure:^(NSError *error) { done(nil, error); }];
}

- (void)fetchThreads:(void (^)(NSArray<SCThreadComment *> *, NSInteger, NSError *))completion {
    [self readPath:@"/comment/new" params:@{@"id":_songId, @"type":@0, @"pageSize":@20, @"sortType":@2}
        completion:^(NSDictionary *data, NSError *error) {
        NSMutableArray *roots = [[self localItems:[self->_prefix stringByAppendingString:@"posts.root"]] mutableCopy];
        NSInteger localCount = roots.count;
        for (SCThreadComment *item in [NSArray yy_modelArrayWithClass:SCThreadComment.class json:data[@"comments"] ?: @[]]) {
            if (!item.commentId.length) continue;
            item.hasMore = item.replyCount > 0;
            [roots addObject:item];
        }
        for (SCThreadComment *item in roots) {
            item.replies = [self localItems:[self->_prefix stringByAppendingFormat:@"posts.%@", item.commentId]];
            item.replyCount += item.replies.count;
        }
        completion(roots, [data[@"totalCount"] integerValue] + localCount, error);
    }];
}

/// 收起只重置显示状态；作废在途响应，防止慢请求把刚收起的楼层重新展开。
- (void)collapseThread:(SCThreadComment *)root {
    root.pageGeneration++;
    root.visibleCount = 0;
    root.loading = NO;
    root.failed = NO;
}

/// 每次最多多显示 15 条；收起只隐藏，重新展开优先复用缓存。time 是服务端游标，不是 offset。
- (void)expandThread:(SCThreadComment *)root completion:(void (^)(NSError *))completion {
    if (root.loading) return;
    NSInteger next = root.visibleCount + SCReplyStep;
    if (!root.hasMore || next <= (NSInteger)root.replies.count) {
        root.visibleCount = MIN(next, (NSInteger)root.replies.count);
        completion(nil);
        return;
    }
    root.loading = YES;
    NSUInteger generation = root.pageGeneration;
    [self readPath:@"/comment/floor" params:@{@"type":@0, @"id":_songId, @"parentCommentId":root.commentId,
        @"limit":@(SCReplyStep), @"time":root.cursor ?: @(-1)} completion:^(NSDictionary *data, NSError *error) {
        if (generation != root.pageGeneration) return;
        root.loading = NO;
        root.failed = error != nil;
        if (error) { completion(error); return; }
        NSMutableArray *rows = [root.replies mutableCopy];
        NSMutableSet *ids = [NSMutableSet setWithArray:[rows valueForKey:@"commentId"]];
        for (NSDictionary *raw in data[@"comments"]) {
            SCThreadComment *item = [SCThreadComment yy_modelWithDictionary:raw];
            if (!item.commentId.length || [ids containsObject:item.commentId] || [item.commentId isEqual:root.commentId]) continue;
            // 直接回复楼主时不重复显示楼主名，只有回复其他楼层才显示箭头。
            NSDictionary *quote = [raw[@"beReplied"] isKindOfClass:NSArray.class] ? [raw[@"beReplied"] firstObject] : nil;
            if ([quote isKindOfClass:NSDictionary.class] && ![[quote[@"beRepliedCommentId"] description] isEqual:root.commentId]) {
                item.replyTo = item.beReplied.firstObject.user.nickname ?: @"";
            }
            [ids addObject:item.commentId];
            [rows addObject:item];
        }
        NSNumber *cursor = data[@"time"];
        root.hasMore = [data[@"hasMore"] boolValue];
        if (root.hasMore && (![cursor isKindOfClass:NSNumber.class] || [cursor isEqual:root.cursor] || rows.count == root.replies.count)) {
            root.failed = YES;
            completion([NSError errorWithDomain:@"SCComment" code:2 userInfo:@{NSLocalizedDescriptionKey:@"回复分页未更新"}]);
            return;
        }
        root.cursor = cursor;
        root.replies = rows;
        root.visibleCount = MIN(root.visibleCount + SCReplyStep, (NSInteger)rows.count);
        if (!root.hasMore) root.replyCount = rows.count;
        completion(nil);
    }];
}
@end
