//
//  SCCommentService.h
//  SpotifyClone
//
//  评论业务服务：Controller 不直接访问网络，所有请求统一经过 SCNetworkManager。
//  当前使用本地网易云 API `/comment/music`，主评论分页由 offset/limit 控制。
//

#import <Foundation/Foundation.h>
#import "../Models/SCCommentModel.h"

NS_ASSUME_NONNULL_BEGIN

@interface SCCommentService : NSObject

/// 获取歌曲主评论分页；接口返回的 beReplied 会一并映射为回复模型。
/// @param songId 网易云歌曲 ID
/// @param limit 主评论页大小
/// @param offset 主评论偏移量
/// @param completion 主线程回调评论页或错误
+ (void)fetchCommentsForSongId:(NSString *)songId
                         limit:(NSInteger)limit
                        offset:(NSInteger)offset
                    completion:(void (^)(SCCommentPage * _Nullable page, NSError * _Nullable error))completion;

@end

NS_ASSUME_NONNULL_END
