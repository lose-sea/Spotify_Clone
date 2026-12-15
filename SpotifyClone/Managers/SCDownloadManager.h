//
//  SCDownloadManager.h
//  SpotifyClone
//
//  【架构层：Manager 业务管理层】
//  职责：基于 NSURLSessionDownloadTask 的离线音频下载与本地沙盒缓存管理器。
//  核心设计：
//  - 实时取链：下载前实时调用 SCMusicService 拉取最新音频地址（不持久化易过期的 CDN URL）
//  - 全局复用 + 用户隔离：物理文件存放在 Documents/Downloads/<songId>.mp3（仅存相对路径避免容器 UUID 变更失效）；
//    数据库记录按 userId 隔离，通过引用计数决定删除记录时是否移除物理文件
//  - 断点与重启恢复：支持暂停保留 resumeData 续传，支持 App 重启后修正中断状态与校验本地文件完整性
//  调用关系：被 SCMusicPlayerManager（播放前查询离线缓存）与下载管理页 VC 调用；
//            向下依赖 SCMusicService、SCDatabaseManager、SCUserManager。
//

#import <Foundation/Foundation.h>
#import "../Models/SCSongModel.h"
#import "../Models/SCDownloadModel.h"

NS_ASSUME_NONNULL_BEGIN

/// 下载进度、状态或列表发生变更时在主线程派发的全局通知（UI 监听刷新下载进度条与按钮状态）
FOUNDATION_EXPORT NSNotificationName const SCDownloadDidUpdateNotification;

@interface SCDownloadManager : NSObject

/// 全局单例入口
+ (instancetype)sharedManager;

/// 检查指定歌曲是否已下载且沙盒文件真实存在，存在则返回本地 file:// URL（供播放器秒开离线播放）
- (nullable NSURL *)localAudioURLForSongId:(NSString *)songId;

/// 发起或重试下载单曲（若本地已有其他账号下载的文件，直接秒存记录复用缓存）
- (void)downloadSong:(SCSongModel *)song;

/// 暂停正在进行的下载（通过 cancelByProducingResumeData: 保留断点数据以便续传）
- (void)pauseDownloadForSongId:(NSString *)songId;

/// 恢复暂停或失败的下载（优先使用内存 resumeData 续传，不可用时查库重新取链下载）
- (void)resumeDownloadForSongId:(NSString *)songId;

/// 删除当前用户的下载记录（通过 WCDB 统计剩余引用数，若无其他账号引用才同步删除沙盒物理音频文件）
- (void)deleteDownloadForSongId:(NSString *)songId completion:(nullable void (^)(void))completion;

/// 获取当前用户的全部下载列表（自动校验沙盒文件完整性，并将 App 重启导致的中断任务修正为已暂停）
- (void)fetchCurrentUserDownloadsWithCompletion:(void (^)(NSArray<SCDownloadModel *> *items))completion;

@end

NS_ASSUME_NONNULL_END
