//
//  SCDownloadModel.h
//  SpotifyClone
//
//  离线下载记录模型（数据库仅保存沙盒相对路径与状态，绝不存音频二进制或过期 URL）。
//

//  【架构定位】Models 模型层 - 离线下载任务与持久化记录模型。
//  【核心职责】承载单首歌曲在沙盒中的下载状态、进度与相对路径；
//  在数据库（SCDownloadTable）与下载管理器（SCDownloadManager）、下载管理页（SCDownloadViewController）之间传递。
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// 离线下载任务状态枚举
typedef NS_ENUM(NSInteger, SCDownloadStatus) {
    SCDownloadStatusPending = 0,     // 排队等待
    SCDownloadStatusDownloading = 1, // 下载中
    SCDownloadStatusPaused = 2,      // 已暂停（保留断点续传数据）
    SCDownloadStatusCompleted = 3,   // 下载完成（可离线秒播）
    SCDownloadStatusFailed = 4       // 下载失败（支持点击重试）
};


@interface SCDownloadModel : NSObject

@property (nonatomic, copy) NSString *recordKey;       // "<userId>_<songId>" 复合主键（实现按用户隔离下载记录）
/// 所属用户 ID（用于多账号/游客切换隔离；底层沙盒音频文件本身可按 songId 全局复用）
@property (nonatomic, copy) NSString *userId;
/// 歌曲唯一 ID
@property (nonatomic, copy) NSString *songId;
/// 歌曲标题（冗余存储以便离线无网时直接展示列表）
@property (nonatomic, copy) NSString *songName;
/// 歌手名（冗余存储以便离线展示）
@property (nonatomic, copy) NSString *artistName;
/// 封面链接（配合 SDWebImage 磁盘缓存离线展示）
@property (nonatomic, copy) NSString *coverURL;
// 注意：必须存沙盒相对路径而非绝对路径！因为 iOS 每次覆盖安装或系统更新后，应用沙盒容器根目录的 UUID 会变化，存绝对路径会导致重启后找不到文件
@property (nonatomic, copy) NSString *relativePath;    // 本地相对路径, 如 "Downloads/<songId>.mp3"
@property (nonatomic, assign) SCDownloadStatus status;     // 下载状态
@property (nonatomic, assign) double progress;      // 下载进度（归一化浮点数 0.0 ~ 1.0）
@property (nonatomic, assign) long long fileSize;   // 文件字节数
@property (nonatomic, assign) NSTimeInterval updatedAt; // 更新时间戳

@end

NS_ASSUME_NONNULL_END
