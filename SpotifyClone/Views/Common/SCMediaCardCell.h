//
//  SCMediaCardCell.h
//  SpotifyClone
//
//  首页 CompositionalLayout 复用组件集合：
//  - SCQuickAccessCell（2 列 56pt 快速访问卡）
//  - SCMediaCardCell（横滑方形歌单/专辑卡 & 圆形艺人卡）
//  - SCHomeSongRowCell（开始收听 / 热播歌曲行，在播歌名变 Spotify 绿）
//  - SCSectionHeaderView（分区标题头）
//

#import <UIKit/UIKit.h>
#import "../../Models/SCSongModel.h"

NS_ASSUME_NONNULL_BEGIN

@interface SCQuickAccessCell : UICollectionViewCell
- (void)configureWithTitle:(NSString *)title imageURL:(nullable NSString *)imageURL;
@end

@interface SCMediaCardCell : UICollectionViewCell
- (void)configureWithTitle:(NSString *)title
                  subtitle:(nullable NSString *)subtitle
                  imageURL:(nullable NSString *)imageURL
                  isCircle:(BOOL)isCircle;
@end

@interface SCHomeSongRowCell : UICollectionViewCell
@property (nonatomic, copy, nullable) dispatch_block_t onMoreTap;
- (void)configureWithSong:(SCSongModel *)song isCurrentPlaying:(BOOL)isCurrentPlaying;
@end

@interface SCSectionHeaderView : UICollectionReusableView
@property (nonatomic, copy, nullable) dispatch_block_t onActionTap;
- (void)configureWithTitle:(NSString *)title
                  subtitle:(nullable NSString *)subtitle
               actionTitle:(nullable NSString *)actionTitle;
@end

NS_ASSUME_NONNULL_END
