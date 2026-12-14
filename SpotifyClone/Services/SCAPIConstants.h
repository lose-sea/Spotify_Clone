//
//  SCAPIConstants.h
//  SpotifyClone
//
//  全部基于第 0 阶段实测确认的本地网易云 API 路径常量（绝不硬编码 Base URL）。
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// const 放在 * 右边是 OC 声明全局字符串常量的标准写法：
//• const NSString *a（const 在 * 左边）：修饰的是内容，指针 a 还能被别人改成指向别的字符串。
//• NSString *const a（const 在 * 右边）：把指针本身锁死，全项目任何代码都不能再篡改 SCAPIPathCloudSearch 的指向。

FOUNDATION_EXPORT NSString *const SCAPIPathCloudSearch;     // 搜索结果
FOUNDATION_EXPORT NSString *const SCAPIPathSearchSuggest;   // 联想词
FOUNDATION_EXPORT NSString *const SCAPIPathSearchHotDetail;     // 热搜榜
FOUNDATION_EXPORT NSString *const SCAPIPathPlaylistCatlist;
FOUNDATION_EXPORT NSString *const SCAPIPathPersonalized;    // 推荐歌单
FOUNDATION_EXPORT NSString *const SCAPIPathPersonalizedNewSong; // 
FOUNDATION_EXPORT NSString *const SCAPIPathBanner;
FOUNDATION_EXPORT NSString *const SCAPIPathToplist;
FOUNDATION_EXPORT NSString *const SCAPIPathTopPlaylist;
FOUNDATION_EXPORT NSString *const SCAPIPathTopAlbum;
FOUNDATION_EXPORT NSString *const SCAPIPathTopArtists;
FOUNDATION_EXPORT NSString *const SCAPIPathSongDetail;
FOUNDATION_EXPORT NSString *const SCAPIPathSongURLV1;
FOUNDATION_EXPORT NSString *const SCAPIPathLyric;
FOUNDATION_EXPORT NSString *const SCAPIPathPlaylistDetail;
FOUNDATION_EXPORT NSString *const SCAPIPathPlaylistTrackAll;
FOUNDATION_EXPORT NSString *const SCAPIPathAlbum;
FOUNDATION_EXPORT NSString *const SCAPIPathArtists;
FOUNDATION_EXPORT NSString *const SCAPIPathArtistSongs;
FOUNDATION_EXPORT NSString *const SCAPIPathArtistAlbum;
FOUNDATION_EXPORT NSString *const SCAPIPathArtistDesc;
FOUNDATION_EXPORT NSString *const SCAPIPathRegisterAnonimous;

@interface SCAPIConstants : NSObject

/// 从 Info.plist (SCAPIBaseURL -> Config/Secrets.xcconfig) 动态读取接口根地址
+ (NSString *)baseURLString;

@end

NS_ASSUME_NONNULL_END
