//
//  SCPremiumPlaceholderViewController.h
//  SpotifyClone
//
//  Spotify Premium 方案展示页（参考 Spotify_product 视觉结构 + 顶部头像抽屉入口）。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface SCPremiumPlaceholderViewController : UIViewController

@property (nonatomic, copy, nullable) dispatch_block_t onAvatarTap;

@end

NS_ASSUME_NONNULL_END
