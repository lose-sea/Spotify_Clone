//
//  SCAPIConstants.h
//  SpotifyClone
//
//  全部基于第 0 阶段实测确认的本地网易云 API 路径常量（绝不硬编码 Base URL）。
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString *const SCAPIPathCloudSearch;
FOUNDATION_EXPORT NSString *const SCAPIPathSearchSuggest;
FOUNDATION_EXPORT NSString *const SCAPIPathSearchHotDetail;
FOUNDATION_EXPORT NSString *const SCAPIPathPlaylistCatlist;
FOUNDATION_EXPORT NSString *const SCAPIPathPersonalized;
FOUNDATION_EXPORT NSString *const SCAPIPathPersonalizedNewSong;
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
