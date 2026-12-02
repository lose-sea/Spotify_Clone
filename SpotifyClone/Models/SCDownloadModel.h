//
//  SCDownloadModel.h
//  SpotifyClone
//
//  离线下载记录模型（数据库仅保存沙盒相对路径与状态，绝不存音频二进制或过期 URL）。
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, SCDownloadStatus) {
    SCDownloadStatusPending = 0,
    SCDownloadStatusDownloading = 1,
    SCDownloadStatusPaused = 2,
    SCDownloadStatusCompleted = 3,
    SCDownloadStatusFailed = 4
};

@interface SCDownloadModel : NSObject

@property (nonatomic, copy) NSString *recordKey;       // "<userId>_<songId>" 复合主键
@property (nonatomic, copy) NSString *userId;
@property (nonatomic, copy) NSString *songId;
@property (nonatomic, copy) NSString *songName;
@property (nonatomic, copy) NSString *artistName;
@property (nonatomic, copy) NSString *coverURL;
@property (nonatomic, copy) NSString *relativePath;    // 如 "Downloads/<songId>.mp3"
@property (nonatomic, assign) SCDownloadStatus status;
@property (nonatomic, assign) double progress;
@property (nonatomic, assign) long long fileSize;
@property (nonatomic, assign) NSTimeInterval updatedAt;

@end

NS_ASSUME_NONNULL_END
