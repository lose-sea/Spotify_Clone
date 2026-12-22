// SCSocialViewController.h
// 社交根页面沿用主容器的头像回调，不依赖具体的抽屉实现。
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN
@interface SCSocialViewController : UIViewController
@property (nonatomic, copy, nullable) dispatch_block_t onAvatarTap;
@end
NS_ASSUME_NONNULL_END
