//
//  SCDownloadManager.m
//  SpotifyClone
//
//  【离线下载与沙盒存储实现】
//  核心知识点：
//  1. NSURLSessionDownloadTask 会在下载期间将数据写入系统临时目录（tmp），下载完成后回调
//     URLSession:downloadTask:didFinishDownloadingToURL:，开发者必须在回调返回前将临时文件移动（moveItemAtURL:）
//     到持久目录（如 Documents/Downloads），否则回调结束系统会自动清理临时文件。
//  2. iOS 沙盒每次重装或系统升级可能会改变 Sandbox Container UUID，因此数据库只保存相对路径
//     "Downloads/<songId>.mp3"，运行时再动态拼接 Documents 绝对路径。
//  3. 将 delegateQueue 设为 [NSOperationQueue mainQueue]，使所有代理回调与字典读写均串行落在主线程，
//     避免多线程读写 activeTasks / inFlightModels 引发崩溃。
//

#import "SCDownloadManager.h"
#import "SCUserManager.h"
#import "../Database/SCDatabaseManager.h"
#import "../Services/SCMusicService.h"
#import "../Utils/SCToast.h"

NSNotificationName const SCDownloadDidUpdateNotification = @"SCDownloadDidUpdateNotification";

@interface SCDownloadManager () <NSURLSessionDownloadDelegate>

/// 负责执行文件下载的会话实例（强引用 delegate 直到 invalidate，单例生命周期与 App 一致）
@property (nonatomic, strong) NSURLSession *downloadSession;
/// 正在进行的下载任务映射表：key = songId, value = NSURLSessionDownloadTask
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSURLSessionDownloadTask *> *activeTasks;
/// 暂停时生成的断点续传数据映射表：key = songId, value = resumeData（仅内存持有，App 重启后失效）
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSData *> *resumeDataMap;
/// 正在下载或已暂停任务的内存模型缓存：key = songId，用于实时追踪进度与状态同步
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
        // 指定 delegateQueue 为主队列，简化线程同步并方便直接更新模型与派发 UI 通知
        _downloadSession = [NSURLSession sessionWithConfiguration:config delegate:self delegateQueue:[NSOperationQueue mainQueue]];
        _activeTasks = [NSMutableDictionary dictionary];
        _resumeDataMap = [NSMutableDictionary dictionary];
        _inFlightModels = [NSMutableDictionary dictionary];
        [self ensureDownloadDirectoryExists];
    }
    return self;
}

#pragma mark - 沙盒路径与文件存在校验

/// 返回 Documents/Downloads 目录绝对路径
- (NSString *)downloadsDirectoryPath {
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    return [docs stringByAppendingPathComponent:@"Downloads"];
}

/// 确保下载目录存在（首次运行或目录被意外清理时自动重建）
- (void)ensureDownloadDirectoryExists {
    NSString *dir = [self downloadsDirectoryPath];
    if (![[NSFileManager defaultManager] fileExistsAtPath:dir]) {
        [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    }
}

/// 生成入库用的相对路径（规避沙盒 UUID 变化导致绝对路径失效）
- (NSString *)relativePathForSongId:(NSString *)songId {
    return [NSString stringWithFormat:@"Downloads/%@.mp3", songId];
}

/// 将数据库中的相对路径还原为当前沙盒下的绝对路径
- (NSString *)absolutePathForRelativePath:(NSString *)relativePath {
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    return [docs stringByAppendingPathComponent:relativePath];
}

/// 检查沙盒物理文件是否真实存在；播放前（SCMusicPlayerManager）与列表校验均依赖此方法
- (nullable NSURL *)localAudioURLForSongId:(NSString *)songId {
    if (songId.length == 0) return nil;
    NSString *absPath = [self absolutePathForRelativePath:[self relativePathForSongId:songId]];
    if ([[NSFileManager defaultManager] fileExistsAtPath:absPath]) {
        return [NSURL fileURLWithPath:absPath];
    }
    return nil;
}

#pragma mark - 下载控制 API

/// 发起或重试下载指定歌曲
- (void)downloadSong:(SCSongModel *)song {
    if (!song || song.songId.length == 0) return;

    // 读取当前账号 ID（未登录兜底游客 ID），确保下载记录按账号隔离
    NSString *uid = [SCUserManager sharedManager].currentUser.userId ?: SCGuestUserId;
    // 先落盘全局歌曲元数据表，确保重启恢复或离线展示时能反查完整曲目信息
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

    // 防止同一首歌被用户连续点击触发重复下载任务
    if (self.activeTasks[song.songId]) {
        [SCToast showMessage:@"该歌曲正在下载中"];
        return;
    }

    // 先写入 Downloading 占位记录，让下载页立即可见进度条目
    SCDownloadModel *model = [self buildModelForUser:uid song:song];
    model.status = SCDownloadStatusDownloading;
    model.progress = 0.0;
    self.inFlightModels[song.songId] = model;
    [[SCDatabaseManager sharedManager] saveDownload:model completion:nil];
    [self notifyUpdate];
    [SCToast showMessage:[NSString stringWithFormat:@"开始下载《%@》", song.name]];

    // 实时请求服务端获取最新有效 CDN 播放链（音频链接通常有有效期，不可写死）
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
        // 借用 taskDescription 绑定 songId，在 NSURLSessionDownloadDelegate 回调中快速定位对应模型
        task.taskDescription = song.songId;
        weakSelf.activeTasks[song.songId] = task;
        [task resume];
    }];
}

/// 暂停下载：调用 cancelByProducingResumeData: 生成续传凭证（内部包含已下载偏移与临时文件路径）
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

/// 恢复下载：若本次进程内的 resumeData 仍有效则断点续传；否则重新查库取链从头下载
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

/// 删除当前用户的下载记录，并依据全库引用计数决定是否清理磁盘文件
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

/// 查询当前用户的全部下载记录，并执行“运行态合并 + 重启恢复 + 文件完整性校验”
- (void)fetchCurrentUserDownloadsWithCompletion:(void (^)(NSArray<SCDownloadModel *> *))completion {
    NSString *uid = [SCUserManager sharedManager].currentUser.userId ?: SCGuestUserId;
    __weak typeof(self) weakSelf = self;
    [[SCDatabaseManager sharedManager] fetchDownloadsForUser:uid completion:^(NSArray<SCDownloadModel *> *items) {
        for (SCDownloadModel *item in items) {
            if (weakSelf.inFlightModels[item.songId]) {
                // 优先覆盖内存中的实时进度与状态，避免数据库异步落盘延迟导致进度跳回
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

/// 下载进度回调（已配置在主队列执行，可直接更新内存进度并通知 UI）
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

/// 下载完成回调：必须在本方法返回前把临时文件 location 移入 Documents/Downloads
- (void)URLSession:(NSURLSession *)session
      downloadTask:(NSURLSessionDownloadTask *)downloadTask
didFinishDownloadingToURL:(NSURL *)location {
    NSString *songId = downloadTask.taskDescription;
    SCDownloadModel *model = self.inFlightModels[songId];
    [self ensureDownloadDirectoryExists];

    NSString *destPath = [self absolutePathForRelativePath:[self relativePathForSongId:songId]];
    NSURL *destURL = [NSURL fileURLWithPath:destPath];
    // 先清理可能残留的同名旧文件，否则 moveItemAtURL: 会因目标已存在报错
    [[NSFileManager defaultManager] removeItemAtURL:destURL error:nil];

    NSError *moveError = nil;
    BOOL moved = [[NSFileManager defaultManager] moveItemAtURL:location toURL:destURL error:&moveError];

    [self.activeTasks removeObjectForKey:songId];
    if (model) {
        model.status = moved ? SCDownloadStatusCompleted : SCDownloadStatusFailed;
        model.progress = moved ? 1.0 : model.progress;
        if (moved) {
            // 读取实际落盘后的文件字节数，用于 UI 展示大小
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

/// 任务结束回调（包含成功与失败）：仅在发生非主动取消的错误时落盘失败状态
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    if (!error) return;
    NSString *songId = task.taskDescription;
    // 主动暂停（cancelByProducingResumeData）或删除（cancel）会触发 NSURLErrorCancelled，不能覆盖为失败态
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

/// 构造下载数据库记录模型（主键 recordKey = userId_songId 实现多账号独立状态）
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

/// 统一在主线程派发下载状态更新通知，保证通知接收方可直接刷新 UIKit 控件
- (void)notifyUpdate {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:SCDownloadDidUpdateNotification object:nil];
    });
}

@end
