//
//  SCNetworkManager.m
//  SpotifyClone
//
//  基于 AFNetworking 4.0.1 的统一网络请求引擎实现：
//  1. 封装 AFHTTPSessionManager，配置超时与多 Content-Type JSON 解析兼容。
//  2. 实现 301 业务码自动匿名 Cookie 兜底（/register/anonimous）与单次重试闭环。
//  3. 保证所有对外回调（成功/失败）统一派发到主线程，避免业务层误在子线程更新 UI。
//

#import "SCNetworkManager.h"
#import "SCAPIConstants.h"
#import <AFNetworking/AFNetworking.h>

NSErrorDomain const SCNetworkErrorDomain = @"com.spotifyclone.network";

@interface SCNetworkManager ()

/// AFNetworking 核心会话管理器（内部维护 NSURLSession 与连接池，应长期复用同一实例）
@property (nonatomic, strong) AFHTTPSessionManager *sessionManager;

/// 缓存的匿名游客 Cookie；使用 copy 修饰防止外部传入可变 NSMutableString 时被意外篡改
@property (nonatomic, copy, nullable) NSString *anonymousCookie;

@end

@implementation SCNetworkManager

#pragma mark - Lifecycle & Singleton

/// 使用 dispatch_once 保证全生命周期内仅初始化一次，线程安全
+ (instancetype)sharedManager {
    static SCNetworkManager *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[SCNetworkManager alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
         // 创建核心并绑定根地址
        // 将字符串转换为 NSURL
        NSURL *baseURL = [NSURL URLWithString:[SCAPIConstants baseURLString]];
        // 创建核心会话管理器
        _sessionManager = [[AFHTTPSessionManager alloc] initWithBaseURL:baseURL];
        
        // 拼接参数
        _sessionManager.requestSerializer = [AFHTTPRequestSerializer serializer];
        
        
        // 为音乐接口留出响应时间，同时避免弱网下长时间等待。
        _sessionManager.requestSerializer.timeoutInterval = 12.0;
        
        // 将 JSON 字节流反序列化为 OC 的 NSDictionary / NSArray
        _sessionManager.responseSerializer = [AFJSONResponseSerializer serializer];

        // 扩展允许接收的响应头类型
        // 把 AFNetworking 原来“只读不能改”的白名单集合，复印成一份“可以往里加东西”的可变集合。
        NSMutableSet *types = [NSMutableSet setWithSet:_sessionManager.responseSerializer.acceptableContentTypes];
        // 部分接口或代理层可能返回 text/plain / text/html 头但内容实为 JSON，需扩充可接收 MIME 类型避免解析报错
        [types addObject:@"text/plain"];
        [types addObject:@"text/html"];
        _sessionManager.responseSerializer.acceptableContentTypes = types;
    }
    return self;
}

#pragma mark - Public Request Entry

- (nullable NSURLSessionDataTask *)GET:(NSString *)path
                            parameters:(nullable NSDictionary *)parameters
                               success:(SCNetworkSuccessBlock)success
                               failure:(SCNetworkFailureBlock)failure {
    // 外部入口默认开启 allowAnonRetry = YES，允许在首次遭遇 301 时尝试匿名兜底一次
    return [self executeGET:path parameters:parameters allowAnonRetry:YES success:success failure:failure];
}

#pragma mark - Internal Request & 301 Anonymous Fallback

/// 核心 GET 执行器（支持控制是否允许 301 自动匿名兜底重试，防止无限递归）
/// @param allowAnonRetry 为 YES 时若返回 code == 301，会先拉取匿名 Cookie 再以 allowAnonRetry = NO 重试一次
- (nullable NSURLSessionDataTask *)executeGET:(NSString *)path
                                   parameters:(nullable NSDictionary *)parameters
                               allowAnonRetry:(BOOL)allowAnonRetry
                                      success:(SCNetworkSuccessBlock)success
                                      failure:(SCNetworkFailureBlock)failure {
    
    // 若内存中已缓存匿名 Cookie，则随请求头一并携带
    NSMutableDictionary *headers = [NSMutableDictionary dictionary];
    if (self.anonymousCookie.length > 0) {
        headers[@"Cookie"] = self.anonymousCookie;
    }

#ifdef DEBUG
    NSLog(@"[SCNetwork] GET %@ params=%@", path, parameters ?: @{});
#endif

    // 教学要点：即便本类是单例，在 Block 中仍坚持使用 weakSelf，避免循环引用隐患并保持工程编码规范一致
    __weak typeof(self) weakSelf = self;
    return [self.sessionManager GET:path
                         parameters:parameters
                            headers:headers
                           progress:nil
                            success:^(NSURLSessionDataTask * _Nonnull task, id _Nullable responseObject) {
        // 1. 校验响应体类型，防御非 JSON 字典响应导致后续 KVC/下标取值崩溃
        if (![responseObject isKindOfClass:[NSDictionary class]]) {
            NSError *parseError = [NSError errorWithDomain:SCNetworkErrorDomain
                                                      code:-1001
                                                  userInfo:@{NSLocalizedDescriptionKey: @"服务端响应格式异常"}];
            [weakSelf invokeFailure:failure error:parseError];
            return;
        }

        NSDictionary *dict = (NSDictionary *)responseObject;
        NSNumber *codeNum = dict[@"code"];
        // 部分接口成功时不返回 code 字段，默认按 200 处理
        NSInteger code = codeNum ? codeNum.integerValue : 200;

        // 2. 301 匿名游客兜底机制：
        // 遇到需要登录（301）时，调用当前音乐服务的匿名游客接口并重试一次；
        // 需同时满足 allowAnonRetry == YES 且当前请求不是匿名接口本身，彻底杜绝死循环。
        if (code == 301 && allowAnonRetry && ![path isEqualToString:SCAPIPathRegisterAnonimous]) {
            // 获取网易云 API 的匿名游客接口
            [weakSelf fetchAnonymousCookieWithCompletion:^(BOOL ok) {
                if (ok) {
                    // 拿到匿名 Cookie 后携带新 Cookie 重试原请求，并将 allowAnonRetry 设为 NO 限制最多重试 1 次
                    [weakSelf executeGET:path parameters:parameters allowAnonRetry:NO success:success failure:failure];
                } else {
                    NSError *authErr = [NSError errorWithDomain:SCNetworkErrorDomain
                                                           code:301
                                                       userInfo:@{NSLocalizedDescriptionKey: @"接口需要登录态且匿名兜底失败"}];
                    [weakSelf invokeFailure:failure error:authErr];
                }
            }];
            return;
        }

        // 3. 统一拦截非 200 业务错误码（优先提取服务端返回的 msg / message）
        if (code != 200) {
            // 这里不用 == nil,是因为JSON里返回 "msg": null, 解析出来的的是 NSNull 对象
            NSString *msg = [dict[@"msg"] isKindOfClass:[NSString class]] ? dict[@"msg"] :
                            ([dict[@"message"] isKindOfClass:[NSString class]] ? dict[@"message"] : [NSString stringWithFormat:@"服务返回业务错误码 %ld", (long)code]);
            
            NSError *bizError = [NSError errorWithDomain:SCNetworkErrorDomain   // 指定错误域, 标明错误来源是自己封装的网络层
                                                    code:code
                                                userInfo:@{NSLocalizedDescriptionKey: msg}];
            [weakSelf invokeFailure:failure error:bizError];
            return;
        }

        // 4. 严格保证在主线程回调成功结果（AFNetworking 默认回调在主队列，显式派发可防止底层队列配置变化带来的线程风险）
        if (success) {
            dispatch_async(dispatch_get_main_queue(), ^{
                success(dict);
            });
        }
    } failure:^(NSURLSessionDataTask * _Nullable task, NSError * _Nonnull error) {
        // 主动取消的请求（如搜索防抖取消旧任务）保持原始 NSURLErrorCancelled 供业务层静默忽略，不包装成友好错误文案
        if (error.code == NSURLErrorCancelled) {
            [weakSelf invokeFailure:failure error:error];
            return;
        }

        // 将底层网络错误转换为用户可理解的中文提示，同时通过 NSUnderlyingErrorKey 保留原始错误供排查
        NSHTTPURLResponse *response = [task.response isKindOfClass:NSHTTPURLResponse.class] ? (NSHTTPURLResponse *)task.response : nil;
        NSString *friendly = @"音乐请求失败，请稍后重试";
        if (response.statusCode == 429) {
            friendly = @"请求过于频繁，请稍后重试";
        } else if (response.statusCode >= 500) {
            friendly = @"音乐服务暂时不可用，请稍后重试";
        } else if ([error.domain isEqualToString:NSURLErrorDomain]) {
            switch (error.code) {
                case NSURLErrorNotConnectedToInternet:
                case NSURLErrorNetworkConnectionLost:
                    friendly = @"网络连接已断开，请检查网络连接";
                    break;
                case NSURLErrorTimedOut:
                    friendly = @"请求超时，请稍后重试";
                    break;
                case NSURLErrorCannotFindHost:
                case NSURLErrorDNSLookupFailed:
                case NSURLErrorCannotConnectToHost:
                    friendly = @"无法连接音乐服务，请稍后重试";
                    break;
                default:
                    break;
            }
        }
        NSError *wrapped = [NSError errorWithDomain:SCNetworkErrorDomain
                                               code:error.code
                                           userInfo:@{NSLocalizedDescriptionKey: friendly, NSUnderlyingErrorKey: error}];
        [weakSelf invokeFailure:failure error:wrapped];
    }];
}

/// 调用 /register/anonimous 获取匿名游客 Cookie 并缓存在内存中
/// @note 携带毫秒级 timestamp 参数防止服务端/HTTP 缓存命中旧响应
- (void)fetchAnonymousCookieWithCompletion:(void (^)(BOOL ok))completion {
    __weak typeof(self) weakSelf = self;
    [self.sessionManager GET:SCAPIPathRegisterAnonimous
                  parameters:@{@"timestamp": @((long long)([[NSDate date] timeIntervalSince1970] * 1000))}
                     headers:nil
                    progress:nil
                     success:^(NSURLSessionDataTask * _Nonnull task, id _Nullable responseObject) {
        if ([responseObject isKindOfClass:[NSDictionary class]] && [responseObject[@"cookie"] isKindOfClass:[NSString class]]) {
            weakSelf.anonymousCookie = responseObject[@"cookie"];
            if (completion) completion(YES);
        } else {
            if (completion) completion(NO);
        }
    } failure:^(NSURLSessionDataTask * _Nullable task, NSError * _Nonnull error) {
        if (completion) completion(NO);
    }];
}

#pragma mark - Main-Thread Callback Helper

/// 统一将失败回调派发到主线程，确保上层 Service / ViewModel / Controller 可安全更新 UI
- (void)invokeFailure:(SCNetworkFailureBlock)failure error:(NSError *)error {
    if (!failure) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        failure(error);
    });
}

@end
