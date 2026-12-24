//
//  SCSearchService.h
//  SpotifyClone
//
//  架构定位：Services 网络服务层 - 搜索业务服务。
//  职责：
//  - 封装 /cloudsearch（综合搜索与分页）、/search/suggest（实时联想词）、/search/hot/detail（热搜榜）。
//  - 通过实例弱持有活跃的 NSURLSessionDataTask，在新请求发起或页面清空时自动 cancel 旧任务，彻底解决输入联想/快速切换 Tab 时的异步竞态错乱问题。
//  调用方：搜索页 / 搜索结果页 ViewController；被调用方：SCNetworkManager、YYModel。
//

#import <Foundation/Foundation.h>
#import "../Models/SCSongModel.h"
#import "../Models/SCAlbumModel.h"
#import "../Models/SCArtistModel.h"
#import "../Models/SCPlaylistModel.h"
#import "../Models/SCRadioModel.h"

NS_ASSUME_NONNULL_BEGIN

/// 网易云 /cloudsearch 接口支持的搜索资源类型枚举（对应服务端 type 参数值）
typedef NS_ENUM(NSInteger, SCSearchType) {
    SCSearchTypeSong     = 1,    // 单曲 -> 解析为 SCSongModel 数组
    SCSearchTypeAlbum    = 10,   // 专辑 -> 解析为 SCAlbumModel 数组
    SCSearchTypeArtist   = 100,  // 艺人 -> 解析为 SCArtistModel 数组
    SCSearchTypePlaylist = 1000, // 歌单 -> 解析为 SCPlaylistModel 数组
    SCSearchTypeRadio    = 1009  // 播客/有声书电台 -> 解析为 SCRadioModel 数组
};

@interface SCSearchService : NSObject

/// 主动取消当前正在进行的主搜索请求（如用户清空搜索框或退出页面时调用）
- (void)cancelCurrentSearch;

/// 发起分页综合搜索（/cloudsearch），内部会自动取消上一条未完成的搜索任务以防竞态
/// @param keyword 搜索关键词（空字符串将直接主线程风格回调空数组）
/// @param type 资源类型（单曲/专辑/艺人/歌单）
/// @param limit 每页条数
/// @param offset 分页偏移量
/// @param completion 主线程回调：items 为对应模型数组，hasMore 指示是否还有下一页
- (void)searchWithKeyword:(NSString *)keyword
                     type:(SCSearchType)type
                    limit:(NSInteger)limit
                   offset:(NSInteger)offset
               completion:(void (^)(NSArray * _Nullable items, BOOL hasMore, NSError * _Nullable error))completion;

/// 实时拉取搜索联想词（/search/suggest），内部会自动取消上一条未完成的联想请求以防竞态
/// @param keyword 当前输入框文本
/// @param completion 主线程回调联想词字符串数组；若任务被主动取消则静默不回调
- (void)fetchSuggestionsForKeyword:(NSString *)keyword
                        completion:(void (^)(NSArray<NSString *> * _Nullable suggestions, NSError * _Nullable error))completion;

/// 拉取热搜榜关键词（/search/hot/detail，无任务状态依赖，最多截取前 12 条）
+ (void)fetchHotSearchWordsWithCompletion:(void (^)(NSArray<NSString *> * _Nullable hotWords, NSError * _Nullable error))completion;

@end

NS_ASSUME_NONNULL_END
