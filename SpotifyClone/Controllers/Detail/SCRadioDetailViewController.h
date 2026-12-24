//
//  SCRadioDetailViewController.h
//  SpotifyClone
//
//  播客 / 有声书节目详情与分集播放页控制器。
//  - 复用 SCMusicPlayerManager 播放节目分集（每期节目的 mainSong.id 映射为 SCSongModel）。
//  - 支持封面主色渐变头部、本地 WCDB 订阅收藏、分页加载更多节目、喜欢/下载/更多操作。
//

#import <UIKit/UIKit.h>
#import "../../Models/SCRadioModel.h"

NS_ASSUME_NONNULL_BEGIN

@interface SCRadioDetailViewController : UIViewController

/// 使用播客/有声书电台模型初始化详情页
- (instancetype)initWithRadio:(SCRadioModel *)radio;

@end

NS_ASSUME_NONNULL_END
