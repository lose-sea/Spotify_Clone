//
//  SCAudioSessionManager.m
//  SpotifyClone
//

#import "SCAudioSessionManager.h"
#import <AVFoundation/AVFoundation.h>

@interface SCAudioSessionManager ()
@property (nonatomic, strong) dispatch_queue_t sessionQueue;
@end

@implementation SCAudioSessionManager

- (instancetype)init {
    self = [super init];
    if (self) {
        dispatch_queue_attr_t attr = dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INITIATED, 0);
        _sessionQueue = dispatch_queue_create("com.spotifyclone.audiosession", attr);

        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(handleInterruption:)
                                                     name:AVAudioSessionInterruptionNotification
                                                   object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(handleRouteChange:)
                                                     name:AVAudioSessionRouteChangeNotification
                                                   object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)configurePlaybackSession {
    // AVAudioSession 的 setCategory/setActive 会与系统音频服务同步 XPC 通信，
    // 放到后台串行队列异步执行，避免阻塞主线程并消除 Xcode Thread Performance Checker 紫色警告。
    dispatch_async(self.sessionQueue, ^{
        AVAudioSession *session = [AVAudioSession sharedInstance];
        NSError *error = nil;
        [session setCategory:AVAudioSessionCategoryPlayback error:&error];
        [session setActive:YES error:&error];
    });
}

- (void)handleInterruption:(NSNotification *)notification {
    NSNumber *typeValue = notification.userInfo[AVAudioSessionInterruptionTypeKey];
    if (!typeValue) return;
    AVAudioSessionInterruptionType type = (AVAudioSessionInterruptionType)typeValue.unsignedIntegerValue;
    if (type == AVAudioSessionInterruptionTypeBegan) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (self.onShouldPause) self.onShouldPause();
        });
    } else if (type == AVAudioSessionInterruptionTypeEnded) {
        NSNumber *optValue = notification.userInfo[AVAudioSessionInterruptionOptionKey];
        if (optValue && (optValue.unsignedIntegerValue & AVAudioSessionInterruptionOptionShouldResume)) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (self.onShouldResume) self.onShouldResume();
            });
        }
    }
}

- (void)handleRouteChange:(NSNotification *)notification {
    NSNumber *reasonVal = notification.userInfo[AVAudioSessionRouteChangeReasonKey];
    if (!reasonVal) return;
    if ((AVAudioSessionRouteChangeReason)reasonVal.unsignedIntegerValue == AVAudioSessionRouteChangeReasonOldDeviceUnavailable) {
        // 耳机断开时自动暂停，防止公放尴尬
        dispatch_async(dispatch_get_main_queue(), ^{
            if (self.onShouldPause) self.onShouldPause();
        });
    }
}

@end
