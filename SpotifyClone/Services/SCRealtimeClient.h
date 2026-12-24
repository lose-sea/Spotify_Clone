//
//  SCRealtimeClient.h
//  SpotifyClone
//
//  基于 iOS 15+ 原生 NSURLSessionWebSocketTask 的实时推送客户端：
//  - 自动 JWT 鉴权、指数退避重连、20s 心跳保活
//  - 5 次 ping/pong 中位数计算 serverTimeMs - localMs，支撑一起听毫秒级同步
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSNotificationName const SCRealtimeEventNotification;
FOUNDATION_EXPORT NSNotificationName const SCRealtimeConnectionStateDidChangeNotification;

@interface SCRealtimeClient : NSObject

+ (instancetype)sharedClient;

@property (nonatomic, assign, readonly, getter=isConnected) BOOL connected;
@property (nonatomic, assign, readonly) double clockOffsetMs;

- (void)connectWithAccessToken:(NSString *)accessToken;
- (void)disconnect;
- (void)sendEvent:(NSString *)event data:(NSDictionary *)data;
- (int64_t)estimatedServerTimeMs;

@end

NS_ASSUME_NONNULL_END
