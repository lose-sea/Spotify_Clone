//
//  SCPremiumPlaceholderViewController.h
//  SpotifyClone
//
//  【架构定位】MVC - Controller 层（主 TabBar 第 4 个「Premium」占位展示页）
//  【核心功能】Spotify Premium 方案展示页（参考 Spotify_product 视觉结构 + 顶部头像抽屉入口）：
//  - 监听账号变更通知同步刷新左上角头像首字母与身份色
//  - 展示深绿 Hero 试用卡片及个人/双人/家庭方案卡片，点击弹出深色系统提示框
//  【调用关系】由 SCMainTabBarController 创建并包装为第 4 个 Tab；点击头像通过 onAvatarTap 打开侧边抽屉。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface SCPremiumPlaceholderViewController : UIViewController

/// 点击顶部左侧用户头像按钮时回调，由 SCMainTabBarController 转发以打开左侧抽屉菜单
@property (nonatomic, copy, nullable) dispatch_block_t onAvatarTap;

@end

NS_ASSUME_NONNULL_END
