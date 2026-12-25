//
//  SCLoginWelcomeViewController.h
//  SpotifyClone
//
//  【架构定位】MVC - Controller 层（主入口一体化登录/注册控制器）
//  【核心功能】一体化登录 / 注册页（参考 Spotify_MusicPlayer 单页卡片式设计）：
//  - 顶部 Spotify 标志性深翠绿微光渐变 + 原版绿色声波 Logo + 标题/副标题
//  - 居中大圆角卡片内支持「登录 / 注册」双 Tab + 绿色短指示条平滑切换
//  - 注册态动态展开「再次确认密码」与「邮箱（选填）」输入框，接入 WCDB 多账号加盐哈希存储
//  - 提供 Apple / Google 胶囊占位入口、「演示账号一键登录」与「游客登录」入口
//  【调用关系】
//  - 下游调用 SCUserManager 执行本地 WCDB 账号校验、注册与演示账号初始化；
//  - 上游通过 onAuthSuccess / onGuestContinueTap Block 通知 SCAppCoordinator 切换主界面根控制器。
//

#import <UIKit/UIKit.h>
#import "../../Models/SCUserModel.h"

NS_ASSUME_NONNULL_BEGIN

@interface SCLoginWelcomeViewController : UIViewController

/// 正式账号登录或注册成功回调（由 SCAppCoordinator 刷新数据并切换至主界面）
/// @param user 登录或注册成功后的用户模型
/// @param isRegister YES 表示新注册，NO 表示登录或演示账号登录
@property (nonatomic, copy, nullable) void (^onAuthSuccess)(SCUserModel *user, BOOL isRegister);

/// 点击「游客登录」回调（由 SCAppCoordinator 激活本地游客并进入主界面）
@property (nonatomic, copy, nullable) dispatch_block_t onGuestContinueTap;

/// 标记是否从侧边抽屉「添加账号」弹窗进入（YES 时左上角展示关闭按钮且保留原账号会话）
@property (nonatomic, assign) BOOL isAddAccountMode;

/// 添加账号模式下点击左上角关闭按钮的回调
@property (nonatomic, copy, nullable) dispatch_block_t onCancelTap;

@end

NS_ASSUME_NONNULL_END
