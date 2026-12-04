//
//  SCCreateSheetView.h
//  SpotifyClone
//
//  点击底部第 5 个「创建(+)」Tab 弹出的悬浮深灰圆角菜单（1:1 对照实机截图）：
//  - 4 个入口：歌单 / 共建歌单 / 共享合辑 / Jam
//  - 遮罩停在 TabBar 上方，让底栏 4 个 Tab 保持清晰可见，同时第 5 个 Tab 变为白底黑 × 圆形关闭按钮
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface SCCreateSheetView : UIView

@property (nonatomic, copy, nullable) dispatch_block_t onCreatePlaylistTap;
@property (nonatomic, copy, nullable) void (^onUnsupportedTap)(NSString *featureName);
@property (nonatomic, copy, nullable) dispatch_block_t onDismiss;

- (void)showInView:(UIView *)parentView aboveAnchorView:(UIView *)tabBar;
- (void)dismiss;

@end

NS_ASSUME_NONNULL_END
