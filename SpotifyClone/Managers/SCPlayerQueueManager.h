//
//  SCPlayerQueueManager.h
//  SpotifyClone
//
//  【架构层：Manager 业务管理层（播放器子模块）】
//  职责：纯内存的播放队列维护与播放模式状态机（顺序循环 / 随机播放 / 单曲循环）。
//  设计思路：将队列下标计算、插队/删歌游标修正、随机防重复抽样与 AVPlayer 媒体控制解耦，
//            由 SCMusicPlayerManager 持有并对外暴露只读接口，方便队列页展示与单元测试。
//

#import <Foundation/Foundation.h>
#import "../Models/SCSongModel.h"

NS_ASSUME_NONNULL_BEGIN

/// 播放模式枚举（按此顺序轮换）
typedef NS_ENUM(NSInteger, SCPlayMode) {
    SCPlayModeSequential = 0, // 列表顺序循环播放
    SCPlayModeShuffle    = 1, // 随机播放（保证多首歌时不连续重复当前曲目）
    SCPlayModeRepeatOne  = 2  // 单曲循环（仅影响自动播完切歌；手动点击下一曲仍可切走）
};

@interface SCPlayerQueueManager : NSObject

/// 当前播放队列只读快照（getter 返回不可变副本，防止外部直接修改内部可变数组）
@property (nonatomic, copy, readonly) NSArray<SCSongModel *> *queue;
/// 当前曲目在队列中的下标（空队列或当前曲目不属于待播歌单时为 -1）
@property (nonatomic, assign, readonly) NSInteger currentIndex;
/// 当前播放模式
@property (nonatomic, assign) SCPlayMode playMode;
/// 根据 currentIndex 映射得到的当前歌曲模型（越界或空队列时返回 nil）
@property (nonatomic, strong, readonly, nullable) SCSongModel *currentSong;

/// 替换整个播放队列并设置起始播放下标（自动钳制越界下标）
- (void)setQueue:(NSArray<SCSongModel *> *)songs startIndex:(NSInteger)index;
/// 只准备随机队列，不触发播放。当前曲目不在歌单时，下一首从整张歌单中抽取。
- (void)prepareShuffleWithSongs:(NSArray<SCSongModel *> *)songs keepingCurrentSong:(nullable SCSongModel *)currentSong;
/// 将歌曲插入到“当前曲目的下一首”位置（常用于“下一首播放”功能）
- (void)insertNextSong:(SCSongModel *)song;
/// 从队列中移除指定下标曲目，并同步修正 currentIndex 防止指向错位或越界
- (void)removeSongAtIndex:(NSInteger)index;
/// 手动选中队列中指定下标的曲目并返回该歌曲模型
- (nullable SCSongModel *)selectSongAtIndex:(NSInteger)index;
/// 推进到下一曲（isAutomatic 区分“自然播完自动切歌”与“用户手动点击下一首”）
- (nullable SCSongModel *)advanceToNextSongAutomatic:(BOOL)isAutomatic;
/// 回退到上一曲（随机模式下同样随机抽取非当前曲目；顺序模式下使用防负值取模回绕）
- (nullable SCSongModel *)stepToPreviousSong;
/// 按 顺序 -> 随机 -> 单曲循环 顺序轮换播放模式并返回新模式
- (SCPlayMode)cyclePlayMode;

@end

NS_ASSUME_NONNULL_END
