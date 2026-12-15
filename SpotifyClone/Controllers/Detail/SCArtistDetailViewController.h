//
//  SCArtistDetailViewController.h
//  SpotifyClone
//
//  艺人详情页控制器（MVC 架构中的 Detail ViewController 层）：
//  - 职责：展示艺人顶部大图渐变、3 行可点击展开简介、关注/取消关注按钮、
//         「热门歌曲」（最多前 10 首）与「专辑与单曲」（带 56×56 封面及年份类型）两大分区
//  - 主要调用方：主页、搜索页、音乐库页、播放器菜单通过导航栈 Push 进入
//  - 主要依赖：SCMusicService（拉取艺人详情/热门歌曲/专辑）、SCLibraryManager（艺人关注状态）、
//             SCMusicPlayerManager（播放热门曲目）、SCAlbumDetailViewController（点击专辑跳转）
//

#import <UIKit/UIKit.h>
#import "../../Models/SCArtistModel.h"

NS_ASSUME_NONNULL_BEGIN

/// 艺人详情页控制器
@interface SCArtistDetailViewController : UIViewController

/// 使用艺人基础模型初始化控制器（进入页面后异步请求热门歌曲、专辑与完整简介）
/// @param artist 列表页传入的艺人模型（至少包含 artistId）
- (instancetype)initWithArtist:(SCArtistModel *)artist;

@end

NS_ASSUME_NONNULL_END
