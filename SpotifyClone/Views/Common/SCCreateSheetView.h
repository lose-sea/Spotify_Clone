//
//  SCCreateSheetView.h
//  SpotifyClone
//
//  点击底部第 5 个「创建(+)」Tab 弹出的深灰圆角浮层（对照实机截图 c54957b9...jpg）。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface SCCreateSheetView : UIView

@property (nonatomic, copy, nullable) dispatch_block_t onCreatePlaylistTap;
@property (nonatomic, copy, nullable) dispatch_block_t onDismiss;

- (void)showInView:(UIView *)parentView aboveBottomOffset:(CGFloat)bottomOffset;
- (void)dismiss;

@end

NS_ASSUME_NONNULL_END
