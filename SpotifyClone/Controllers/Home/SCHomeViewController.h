//
//  SCHomeViewController.h
//  SpotifyClone
//
//  Spotify 原生首页（严格使用 UICollectionView + UICollectionViewCompositionalLayout）：
//  顶部固定头像（呼出侧边抽屉）+ 5 个筛选 Chip（全部 / 音乐 / 关注中 / 播客 / 有声书），
//  真实接入本地网易云 API 推荐歌单、新歌、热门艺人、新碟与排行榜。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface SCHomeViewController : UIViewController

@property (nonatomic, copy, nullable) dispatch_block_t onAvatarTap;

@end

NS_ASSUME_NONNULL_END
