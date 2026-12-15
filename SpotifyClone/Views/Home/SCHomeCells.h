//
//  SCHomeCells.h
//  SpotifyClone
//
//  【架构定位】：View 层（首页专属视觉卡片 Cell 集合）
//  - 所属模块：Views/Home
//  - 调用关系：专供首页数据源 SCHomeDataSource 在 UICollectionViewCompositionalLayout 中注册与复用，用于高还原度呈现 Spotify 首页的标签媒体卡、彩色电台卡、圆形艺人卡与「关注中」最新发布大卡片。
//
//  首页特色 CompositionalLayout 复用 Cell 集合（参考 Spotify_product 视觉体系）：
//  1. SCHomeTagMediaCardCell - 方形大封面卡片（支持封面下方「专辑 / EP」类型标签）
//  2. SCHomeRadioCardCell    - Spotify 标志性彩色「推荐电台」卡片（三连真实圆形艺人头像）
//  3. SCHomeArtistCircleCell - 正圆形艺人肖像卡片
//  4. SCHomeReleaseCardCell  - 「关注中」单列最新发布彩色大卡片（动态封面取色 + 试听/收藏/播放）
//

#import <UIKit/UIKit.h>
#import "../../Models/SCSongModel.h"

NS_ASSUME_NONNULL_BEGIN

/// 首页方形大封面卡片（支持封面下方展示「专辑 / 单曲」等分类标签、主标题与副标题）
@interface SCHomeTagMediaCardCell : UICollectionViewCell
/// 绑定标签媒体卡片数据（主线程调用）
/// @param title 主标题
/// @param subtitle 副标题（为空时自动隐藏）
/// @param tagText 封面下方类型标签文案（如「专辑」「单曲」，为空时自动隐藏）
/// @param imageURL 封面 URL 字符串
- (void)configureWithTitle:(NSString *)title
                  subtitle:(nullable NSString *)subtitle
                   tagText:(nullable NSString *)tagText
                  imageURL:(nullable NSString *)imageURL;
@end

/// Spotify 标志性彩色「推荐电台」卡片（纯色圆角背景 + 角落电台标识 + 中央三连重叠圆形头像 + 底部描述）
@interface SCHomeRadioCardCell : UICollectionViewCell
/// 绑定推荐电台卡片数据（主线程调用）
/// @param artistName 卡片左下角加粗叠加展示的艺人名称
/// @param desc 卡片下方描述文案（最多两行）
/// @param centerURL 中央主艺人头像 URL
/// @param leftURL 左侧辅助头像 URL（为空时兜底使用 centerURL）
/// @param rightURL 右侧辅助头像 URL（为空时兜底使用 centerURL）
/// @param cardColor 电台卡片背景主题色
- (void)configureWithArtistName:(NSString *)artistName
                    description:(NSString *)desc
                 centerImageURL:(nullable NSString *)centerURL
                   leftImageURL:(nullable NSString *)leftURL
                  rightImageURL:(nullable NSString *)rightURL
                      cardColor:(UIColor *)cardColor;
@end

/// 首页正圆形艺人头像卡片（头像圆形裁剪 + 下方居中艺人名称）
@interface SCHomeArtistCircleCell : UICollectionViewCell
/// 绑定艺人头像与名称（主线程调用）
/// @param name 艺人名称
/// @param imageURL 艺人头像 URL 字符串
- (void)configureWithName:(NSString *)name imageURL:(nullable NSString *)imageURL;
@end

/// 「关注中」Tab 单列最新发布大卡片（支持封面主色提取背景 + 试听胶囊 / 收藏 / 播放 / 更多操作）
@interface SCHomeReleaseCardCell : UICollectionViewCell
/// 点击「试听单曲」或右下角圆形播放按钮时的回调
@property (nonatomic, copy, nullable) dispatch_block_t onPlayTap;
/// 点击「喜欢/取消喜欢」按钮时的回调
@property (nonatomic, copy, nullable) dispatch_block_t onLikeTap;
/// 点击右上角竖向「···」更多菜单按钮时的回调
@property (nonatomic, copy, nullable) dispatch_block_t onMoreTap;

/// 绑定新歌发布卡片数据与初始背景色（主线程调用；封面加载完成后会提取暗色主色调覆盖背景）
/// @param song 发布的单曲模型
/// @param fallbackColor 封面未加载完成或取色失败时使用的兜底背景色
/// @param isLiked 当前歌曲是否已被收藏（控制绿色勾选与加号图标切换）
- (void)configureWithSong:(SCSongModel *)song
            fallbackColor:(UIColor *)fallbackColor
                  isLiked:(BOOL)isLiked;
@end

NS_ASSUME_NONNULL_END
