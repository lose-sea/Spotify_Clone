//
//  SCMainTabBarController.h
//  SpotifyClone
//
//  【架构定位】MVC - Controller 层（主界面根 TabBar 容器）
//  【核心功能】主界面 5-Tab 定制容器（主页 / 搜索 / 音乐库 / Premium / 创建(+)）：
//  - 拦截第 5 个「创建(+)」Tab，原地弹出 SCCreateSheetView 新建歌单浮层，不切换当前内容页
//  - 全局常驻悬浮 SCMiniPlayerView，切页不打断播放，点击弹出 SCFullPlayerViewController
//  - 提供跨 Tab 在当前激活导航栈推入二级详情页的能力
//  【调用关系】
//  - 外层被 SCDrawerContainerViewController 持有作为 mainViewController；
//  - 内部各 Tab 通过 onAvatarTap 触发 onRequestOpenDrawer 打开左侧抽屉；
//  - SCAppCoordinator 通过 pushViewControllerInActiveTab: 响应抽屉菜单跳转。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface SCMainTabBarController : UITabBarController

/// 任意主 Tab 点击左上角头像时回调，由 SCDrawerContainerViewController / SCAppCoordinator 展开侧边抽屉
@property (nonatomic, copy, nullable) dispatch_block_t onRequestOpenDrawer;

/// 从当前激活 Tab 的导航栈推入二级页面（供左侧抽屉菜单及创建歌单后统一跳转）
/// @param viewController 待推入的二级页面控制器（如 SCPlaylistDetailViewController 等）
- (void)pushViewControllerInActiveTab:(UIViewController *)viewController;

@end

NS_ASSUME_NONNULL_END
