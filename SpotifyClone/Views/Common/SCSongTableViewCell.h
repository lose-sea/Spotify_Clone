//
//  SCSongTableViewCell.h
//  SpotifyClone
//
//  全项目通用的 Spotify 风格歌曲列表行（64pt 高度，带在播绿字、离线标识与更多菜单按钮）。
//

#import <UIKit/UIKit.h>
#import "../../Models/SCSongModel.h"
#import "../../Models/SCPlaylistModel.h"

NS_ASSUME_NONNULL_BEGIN

@interface SCSongTableViewCell : UITableViewCell

@property (nonatomic, copy, nullable) dispatch_block_t onMoreTap;

- (void)configureWithSong:(SCSongModel *)song
                    index:(NSInteger)indexNumber // >0 时显示序号（艺人热门/专辑）
         isCurrentPlaying:(BOOL)isCurrentPlaying
               isOffline:(BOOL)isOffline;

@end

@interface SCSongActionHelper : NSObject

/// 弹出统一歌曲更多菜单（喜欢、下一首播放、加入自建歌单、下载离线音频）
+ (void)presentActionsForSong:(SCSongModel *)song
           fromViewController:(UIViewController *)viewController
          removablePlaylistId:(nullable NSString *)removablePlaylistId
                    onUpdated:(nullable dispatch_block_t)onUpdated;

/// 弹出新建歌单输入框并持久化至 WCDB
+ (void)presentCreatePlaylistAlertFromViewController:(UIViewController *)viewController
                                          completion:(nullable void (^)(SCPlaylistModel * _Nullable created))completion;

@end

NS_ASSUME_NONNULL_END
