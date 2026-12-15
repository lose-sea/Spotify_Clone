//
//  SCPlaylistModel.h
//  SpotifyClone
//
//  歌单模型（同时承载网易云在线歌单与用户本地 WCDB 自建歌单）。
//

//  【架构定位】Models 模型层 - 歌单元数据模型。
//  歌单模型（同时承载网易云在线歌单与用户本地 WCDB 自建歌单）。
//  【调用方】SCMusicService / SCLibraryManager / 首页与音乐库歌单页。
//

#import <Foundation/Foundation.h>
#import <YYModel/YYModel.h>

NS_ASSUME_NONNULL_BEGIN

@interface SCPlaylistModel : NSObject <YYModel>

/// 歌单唯一 ID（在线歌单为网易云数字 ID 字符串，本地自建歌单通常为 UUID 或时间戳前缀 ID）
@property (nonatomic, copy) NSString *playlistId;
@property (nonatomic, copy) NSString *userId;       // 本地自建歌单归属 userId（实现多账号隔离）；在线歌单为空
/// 歌单标题
@property (nonatomic, copy) NSString *name;
/// 歌单封面 URL（已通过 SCURLHelper 转为 https://；本地新建空歌单可取首曲封面或留空占位）
@property (nonatomic, copy) NSString *coverURL;
/// 歌单简介或编辑推荐文案（对应接口 description / copywriter）
@property (nonatomic, copy) NSString *desc;
/// 创建者昵称（在线歌单取 creator.nickname，本地歌单取当前用户昵称）
@property (nonatomic, copy) NSString *creatorName;
/// 累计播放量（通过 SCURLHelper formatPlayCount: 格式化展示）
@property (nonatomic, assign) long long playCount;
/// 歌单内曲目总数
@property (nonatomic, assign) NSInteger trackCount;
@property (nonatomic, assign) BOOL isUserCreated;       // 是否是本地自建的歌单（YES 表示存在 WCDB，支持增删歌曲）
/// 最近更新时间戳（Unix 秒，用于音乐库按最近编辑排序）
@property (nonatomic, assign) NSTimeInterval updatedAt;

@end

NS_ASSUME_NONNULL_END
