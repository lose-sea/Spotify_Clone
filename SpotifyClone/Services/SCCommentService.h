//
//  SCCommentService.h
//  SpotifyClone
//
//  评论业务服务：Controller 不直接访问网络，所有请求统一经过 SCNetworkManager。
//  远端只读：beReplied 是引用的上级，真正的楼层回复来自 /comment/floor。
//

#import <Foundation/Foundation.h>
#import "../Models/SCCommentModel.h"

NS_ASSUME_NONNULL_BEGIN

/// 展示所需的扩展字段；仅根评论维护楼层游标和已展开数量。
@interface SCThreadComment : SCCommentModel
@property (nonatomic, copy) NSDictionary *ipLocation;
@property (nonatomic) NSInteger replyCount;
@property (nonatomic, copy) NSString *replyTo;
@property (nonatomic) BOOL local;
/// 本机发言的 Unix 秒数，区别于网易云楼层分页游标。
@property (nonatomic) NSTimeInterval localCreatedAt;
- (NSString *)displayTimeAtDate:(NSDate *)now;
@property (nonatomic, copy) NSArray<SCThreadComment *> *replies;
@property (nonatomic, copy) NSNumber *cursor;
@property (nonatomic) NSInteger visibleCount;
@property (nonatomic) BOOL hasMore, loading, failed;
@end

/// 每个抽屉持有自己的服务，绑定打开时的本地账号和歌曲。
@interface SCCommentService : NSObject
- (instancetype)initWithSongId:(NSString *)songId;
- (void)fetchThreads:(void (^)(NSArray<SCThreadComment *> *comments, NSInteger total, NSError * _Nullable error))completion;
- (void)expandThread:(SCThreadComment *)root completion:(void (^)(NSError * _Nullable error))completion;
- (void)collapseThread:(SCThreadComment *)root;
- (BOOL)isLiked:(SCThreadComment *)item;
- (void)toggleLike:(SCThreadComment *)item;
- (SCThreadComment *)saveText:(NSString *)text root:(nullable SCThreadComment *)root target:(nullable SCThreadComment *)target;

@end

NS_ASSUME_NONNULL_END
