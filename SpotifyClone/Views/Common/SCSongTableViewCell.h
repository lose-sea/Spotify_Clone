//
//  SCSongTableViewCell.h
//  SpotifyClone
//
//  【架构定位】：View 层与公共交互辅助类
//  - 所属模块：Views/Common
//  - 调用关系：SCSongTableViewCell 被搜索结果页、歌单详情页、艺人详情页、音乐库、播放历史等 UITableView 页面广泛复用；SCSongActionHelper 将歌曲「更多操作菜单」与「新建歌单弹窗」从各 ViewController 中抽离复用，内部协调 SCLibraryManager、SCMusicPlayerManager 与 SCDownloadManager。
//
//  全项目通用的 Spotify 风格歌曲列表行（64pt 高度，带在播绿字、离线标识与更多菜单按钮）。
//

#import <UIKit/UIKit.h>
#import "../../Models/SCSongModel.h"
#import "../../Models/SCPlaylistModel.h"

NS_ASSUME_NONNULL_BEGIN

/// 全项目通用歌曲列表行 Cell（支持可选序号列、48pt 封面、离线/VIP 标识、在播绿字与更多按钮）
@interface SCSongTableViewCell : UITableViewCell

/// 点击右侧「···」按钮时触发的回调（由外部 ViewController 绑定并唤起 SCSongActionHelper）
@property (nonatomic, copy, nullable) dispatch_block_t onMoreTap;

/// 配置歌曲行展示内容（主线程调用）
/// @param song 歌曲模型
/// @param indexNumber 序号（>0 时在封面左侧显示排名序号，适用于艺人热门/专辑曲目；<=0 时隐藏序号列）
/// @param isCurrentPlaying 是否为当前正在播放曲目（YES 时歌名带「♫」前缀并显示 Spotify 绿）
/// @param isOffline 是否已缓存离线音频（YES 时副标题拼接「↓ 已下载」标识）
- (void)configureWithSong:(SCSongModel *)song
                    index:(NSInteger)indexNumber // >0 时显示序号（艺人热门/专辑）
         isCurrentPlaying:(BOOL)isCurrentPlaying
               isOffline:(BOOL)isOffline;

@end

/// 歌曲公共操作菜单与新建歌单弹窗辅助类（无状态工具类，全部为类方法）
@interface SCSongActionHelper : NSObject

/// 弹出统一歌曲更多菜单（喜欢、下一首播放、加入自建歌单、下载离线音频）
/// @param song 目标歌曲模型
/// @param viewController 负责 present ActionSheet 的宿主控制器
/// @param removablePlaylistId 若当前处于某个自建歌单详情页，传入该歌单 ID 以追加「从此歌单移除」破坏性选项；否则传 nil
/// @param onUpdated 数据发生变更（收藏/取消喜欢/移除歌曲）后的主线程刷新回调
+ (void)presentActionsForSong:(SCSongModel *)song
           fromViewController:(UIViewController *)viewController
          removablePlaylistId:(nullable NSString *)removablePlaylistId
                    onUpdated:(nullable dispatch_block_t)onUpdated;

/// 弹出新建歌单输入框并持久化至 WCDB（主线程调用，内部异步写入后在主线程执行 completion）
/// @param viewController 负责 present Alert 的宿主控制器
/// @param completion 创建完成回调，创建成功返回新建歌单模型，取消或名称非法返回 nil
+ (void)presentCreatePlaylistAlertFromViewController:(UIViewController *)viewController
                                          completion:(nullable void (^)(SCPlaylistModel * _Nullable created))completion;

@end

NS_ASSUME_NONNULL_END
