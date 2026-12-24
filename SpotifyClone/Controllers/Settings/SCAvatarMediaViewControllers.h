//
//  SCAvatarMediaViewControllers.h
//  SpotifyClone
//
//  头像全屏查看器（支持双指缩放与快捷更换）与圆形头像裁剪编辑器（支持拖动、缩放、90° 旋转）。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// 全屏深色头像查看器：有自定义头像时支持双指/双击缩放，无自定义头像时居中展示圆形首字母头像。
@interface SCAvatarPreviewViewController : UIViewController

/// 点击底部「更换头像」时回调（预览页先自动 dismiss 后触发）
@property (nonatomic, copy, nullable) dispatch_block_t onChangeAvatarTap;

- (instancetype)initWithAvatarImage:(nullable UIImage *)image
                    fallbackInitial:(NSString *)initial
                      fallbackColor:(UIColor *)color NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithNibName:(nullable NSString *)nibNameOrNil bundle:(nullable NSBundle *)nibBundleOrNil NS_UNAVAILABLE;
- (nullable instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;

@end

/// Spotify 深色风格圆形头像裁剪编辑器：支持拖动、双指缩放、90° 顺时针旋转与 400x400 精准输出。
@interface SCAvatarCropViewController : UIViewController

/// 点击「使用头像」裁剪完成后的回调（主线程）
@property (nonatomic, copy, nullable) void (^onComplete)(UIImage *croppedImage);

- (instancetype)initWithSourceImage:(UIImage *)sourceImage NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithNibName:(nullable NSString *)nibNameOrNil bundle:(nullable NSBundle *)nibBundleOrNil NS_UNAVAILABLE;
- (nullable instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;

@end

NS_ASSUME_NONNULL_END
