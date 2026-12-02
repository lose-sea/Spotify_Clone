//
//  SCPlayerQueueManager.m
//  SpotifyClone
//

#import "SCPlayerQueueManager.h"

@interface SCPlayerQueueManager ()
@property (nonatomic, strong) NSMutableArray<SCSongModel *> *mutableQueue;
@property (nonatomic, assign, readwrite) NSInteger currentIndex;
@end

@implementation SCPlayerQueueManager

- (instancetype)init {
    self = [super init];
    if (self) {
        _mutableQueue = [NSMutableArray array];
        _currentIndex = -1;
        _playMode = SCPlayModeSequential;
    }
    return self;
}

- (NSArray<SCSongModel *> *)queue {
    return [self.mutableQueue copy];
}

- (nullable SCSongModel *)currentSong {
    if (self.currentIndex >= 0 && self.currentIndex < (NSInteger)self.mutableQueue.count) {
        return self.mutableQueue[self.currentIndex];
    }
    return nil;
}

- (void)setQueue:(NSArray<SCSongModel *> *)songs startIndex:(NSInteger)index {
    [self.mutableQueue removeAllObjects];
    if (songs.count > 0) {
        [self.mutableQueue addObjectsFromArray:songs];
        self.currentIndex = MAX(0, MIN(index, (NSInteger)songs.count - 1));
    } else {
        self.currentIndex = -1;
    }
}

- (void)insertNextSong:(SCSongModel *)song {
    if (!song) return;
    if (self.mutableQueue.count == 0) {
        [self.mutableQueue addObject:song];
        self.currentIndex = 0;
        return;
    }
    NSInteger insertIdx = MIN((NSInteger)self.mutableQueue.count, self.currentIndex + 1);
    [self.mutableQueue insertObject:song atIndex:insertIdx];
}

- (void)removeSongAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)self.mutableQueue.count) return;
    [self.mutableQueue removeObjectAtIndex:index];
    if (self.mutableQueue.count == 0) {
        self.currentIndex = -1;
    } else if (index < self.currentIndex) {
        self.currentIndex -= 1;
    } else if (self.currentIndex >= (NSInteger)self.mutableQueue.count) {
        self.currentIndex = (NSInteger)self.mutableQueue.count - 1;
    }
}

- (nullable SCSongModel *)selectSongAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)self.mutableQueue.count) return nil;
    self.currentIndex = index;
    return self.currentSong;
}

- (nullable SCSongModel *)advanceToNextSongAutomatic:(BOOL)isAutomatic {
    if (self.mutableQueue.count == 0) return nil;
    if (isAutomatic && self.playMode == SCPlayModeRepeatOne) {
        return self.currentSong;
    }
    if (self.playMode == SCPlayModeShuffle && self.mutableQueue.count > 1) {
        NSInteger nextIdx = self.currentIndex;
        while (nextIdx == self.currentIndex) {
            nextIdx = (NSInteger)arc4random_uniform((uint32_t)self.mutableQueue.count);
        }
        self.currentIndex = nextIdx;
        return self.currentSong;
    }
    self.currentIndex = (self.currentIndex + 1) % (NSInteger)self.mutableQueue.count;
    return self.currentSong;
}

- (nullable SCSongModel *)stepToPreviousSong {
    if (self.mutableQueue.count == 0) return nil;
    if (self.playMode == SCPlayModeShuffle && self.mutableQueue.count > 1) {
        return [self advanceToNextSongAutomatic:NO];
    }
    self.currentIndex = (self.currentIndex - 1 + (NSInteger)self.mutableQueue.count) % (NSInteger)self.mutableQueue.count;
    return self.currentSong;
}

- (SCPlayMode)cyclePlayMode {
    self.playMode = (SCPlayMode)((self.playMode + 1) % 3);
    return self.playMode;
}

@end
