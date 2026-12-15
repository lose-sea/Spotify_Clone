//
//  SCSearchViewController.h
//  SpotifyClone
//
//  搜索页控制器（MVC 架构中的 ViewController 层，对应底部 Tab 栏第 2 项）：
//  - 对照实机截图（411af25c...jpg & 88c89029...jpg & 联想/筛选态截图）：
//    - 默认浏览态：2 列彩色浏览分类卡片 + 横向「发现新内容」+ 更多分类（UICollectionViewCompositionalLayout）
//    - 激活态首页：WCDB 持久化搜索历史（左滑单条删除 / 清空 / 点击重搜）
//    - 实时联想态：320ms 防抖 + /search/suggest 与艺人/歌单并发混合预览
//    - 筛选结果态：自动取消旧请求 + /cloudsearch（歌曲/艺人/歌单/专辑 4 分类 + 分页 + 真实错误态）
//  - 主要调用方：SCMainTabBarController（作为搜索 Tab 根视图控制器）
//  - 主要依赖：SCSearchService（搜索网络请求）、SCMusicService（浏览区封面池）、
//             SCLibraryManager（历史与收藏状态）、SCMusicPlayerManager（点播歌曲）
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// 搜索主页面控制器（内含浏览态容器与全屏激活搜索态浮层）
@interface SCSearchViewController : UIViewController

/// 点击左上角用户头像时的回调（使用 copy 修饰 Block 以将其从栈区拷贝至堆区，避免野指针；由主 Tab 容器注入以弹出侧边抽屉）
@property (nonatomic, copy, nullable) dispatch_block_t onAvatarTap;

@end

NS_ASSUME_NONNULL_END
