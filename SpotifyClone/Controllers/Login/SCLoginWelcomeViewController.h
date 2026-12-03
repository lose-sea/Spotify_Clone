//
//  SCLoginWelcomeViewController.h
//  SpotifyClone
//
//  一体化登录 / 注册页（参考 Spotify_MusicPlayer 单页卡片式设计）：
//  - 顶部 Spotify 标志性深翠绿微光渐变 + 原版绿色声波 Logo + 标题/副标题
//  - 居中大圆角卡片内支持「登录 / 注册」双 Tab + 绿色短指示条平滑切换
//  - 注册态动态展开「再次确认密码」与「邮箱（选填）」输入框，接入 WCDB 多账号加盐哈希存储
//  - 提供 Facebook / Apple / Google 胶囊占位入口与「游客登录」入口
//

#import <UIKit/UIKit.h>
#import "../../Models/SCUserModel.h"

NS_ASSUME_NONNULL_BEGIN

@interface SCLoginWelcomeViewController : UIViewController

/// 正式账号登录或注册成功回调（由 SCAppCoordinator 刷新数据并切换至主界面）
@property (nonatomic, copy, nullable) void (^onAuthSuccess)(SCUserModel *user, BOOL isRegister);

/// 点击「游客登录」回调（由 SCAppCoordinator 激活本地游客并进入主界面）
@property (nonatomic, copy, nullable) dispatch_block_t onGuestContinueTap;

@end

NS_ASSUME_NONNULL_END
