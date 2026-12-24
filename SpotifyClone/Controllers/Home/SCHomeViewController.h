//
//  SCHomeViewController.h
//  SpotifyClone
//
//  Spotify 原生首页控制器（MVC 架构中的 Controller 层）：
//  - 架构职责：作为底部 Tab 0「首页」导航栈的根控制器，协调顶部筛选胶囊栏与首页瀑布流内容展示；
//    不直接发裸网络请求或操作数据库，而是通过 SCMusicService 拉取在线推荐流、通过 SCLibraryManager
//    读取本地 WCDB 已关注艺人，再交由 SCMusicPlayerManager 触发音频播放。
//  - 核心布局：严格使用 UICollectionView + UICollectionViewCompositionalLayout 实现多风格混排
//    （2 列快捷歌单网格、连续横滑卡片、三连头像电台卡、关注中单列发布大卡片与底部加载更多 Footer）。
//  - 顶部交互：固定用户头像（触发 onAvatarTap 呼出侧边抽屉）+ 联动筛选胶囊
//    （全部 / [音乐 → 弹簧展开 关注中] / 播客 / 有声书）。
//  - 主要调用方：SCMainTabBarController（装配进 UINavigationController 并注入 onAvatarTap）。
//  - 主要被调用方：SCMusicService、SCLibraryManager、SCMusicPlayerManager、SCUserManager 及各详情页控制器。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface SCHomeViewController : UIViewController

/// 点击左上角头像按钮时的回调（由外层容器注入，用于打开左侧用户抽屉）
/// @note 使用 copy 修饰 Block 属性：ARC 下栈区 Block 需拷贝至堆区，避免作用域结束后悬垂失效；nullable 表示可不设置
@property (nonatomic, copy, nullable) dispatch_block_t onAvatarTap;

/// 供外部入口（如音乐库「添加播客」）直接切换首页顶部筛选频道（0:全部 1:音乐 2:关注中 3:播客 4:有声书）
- (void)selectFilterIndex:(NSInteger)index;

@end

NS_ASSUME_NONNULL_END
