//
//  SCLibraryViewController.h
//  SpotifyClone
//
//  音乐库首页控制器（MVC 架构中的 Controller 层，对照实机截图 12ab5531...jpg）：
//  - 架构职责：作为底部 Tab 2「音乐库」导航栈的根控制器，聚合展示当前用户维度下的多源本地数据与入口；
//    通过 SCLibraryManager / SCDownloadManager（WCDB 多账号隔离）并发拉取 6 类数据后统一建模展示。
//  - 核心功能：顶部头像 +「音乐库」+ 搜索跳转 + 新建歌单(+)；单选筛选胶囊（歌单 / 艺人 + 圆形 ✕ 重置）；
//    排序切换（最近播放 / 按名称）与布局切换（单列列表 / 双列网格）；置顶「我喜欢的歌曲」与「本地离线下载」、
//    自建/收藏歌单、已关注艺人、由播放历史提取的最近听的艺人（最多 5 个）及底部快捷入口。
//  - 主要调用方：SCMainTabBarController（装配并注入 onAvatarTap）。
//  - 主要被调用方：SCLibraryManager、SCDownloadManager、SCUserManager、SCSongActionHelper 及歌单/艺人/下载详情页。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface SCLibraryViewController : UIViewController

/// 点击左上角头像按钮时的回调（由外层容器注入，用于呼出左侧用户抽屉）
/// @note 使用 copy 将栈上 Block 复制到堆区延长生命周期，nullable 允许外部不绑定
@property (nonatomic, copy, nullable) dispatch_block_t onAvatarTap;

@end

NS_ASSUME_NONNULL_END
