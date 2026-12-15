//
//  SCAudioSessionManager.m
//  SpotifyClone
//
//  【音频会话与系统事件管理】
//  核心知识点：
//  1. AVAudioSession 配置（setCategory / setActive）底层涉及与系统守护进程 mediaserverd 的同步 XPC 通信，
//     在主线程调用会造成毫秒级至数十毫秒的卡顿，并触发 Xcode Thread Performance Checker 警告；
//     因此必须放在专用后台串行队列（sessionQueue）中执行。
//  2. 使用串行队列（DISPATCH_QUEUE_SERIAL）可保证多次 configurePlaybackSession 调用严格按顺序执行，
//     避免并发修改会话状态导致竞态条件。
//  3. 系统中断与路由变化通知不保证在主线程派发，回调播放器前必须显式切回主队列。
//

#import "SCAudioSessionManager.h"
#import <AVFoundation/AVFoundation.h>

@interface SCAudioSessionManager ()
/// 专用后台串行队列：隔离 AVAudioSession 的同步 XPC 阻塞调用，确保配置顺序执行且不卡顿主线程
@property (nonatomic, strong) dispatch_queue_t sessionQueue;
@end

@implementation SCAudioSessionManager

/// 初始化音频会话管理器：创建高优先级后台串行队列，并订阅系统中断与音频路由变更通知
- (instancetype)init {
    self = [super init];
    if (self) {
        // 指定 QOS_CLASS_USER_INITIATED，确保用户点击播放时能及时完成会话激活，同时不阻塞主线程 UI 渲染
        dispatch_queue_attr_t attr = dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INITIATED, 0);
        _sessionQueue = dispatch_queue_create("com.spotifyclone.audiosession", attr);

        // 监听系统级音频中断（如来电、FaceTime、闹钟、Siri 或其他 App 抢占音频焦点）
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(handleInterruption:)
                                                     name:AVAudioSessionInterruptionNotification
                                                   object:nil];
        // 监听音频输出路由变更（如拔出有线耳机、断开蓝牙耳机/车载音频）
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(handleRouteChange:)
                                                     name:AVAudioSessionRouteChangeNotification
                                                   object:nil];
    }
    return self;
}

/// 销毁时移除全部通知监听，防止野指针崩溃
- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

/// 异步配置并激活后台播放会话（需配合 Info.plist 中的 UIBackgroundModes = audio 生效）
- (void)configurePlaybackSession {
    // AVAudioSession 的 setCategory/setActive 会与系统音频服务同步 XPC 通信，
    // 放到后台串行队列异步执行，避免阻塞主线程并消除 Xcode Thread Performance Checker 紫色警告。
    dispatch_async(self.sessionQueue, ^{
        AVAudioSession *session = [AVAudioSession sharedInstance];
        NSError *error = nil;
        // AVAudioSessionCategoryPlayback 表示纯播放类别：锁屏/静音键开启/切后台时仍允许持续出声
        [session setCategory:AVAudioSessionCategoryPlayback error:&error];
        [session setActive:YES error:&error];
    });
}

#pragma mark - 系统音频通知处理

/// 处理系统音频中断通知（来电/闹钟/其他 App 独占音频）
- (void)handleInterruption:(NSNotification *)notification {
    NSNumber *typeValue = notification.userInfo[AVAudioSessionInterruptionTypeKey];
    if (!typeValue) return;
    AVAudioSessionInterruptionType type = (AVAudioSessionInterruptionType)typeValue.unsignedIntegerValue;
    if (type == AVAudioSessionInterruptionTypeBegan) {
        // 中断开始：通知播放器暂停播放（回到主线程以安全操作 AVPlayer 与更新 UI）
        dispatch_async(dispatch_get_main_queue(), ^{
            if (self.onShouldPause) self.onShouldPause();
        });
    } else if (type == AVAudioSessionInterruptionTypeEnded) {
        // 中断结束：仅当系统在 userInfo 中明确附带 ShouldResume 标志时才自动恢复播放
        // （例如短暂电话结束后可恢复；若因打开其他音乐 App 被打断，系统通常不给此标志，避免抢回焦点）
        NSNumber *optValue = notification.userInfo[AVAudioSessionInterruptionOptionKey];
        if (optValue && (optValue.unsignedIntegerValue & AVAudioSessionInterruptionOptionShouldResume)) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (self.onShouldResume) self.onShouldResume();
            });
        }
    }
}

/// 处理音频硬件路由变更通知（如耳机插拔、蓝牙设备断连）
- (void)handleRouteChange:(NSNotification *)notification {
    NSNumber *reasonVal = notification.userInfo[AVAudioSessionRouteChangeReasonKey];
    if (!reasonVal) return;
    // OldDeviceUnavailable 代表原先的输出设备（有线/蓝牙耳机）不可用，系统已回退到扬声器
    if ((AVAudioSessionRouteChangeReason)reasonVal.unsignedIntegerValue == AVAudioSessionRouteChangeReasonOldDeviceUnavailable) {
        // 耳机断开时自动暂停，防止公放尴尬（符合 Apple Human Interface Guidelines 媒体规范）
        dispatch_async(dispatch_get_main_queue(), ^{
            if (self.onShouldPause) self.onShouldPause();
        });
    }
}

@end
