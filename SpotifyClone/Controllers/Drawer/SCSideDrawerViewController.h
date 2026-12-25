//
//  SCSideDrawerViewController.h
//  SpotifyClone
//
//  【架构定位】MVC - Controller 层（左侧滑出抽屉菜单控制器）
//  【核心功能】左侧滑出个人菜单（对照实机截图 02b9dbf5...jpg / d580f317...jpg）：
//  - 展示当前登录用户/游客头像、昵称与身份副标题，并监听账号切换通知自动刷新
//  - 集中提供个人资料、收听统计信息、最近播放、下载内容、设置与退出登录等二级功能入口
//  【调用关系】被 SCDrawerContainerViewController 作为左侧抽屉子控制器持有；
//  菜单项点击通过 onMenuAction Block 上报给 SCAppCoordinator 统一关闭抽屉并完成页面跳转或登出。
//

#import <UIKit/UIKit.h>
#import "../../Models/SCUserModel.h"

NS_ASSUME_NONNULL_BEGIN

/// 侧边抽屉支持路由的菜单动作枚举
typedef NS_ENUM(NSInteger, SCDrawerMenuAction) {
    SCDrawerMenuActionProfile = 0,     ///< 点击顶部个人资料卡片（查看个人资料）
    SCDrawerMenuActionAddAccount,      ///< 点击「添加账号」进入登录/注册弹窗
    SCDrawerMenuActionListeningStats,  ///< 点击「收听统计信息」菜单行
    SCDrawerMenuActionRecentPlays,     ///< 点击「最近播放」菜单行
    SCDrawerMenuActionDownloads,       ///< 点击「下载内容」菜单行
    SCDrawerMenuActionSettings,        ///< 点击「设置和隐私」菜单行
    SCDrawerMenuActionMessages,        ///< 点击「消息 / 新消息」入口
    SCDrawerMenuActionFriends,         ///< 点击「好友与动态」入口
    SCDrawerMenuActionListenRooms,     ///< 点击「一起听房间」入口
    SCDrawerMenuActionLogout           ///< 点击底部「退出登录」按钮
};

@interface SCSideDrawerViewController : UIViewController

/// 菜单功能项、添加账号或退出登录点击回调（由 SCAppCoordinator 统一处理路由与状态切换）
@property (nonatomic, copy, nullable) void (^onMenuAction)(SCDrawerMenuAction action);

/// 点击已添加账号列表中某一账号行时触发（由 SCAppCoordinator 统一执行切换并重置主界面）
@property (nonatomic, copy, nullable) void (^onSwitchAccount)(SCUserModel *account);

/// 从 SCUserManager 同步读取当前账号信息并刷新抽屉内头像、昵称及身份文案
- (void)refreshUserInfo;

@end

NS_ASSUME_NONNULL_END
