//
//  SCDownloadManager.m
//  SpotifyClone
//

#import "SCDownloadManager.h"
#import "SCUserManager.h"
#import "../Database/SCDatabaseManager.h"
#import "../Services/SCMusicService.h"
#import "../Utils/SCToast.h"

NSNotificationName const SCDownloadDidUpdateNotification = @"SCDownloadDidUpdateNotification";

@interface SCDownloadManager () <NSURLSessionDownloadDelegate>

@property (nonatomic, strong) NSURLSession *downloadSession;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSURLSessionDownloadTask *> *activeTasks;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSData *> *resumeDataMap;
@property (nonatomic, strong) NSMutableDictionary<NSString *, SCDownloadModel *> *inFlightModels;

@end

@implementation SCDownloadManager

+ (instancetype)sharedManager {
    static SCDownloadManager *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[SCDownloadManager alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        NSURLSessionConfiguration *config = [NSURLSessionConfiguration defaultSessionConfiguration];
        _downloadSession = [NSURLSession sessionWithConfiguration:config delegate:self delegateQueue:[NSOperationQueue mainQueue]];
        _activeTasks = [NSMutableDictionary dictionary];
        _resumeDataMap = [NSMutableDictionary dictionary];
        _inFlightModels = [NSMutableDictionary dictionary];
        [self ensureDownloadDirectoryExists];
    }
    return self;
}

- (NSString *)downloadsDirectoryPath {
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    return [docs stringByAppendingPathComponent:@"Downloads"];
}

- (void)ensureDownloadDirectoryExists {
    NSString *dir = [self downloadsDirectoryPath];
    if (![[NSFileManager defaultManager] fileExistsAtPath:dir]) {
        [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    }
}

- (NSString *)relativePathForSongId:(NSString *)songId {
    return [NSString stringWithFormat:@"Downloads/%@.mp3", songId];
}

- (NSString *)absolutePathForRelativePath:(NSString *)relativePath {
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    return [docs stringByAppendingPathComponent:relativePath];
}

- (nullable NSURL *)localAudioURLForSongId:(NSString *)songId {
    if (songId.length == 0) return nil;
    NSString *absPath = [self absolutePathForRelativePath:[self relativePathForSongId:songId]];
    if ([[NSFileManager defaultManager] fileExistsAtPath:absPath]) {
        return [NSURL fileURLWithPath:absPath];
    }
    return nil;
}

- (void)downloadSong:(SCSongModel *)song {
    if (!song || song.songId.length == 0) return;

    NSString *uid = [SCUserManager sharedManager].currentUser.userId ?: SCGuestUserId;
    [[SCDatabaseManager sharedManager] saveSong:song];

    // 若沙盒已存在其他账号下载好的音频，直接复用文件无需重复消耗流量
    NSURL *existingFile = [self localAudioURLForSongId:song.songId];
    if (existingFile) {
        SCDownloadModel *doneModel = [self buildModelForUser:uid song:song];
        doneModel.status = SCDownloadStatusCompleted;
        doneModel.progress = 1.0;
        NSDictionary *attrs = [[NSFileManager defaultManager] attributesOfItemAtPath:existingFile.path error:nil];
        doneModel.fileSize = [attrs[NSFileSize] longLongValue];
        [[SCDatabaseManager sharedManager] saveDownload:doneModel completion:^(BOOL ok) {
            [self notifyUpdate];
            [SCToast showMessage:@"已加入离线下载（复用本地缓存）"];
        }];
        return;
    }

    if (self.activeTasks[song.songId]) {
        [SCToast showMessage:@"该歌曲正在下载中"];
        return;
    }

    SCDownloadModel *model = [self buildModelForUser:uid song:song];
    model.status = SCDownloadStatusDownloading;
    model.progress = 0.0;
    self.inFlightModels[song.songId] = model;
    [[SCDatabaseManager sharedManager] saveDownload:model completion:nil];
    [self notifyUpdate];
    [SCToast showMessage:[NSString stringWithFormat:@"开始下载《%@》", song.name]];

    __weak typeof(self) weakSelf = self;
    [SCMusicService fetchPlayableURLForSongId:song.songId completion:^(NSString * _Nullable urlString, BOOL isTrial, NSTimeInterval trialEndSeconds, NSError * _Nullable error) {
        if (error || urlString.length == 0) {
            model.status = SCDownloadStatusFailed;
            [[SCDatabaseManager sharedManager] saveDownload:model completion:nil];
            [weakSelf.inFlightModels removeObjectForKey:song.songId];
            [weakSelf notifyUpdate];
            [SCToast showMessage:error.localizedDescription ?: @"无法获取下载地址"];
            return;
        }
        NSURL *url = [NSURL URLWithString:urlString];
        NSURLSessionDownloadTask *task = [weakSelf.downloadSession downloadTaskWithURL:url];
        task.taskDescription = song.songId;
        weakSelf.activeTasks[song.songId] = task;
        [task resume];
    }];
}

- (void)pauseDownloadForSongId:(NSString *)songId {
    NSURLSessionDownloadTask *task = self.activeTasks[songId];
    if (!task) return;
    __weak typeof(self) weakSelf = self;
    [task cancelByProducingResumeData:^(NSData * _Nullable resumeData) {
        if (resumeData) {
            weakSelf.resumeDataMap[songId] = resumeData;
        }
        [weakSelf.activeTasks removeObjectForKey:songId];
        SCDownloadModel *model = weakSelf.inFlightModels[songId];
        if (model) {
            model.status = SCDownloadStatusPaused;
            [[SCDatabaseManager sharedManager] saveDownload:model completion:nil];
        }
        [weakSelf notifyUpdate];
    }];
}

- (void)resumeDownloadForSongId:(NSString *)songId {
    NSData *resumeData = self.resumeDataMap[songId];
    SCDownloadModel *model = self.inFlightModels[songId];
    if (resumeData && model) {
        [self.resumeDataMap removeObjectForKey:songId];
        model.status = SCDownloadStatusDownloading;
        NSURLSessionDownloadTask *task = [self.downloadSession downloadTaskWithResumeData:resumeData];
        task.taskDescription = songId;
        self.activeTasks[songId] = task;
        [task resume];
        [[SCDatabaseManager sharedManager] saveDownload:model completion:nil];
        [self notifyUpdate];
        return;
    }

    // 重启后 resumeData 不可用时，从 WCDB 取回歌曲元数据重新实时取链下载
    __weak typeof(self) weakSelf = self;
    [[SCDatabaseManager sharedManager] fetchSongsByIds:@[songId] completion:^(NSArray<SCSongModel *> *songs) {
        if (songs.firstObject) {
            [weakSelf downloadSong:songs.firstObject];
        }
    }];
}

- (void)deleteDownloadForSongId:(NSString *)songId completion:(void (^)(void))completion {
    [self.activeTasks[songId] cancel];
    [self.activeTasks removeObjectForKey:songId];
    [self.resumeDataMap removeObjectForKey:songId];
    [self.inFlightModels removeObjectForKey:songId];

    NSString *uid = [SCUserManager sharedManager].currentUser.userId ?: SCGuestUserId;
    __weak typeof(self) weakSelf = self;
    [[SCDatabaseManager sharedManager] deleteDownloadForUser:uid songId:songId completion:^(NSInteger remainingRefsForSong) {
        // 仅当所有账号都不再引用该音频时，才删除沙盒物理文件
        if (remainingRefsForSong == 0) {
            NSString *absPath = [weakSelf absolutePathForRelativePath:[weakSelf relativePathForSongId:songId]];
            [[NSFileManager defaultManager] removeItemAtPath:absPath error:nil];
        }
        [weakSelf notifyUpdate];
        if (completion) completion();
    }];
}

- (void)fetchCurrentUserDownloadsWithCompletion:(void (^)(NSArray<SCDownloadModel *> *))completion {
    NSString *uid = [SCUserManager sharedManager].currentUser.userId ?: SCGuestUserId;
    __weak typeof(self) weakSelf = self;
    [[SCDatabaseManager sharedManager] fetchDownloadsForUser:uid completion:^(NSArray<SCDownloadModel *> *items) {
        for (SCDownloadModel *item in items) {
            if (weakSelf.inFlightModels[item.songId]) {
                item.status = weakSelf.inFlightModels[item.songId].status;
                item.progress = weakSelf.inFlightModels[item.songId].progress;
            } else if (item.status == SCDownloadStatusDownloading) {
                // App 重启导致上次未完成任务中断，修正状态为已暂停供用户点击恢复
                item.status = SCDownloadStatusPaused;
                [[SCDatabaseManager sharedManager] saveDownload:item completion:nil];
            } else if (item.status == SCDownloadStatusCompleted && ![weakSelf localAudioURLForSongId:item.songId]) {
                // 校验沙盒文件不存在则标记失败，避免播放时静默异常
                item.status = SCDownloadStatusFailed;
                item.progress = 0;
                [[SCDatabaseManager sharedManager] saveDownload:item completion:nil];
            }
        }
        if (completion) completion(items);
    }];
}

#pragma mark - NSURLSessionDownloadDelegate

- (void)URLSession:(NSURLSession *)session
      downloadTask:(NSURLSessionDownloadTask *)downloadTask
      didWriteData:(int64_t)bytesWritten
 totalBytesWritten:(int64_t)totalBytesWritten
totalBytesExpectedToWrite:(int64_t)totalBytesExpectedToWrite {
    NSString *songId = downloadTask.taskDescription;
    SCDownloadModel *model = self.inFlightModels[songId];
    if (!model || totalBytesExpectedToWrite <= 0) return;

    model.progress = (double)totalBytesWritten / (double)totalBytesExpectedToWrite;
    model.fileSize = totalBytesExpectedToWrite;
    [self notifyUpdate];
}

- (void)URLSession:(NSURLSession *)session
      downloadTask:(NSURLSessionDownloadTask *)downloadTask
didFinishDownloadingToURL:(NSURL *)location {
    NSString *songId = downloadTask.taskDescription;
    SCDownloadModel *model = self.inFlightModels[songId];
    [self ensureDownloadDirectoryExists];

    NSString *destPath = [self absolutePathForRelativePath:[self relativePathForSongId:songId]];
    NSURL *destURL = [NSURL fileURLWithPath:destPath];
    [[NSFileManager defaultManager] removeItemAtURL:destURL error:nil];

    NSError *moveError = nil;
    BOOL moved = [[NSFileManager defaultManager] moveItemAtURL:location toURL:destURL error:&moveError];

    [self.activeTasks removeObjectForKey:songId];
    if (model) {
        model.status = moved ? SCDownloadStatusCompleted : SCDownloadStatusFailed;
        model.progress = moved ? 1.0 : model.progress;
        if (moved) {
            NSDictionary *attrs = [[NSFileManager defaultManager] attributesOfItemAtPath:destPath error:nil];
            model.fileSize = [attrs[NSFileSize] longLongValue];
        }
        model.updatedAt = [[NSDate date] timeIntervalSince1970];
        [[SCDatabaseManager sharedManager] saveDownload:model completion:nil];
        [self.inFlightModels removeObjectForKey:songId];
        [SCToast showMessage:moved ? [NSString stringWithFormat:@"《%@》下载完成，支持离线播放", model.songName] : @"保存离线音频失败"];
    }
    [self notifyUpdate];
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    if (!error) return;
    NSString *songId = task.taskDescription;
    if (error.code == NSURLErrorCancelled) return;

    [self.activeTasks removeObjectForKey:songId];
    SCDownloadModel *model = self.inFlightModels[songId];
    if (model) {
        model.status = SCDownloadStatusFailed;
        [[SCDatabaseManager sharedManager] saveDownload:model completion:nil];
        [self.inFlightModels removeObjectForKey:songId];
    }
    [self notifyUpdate];
}

#pragma mark - Private

- (SCDownloadModel *)buildModelForUser:(NSString *)uid song:(SCSongModel *)song {
    SCDownloadModel *m = [[SCDownloadModel alloc] init];
    m.recordKey = [NSString stringWithFormat:@"%@_%@", uid, song.songId];
    m.userId = uid;
    m.songId = song.songId;
    m.songName = song.name ?: @"";
    m.artistName = song.artistName ?: @"";
    m.coverURL = song.coverURL ?: @"";
    m.relativePath = [self relativePathForSongId:song.songId];
    m.updatedAt = [[NSDate date] timeIntervalSince1970];
    return m;
}

- (void)notifyUpdate {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:SCDownloadDidUpdateNotification object:nil];
    });
}

@end
