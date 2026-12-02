//
//  SCSideDrawerViewController.h
//  SpotifyClone
//
//  左侧滑出个人菜单（对照实机截图 02b9dbf5...jpg / d580f317...jpg）。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, SCDrawerMenuAction) {
    SCDrawerMenuActionProfile = 0,
    SCDrawerMenuActionRecentPlays,
    SCDrawerMenuActionDownloads,
    SCDrawerMenuActionSettings,
    SCDrawerMenuActionLogout
};

@interface SCSideDrawerViewController : UIViewController

@property (nonatomic, copy, nullable) void (^onMenuAction)(SCDrawerMenuAction action);

- (void)refreshUserInfo;

@end

NS_ASSUME_NONNULL_END
