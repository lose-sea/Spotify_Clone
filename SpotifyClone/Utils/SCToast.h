//
//  SCToast.h
//  SpotifyClone
//
//  轻量级全局悬浮提示条（Spotify 深色胶囊风格），
//  用于「暂未支持」「已加入收藏」「暂无播放权限」等短提示，支持任意线程安全调用。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface SCToast : NSObject

/// 在当前激活的 Key Window 底部弹出 2 秒提示（可在子线程安全调用）
+ (void)showMessage:(NSString *)message;

/// 在指定容器视图底部弹出 2 秒提示（可在子线程安全调用）
+ (void)showMessage:(NSString *)message inView:(UIView *)containerView;

@end

NS_ASSUME_NONNULL_END
