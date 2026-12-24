//
//  SCRealtimeClient.m
//  SpotifyClone
//

#import "SCRealtimeClient.h"
#import "SCSocialAPIClient.h"

NSNotificationName const SCRealtimeEventNotification = @"SCRealtimeEventNotification";
NSNotificationName const SCRealtimeConnectionStateDidChangeNotification = @"SCRealtimeConnectionStateDidChangeNotification";

@interface SCRealtimeClient () <NSURLSessionWebSocketDelegate>
@property (nonatomic, strong, nullable) NSURLSession *session;
@property (nonatomic, strong, nullable) NSURLSessionWebSocketTask *wsTask;
@property (nonatomic, copy, nullable) NSString *activeToken;
@property (nonatomic, assign, readwrite, getter=isConnected) BOOL connected;
@property (nonatomic, assign, readwrite) double clockOffsetMs;
@property (nonatomic, strong) NSMutableArray<NSNumber *> *offsetSamples;
@property (nonatomic, strong, nullable) NSTimer *heartbeatTimer;
@property (nonatomic, assign) NSInteger retryAttempt;
@property (nonatomic, assign) BOOL manualDisconnect;
@property (nonatomic, assign) NSUInteger connectionEpoch;
@end

@implementation SCRealtimeClient

+ (instancetype)sharedClient {
    static SCRealtimeClient *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[SCRealtimeClient alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _offsetSamples = [NSMutableArray array];
        _session = [NSURLSession sessionWithConfiguration:[NSURLSessionConfiguration defaultSessionConfiguration]
                                                   delegate:self
                                              delegateQueue:[NSOperationQueue mainQueue]];
    }
    return self;
}

- (void)connectWithAccessToken:(NSString *)accessToken {
    if (accessToken.length == 0) return;
    if (self.connected && [self.activeToken isEqualToString:accessToken]) return;

    self.manualDisconnect = NO;
    self.activeToken = accessToken;
    self.retryAttempt = 0;
    [self openSocket];
}

- (void)disconnect {
    self.manualDisconnect = YES;
    self.activeToken = nil;
    self.connectionEpoch += 1;
    [self stopHeartbeat];
    if (self.wsTask) {
        [self.wsTask cancelWithCloseCode:NSURLSessionWebSocketCloseCodeNormalClosure reason:nil];
        self.wsTask = nil;
    }
    [self setConnectedState:NO];
}

- (void)openSocket {
    if (self.manualDisconnect || self.activeToken.length == 0) return;
    [self stopHeartbeat];
    if (self.wsTask) {
        [self.wsTask cancelWithCloseCode:NSURLSessionWebSocketCloseCodeGoingAway reason:nil];
        self.wsTask = nil;
    }

    NSString *base = [SCSocialAPIClient baseURLString];
    if ([base hasPrefix:@"https://"]) {
        base = [@"wss://" stringByAppendingString:[base substringFromIndex:8]];
    } else if ([base hasPrefix:@"http://"]) {
        base = [@"ws://" stringByAppendingString:[base substringFromIndex:7]];
    }
    NSString *encodedToken = [self.activeToken stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]] ?: @"";
    NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"%@/ws?token=%@", base, encodedToken]];
    if (!url) return;

    self.connectionEpoch += 1;
    NSUInteger epoch = self.connectionEpoch;
    self.wsTask = [self.session webSocketTaskWithURL:url];
    [self.wsTask resume];
    [self receiveNextForEpoch:epoch];
}

- (void)receiveNextForEpoch:(NSUInteger)epoch {
    __weak typeof(self) weakSelf = self;
    [self.wsTask receiveMessageWithCompletionHandler:^(NSURLSessionWebSocketMessage * _Nullable message, NSError * _Nullable error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || strongSelf.connectionEpoch != epoch) return;
        if (error) {
            [strongSelf handleSocketClosedForEpoch:epoch];
            return;
        }
        if (message.type == NSURLSessionWebSocketMessageTypeString && message.string.length > 0) {
            NSData *data = [message.string dataUsingEncoding:NSUTF8StringEncoding];
            NSDictionary *env = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            if ([env isKindOfClass:[NSDictionary class]]) {
                [strongSelf handleEnvelope:env];
            }
        }
        [strongSelf receiveNextForEpoch:epoch];
    }];
}

- (void)handleEnvelope:(NSDictionary *)env {
    NSString *event = [env[@"event"] isKindOfClass:[NSString class]] ? env[@"event"] : @"";
    NSDictionary *data = [env[@"data"] isKindOfClass:[NSDictionary class]] ? env[@"data"] : @{};
    if ([event isEqualToString:@"pong"]) {
        double sendMs = [data[@"clientTimeMs"] doubleValue];
        double serverMs = [data[@"serverTimeMs"] doubleValue];
        double recvMs = [[NSDate date] timeIntervalSince1970] * 1000.0;
        if (sendMs > 0 && serverMs > 0) {
            double sample = serverMs - (sendMs + recvMs) * 0.5;
            [self.offsetSamples addObject:@(sample)];
            if (self.offsetSamples.count > 7) [self.offsetSamples removeObjectAtIndex:0];
            NSArray<NSNumber *> *sorted = [self.offsetSamples sortedArrayUsingSelector:@selector(compare:)];
            self.clockOffsetMs = [sorted[sorted.count / 2] doubleValue];
        }
        return;
    }
    if (event.length > 0) {
        [[NSNotificationCenter defaultCenter] postNotificationName:SCRealtimeEventNotification
                                                            object:self
                                                          userInfo:@{@"event": event, @"data": data}];
    }
}

- (void)sendEvent:(NSString *)event data:(NSDictionary *)data {
    if (!self.wsTask || !self.connected) return;
    NSDictionary *env = @{@"event": event ?: @"", @"data": data ?: @{}};
    NSData *jsonData = [NSJSONSerialization dataWithJSONObject:env options:0 error:nil];
    NSString *str = [[NSString alloc] initWithData:jsonData encoding:NSUTF8StringEncoding];
    if (!str) return;
    NSURLSessionWebSocketMessage *msg = [[NSURLSessionWebSocketMessage alloc] initWithString:str];
    [self.wsTask sendMessage:msg completionHandler:^(__unused NSError * _Nullable error) {}];
}

- (void)sendClockPing {
    int64_t nowMs = (int64_t)([[NSDate date] timeIntervalSince1970] * 1000.0);
    [self sendEvent:@"ping" data:@{@"clientTimeMs": @(nowMs)}];
}

- (int64_t)estimatedServerTimeMs {
    double localMs = [[NSDate date] timeIntervalSince1970] * 1000.0;
    return (int64_t)(localMs + self.clockOffsetMs);
}

- (void)startHeartbeatAndClockSync {
    [self stopHeartbeat];
    [self.offsetSamples removeAllObjects];
    // 建连后连续 5 次 ping/pong 取中位数，快速校准时钟偏移
    for (int i = 0; i < 5; i++) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(i * 0.22 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (self.connected) [self sendClockPing];
        });
    }
    __weak typeof(self) weakSelf = self;
    self.heartbeatTimer = [NSTimer scheduledTimerWithTimeInterval:20.0 repeats:YES block:^(__unused NSTimer *t) {
        [weakSelf sendClockPing];
    }];
}

- (void)stopHeartbeat {
    [self.heartbeatTimer invalidate];
    self.heartbeatTimer = nil;
}

- (void)setConnectedState:(BOOL)connected {
    if (self.connected == connected) return;
    self.connected = connected;
    [[NSNotificationCenter defaultCenter] postNotificationName:SCRealtimeConnectionStateDidChangeNotification object:self];
}

- (void)handleSocketClosedForEpoch:(NSUInteger)epoch {
    if (self.connectionEpoch != epoch) return;
    [self stopHeartbeat];
    [self setConnectedState:NO];
    if (self.manualDisconnect || self.activeToken.length == 0) return;

    self.retryAttempt = MIN(self.retryAttempt + 1, 5);
    NSTimeInterval delay = MIN(pow(2.0, self.retryAttempt - 1), 15.0);
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || strongSelf.connectionEpoch != epoch || strongSelf.manualDisconnect) return;
        [strongSelf openSocket];
    });
}

#pragma mark - NSURLSessionWebSocketDelegate

- (void)URLSession:(NSURLSession *)session webSocketTask:(NSURLSessionWebSocketTask *)webSocketTask didOpenWithProtocol:(nullable NSString *)protocol {
    if (webSocketTask != self.wsTask) return;
    self.retryAttempt = 0;
    [self setConnectedState:YES];
    [self startHeartbeatAndClockSync];
}

- (void)URLSession:(NSURLSession *)session webSocketTask:(NSURLSessionWebSocketTask *)webSocketTask didCloseWithCode:(NSURLSessionWebSocketCloseCode)closeCode reason:(nullable NSData *)reason {
    if (webSocketTask != self.wsTask) return;
    [self handleSocketClosedForEpoch:self.connectionEpoch];
}

@end
