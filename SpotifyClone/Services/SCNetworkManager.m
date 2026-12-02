//
//  SCNetworkManager.m
//  SpotifyClone
//

#import "SCNetworkManager.h"
#import "SCAPIConstants.h"
#import <AFNetworking/AFNetworking.h>

NSErrorDomain const SCNetworkErrorDomain = @"com.spotifyclone.network";

@interface SCNetworkManager ()

@property (nonatomic, strong) AFHTTPSessionManager *sessionManager;
@property (nonatomic, copy, nullable) NSString *anonymousCookie;

@end

@implementation SCNetworkManager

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
        NSURL *baseURL = [NSURL URLWithString:[SCAPIConstants baseURLString]];
        _sessionManager = [[AFHTTPSessionManager alloc] initWithBaseURL:baseURL];
        _sessionManager.requestSerializer = [AFHTTPRequestSerializer serializer];
        _sessionManager.requestSerializer.timeoutInterval = 12.0;
        _sessionManager.responseSerializer = [AFJSONResponseSerializer serializer];
        NSMutableSet *types = [NSMutableSet setWithSet:_sessionManager.responseSerializer.acceptableContentTypes];
        [types addObject:@"text/plain"];
        [types addObject:@"text/html"];
        _sessionManager.responseSerializer.acceptableContentTypes = types;
    }
    return self;
}

- (nullable NSURLSessionDataTask *)GET:(NSString *)path
                            parameters:(nullable NSDictionary *)parameters
                               success:(SCNetworkSuccessBlock)success
                               failure:(SCNetworkFailureBlock)failure {
    return [self executeGET:path parameters:parameters allowAnonRetry:YES success:success failure:failure];
}

- (nullable NSURLSessionDataTask *)executeGET:(NSString *)path
                                   parameters:(nullable NSDictionary *)parameters
                               allowAnonRetry:(BOOL)allowAnonRetry
                                      success:(SCNetworkSuccessBlock)success
                                      failure:(SCNetworkFailureBlock)failure {
    NSMutableDictionary *headers = [NSMutableDictionary dictionary];
    if (self.anonymousCookie.length > 0) {
        headers[@"Cookie"] = self.anonymousCookie;
    }

#ifdef DEBUG
    NSLog(@"[SCNetwork] GET %@ params=%@", path, parameters ?: @{});
#endif

    __weak typeof(self) weakSelf = self;
    return [self.sessionManager GET:path
                         parameters:parameters
                            headers:headers
                           progress:nil
                            success:^(NSURLSessionDataTask * _Nonnull task, id _Nullable responseObject) {
        if (![responseObject isKindOfClass:[NSDictionary class]]) {
            NSError *parseError = [NSError errorWithDomain:SCNetworkErrorDomain
                                                      code:-1001
                                                  userInfo:@{NSLocalizedDescriptionKey: @"服务端响应格式异常"}];
            [weakSelf invokeFailure:failure error:parseError];
            return;
        }

        NSDictionary *dict = (NSDictionary *)responseObject;
        NSNumber *codeNum = dict[@"code"];
        NSInteger code = codeNum ? codeNum.integerValue : 200;

        // 遇到需要登录（301）时，自动调用本地 API 匿名游客接口兜底并重试一次
        if (code == 301 && allowAnonRetry && ![path isEqualToString:SCAPIPathRegisterAnonimous]) {
            [weakSelf fetchAnonymousCookieWithCompletion:^(BOOL ok) {
                if (ok) {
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

        if (code != 200) {
            NSString *msg = [dict[@"msg"] isKindOfClass:[NSString class]] ? dict[@"msg"] :
                            ([dict[@"message"] isKindOfClass:[NSString class]] ? dict[@"message"] : [NSString stringWithFormat:@"服务返回业务错误码 %ld", (long)code]);
            NSError *bizError = [NSError errorWithDomain:SCNetworkErrorDomain
                                                    code:code
                                                userInfo:@{NSLocalizedDescriptionKey: msg}];
            [weakSelf invokeFailure:failure error:bizError];
            return;
        }

        if (success) {
            dispatch_async(dispatch_get_main_queue(), ^{
                success(dict);
            });
        }
    } failure:^(NSURLSessionDataTask * _Nullable task, NSError * _Nonnull error) {
        // 主动取消的请求（如搜索防抖取消旧任务）保持原始 NSURLErrorCancelled 供业务层静默忽略
        if (error.code == NSURLErrorCancelled) {
            [weakSelf invokeFailure:failure error:error];
            return;
        }

        NSString *friendly = @"网络连接失败，请确认本机网易云 API（localhost:3000）已启动";
        if (error.code == NSURLErrorTimedOut) {
            friendly = @"请求超时，请检查本地网络或 API 服务状态";
        }
        NSError *wrapped = [NSError errorWithDomain:SCNetworkErrorDomain
                                               code:error.code
                                           userInfo:@{NSLocalizedDescriptionKey: friendly, NSUnderlyingErrorKey: error}];
        [weakSelf invokeFailure:failure error:wrapped];
    }];
}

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

- (void)invokeFailure:(SCNetworkFailureBlock)failure error:(NSError *)error {
    if (!failure) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        failure(error);
    });
}

@end
