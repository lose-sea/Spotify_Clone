//
//  SCSearchService.m
//  SpotifyClone
//
//  搜索服务实现：
//  1. 维护 activeSearchTask 与 activeSuggestTask 弱引用，实现“后发先至”竞态防护与搜索防抖取消。
//  2. 对服务端返回的 NSURLErrorCancelled 静默丢弃，避免在快速输入时向用户误报错误提示。
//  3. 使用 YYModel 将不同 SCSearchType 的 JSON 列表反序列化为强类型模型数组。
//

#import "SCSearchService.h"
#import "SCNetworkManager.h"
#import "SCAPIConstants.h"
#import <YYModel/YYModel.h>

@interface SCSearchService ()

/// 教学要点（为何用 weak 持有 NSURLSessionDataTask）：
/// 底层 NSURLSession 队列在请求完成/取消前会强持有该 Task；
/// 业务层只需 weak 持有以便在需要时调用 -cancel，任务结束释放后指针会自动置 nil，不会产生额外生命周期滞留。
@property (nonatomic, weak, nullable) NSURLSessionDataTask *activeSearchTask;
@property (nonatomic, weak, nullable) NSURLSessionDataTask *activeSuggestTask;

@end

@implementation SCSearchService

#pragma mark - Task Cancellation


// 主动掐掉当前还在网络中飞行的主搜索请求。
- (void)cancelCurrentSearch {
    [self.activeSearchTask cancel];
    self.activeSearchTask = nil;
}

#pragma mark - Cloud Search (/cloudsearch)

- (void)searchWithKeyword:(NSString *)keyword
                     type:(SCSearchType)type
                    limit:(NSInteger)limit
                   offset:(NSInteger)offset
               completion:(void (^)(NSArray * _Nullable, BOOL, NSError * _Nullable))completion {
    // 竞态防护：发起新搜索前先取消旧搜索任务，确保慢返回的旧响应不会覆盖新结果
    [self.activeSearchTask cancel];
    if (keyword.length == 0) {
        if (completion) completion(@[], NO, nil);
        return;
    }

    NSDictionary *params = @{
        @"keywords": keyword,
        @"type": @(type),
        @"limit": @(limit),
        @"offset": @(offset)
    };
    
    
    self.activeSearchTask = [[SCNetworkManager sharedManager] GET:SCAPIPathCloudSearch
                                                       parameters:params
                                                          success:^(NSDictionary *res) {
        NSDictionary *result = [res[@"result"] isKindOfClass:[NSDictionary class]] ? res[@"result"] : @{};
        // 拿到的模型数组
        NSArray *items = @[];
        // 匹配关键词的全部总条数
        NSInteger totalCount = 0;

        // 按搜索类型映射不同的 JSON 字段键名及对应 Model 类
        switch (type) {
            case SCSearchTypeSong:
                items = [NSArray yy_modelArrayWithClass:[SCSongModel class] json:result[@"songs"]] ?: @[];
                totalCount = [result[@"songCount"] integerValue];
                break;
            case SCSearchTypeAlbum:
                items = [NSArray yy_modelArrayWithClass:[SCAlbumModel class] json:result[@"albums"]] ?: @[];
                totalCount = [result[@"albumCount"] integerValue];
                break;
            case SCSearchTypeArtist:
                items = [NSArray yy_modelArrayWithClass:[SCArtistModel class] json:result[@"artists"]] ?: @[];
                totalCount = [result[@"artistCount"] integerValue];
                break;
            case SCSearchTypePlaylist:
                items = [NSArray yy_modelArrayWithClass:[SCPlaylistModel class] json:result[@"playlists"]] ?: @[];
                totalCount = [result[@"playlistCount"] integerValue];
                break;
            case SCSearchTypeRadio:
                items = [NSArray yy_modelArrayWithClass:[SCRadioModel class] json:result[@"djRadios"]] ?: @[];
                totalCount = [result[@"djRadiosCount"] integerValue];
                break;
        }

        // 分页边界判定：已拉取条数小于服务端总数且本次确实返回了数据，才认为还有下一页（避免服务端虚标总数时死循环加载）
        BOOL hasMore = (offset + (NSInteger)items.count) < totalCount && items.count > 0;
        if (completion) completion(items, hasMore, nil);
    } failure:^(NSError *error) {
        // 被新请求主动取消的任务静默返回，不触发 UI 错误态
        if (error.code == NSURLErrorCancelled) {
            return;
        }
        if (completion) completion(nil, NO, error);
    }];
}

#pragma mark - Search Suggestions (/search/suggest)

- (void)fetchSuggestionsForKeyword:(NSString *)keyword
                        completion:(void (^)(NSArray<NSString *> * _Nullable, NSError * _Nullable))completion {
    // 竞态防护：连续键入时取消前一次未返回的联想请求（与 Controller 层的防抖定时器 + markedTextRange 配合使用）
    [self.activeSuggestTask cancel];
    if (keyword.length == 0) {
        if (completion) completion(@[], nil);
        return;
    }
    // type=mobile 返回紧凑的 result.allMatch 关键词数组，适合移动端联想列表展示
    NSDictionary *params = @{@"keywords": keyword, @"type": @"mobile"};
    self.activeSuggestTask = [[SCNetworkManager sharedManager] GET:SCAPIPathSearchSuggest
                                                        parameters:params
                                                           success:^(NSDictionary *res) {
        NSDictionary *result = [res[@"result"] isKindOfClass:[NSDictionary class]] ? res[@"result"] : @{};
        NSArray *matches = [result[@"allMatch"] isKindOfClass:[NSArray class]] ? result[@"allMatch"] : @[];
        NSMutableArray<NSString *> *words = [NSMutableArray array];
        for (NSDictionary *m in matches) {
            if ([m[@"keyword"] isKindOfClass:[NSString class]]) {
                [words addObject:m[@"keyword"]];
            }
        }
        if (completion) completion(words, nil);
    } failure:^(NSError *error) {
        // 主动取消的联想请求静默忽略
        if (error.code == NSURLErrorCancelled) return;
        if (completion) completion(nil, error);
    }];
}


#pragma mark - Hot Search (/search/hot/detail)

// 暂无调用
+ (void)fetchHotSearchWordsWithCompletion:(void (^)(NSArray<NSString *> * _Nullable, NSError * _Nullable))completion {
    
    [[SCNetworkManager sharedManager] GET:SCAPIPathSearchHotDetail parameters:nil success:^(NSDictionary *res) {
        NSArray *data = [res[@"data"] isKindOfClass:[NSArray class]] ? res[@"data"] : @[];
        NSMutableArray<NSString *> *words = [NSMutableArray array];
        for (NSDictionary *item in data) {
            if ([item[@"searchWord"] isKindOfClass:[NSString class]]) {
                [words addObject:item[@"searchWord"]];
                // 热搜标签栏最多展示 12 个高频词，保证界面整洁
                if (words.count >= 12) break;
            }
        }
        if (completion) completion(words, nil);
    } failure:^(NSError *error) {
        if (completion) completion(nil, error);
    }];
}

@end
