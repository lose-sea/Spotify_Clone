//
//  SCToast.h
//  SpotifyClone
//
//  【架构定位】Utils 工具层 - 全局轻提示组件。
//  轻量级全局悬浮提示条（Spotify 深色/高对比胶囊风格），
//  用于「暂未支持」「已加入收藏」「暂无播放权限」等短提示，支持任意线程安全调用。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface SCToast : NSObject

/// 在当前激活的 Key Window 底部弹出 2 秒提示（内部自动切主线程，可在子线程安全调用）
/// @param message 要显示的提示文案（空字符串会被忽略）
+ (void)showMessage:(NSString *)message;

/// 在指定容器视图底部弹出 2 秒提示（内部自动切主线程，可在子线程安全调用）
/// @param message 要显示的提示文案
/// @param containerView 承载 Toast 的父视图（如独立弹窗或模态页的 view）
+ (void)showMessage:(NSString *)message inView:(UIView *)containerView;

@end

NS_ASSUME_NONNULL_END
