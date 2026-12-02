//
//  SCDownloadManager.h
//  SpotifyClone
//
//  基于 NSURLSessionDownloadTask 的离线音频下载与缓存管理器：
//  - 下载前实时调用 SCMusicService 拉取最新音频地址
//  - 音频文件存放在 Documents/Downloads/<songId>.mp3（多账号全局复用，数据库仅存相对路径）
//  - 支持进度回调、暂停/恢复（resumeData）、失败重试、文件存在校验与引用计数清理
//

#import <Foundation/Foundation.h>
#import "../Models/SCSongModel.h"
#import "../Models/SCDownloadModel.h"

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSNotificationName const SCDownloadDidUpdateNotification;

@interface SCDownloadManager : NSObject

+ (instancetype)sharedManager;

/// 检查指定歌曲是否已下载且沙盒文件真实存在，存在则返回本地 fileURL
- (nullable NSURL *)localAudioURLForSongId:(NSString *)songId;

/// 发起或重试下载单曲
- (void)downloadSong:(SCSongModel *)song;

/// 暂停正在进行的下载（保留 resumeData 以便续传）
- (void)pauseDownloadForSongId:(NSString *)songId;

/// 恢复暂停或失败的下载
- (void)resumeDownloadForSongId:(NSString *)songId;

/// 删除当前用户的下载记录（若无其他账号引用则同步删除沙盒物理音频文件）
- (void)deleteDownloadForSongId:(NSString *)songId completion:(nullable void (^)(void))completion;

/// 获取当前用户的全部下载列表（自动校验文件存在性与重启后的中断任务恢复）
- (void)fetchCurrentUserDownloadsWithCompletion:(void (^)(NSArray<SCDownloadModel *> *items))completion;

@end

NS_ASSUME_NONNULL_END
