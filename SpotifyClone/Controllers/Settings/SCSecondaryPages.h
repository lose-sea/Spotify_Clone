//
//  SCSecondaryPages.h
//  SpotifyClone
//
//  抽屉入口二级页面集合（MVC 架构中的 Controller 层），将三个强关联的个人/辅助页面聚合在同一模块：
//  1. SCRecentPlayViewController：最近播放历史页（从 WCDB 读取当前用户的播放历史记录）
//  2. SCSettingsViewController：设置和隐私页（展示账号/API/主题/版本信息，支持清理 SDWebImage 磁盘缓存与退出登录）
//  3. SCProfileViewController：个人资料页（1:1 还原 Spotify 原生深色渐变资料卡、粉丝/关注统计及用户自建歌单管理）
//
//  主要调用方：侧边抽屉控制器（SCDrawerViewController）或首页/导航控制器通过 push 路由跳转，
//             其中跨页面路由（如个人资料页点击齿轮打开设置、设置页点击退出登录）通过 Block 回调解耦给上层容器处理。
//

#import <UIKit/UIKit.h>
#import "../../Models/SCUserModel.h"

NS_ASSUME_NONNULL_BEGIN

/// 「最近播放」二级页面：展示当前用户（按 userId 隔离）本地 WCDB 记录的最近播放歌曲列表。
@interface SCRecentPlayViewController : UIViewController
@end

/// 「设置和隐私」二级页面：支持多账号添加/一键切换、API 地址配置、图片缓存清理及退出登录入口。
@interface SCSettingsViewController : UIViewController
/// 点击“添加账号”行时触发，由上层协调器弹出登录/注册页
@property (nonatomic, copy, nullable) dispatch_block_t onAddAccountTap;
/// 点击其他已添加账号行时触发，由上层协调器切换账号并重置主界面
@property (nonatomic, copy, nullable) void (^onSwitchAccount)(SCUserModel *account);
/// 点击“退出登录”行时触发的回调，使用 copy 修饰以将栈 Block 安全拷贝至堆区，由外层路由容器决定如何切换回登录流。
@property (nonatomic, copy, nullable) dispatch_block_t onLogoutTap;
@end

/// 「个人资料」二级页面：展示渐变背景资料头、头像首字母、关注统计与用户自建歌单列表。
@interface SCProfileViewController : UIViewController
/// 点击操作栏齿轮图标时触发的跨路由跳转回调；若未设置，则默认在当前导航栈内直接 push SCSettingsViewController。
@property (nonatomic, copy, nullable) dispatch_block_t onOpenSettingsTap;
@end

NS_ASSUME_NONNULL_END
