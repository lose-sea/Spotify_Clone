//
//  SCAPIConstants.m
//  SpotifyClone
//

#import "SCAPIConstants.h"

NSString *const SCAPIPathCloudSearch       = @"/cloudsearch";
NSString *const SCAPIPathSearchSuggest     = @"/search/suggest";
NSString *const SCAPIPathSearchHotDetail   = @"/search/hot/detail";
NSString *const SCAPIPathPlaylistCatlist   = @"/playlist/catlist";
NSString *const SCAPIPathPersonalized      = @"/personalized";
NSString *const SCAPIPathPersonalizedNewSong = @"/personalized/newsong";
NSString *const SCAPIPathBanner            = @"/banner";
NSString *const SCAPIPathToplist           = @"/toplist";
NSString *const SCAPIPathTopPlaylist       = @"/top/playlist";
NSString *const SCAPIPathTopAlbum          = @"/top/album";
NSString *const SCAPIPathTopArtists        = @"/top/artists";
NSString *const SCAPIPathSongDetail        = @"/song/detail";
NSString *const SCAPIPathSongURLV1         = @"/song/url/v1";
NSString *const SCAPIPathLyric             = @"/lyric";
NSString *const SCAPIPathPlaylistDetail    = @"/playlist/detail";
NSString *const SCAPIPathPlaylistTrackAll  = @"/playlist/track/all";
NSString *const SCAPIPathAlbum             = @"/album";
NSString *const SCAPIPathArtists           = @"/artists";
NSString *const SCAPIPathArtistSongs       = @"/artist/songs";
NSString *const SCAPIPathArtistAlbum       = @"/artist/album";
NSString *const SCAPIPathArtistDesc        = @"/artist/desc";
NSString *const SCAPIPathRegisterAnonimous = @"/register/anonimous";

@implementation SCAPIConstants

+ (NSString *)baseURLString {
    NSString *configured = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"SCAPIBaseURL"];
    if ([configured isKindOfClass:[NSString class]] && configured.length > 0 && ![configured containsString:@"$("]) {
        return configured;
    }
    return @"http://localhost:3000";
}

@end
