//
//  SCAPIConstants.m
//  SpotifyClone
//
//  接口路由常量定义与 Base URL 动态读取实现。
//

#import "SCAPIConstants.h"

#pragma mark - 搜索相关路径
NSString *const SCAPIPathCloudSearch       = @"/cloudsearch";   // 搜索结果
NSString *const SCAPIPathSearchSuggest     = @"/search/suggest";    // 联想词
NSString *const SCAPIPathSearchHotDetail   = @"/search/hot/detail"; // 热搜榜

#pragma mark - 首页推荐与榜单路径
NSString *const SCAPIPathPlaylistCatlist   = @"/playlist/catlist";  // 歌单分类
NSString *const SCAPIPathPersonalized      = @"/personalized";      // 推荐歌单
NSString *const SCAPIPathPersonalizedNewSong = @"/personalized/newsong";    // 推荐新歌
NSString *const SCAPIPathBanner            = @"/banner";    // 轮播
NSString *const SCAPIPathToplist           = @"/toplist";   // 榜单
NSString *const SCAPIPathTopPlaylist       = @"/top/playlist";  // 精选歌单
NSString *const SCAPIPathTopAlbum          = @"/top/album"; // 新碟
NSString *const SCAPIPathTopArtists        = @"/top/artists";   // 热门艺人

#pragma mark - 歌曲与歌词路径
NSString *const SCAPIPathSongDetail        = @"/song/detail";   // 歌曲详情
NSString *const SCAPIPathSongURLV1         = @"/song/url/v1";   // 实时播放链
NSString *const SCAPIPathLyric             = @"/lyric"; // 歌词 + 翻译

#pragma mark - 歌单、专辑与艺人详情路径
NSString *const SCAPIPathPlaylistDetail    = @"/playlist/detail";
NSString *const SCAPIPathPlaylistTrackAll  = @"/playlist/track/all";
NSString *const SCAPIPathAlbum             = @"/album";
NSString *const SCAPIPathArtists           = @"/artists";
NSString *const SCAPIPathArtistSongs       = @"/artist/songs";
NSString *const SCAPIPathArtistAlbum       = @"/artist/album";
NSString *const SCAPIPathArtistDesc        = @"/artist/desc";

#pragma mark - 匿名游客兜底路径
NSString *const SCAPIPathRegisterAnonimous = @"/register/anonimous";

@implementation SCAPIConstants

/// 动态解析 Base URL：
/// 当工程正确配置了 xcconfig 时，Info.plist 中的 $(SC_API_BASE_URL) 会在编译期被替换为实际地址；
/// 若未配置 xcconfig，Info.plist 中会保留未展开的 "$(..." 字面量，此时判断 ![configured containsString:@"$("] 后自动回退至本机默认端口。
+ (NSString *)baseURLString {
    NSString *configured = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"SCAPIBaseURL"];
    if ([configured isKindOfClass:[NSString class]] && configured.length > 0 && ![configured containsString:@"$("]) {
        return configured;
    }
    return @"http://localhost:3000";
}

@end
