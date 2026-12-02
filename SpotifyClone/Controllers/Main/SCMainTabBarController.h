//
//  SCMainTabBarController.h
//  SpotifyClone
//
//  主界面 5-Tab 定制容器（主页 / 搜索 / 音乐库 / Premium / 创建(+)）：
//  - 拦截第 5 个「创建(+)」Tab，原地弹出 SCCreateSheetView 新建歌单浮层
//  - 全局常驻悬浮 SCMiniPlayerView，切页不打断播放，点击弹出 SCFullPlayerViewController
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface SCMainTabBarController : UITabBarController

@property (nonatomic, copy, nullable) dispatch_block_t onRequestOpenDrawer;

/// 从当前激活 Tab 的导航栈推入二级页面（供左侧抽屉菜单统一跳转）
- (void)pushViewControllerInActiveTab:(UIViewController *)viewController;

@end

NS_ASSUME_NONNULL_END
