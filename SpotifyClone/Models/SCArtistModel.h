//
//  SCArtistModel.h
//  SpotifyClone
//

//  【架构定位】Models 模型层 - 艺人/歌手元数据模型。
//  【核心职责】遵循 <YYModel> 协议，解析网易云搜索艺人、热门艺人或歌手详情接口返回的 JSON 数据。
//

#import <Foundation/Foundation.h>
#import <YYModel/YYModel.h>

NS_ASSUME_NONNULL_BEGIN

@interface SCArtistModel : NSObject <YYModel>

/// 歌手唯一 ID（用于跳转歌手详情页与 WCDB 关注/收藏隔离主键拼接）
@property (nonatomic, copy) NSString *artistId;
/// 歌手艺名
@property (nonatomic, copy) NSString *name;
/// 歌手头像 URL（映射 picUrl / img1v1Url 并已升级 HTTPS）
@property (nonatomic, copy) NSString *avatarURL;
@property (nonatomic, copy) NSString *briefDesc;    // 歌手简介
/// 曲库单曲总数（对应接口 musicSize）
@property (nonatomic, assign) NSInteger musicCount;
@property (nonatomic, assign) NSInteger albumCount; // 专辑数量（对应接口 albumSize）

@end

NS_ASSUME_NONNULL_END
