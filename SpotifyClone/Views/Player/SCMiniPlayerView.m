//
//  SCMiniPlayerView.m
//  SpotifyClone
//
//  【实现说明】：实现全局迷你播放器的布局搭建、通知监听与销毁注销、封面主色取色过渡、底部细进度条动态约束更新以及播放/收藏快捷交互。
//

#import "SCMiniPlayerView.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCURLHelper.h"
#import "../../Utils/SCToast.h"
#import "../../Managers/SCMusicPlayerManager.h"
#import "../../Managers/SCLibraryManager.h"
#import <Masonry/Masonry.h>
#import <SDWebImage/SDWebImage.h>

@interface SCMiniPlayerView ()

/// 左侧 42pt 圆形微缩专辑封面
@property (nonatomic, strong) UIImageView *coverView;
/// 当前播放歌曲名称
@property (nonatomic, strong) UILabel *titleLabel;
/// 歌手名（若为离线文件或 VIP 试听版会附带绿色状态后缀）
@property (nonatomic, strong) UILabel *subtitleLabel;
/// 喜欢/取消喜欢快捷按钮
@property (nonatomic, strong) UIButton *likeButton;
/// 播放/暂停快捷按钮
@property (nonatomic, strong) UIButton *playButton;
/// 底部 2pt 细进度条轨道背景
@property (nonatomic, strong) UIView *progressTrack;
/// 底部 2pt 细进度条已播放填充视图
@property (nonatomic, strong) UIView *progressFill;
/// 缓存进度条宽度约束对象：高频收到进度通知时直接修改该约束数值，避免反复 remake/makeConstraints
@property (nonatomic, strong) MASConstraint *progressWidthConstraint;

@end

@implementation SCMiniPlayerView

#pragma mark - Lifecycle

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [SCTheme colorWithHex:0x2B2422 alpha:0.98];
        self.layer.cornerRadius = SCCornerRadiusMedium;
        self.clipsToBounds = YES;
        [self setupSubviews];
        [self bindNotifications];
        [self syncWithPlayer];
    }
    return self;
}

- (void)dealloc {
    // 必须移除 NSNotificationCenter 观察者，防止视图销毁后通知中心仍持有或派发消息引发异常
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

#pragma mark - Setup

/// 创建子视图并一次性建立全部 Masonry 约束（严格遵守只在初始化阶段 mas_makeConstraints 的纪律）
- (void)setupSubviews {
    _coverView = [[UIImageView alloc] init];
    _coverView.contentMode = UIViewContentModeScaleAspectFill;
    _coverView.layer.cornerRadius = SCCornerRadiusSmall;
    _coverView.clipsToBounds = YES;
    _coverView.backgroundColor = [SCTheme cardColor];

    _titleLabel = [[UILabel alloc] init];
    _titleLabel.font = [SCTheme subheadlineBoldFont];
    _titleLabel.textColor = [SCTheme textPrimaryColor];

    _subtitleLabel = [[UILabel alloc] init];
    _subtitleLabel.font = [SCTheme captionFont];
    _subtitleLabel.textColor = [SCTheme textSecondaryColor];

    _likeButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [_likeButton addTarget:self action:@selector(handleLikeTap) forControlEvents:UIControlEventTouchUpInside];

    _playButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _playButton.tintColor = [SCTheme textPrimaryColor];
    [_playButton addTarget:self action:@selector(handlePlayTap) forControlEvents:UIControlEventTouchUpInside];

    _progressTrack = [[UIView alloc] init];
    _progressTrack.backgroundColor = [[SCTheme textPrimaryColor] colorWithAlphaComponent:0.22];

    _progressFill = [[UIView alloc] init];
    _progressFill.backgroundColor = [SCTheme textPrimaryColor];

    [self addSubview:_coverView];
    [self addSubview:_titleLabel];
    [self addSubview:_subtitleLabel];
    [self addSubview:_likeButton];
    [self addSubview:_playButton];
    [self addSubview:_progressTrack];
    [_progressTrack addSubview:_progressFill];

    // 【Masonry 纪律】：全部约束仅在此创建一次；后续进度更新仅更新 progressWidthConstraint 常量值
    [_coverView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(self).offset(8.0);
        make.centerY.equalTo(self).offset(-1.0);
        make.size.mas_equalTo(CGSizeMake(42.0, 42.0));
    }];
    [_playButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(self).offset(-6.0);
        make.centerY.equalTo(self).offset(-1.0);
        make.size.mas_equalTo(CGSizeMake(40.0, 40.0));
    }];
    [_likeButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(_playButton.mas_left).offset(-2.0);
        make.centerY.equalTo(_playButton);
        make.size.mas_equalTo(CGSizeMake(36.0, 36.0));
    }];
    [_titleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(_coverView.mas_right).offset(10.0);
        make.right.equalTo(_likeButton.mas_left).offset(-6.0);
        make.bottom.equalTo(self.mas_centerY).offset(-1.0);
    }];
    [_subtitleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.right.equalTo(_titleLabel);
        make.top.equalTo(self.mas_centerY).offset(1.0);
    }];
    [_progressTrack mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(self).offset(8.0);
        make.right.equalTo(self).offset(-8.0);
        make.bottom.equalTo(self);
        make.height.mas_equalTo(2.0);
    }];
    [_progressFill mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.top.bottom.equalTo(_progressTrack);
        self.progressWidthConstraint = make.width.mas_equalTo(0.0);
    }];

    // 给整条容器添加轻触手势，用于展开全屏播放器（UIButton 子视图会优先拦截自身区域点击，互不冲突）
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleExpandTap)];
    [self addGestureRecognizer:tap];
}

/// 绑定播放器核心事件通知与曲库收藏变更通知（通知均由对应 Manager 在主线程发出）
- (void)bindNotifications {
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(syncWithPlayer) name:SCPlayerTrackDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(syncWithPlayer) name:SCPlayerStateDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(syncWithPlayer) name:SCLibraryDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(handleProgressNotification:) name:SCPlayerProgressDidChangeNotification object:nil];
}

#pragma mark - Sync & Notifications

- (void)setSuppressed:(BOOL)suppressed {
    if (_suppressed == suppressed) return;
    _suppressed = suppressed;
    [self updateVisibility];
}

- (void)updateVisibility {
    BOOL hasSong = ([SCMusicPlayerManager sharedManager].currentSong != nil);
    self.hidden = self.suppressed || !hasSong;
}

/// 从 SCMusicPlayerManager 与 SCLibraryManager 拉取最新状态刷新 UI（主线程调用）
- (void)syncWithPlayer {
    SCMusicPlayerManager *pm = [SCMusicPlayerManager sharedManager];
    SCSongModel *song = pm.currentSong;
    [self updateVisibility];
    if (!song) return;

    self.titleLabel.text = song.name;
    // 根据播放源（沙盒离线音频 / VIP 30 秒试听版 / 普通在线流）区分副标题文案与高亮颜色
    if (pm.isPlayingOfflineFile) {
        self.subtitleLabel.text = [NSString stringWithFormat:@"%@ · 离线音频", song.artistName];
        self.subtitleLabel.textColor = [SCTheme brandGreenColor];
    } else if (song.isTrial) {
        self.subtitleLabel.text = [NSString stringWithFormat:@"%@ · VIP 试听版", song.artistName];
        self.subtitleLabel.textColor = [SCTheme brandGreenColor];
    } else {
        self.subtitleLabel.text = song.artistName;
        self.subtitleLabel.textColor = [SCTheme textSecondaryColor];
    }

    NSURL *url = [SCURLHelper imageURLWithString:song.coverURL size:160];
    // 使用 __weak 防止 SDWebImage 异步加载回调与动画 Block 强持有 self
    __weak typeof(self) weakSelf = self;
    [self.coverView sd_setImageWithURL:url
                      placeholderImage:[UIImage systemImageNamed:@"music.note"]
                             completed:^(UIImage * _Nullable image, NSError * _Nullable error, SDImageCacheType cacheType, NSURL * _Nullable imageURL) {
        // 从封面提取低亮度主色调，若图片为空则回退默认深棕灰，并通过 0.25s 动画平滑过渡背景色
        UIColor *tint = [SCTheme dominantDarkTintFromImage:image fallback:[SCTheme colorWithHex:0x2B2422 alpha:0.98]];
        [UIView animateWithDuration:0.25 animations:^{
            weakSelf.backgroundColor = [tint colorWithAlphaComponent:0.97];
        }];
    }];

    BOOL liked = [[SCLibraryManager sharedManager] isSongLiked:song.songId];
    NSString *likeIcon = liked ? @"checkmark.circle.fill" : @"plus.circle";
    [self.likeButton setImage:[UIImage systemImageNamed:likeIcon] forState:UIControlStateNormal];
    self.likeButton.tintColor = liked ? [SCTheme brandGreenColor] : [SCTheme textSecondaryColor];

    NSString *playIcon = pm.isPlaying ? @"pause.fill" : @"play.fill";
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:19.0 weight:UIImageSymbolWeightBold];
    [self.playButton setImage:[UIImage systemImageNamed:playIcon withConfiguration:cfg] forState:UIControlStateNormal];
}

/// 响应播放进度通知，按当前轨道实际宽度比例更新进度条宽度约束
- (void)handleProgressNotification:(NSNotification *)note {
    double current = [note.userInfo[@"currentTime"] doubleValue];
    double duration = [note.userInfo[@"duration"] doubleValue];
    // 将比例钳位在 [0.0, 1.0]，避免总时长为 0 或播放器短暂抖动导致负宽度/越界宽度
    CGFloat ratio = (duration > 0) ? MAX(0.0, MIN(1.0, (CGFloat)(current / duration))) : 0.0;
    CGFloat trackWidth = CGRectGetWidth(self.progressTrack.bounds);
    // 直接更新缓存的 MASConstraint 数值，性能开销远低于 remakeConstraints
    self.progressWidthConstraint.mas_equalTo(trackWidth * ratio);
}

#pragma mark - Actions

/// 切换当前在播歌曲的喜欢状态，并异步持久化至 WCDB（SCLibraryManager 变更后会发出通知刷新按钮图标）
- (void)handleLikeTap {
    SCSongModel *song = [SCMusicPlayerManager sharedManager].currentSong;
    if (!song) return;
    [[SCLibraryManager sharedManager] toggleLikeSong:song completion:^(BOOL isLiked) {
        [SCToast showMessage:isLiked ? @"已加入「我喜欢的歌曲」" : @"已取消喜欢"];
    }];
}

/// 切换播放/暂停状态
- (void)handlePlayTap {
    [[SCMusicPlayerManager sharedManager] togglePlayPause];
}

/// 通知宿主控制器（SCMainTabBarController）展开全屏播放器
- (void)handleExpandTap {
    if (self.onExpandTap) self.onExpandTap();
}

@end
