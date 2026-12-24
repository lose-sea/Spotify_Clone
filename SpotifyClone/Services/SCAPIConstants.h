//
//  SCAPIConstants.h
//  SpotifyClone
//
//  架构定位：Services 网络服务层 - 接口路径与环境配置中心。
//  职责：
//  1. 集中管理第 0 阶段实测确认的本地网易云音乐 API（NeteaseCloudMusicApi）路由常量。
//  2. 从 Info.plist（由 Config/Secrets.xcconfig 注入）动态读取 Base URL，避免在源码中硬编码服务地址。
//  调用方：SCNetworkManager、SCMusicService、SCSearchService。
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// 指针常量写法：
// const 放在 * 右边是 OC 声明全局字符串常量的标准写法：
// • const NSString *a（const 在 * 左边）：修饰的是内容，指针 a 还能被别人改成指向别的字符串。
// • NSString *const a（const 在 * 右边）：把指针本身锁死，全项目任何代码都不能再篡改 SCAPIPathCloudSearch 的指向。
// 使用 FOUNDATION_EXPORT 而非 #define 宏：
// • 在二进制中只保留一份字符串常量实例，支持指针直接比较（==），且拥有编译器类型检查。

#pragma mark - 搜索相关接口
FOUNDATION_EXPORT NSString *const SCAPIPathCloudSearch;       // 综合搜索（支持单曲/专辑/艺人/歌单，type=1/10/100/1000）
FOUNDATION_EXPORT NSString *const SCAPIPathSearchSuggest;     // 搜索输入实时联想词（type=mobile）
FOUNDATION_EXPORT NSString *const SCAPIPathSearchHotDetail;   // 热搜榜详情（含 searchWord）

#pragma mark - 首页推荐与榜单接口
FOUNDATION_EXPORT NSString *const SCAPIPathPlaylistCatlist;   // 歌单全部分类标签（摇滚、电子、说唱等）
FOUNDATION_EXPORT NSString *const SCAPIPathPersonalized;      // 个性化推荐歌单
FOUNDATION_EXPORT NSString *const SCAPIPathPersonalizedNewSong; // 个性化推荐新歌
FOUNDATION_EXPORT NSString *const SCAPIPathBanner;            // 首页轮播图
FOUNDATION_EXPORT NSString *const SCAPIPathToplist;           // 官方音乐排行榜汇总
FOUNDATION_EXPORT NSString *const SCAPIPathTopPlaylist;       // 按分类筛选的网友精选碟/热门歌单
FOUNDATION_EXPORT NSString *const SCAPIPathTopAlbum;          // 新碟上架（含周榜 weekData / 月榜 monthData）
FOUNDATION_EXPORT NSString *const SCAPIPathTopArtists;        // 热门歌手榜（支持分页）

#pragma mark - 歌曲播放与歌词接口
FOUNDATION_EXPORT NSString *const SCAPIPathSongDetail;        // 歌曲详情元数据
FOUNDATION_EXPORT NSString *const SCAPIPathSongURLV1;         // 实时获取音频播放链接与试听区间（URL 会过期，禁止落库）
FOUNDATION_EXPORT NSString *const SCAPIPathLyric;             // LRC 原文歌词与翻译歌词（lrc / tlyric）

#pragma mark - 歌单、专辑与艺人详情接口
FOUNDATION_EXPORT NSString *const SCAPIPathPlaylistDetail;    // 获取歌单头部信息（歌单名、封面、简介；未登录仅返回前10首）
FOUNDATION_EXPORT NSString *const SCAPIPathPlaylistTrackAll;  // 分页拉取歌单全量曲目（规避 /playlist/detail 10首截断）
FOUNDATION_EXPORT NSString *const SCAPIPathAlbum;             // 获取专辑详情与专辑内全部曲目
FOUNDATION_EXPORT NSString *const SCAPIPathArtists;           // 获取艺人基本信息与热门 50 首单曲
FOUNDATION_EXPORT NSString *const SCAPIPathArtistSongs;       // 分页获取艺人全部歌曲
FOUNDATION_EXPORT NSString *const SCAPIPathArtistAlbum;       // 分页获取艺人专辑列表
FOUNDATION_EXPORT NSString *const SCAPIPathArtistDesc;        // 获取艺人详细简介

#pragma mark - 播客与有声书（DJ 电台）接口
FOUNDATION_EXPORT NSString *const SCAPIPathDJHot;             // 热门播客/电台
FOUNDATION_EXPORT NSString *const SCAPIPathDJToplist;         // 热门电台榜单
FOUNDATION_EXPORT NSString *const SCAPIPathDJRecommend;       // 推荐电台
FOUNDATION_EXPORT NSString *const SCAPIPathDJPersonalize;     // 个性推荐电台
FOUNDATION_EXPORT NSString *const SCAPIPathDJRadioHot;        // 分类热门电台（cateId）
FOUNDATION_EXPORT NSString *const SCAPIPathDJRecommendType;   // 分类推荐电台（type）
FOUNDATION_EXPORT NSString *const SCAPIPathDJDetail;          // 电台详情（rid）
FOUNDATION_EXPORT NSString *const SCAPIPathDJProgram;         // 电台节目分集列表（rid）

#pragma mark - 匿名鉴权兜底接口
/// 游客匿名注册接口：当无 Cookie 请求遇到业务码 301（需要登录）时，由 SCNetworkManager 自动调用兜底
FOUNDATION_EXPORT NSString *const SCAPIPathRegisterAnonimous;

@interface SCAPIConstants : NSObject

/// 从 Info.plist (SCAPIBaseURL -> Config/Secrets.xcconfig) 动态读取接口根地址；未配置时兜底返回 http://localhost:3000
+ (NSString *)baseURLString;

@end

NS_ASSUME_NONNULL_END
