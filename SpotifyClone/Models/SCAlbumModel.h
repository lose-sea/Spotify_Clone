//
//  SCAlbumModel.h
//  SpotifyClone
//

//  【架构定位】Models 模型层 - 专辑元数据模型。
//  【核心职责】遵循 <YYModel> 协议，解析网易云 /cloudsearch(album)、/album 等接口返回的专辑 JSON；
//  被 SCNetworkService / SCSearchViewController / SCLibraryManager 及 WCDB 专辑表复用。
//

#import <Foundation/Foundation.h>
#import <YYModel/YYModel.h>

NS_ASSUME_NONNULL_BEGIN

@interface SCAlbumModel : NSObject <YYModel>

/// 专辑唯一 ID（字符串化存储，避免 64 位整数在部分接口/WCDB 键拼接时精度或类型不一致）
@property (nonatomic, copy) NSString *albumId;
/// 专辑名称（使用 copy 防止外部传入 NSMutableString 被意外篡改）
@property (nonatomic, copy) NSString *name;
/// 主创艺人 ID
@property (nonatomic, copy) NSString *artistId;
/// 主创艺人名称（缺省兜底 @"未知艺人"）
@property (nonatomic, copy) NSString *artistName;
/// 专辑封面图链接（已在模型转换时通过 SCURLHelper 升级为 https://）
@property (nonatomic, copy) NSString *coverURL;
/// 专辑简介（对应接口 description 字段，避开 NSObject 原生只读属性 description 冲突）
@property (nonatomic, copy) NSString *desc;
/// 发行时间（Unix 毫秒时间戳）
@property (nonatomic, assign) long long publishTime;
/// 专辑内包含的曲目总数（对应接口 size 字段）
@property (nonatomic, assign) NSInteger songCount;

@end

NS_ASSUME_NONNULL_END
