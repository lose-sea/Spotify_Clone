//
//  SCPlayerQueueManager.h
//  SpotifyClone
//
//  播放队列与播放模式（顺序 / 随机 / 单曲循环）状态管理器。
//

#import <Foundation/Foundation.h>
#import "../Models/SCSongModel.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, SCPlayMode) {
    SCPlayModeSequential = 0,
    SCPlayModeShuffle    = 1,
    SCPlayModeRepeatOne  = 2
};

@interface SCPlayerQueueManager : NSObject

@property (nonatomic, copy, readonly) NSArray<SCSongModel *> *queue;
@property (nonatomic, assign, readonly) NSInteger currentIndex;
@property (nonatomic, assign) SCPlayMode playMode;
@property (nonatomic, strong, readonly, nullable) SCSongModel *currentSong;

- (void)setQueue:(NSArray<SCSongModel *> *)songs startIndex:(NSInteger)index;
- (void)insertNextSong:(SCSongModel *)song;
- (void)removeSongAtIndex:(NSInteger)index;
- (nullable SCSongModel *)selectSongAtIndex:(NSInteger)index;
- (nullable SCSongModel *)advanceToNextSongAutomatic:(BOOL)isAutomatic;
- (nullable SCSongModel *)stepToPreviousSong;
- (SCPlayMode)cyclePlayMode;

@end

NS_ASSUME_NONNULL_END
