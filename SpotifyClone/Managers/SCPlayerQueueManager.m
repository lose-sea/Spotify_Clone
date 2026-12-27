//
//  SCPlayerQueueManager.m
//  SpotifyClone
//
//  【播放队列与模式状态机实现】
//  核心知识点：
//  1. 内部持有 NSMutableArray，对外暴露 NSArray copy 属性，既能高效增删又保证封装安全。
//  2. 删除歌曲时的游标维护：若删除位置在 currentIndex 之前，currentIndex 需减 1 才能继续指向同一首歌。
//  3. 随机模式防死循环：仅当队列元素 > 1 时才用 while 去重，避免单曲队列陷入死循环。
//  4. C/OC 负数取模陷阱：(-1 % N) 在 C 语言中为 -1 而非 N-1，因此上一曲必须写成 (idx - 1 + count) % count。
//

#import "SCPlayerQueueManager.h"

@interface SCPlayerQueueManager ()
/// 内部可变队列存储
@property (nonatomic, strong) NSMutableArray<SCSongModel *> *mutableQueue;
/// 内部可写当前游标（-1 表示当前队列尚未选中歌曲）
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

/// 返回不可变快照，防止外部篡改队列数组却绕过游标维护逻辑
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
        // 将传入下标钳制在 [0, count - 1] 合法范围，防止外部越界
        self.currentIndex = MAX(0, MIN(index, (NSInteger)songs.count - 1));
    } else {
        self.currentIndex = -1;
    }
}

- (void)prepareShuffleWithSongs:(NSArray<SCSongModel *> *)songs keepingCurrentSong:(nullable SCSongModel *)currentSong {
    if (songs.count == 0) return;
    self.playMode = SCPlayModeShuffle;
    [self.mutableQueue removeAllObjects];
    self.currentIndex = -1;
    for (SCSongModel *song in songs) {
        // 从其他页面进入时，同一首歌可能是不同的模型实例；保留当前实例的试听等播放信息。
        if (song == currentSong || (currentSong.songId.length > 0 && [song.songId isEqualToString:currentSong.songId])) {
            if (self.currentIndex >= 0) continue; // 不让重复条目成为紧接着的下一首
            self.currentIndex = (NSInteger)self.mutableQueue.count;
            [self.mutableQueue addObject:currentSong];
        } else {
            [self.mutableQueue addObject:song];
        }
    }
}

- (void)insertNextSong:(SCSongModel *)song {
    if (!song) return;
    if (self.mutableQueue.count == 0) {
        [self.mutableQueue addObject:song];
        self.currentIndex = 0;
        return;
    }
    // 插入位置紧随当前播放曲目之后
    NSInteger insertIdx = MIN((NSInteger)self.mutableQueue.count, self.currentIndex + 1);
    [self.mutableQueue insertObject:song atIndex:insertIdx];
}

- (void)removeSongAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)self.mutableQueue.count) return;
    [self.mutableQueue removeObjectAtIndex:index];
    if (self.mutableQueue.count == 0) {
        // 队列已清空，重置为哨兵值 -1
        self.currentIndex = -1;
    } else if (index < self.currentIndex) {
        // 被删歌曲在当前曲目之前，后续元素整体前移一位，currentIndex 同步减 1 以保持指向原歌曲
        self.currentIndex -= 1;
    } else if (self.currentIndex >= (NSInteger)self.mutableQueue.count) {
        // 若删掉了最后一首且正好是当前曲目，将游标钳制到新的末尾下标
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
    // 仅“自然播完自动切歌”受单曲循环约束；用户手动点“下一曲”时应切到下一首
    if (isAutomatic && self.playMode == SCPlayModeRepeatOne) {
        return self.currentSong;
    }
    // 只有队列曲目数 > 1 时才能避开 currentIndex 重新抽取，否则会陷入 while 死循环
    if (self.playMode == SCPlayModeShuffle && self.mutableQueue.count > 1) {
        NSInteger nextIdx = self.currentIndex;
        while (nextIdx == self.currentIndex) {
            nextIdx = (NSInteger)arc4random_uniform((uint32_t)self.mutableQueue.count);
        }
        self.currentIndex = nextIdx;
        return self.currentSong;
    }
    // 顺序循环：到达队尾后取模回绕到第 0 首
    self.currentIndex = (self.currentIndex + 1) % (NSInteger)self.mutableQueue.count;
    return self.currentSong;
}

- (nullable SCSongModel *)stepToPreviousSong {
    if (self.mutableQueue.count == 0) return nil;
    if (self.playMode == SCPlayModeShuffle && self.mutableQueue.count > 1) {
        return [self advanceToNextSongAutomatic:NO];
    }
    // 加 count 后再取模，防止 currentIndex == 0 时 (0 - 1) % count 得到负数下标 -1
    self.currentIndex = (self.currentIndex - 1 + (NSInteger)self.mutableQueue.count) % (NSInteger)self.mutableQueue.count;
    return self.currentSong;
}

- (SCPlayMode)cyclePlayMode {
    // 枚举值 0 -> 1 -> 2 -> 0 顺时针轮换
    self.playMode = (SCPlayMode)((self.playMode + 1) % 3);
    return self.playMode;
}

@end
