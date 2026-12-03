//
//  SCHomeCells.h
//  SpotifyClone
//
//  首页特色 CompositionalLayout 复用 Cell 集合（参考 Spotify_product 视觉体系）：
//  1. SCHomeTagMediaCardCell - 方形大封面卡片（支持封面下方「专辑 / EP」类型标签）
//  2. SCHomeRadioCardCell    - Spotify 标志性彩色「推荐电台」卡片（三连真实圆形艺人头像）
//  3. SCHomeArtistCircleCell - 正圆形艺人肖像卡片
//  4. SCHomeReleaseCardCell  - 「关注中」单列最新发布彩色大卡片（动态封面取色 + 试听/收藏/播放）
//

#import <UIKit/UIKit.h>
#import "../../Models/SCSongModel.h"

NS_ASSUME_NONNULL_BEGIN

@interface SCHomeTagMediaCardCell : UICollectionViewCell
- (void)configureWithTitle:(NSString *)title
                  subtitle:(nullable NSString *)subtitle
                   tagText:(nullable NSString *)tagText
                  imageURL:(nullable NSString *)imageURL;
@end

@interface SCHomeRadioCardCell : UICollectionViewCell
- (void)configureWithArtistName:(NSString *)artistName
                    description:(NSString *)desc
                 centerImageURL:(nullable NSString *)centerURL
                   leftImageURL:(nullable NSString *)leftURL
                  rightImageURL:(nullable NSString *)rightURL
                      cardColor:(UIColor *)cardColor;
@end

@interface SCHomeArtistCircleCell : UICollectionViewCell
- (void)configureWithName:(NSString *)name imageURL:(nullable NSString *)imageURL;
@end

@interface SCHomeReleaseCardCell : UICollectionViewCell
@property (nonatomic, copy, nullable) dispatch_block_t onPlayTap;
@property (nonatomic, copy, nullable) dispatch_block_t onLikeTap;
@property (nonatomic, copy, nullable) dispatch_block_t onMoreTap;

- (void)configureWithSong:(SCSongModel *)song
            fallbackColor:(UIColor *)fallbackColor
                  isLiked:(BOOL)isLiked;
@end

NS_ASSUME_NONNULL_END
