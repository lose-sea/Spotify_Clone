//
//  SCSecondaryPages.h
//  SpotifyClone
//
//  抽屉入口二级页面集合：最近播放（SCRecentPlayViewController）、
//  设置和隐私（SCSettingsViewController）、个人资料（SCProfileViewController）。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface SCRecentPlayViewController : UIViewController
@end

@interface SCSettingsViewController : UIViewController
@property (nonatomic, copy, nullable) dispatch_block_t onLogoutTap;
@end

@interface SCProfileViewController : UIViewController
@property (nonatomic, copy, nullable) dispatch_block_t onOpenSettingsTap;
@end

NS_ASSUME_NONNULL_END
