//
//  SCNetworkManager.h
//  SpotifyClone
//
//  基于 AFNetworking 4.0.1 的统一网络层：
//  - 默认无 Cookie 请求；遇业务码 301（需要登录）时自动调用 /register/anonimous 获取匿名游客 Cookie 兜底重试一次
//  - 返回 NSURLSessionDataTask 供调用方取消旧请求（用于实时搜索防抖）
//  - 统一处理网络错误、超时、取消与业务错误码，并在主线程回调结果
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSErrorDomain const SCNetworkErrorDomain;

typedef void (^SCNetworkSuccessBlock)(NSDictionary *responseObject);
typedef void (^SCNetworkFailureBlock)(NSError *error);

@interface SCNetworkManager : NSObject

+ (instancetype)sharedManager;

- (nullable NSURLSessionDataTask *)GET:(NSString *)path
                            parameters:(nullable NSDictionary *)parameters
                               success:(SCNetworkSuccessBlock)success
                               failure:(SCNetworkFailureBlock)failure;

@end

NS_ASSUME_NONNULL_END
