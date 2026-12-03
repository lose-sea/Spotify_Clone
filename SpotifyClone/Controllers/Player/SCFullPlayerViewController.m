//
//  SCFullPlayerViewController.m
//  SpotifyClone
//

#import "SCFullPlayerViewController.h"
#import "SCLyricViewController.h"
#import "SCPlayQueueViewController.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCURLHelper.h"
#import "../../Utils/SCToast.h"
#import "../../Managers/SCMusicPlayerManager.h"
#import "../../Managers/SCLibraryManager.h"
#import "../../Managers/SCDownloadManager.h"
#import "../../Views/Common/SCSongTableViewCell.h"
#import <Masonry/Masonry.h>
#import <SDWebImage/SDWebImage.h>

@interface SCFullPlayerViewController ()

@property (nonatomic, strong) CAGradientLayer *bgGradientLayer;
@property (nonatomic, strong) UIScrollView *scrollView;
@property (nonatomic, strong) UILabel *sourcePrefixLabel;
@property (nonatomic, strong) UILabel *sourceLabel;
@property (nonatomic, strong) UIImageView *coverView;
@property (nonatomic, strong) UIView *lyricCardView;
@property (nonatomic, strong) UILabel *liveLineLabel;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *artistLabel;
@property (nonatomic, strong) UILabel *badgeLabel;
@property (nonatomic, strong) UIButton *likeButton;
@property (nonatomic, strong) UISlider *progressSlider;
@property (nonatomic, strong) UILabel *elapsedLabel;
@property (nonatomic, strong) UILabel *totalLabel;
@property (nonatomic, strong) UIButton *shuffleButton;
@property (nonatomic, strong) UIButton *playPauseButton;
@property (nonatomic, strong) UIButton *repeatButton;
@property (nonatomic, strong) UILabel *lyricPreviewLabel;
@property (nonatomic, assign) BOOL isDraggingSlider;

@end

@implementation SCFullPlayerViewController

- (UIStatusBarStyle)preferredStatusBarStyle {
    return UIStatusBarStyleLightContent;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme backgroundColor];
    [self setupGradientBackground];
    [self setupScrollablePlayerUI];
    [self bindNotifications];
    [self syncAll];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.bgGradientLayer.frame = self.view.bounds;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)setupGradientBackground {
    _bgGradientLayer = [CAGradientLayer layer];
    _bgGradientLayer.colors = @[
        (id)[SCTheme colorWithHex:0x1E3D2F alpha:1.0].CGColor,
        (id)[SCTheme colorWithHex:0x14241E alpha:1.0].CGColor,
        (id)[SCTheme backgroundColor].CGColor
    ];
    _bgGradientLayer.locations = @[@0.0, @0.55, @1.0];
    [self.view.layer insertSublayer:_bgGradientLayer atIndex:0];
}

- (void)setupScrollablePlayerUI {
    _scrollView = [[UIScrollView alloc] init];
    _scrollView.showsVerticalScrollIndicator = NO;
    [self.view addSubview:_scrollView];
    [_scrollView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.edges.equalTo(self.view);
    }];

    UIView *content = [[UIView alloc] init];
    [_scrollView addSubview:content];
    [content mas_makeConstraints:^(MASConstraintMaker *make) {
        make.edges.equalTo(_scrollView);
        make.width.equalTo(_scrollView);
    }];

    // 1. 顶栏（收起 + 两行来源标题 + 更多，对照图 12）
    UIButton *downBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [downBtn setImage:[UIImage systemImageNamed:@"chevron.down"] forState:UIControlStateNormal];
    downBtn.tintColor = [SCTheme textPrimaryColor];
    [downBtn addTarget:self action:@selector(handleClose) forControlEvents:UIControlEventTouchUpInside];

    _sourcePrefixLabel = [[UILabel alloc] init];
    _sourcePrefixLabel.font = [UIFont systemFontOfSize:11.0 weight:UIFontWeightRegular];
    _sourcePrefixLabel.textColor = [[SCTheme textPrimaryColor] colorWithAlphaComponent:0.78];
    _sourcePrefixLabel.textAlignment = NSTextAlignmentCenter;
    _sourcePrefixLabel.text = @"播放自“歌单”";

    _sourceLabel = [[UILabel alloc] init];
    _sourceLabel.font = [SCTheme subheadlineBoldFont];
    _sourceLabel.textColor = [SCTheme textPrimaryColor];
    _sourceLabel.textAlignment = NSTextAlignmentCenter;
    _sourceLabel.text = @"正在播放";

    UIButton *moreBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [moreBtn setImage:[UIImage systemImageNamed:@"ellipsis"] forState:UIControlStateNormal];
    moreBtn.tintColor = [SCTheme textPrimaryColor];
    [moreBtn addTarget:self action:@selector(handleMore) forControlEvents:UIControlEventTouchUpInside];

    // 2. 封面图
    _coverView = [[UIImageView alloc] init];
    _coverView.contentMode = UIViewContentModeScaleAspectFill;
    _coverView.layer.cornerRadius = SCCornerRadiusMedium;
    _coverView.clipsToBounds = YES;
    _coverView.backgroundColor = [SCTheme cardColor];

    // 3. 单行实时歌词预览
    _liveLineLabel = [[UILabel alloc] init];
    _liveLineLabel.font = [SCTheme subheadlineBoldFont];
    _liveLineLabel.textColor = [[SCTheme textPrimaryColor] colorWithAlphaComponent:0.88];
    _liveLineLabel.numberOfLines = 1;

    // 4. 歌名、歌手、徽标与收藏
    _titleLabel = [[UILabel alloc] init];
    _titleLabel.font = [SCTheme playerTitleFont];
    _titleLabel.textColor = [SCTheme textPrimaryColor];

    _artistLabel = [[UILabel alloc] init];
    _artistLabel.font = [SCTheme bodyFont];
    _artistLabel.textColor = [SCTheme textSecondaryColor];

    _badgeLabel = [[UILabel alloc] init];
    _badgeLabel.font = [SCTheme captionFont];
    _badgeLabel.textColor = [SCTheme brandGreenColor];

    _likeButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [_likeButton addTarget:self action:@selector(handleLike) forControlEvents:UIControlEventTouchUpInside];

    // 5. 进度条与时间
    _progressSlider = [[UISlider alloc] init];
    _progressSlider.minimumTrackTintColor = [SCTheme textPrimaryColor];
    _progressSlider.maximumTrackTintColor = [[SCTheme textPrimaryColor] colorWithAlphaComponent:0.25];
    _progressSlider.thumbTintColor = [SCTheme textPrimaryColor];
    [_progressSlider addTarget:self action:@selector(handleSliderDown) forControlEvents:UIControlEventTouchDown];
    [_progressSlider addTarget:self action:@selector(handleSliderChanged) forControlEvents:UIControlEventValueChanged];
    [_progressSlider addTarget:self action:@selector(handleSliderUp) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];

    _elapsedLabel = [[UILabel alloc] init];
    _elapsedLabel.font = [SCTheme captionFont];
    _elapsedLabel.textColor = [SCTheme textSecondaryColor];

    _totalLabel = [[UILabel alloc] init];
    _totalLabel.font = [SCTheme captionFont];
    _totalLabel.textColor = [SCTheme textSecondaryColor];
    _totalLabel.textAlignment = NSTextAlignmentRight;

    // 6. 5 键播控栏
    _shuffleButton = [self buildControlButton:@"shuffle" size:20.0 action:@selector(handleToggleShuffle)];
    UIButton *prevBtn = [self buildControlButton:@"backward.end.fill" size:28.0 action:@selector(handlePrev)];
    _playPauseButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _playPauseButton.backgroundColor = [SCTheme textPrimaryColor];
    _playPauseButton.tintColor = [SCTheme pureBlackColor];
    _playPauseButton.layer.cornerRadius = 32.0;
    [_playPauseButton addTarget:self action:@selector(handlePlayPause) forControlEvents:UIControlEventTouchUpInside];
    UIButton *nextBtn = [self buildControlButton:@"forward.end.fill" size:28.0 action:@selector(handleNext)];
    _repeatButton = [self buildControlButton:@"repeat" size:20.0 action:@selector(handleToggleRepeat)];

    // 7. 次级工具栏（下载 / 分享 / 队列）
    UIButton *downloadBtn = [self buildControlButton:@"arrow.down.circle" size:20.0 action:@selector(handleDownload)];
    UIButton *shareBtn = [self buildControlButton:@"square.and.arrow.up" size:20.0 action:@selector(handleShare)];
    UIButton *queueBtn = [self buildControlButton:@"list.bullet" size:20.0 action:@selector(handleQueue)];

    // 8. 歌词预览圆角卡片（对照 cfab4950...jpg & 图 12）
    UIView *lyricCard = [[UIView alloc] init];
    lyricCard.backgroundColor = [SCTheme colorWithHex:0x274C3A alpha:0.95];
    lyricCard.layer.cornerRadius = SCCornerRadiusLarge;
    self.lyricCardView = lyricCard;
    UITapGestureRecognizer *lyricTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleOpenFullLyric)];
    [lyricCard addGestureRecognizer:lyricTap];

    UILabel *cardHeader = [[UILabel alloc] init];
    cardHeader.text = @"歌词预览";
    cardHeader.font = [SCTheme subheadlineBoldFont];
    cardHeader.textColor = [SCTheme textPrimaryColor];

    _lyricPreviewLabel = [[UILabel alloc] init];
    _lyricPreviewLabel.font = [SCTheme sectionTitleFont];
    _lyricPreviewLabel.textColor = [SCTheme textPrimaryColor];
    _lyricPreviewLabel.numberOfLines = 4;

    UIButton *showLyricBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [showLyricBtn setTitle:@"显示歌词" forState:UIControlStateNormal];
    [showLyricBtn setTitleColor:[SCTheme pureBlackColor] forState:UIControlStateNormal];
    showLyricBtn.titleLabel.font = [SCTheme subheadlineBoldFont];
    showLyricBtn.backgroundColor = [SCTheme textPrimaryColor];
    showLyricBtn.layer.cornerRadius = 16.0;
    [showLyricBtn addTarget:self action:@selector(handleOpenFullLyric) forControlEvents:UIControlEventTouchUpInside];

    [lyricCard addSubview:cardHeader];
    [lyricCard addSubview:_lyricPreviewLabel];
    [lyricCard addSubview:showLyricBtn];

    NSArray *subs = @[downBtn, _sourcePrefixLabel, _sourceLabel, moreBtn, _coverView, _liveLineLabel,
                      _titleLabel, _artistLabel, _badgeLabel, _likeButton,
                      _progressSlider, _elapsedLabel, _totalLabel,
                      _shuffleButton, prevBtn, _playPauseButton, nextBtn, _repeatButton,
                      downloadBtn, shareBtn, queueBtn, lyricCard];
    for (UIView *v in subs) [content addSubview:v];

    [downBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(content.mas_safeAreaLayoutGuideTop).offset(8.0);
        make.left.equalTo(content).offset(16.0);
        make.size.mas_equalTo(CGSizeMake(40.0, 40.0));
    }];
    [moreBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.centerY.equalTo(downBtn);
        make.right.equalTo(content).offset(-16.0);
        make.size.mas_equalTo(CGSizeMake(40.0, 40.0));
    }];
    [_sourcePrefixLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.bottom.equalTo(downBtn.mas_centerY).offset(-1.0);
        make.left.equalTo(downBtn.mas_right).offset(8.0);
        make.right.equalTo(moreBtn.mas_left).offset(-8.0);
    }];
    [_sourceLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(downBtn.mas_centerY).offset(1.0);
        make.left.right.equalTo(_sourcePrefixLabel);
    }];
    [_coverView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(downBtn.mas_bottom).offset(20.0);
        make.left.equalTo(content).offset(24.0);
        make.right.equalTo(content).offset(-24.0);
        make.height.equalTo(_coverView.mas_width);
    }];
    [_liveLineLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_coverView.mas_bottom).offset(18.0);
        make.left.right.equalTo(_coverView);
    }];
    [_likeButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(_coverView);
        make.top.equalTo(_liveLineLabel.mas_bottom).offset(14.0);
        make.size.mas_equalTo(CGSizeMake(36.0, 36.0));
    }];
    [_titleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(_coverView);
        make.right.equalTo(_likeButton.mas_left).offset(-8.0);
        make.top.equalTo(_liveLineLabel.mas_bottom).offset(10.0);
    }];
    [_artistLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.right.equalTo(_titleLabel);
        make.top.equalTo(_titleLabel.mas_bottom).offset(4.0);
    }];
    [_badgeLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.right.equalTo(_titleLabel);
        make.top.equalTo(_artistLabel.mas_bottom).offset(4.0);
    }];
    [_progressSlider mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_badgeLabel.mas_bottom).offset(14.0);
        make.left.right.equalTo(_coverView);
    }];
    [_elapsedLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(_progressSlider);
        make.top.equalTo(_progressSlider.mas_bottom).offset(4.0);
    }];
    [_totalLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(_progressSlider);
        make.centerY.equalTo(_elapsedLabel);
    }];
    [_playPauseButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_elapsedLabel.mas_bottom).offset(14.0);
        make.centerX.equalTo(content);
        make.size.mas_equalTo(CGSizeMake(64.0, 64.0));
    }];
    [prevBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(_playPauseButton.mas_left).offset(-26.0);
        make.centerY.equalTo(_playPauseButton);
        make.size.mas_equalTo(CGSizeMake(44.0, 44.0));
    }];
    [nextBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(_playPauseButton.mas_right).offset(26.0);
        make.centerY.equalTo(_playPauseButton);
        make.size.mas_equalTo(CGSizeMake(44.0, 44.0));
    }];
    [_shuffleButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(_coverView);
        make.centerY.equalTo(_playPauseButton);
        make.size.mas_equalTo(CGSizeMake(36.0, 36.0));
    }];
    [_repeatButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(_coverView);
        make.centerY.equalTo(_playPauseButton);
        make.size.mas_equalTo(CGSizeMake(36.0, 36.0));
    }];
    [downloadBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(_coverView);
        make.top.equalTo(_playPauseButton.mas_bottom).offset(18.0);
        make.size.mas_equalTo(CGSizeMake(36.0, 36.0));
    }];
    [queueBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(_coverView);
        make.centerY.equalTo(downloadBtn);
        make.size.mas_equalTo(CGSizeMake(36.0, 36.0));
    }];
    [shareBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(queueBtn.mas_left).offset(-12.0);
        make.centerY.equalTo(downloadBtn);
        make.size.mas_equalTo(CGSizeMake(36.0, 36.0));
    }];
    [lyricCard mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(downloadBtn.mas_bottom).offset(22.0);
        make.left.right.equalTo(_coverView);
        make.bottom.equalTo(content).offset(-36.0);
    }];
    [cardHeader mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(lyricCard).offset(16.0);
        make.left.equalTo(lyricCard).offset(16.0);
    }];
    [_lyricPreviewLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(cardHeader.mas_bottom).offset(14.0);
        make.left.equalTo(lyricCard).offset(16.0);
        make.right.equalTo(lyricCard).offset(-16.0);
    }];
    [showLyricBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_lyricPreviewLabel.mas_bottom).offset(16.0);
        make.left.equalTo(lyricCard).offset(16.0);
        make.bottom.equalTo(lyricCard).offset(-16.0);
        make.size.mas_equalTo(CGSizeMake(96.0, 32.0));
    }];
}

- (UIButton *)buildControlButton:(NSString *)icon size:(CGFloat)size action:(SEL)action {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:size weight:UIImageSymbolWeightMedium];
    [btn setImage:[UIImage systemImageNamed:icon withConfiguration:cfg] forState:UIControlStateNormal];
    btn.tintColor = [SCTheme textPrimaryColor];
    [btn addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return btn;
}

- (void)bindNotifications {
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(syncAll) name:SCPlayerTrackDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(syncAll) name:SCPlayerStateDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(syncAll) name:SCPlayerLyricDidUpdateNotification object:nil];
    [nc addObserver:self selector:@selector(syncAll) name:SCLibraryDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(handleProgress:) name:SCPlayerProgressDidChangeNotification object:nil];
}

- (void)syncAll {
    SCMusicPlayerManager *pm = [SCMusicPlayerManager sharedManager];
    SCSongModel *song = pm.currentSong;
    self.sourcePrefixLabel.text = song.albumName.length > 0 ? @"播放自“专辑”" : @"正在播放";
    self.sourceLabel.text = song.albumName.length > 0 ? song.albumName : (song.artistName ?: @"SpotifyClone");
    self.titleLabel.text = song.name ?: @"未选择歌曲";
    self.artistLabel.text = song.artistName ?: @"";

    if (pm.isPlayingOfflineFile) {
        self.badgeLabel.text = @"● 离线音频本地播放";
    } else if (song.isTrial) {
        self.badgeLabel.text = [NSString stringWithFormat:@"● VIP 试听版（%.0f 秒）", song.trialEndSeconds > 0 ? song.trialEndSeconds : 30.0];
    } else {
        self.badgeLabel.text = @" ";
    }

    NSURL *coverURL = [SCURLHelper imageURLWithString:song.coverURL size:640];
    __weak typeof(self) weakSelf = self;
    [self.coverView sd_setImageWithURL:coverURL
                      placeholderImage:[UIImage systemImageNamed:@"music.note"]
                             completed:^(UIImage * _Nullable image, NSError * _Nullable error, SDImageCacheType cacheType, NSURL * _Nullable imageURL) {
        UIColor *dominant = [SCTheme dominantDarkTintFromImage:image fallback:[SCTheme colorWithHex:0x1E3D2F alpha:1.0]];
        weakSelf.bgGradientLayer.colors = @[
            (id)dominant.CGColor,
            (id)[dominant colorWithAlphaComponent:0.55].CGColor,
            (id)[SCTheme backgroundColor].CGColor
        ];
        weakSelf.lyricCardView.backgroundColor = [dominant colorWithAlphaComponent:0.92];
    }];

    BOOL liked = [[SCLibraryManager sharedManager] isSongLiked:song.songId];
    [self.likeButton setImage:[UIImage systemImageNamed:(liked ? @"checkmark.circle.fill" : @"plus.circle")] forState:UIControlStateNormal];
    self.likeButton.tintColor = liked ? [SCTheme brandGreenColor] : [SCTheme textPrimaryColor];

    UIImageSymbolConfiguration *pCfg = [UIImageSymbolConfiguration configurationWithPointSize:26.0 weight:UIImageSymbolWeightBold];
    [self.playPauseButton setImage:[UIImage systemImageNamed:(pm.isPlaying ? @"pause.fill" : @"play.fill") withConfiguration:pCfg] forState:UIControlStateNormal];

    SCPlayMode mode = pm.queueManager.playMode;
    self.shuffleButton.tintColor = (mode == SCPlayModeShuffle) ? [SCTheme brandGreenColor] : [SCTheme textSecondaryColor];
    self.repeatButton.tintColor = (mode == SCPlayModeRepeatOne) ? [SCTheme brandGreenColor] : [SCTheme textSecondaryColor];
    NSString *repIcon = (mode == SCPlayModeRepeatOne) ? @"repeat.1" : @"repeat";
    [self.repeatButton setImage:[UIImage systemImageNamed:repIcon] forState:UIControlStateNormal];

    [self updateLyricPreviewForTime:pm.currentTime];
}

- (void)handleProgress:(NSNotification *)note {
    double current = [note.userInfo[@"currentTime"] doubleValue];
    double duration = [note.userInfo[@"duration"] doubleValue];
    if (!self.isDraggingSlider && duration > 0) {
        self.progressSlider.maximumValue = (float)duration;
        self.progressSlider.value = (float)current;
    }
    if (!self.isDraggingSlider) {
        self.elapsedLabel.text = [SCURLHelper formatSeconds:current];
    }
    self.totalLabel.text = [SCURLHelper formatSeconds:duration];
    [self updateLyricPreviewForTime:current];
}

- (void)updateLyricPreviewForTime:(NSTimeInterval)time {
    SCLyricModel *lyric = [SCMusicPlayerManager sharedManager].currentLyric;
    if (lyric.lines.count == 0) {
        self.liveLineLabel.text = @" ";
        self.lyricPreviewLabel.text = @"暂无歌词或纯音乐";
        return;
    }
    NSInteger idx = [lyric lineIndexForTime:time];
    if (idx == NSNotFound) idx = 0;
    self.liveLineLabel.text = lyric.lines[idx].text;

    NSMutableArray<NSString *> *preview = [NSMutableArray array];
    for (NSInteger i = idx; i < MIN((NSInteger)lyric.lines.count, idx + 4); i++) {
        [preview addObject:lyric.lines[i].text];
    }
    self.lyricPreviewLabel.text = [preview componentsJoinedByString:@"\n"];
}

#pragma mark - Actions

- (void)handleClose { [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)handlePlayPause { [[SCMusicPlayerManager sharedManager] togglePlayPause]; }
- (void)handlePrev { [[SCMusicPlayerManager sharedManager] playPrevious]; }
- (void)handleNext { [[SCMusicPlayerManager sharedManager] playNext]; }

- (void)handleToggleShuffle {
    SCPlayerQueueManager *qm = [SCMusicPlayerManager sharedManager].queueManager;
    qm.playMode = (qm.playMode == SCPlayModeShuffle) ? SCPlayModeSequential : SCPlayModeShuffle;
    [self syncAll];
    [SCToast showMessage:(qm.playMode == SCPlayModeShuffle) ? @"已开启随机播放" : @"已切换顺序播放"];
}

- (void)handleToggleRepeat {
    SCPlayerQueueManager *qm = [SCMusicPlayerManager sharedManager].queueManager;
    qm.playMode = (qm.playMode == SCPlayModeRepeatOne) ? SCPlayModeSequential : SCPlayModeRepeatOne;
    [self syncAll];
    [SCToast showMessage:(qm.playMode == SCPlayModeRepeatOne) ? @"已开启单曲循环" : @"已切换列表顺序"];
}

- (void)handleLike {
    SCSongModel *song = [SCMusicPlayerManager sharedManager].currentSong;
    if (!song) return;
    [[SCLibraryManager sharedManager] toggleLikeSong:song completion:^(BOOL isLiked) {
        [SCToast showMessage:isLiked ? @"已添加到我喜欢的歌曲" : @"已取消喜欢"];
    }];
}

- (void)handleDownload {
    SCSongModel *song = [SCMusicPlayerManager sharedManager].currentSong;
    if (song) [[SCDownloadManager sharedManager] downloadSong:song];
}

- (void)handleShare {
    SCSongModel *song = [SCMusicPlayerManager sharedManager].currentSong;
    if (!song) return;
    NSString *text = [NSString stringWithFormat:@"分享一首好歌：《%@》 - %@", song.name, song.artistName];
    UIActivityViewController *shareVC = [[UIActivityViewController alloc] initWithActivityItems:@[text] applicationActivities:nil];
    [self presentViewController:shareVC animated:YES completion:nil];
}

- (void)handleMore {
    SCSongModel *song = [SCMusicPlayerManager sharedManager].currentSong;
    if (song) [SCSongActionHelper presentActionsForSong:song fromViewController:self removablePlaylistId:nil onUpdated:nil];
}

- (void)handleQueue {
    SCPlayQueueViewController *vc = [[SCPlayQueueViewController alloc] init];
    [self presentViewController:vc animated:YES completion:nil];
}

- (void)handleOpenFullLyric {
    SCLyricViewController *vc = [[SCLyricViewController alloc] init];
    vc.modalPresentationStyle = UIModalPresentationFullScreen;
    [self presentViewController:vc animated:YES completion:nil];
}

- (void)handleSliderDown { self.isDraggingSlider = YES; }
- (void)handleSliderChanged { self.elapsedLabel.text = [SCURLHelper formatSeconds:self.progressSlider.value]; }
- (void)handleSliderUp {
    self.isDraggingSlider = NO;
    [[SCMusicPlayerManager sharedManager] seekToTime:self.progressSlider.value];
}

@end
