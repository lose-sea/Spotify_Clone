//
//  SCNetworkManager.h
//  SpotifyClone
//
//  架构定位：Services 网络服务层 - 底层 HTTP 请求单例引擎（MVC + Service + Manager + Database）。
//  核心职责（基于 AFNetworking 4.0.1 封装）：
//  - 统一管理 BaseURL、超时时间、JSON 序列化及 Content-Type 兼容。
//  - 默认无 Cookie 请求；遇业务码 301（需要登录）时自动调用 /register/anonimous 获取匿名游客 Cookie 兜底重试一次。
//  - 返回 NSURLSessionDataTask 供调用方取消旧请求（用于实时搜索防抖与防竞态）。
//  - 统一处理网络错误、超时、取消与业务错误码，并保证所有成功/失败回调都在主线程执行。
//  调用方：SCMusicService、SCSearchService（Controller 禁止直接调用本类发请求）。
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// 统一网络层错误域标识，用于区分系统底层 NSURLErrorDomain 与业务/封装后的网络错误
FOUNDATION_EXPORT NSErrorDomain const SCNetworkErrorDomain;

/// 网络请求成功回调 Block（已在主线程派发，responseObject 保证为已解析的 NSDictionary）
typedef void (^SCNetworkSuccessBlock)(NSDictionary *responseObject);
/// 网络请求失败回调 Block（已在主线程派发；主动取消任务时会保留 NSURLErrorCancelled 错误码）
typedef void (^SCNetworkFailureBlock)(NSError *error);

@interface SCNetworkManager : NSObject

/// 全局线程安全单例入口
+ (instancetype)sharedManager;

/// 发起 GET 请求（默认开启 301 匿名 Cookie 自动兜底重试）
/// @param path 相对路径常量（定义于 SCAPIConstants.h，如 @"/cloudsearch"）
/// @param parameters URL 查询参数字典
/// @param success 主线程成功回调
/// @param failure 主线程失败回调
/// @return 关联的 NSURLSessionDataTask 实例，调用方可用弱引用持有并在需要时调用 -cancel
- (nullable NSURLSessionDataTask *)GET:(NSString *)path
                            parameters:(nullable NSDictionary *)parameters
                               success:(SCNetworkSuccessBlock)success
                               failure:(SCNetworkFailureBlock)failure;

@end

NS_ASSUME_NONNULL_END
