//
//  SCDownloadModel.h
//  SpotifyClone
//
//  离线下载记录模型（数据库仅保存沙盒相对路径与状态，绝不存音频二进制或过期 URL）。
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, SCDownloadStatus) {
    SCDownloadStatusPending = 0,     // 排队等待
    SCDownloadStatusDownloading = 1, // 下载中
    SCDownloadStatusPaused = 2,      // 已暂停（保留断点续传数据）
    SCDownloadStatusCompleted = 3,   // 下载完成（可离线秒播）
    SCDownloadStatusFailed = 4       // 下载失败（支持点击重试）
};


@interface SCDownloadModel : NSObject

@property (nonatomic, copy) NSString *recordKey;       // "<userId>_<songId>" 复合主键
@property (nonatomic, copy) NSString *userId;
@property (nonatomic, copy) NSString *songId;
@property (nonatomic, copy) NSString *songName;
@property (nonatomic, copy) NSString *artistName;
@property (nonatomic, copy) NSString *coverURL;
@property (nonatomic, copy) NSString *relativePath;    // 本地相对路径, 如 "Downloads/<songId>.mp3"
@property (nonatomic, assign) SCDownloadStatus status;     // 下载状态
@property (nonatomic, assign) double progress;      // 下载进度
@property (nonatomic, assign) long long fileSize;   // 文件字节数
@property (nonatomic, assign) NSTimeInterval updatedAt; // 更新时间戳

@end

NS_ASSUME_NONNULL_END
