//
//  SCMediaCardCell.h
//  SpotifyClone
//
//  【架构定位】：View 层（首页及通用媒体流复用 Cell 与分区头集合）
//  - 所属模块：Views/Common
//  - 调用关系：主要由首页数据源（SCHomeDataSource）及搜索/发现模块在 UICollectionViewCompositionalLayout 中注册与复用，通过 configureWith... 方法接收 Model 或展示数据，并通过 Block 回调（onMoreTap / onActionTap）将交互事件回传给 Controller。
//
//  首页 CompositionalLayout 复用组件集合：
//  - SCQuickAccessCell（2 列 56pt 快速访问卡）
//  - SCMediaCardCell（横滑方形歌单/专辑卡 & 圆形艺人卡）
//  - SCHomeSongRowCell（开始收听 / 热播歌曲行，在播歌名变 Spotify 绿）
//  - SCSectionHeaderView（分区标题头）
//

#import <UIKit/UIKit.h>
#import "../../Models/SCSongModel.h"

NS_ASSUME_NONNULL_BEGIN

/// 首页顶部 2 列网格「快速访问」小卡片（左侧正方形封面 + 右侧最多两行标题）
@interface SCQuickAccessCell : UICollectionViewCell
/// 绑定快速访问卡片数据（主线程调用）
/// @param title 卡片标题（如歌单名、已点赞歌曲等）
/// @param imageURL 封面图片 URL 字符串，可为空
- (void)configureWithTitle:(NSString *)title imageURL:(nullable NSString *)imageURL;
@end

/// 横向滚动通用媒体卡片（同时支持方形歌单/专辑封面与正圆形艺人头像两种模式）
@interface SCMediaCardCell : UICollectionViewCell
/// 绑定媒体卡片数据并切换方形/圆形样式（主线程调用）
/// @param title 主标题（歌单名 / 专辑名 / 艺人名）
/// @param subtitle 副标题，为空时自动隐藏（如艺人卡片通常无副标题）
/// @param imageURL 封面或头像 URL 字符串
/// @param isCircle YES 表示正圆艺人头像且文字居中；NO 表示 6pt 圆角方形封面且文字左对齐
- (void)configureWithTitle:(NSString *)title
                  subtitle:(nullable NSString *)subtitle
                  imageURL:(nullable NSString *)imageURL
                  isCircle:(BOOL)isCircle;
@end

/// 首页「开始收听 / 热播歌曲」单行歌曲 Cell（48pt 封面 + 歌名/歌手 + 右侧更多按钮）
@interface SCHomeSongRowCell : UICollectionViewCell
/// 点击右侧「···」更多按钮时的回调（copy 修饰防止 Block 释放异常）
@property (nonatomic, copy, nullable) dispatch_block_t onMoreTap;
/// 绑定歌曲模型与当前播放高亮状态（主线程调用）
/// @param song 歌曲数据模型
/// @param isCurrentPlaying 是否为当前正在播放的歌曲，YES 时歌名添加「♫」前缀并高亮为 Spotify 绿
- (void)configureWithSong:(SCSongModel *)song isCurrentPlaying:(BOOL)isCurrentPlaying;
@end

/// CompositionalLayout 通用分区头视图（支持可选主标题、上方小字副标题与右侧操作按钮）
@interface SCSectionHeaderView : UICollectionReusableView
/// 点击右侧操作按钮（如「显示全部」）时的回调
@property (nonatomic, copy, nullable) dispatch_block_t onActionTap;
/// 配置分区头文案与操作按钮显隐（主线程调用）
/// @param title 主标题文案
/// @param subtitle 顶部辅助副标题（为空时自动隐藏）
/// @param actionTitle 右侧操作按钮文案（为空时隐藏按钮）
- (void)configureWithTitle:(NSString *)title
                  subtitle:(nullable NSString *)subtitle
               actionTitle:(nullable NSString *)actionTitle;
@end

NS_ASSUME_NONNULL_END
