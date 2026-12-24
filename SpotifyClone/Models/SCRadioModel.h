//
//  SCRadioModel.h
//  SpotifyClone
//
//  【架构定位】Models 模型层 - 播客与有声书（网易云 DJ 电台）实体模型。
//  职责：
//  - 统一承载 /dj/hot、/dj/toplist、/dj/recommend、/dj/radio/hot、/dj/recommend/type、/dj/detail 与 /cloudsearch(type=1009) 的节目元信息。
//  - 提供 -isAudiobook 分类判定辅助方法，便于首页、搜索与音乐库区分展示文案。
//

#import <Foundation/Foundation.h>
#import <YYModel/YYModel.h>

NS_ASSUME_NONNULL_BEGIN

@interface SCRadioModel : NSObject <YYModel>

/// 电台/播客/有声书唯一 ID（映射接口 id）
@property (nonatomic, copy) NSString *radioId;
/// 节目标题
@property (nonatomic, copy) NSString *name;
/// 封面图 URL（已通过 SCURLHelper 升级为 https://）
@property (nonatomic, copy) NSString *coverURL;
/// 主播昵称（从 dic[@"dj"][@"nickname"] 提取）
@property (nonatomic, copy) NSString *creatorName;
/// 分类名称（如：有声书、脱口秀、情感、人文历史）
@property (nonatomic, copy) NSString *category;
/// 分类 ID（10001 有声书、3088097 广播剧、3080097 故事、3080098 人文历史、3148096 文学出版等）
@property (nonatomic, assign) NSInteger categoryId;
/// 节目简介或推荐语
@property (nonatomic, copy) NSString *desc;
/// 总期数
@property (nonatomic, assign) NSInteger programCount;
/// 订阅人数
@property (nonatomic, assign) long long subCount;
/// 累计播放量
@property (nonatomic, assign) long long playCount;

/// 判断该节目是否属于有声书/广播剧/故事/人文历史/文学出版类内容
- (BOOL)isAudiobook;

@end

NS_ASSUME_NONNULL_END
