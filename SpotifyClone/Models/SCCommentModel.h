//
//  SCCommentModel.h
//  SpotifyClone
//
//  网易云歌曲评论模型：主评论与评论回复统一使用同一模型，
//  UI 层通过 beReplied 区分“主评论下的回复”，并自行按 15 条分页展开。
//

#import <Foundation/Foundation.h>
#import <YYModel/YYModel.h>

NS_ASSUME_NONNULL_BEGIN

@class SCCommentUserModel;

/// 评论用户的最小展示模型
@interface SCCommentUserModel : NSObject <YYModel>
@property (nonatomic, copy) NSString *userId;
@property (nonatomic, copy) NSString *nickname;
@property (nonatomic, copy) NSString *avatarURL;
@end

/// 单条歌曲评论或回复
@interface SCCommentModel : NSObject <YYModel>
@property (nonatomic, copy) NSString *commentId;
@property (nonatomic, copy) NSString *content;
@property (nonatomic, copy) NSString *timeText;
@property (nonatomic, assign) NSInteger likedCount;
@property (nonatomic, assign) BOOL liked;
@property (nonatomic, strong, nullable) SCCommentUserModel *user;

/// 网易云返回的该主评论下已有回复。后续界面每次最多新增显示 15 条。
@property (nonatomic, copy) NSArray<SCCommentModel *> *beReplied;
@end

/// 评论分页响应的统一业务模型
@interface SCCommentPage : NSObject
@property (nonatomic, copy) NSArray<SCCommentModel *> *comments;
@property (nonatomic, assign) NSInteger total;
@property (nonatomic, assign) BOOL hasMore;
@end

NS_ASSUME_NONNULL_END
