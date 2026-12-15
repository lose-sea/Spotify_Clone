//
//  SCCreateSheetView.h
//  SpotifyClone
//
//  【架构定位】：View 层（通用悬浮菜单组件）
//  - 所属模块：Views/Common
//  - 调用关系：由主框架控制器（如 SCMainTabBarController）在用户点击底部第 5 个「创建(+)」Tab 时实例化并调用 showInView:aboveAnchorView: 展示；内部通过回调 Block 将用户选择回传给调用方处理（如唤起新建歌单弹窗或提示暂未支持）。
//
//  点击底部第 5 个「创建(+)」Tab 弹出的悬浮深灰圆角菜单（1:1 对照实机截图）：
//  - 4 个入口：歌单 / 共建歌单 / 共享合辑 / Jam
//  - 遮罩停在 TabBar 上方，让底栏 4 个 Tab 保持清晰可见，同时第 5 个 Tab 变为白底黑 × 圆形关闭按钮
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// 「创建(+)」悬浮半透明菜单视图，负责展示创建入口并执行弹簧入场/退场动画
@interface SCCreateSheetView : UIView

/// 点击「歌单」行时触发的回调（使用 copy 修饰将栈区 Block 拷贝至堆区，避免异步回调时悬垂指针）
@property (nonatomic, copy, nullable) dispatch_block_t onCreatePlaylistTap;
/// 点击暂未支持的功能行（共建歌单 / 共享合辑 / Jam）时触发，回传功能名称字符串
@property (nonatomic, copy, nullable) void (^onUnsupportedTap)(NSString *featureName);
/// 菜单开始关闭退场时触发的回调（常用于通知 TabBar 将关闭按钮复位为「+」图标）
@property (nonatomic, copy, nullable) dispatch_block_t onDismiss;

/// 将菜单添加到父视图并锚定在 TabBar 顶部上方，随后执行弹簧入场动画（必须在主线程调用）
/// @param parentView 承载本菜单的父容器视图（通常为 TabBarController.view）
/// @param tabBar 底部锚点视图（TabBar），遮罩底边会紧贴其顶部，确保 TabBar 始终位于最前且可点击关闭
- (void)showInView:(UIView *)parentView aboveAnchorView:(UIView *)tabBar;

/// 执行退场淡出与下移动画，并在动画完成后从父视图移除自身（内置防重入保护）
- (void)dismiss;

@end

NS_ASSUME_NONNULL_END
