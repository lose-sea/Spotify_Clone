//
//  SCFullPlayerViewController.m
//  SpotifyClone
//
//  架构层级：MVC - Controller 层（完整播放器视图控制器）。
//  核心职责：
//  1. 构建可纵向滚动的全屏播放器 UI（Masonry 一次性约束布局 + CAGradientLayer 全屏背景渐变）。
//  2. 在封面图异步下载完成后，通过 SCTheme 提取封面主色并动态刷新背景渐变层与歌词预览卡片色调。
//  3. 监听 SCMusicPlayerManager 与 SCLibraryManager 的广播通知，驱动播控按钮、收藏状态、试听/离线徽标与歌词预览同步。
//  4. 拖动时由手指更新滑块，松手后的跳转时序由播放管理器处理。
//  5. 提供队列弹窗（SCPlayQueueViewController）与全屏歌词页（SCLyricViewController）跳转入口。
//

#import "SCFullPlayerViewController.h"
#import "SCLyricViewController.h"
#import "SCPlayQueueViewController.h"
#import "SCCommentSheetViewController.h"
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

/// 全屏底层渐变图层，颜色随当前歌曲封面主色动态切换；因为是 CALayer，不会参与 Auto Layout，需在 viewDidLayoutSubviews 中同步 frame。
@property (nonatomic, strong) CAGradientLayer *bgGradientLayer;
/// 主体纵向滚动容器，保证在较矮屏幕及下方展开歌词卡片时仍可完整滑动浏览。
@property (nonatomic, strong) UIScrollView *scrollView;
/// 顶栏来源前缀（如“播放自“专辑””或“正在播放”）。
@property (nonatomic, strong) UILabel *sourcePrefixLabel;
/// 顶栏来源主标题（专辑名、歌手名或默认应用名）。
@property (nonatomic, strong) UILabel *sourceLabel;
/// 歌曲高清封面视图（640px 尺寸）。
@property (nonatomic, strong) UIImageView *coverView;
/// 底部「歌词预览」圆角卡片容器，背景色同样随封面主色动态取色。
@property (nonatomic, strong) UIView *lyricCardView;
/// 封面正下方的单行实时滚动歌词预览标签。
@property (nonatomic, strong) UILabel *liveLineLabel;
/// 歌曲主标题标签。
@property (nonatomic, strong) UILabel *titleLabel;
/// 歌手副标题标签。
@property (nonatomic, strong) UILabel *artistLabel;
/// 状态徽标（展示“离线音频本地播放”或“VIP 试听版（XX 秒）”提示）。
@property (nonatomic, strong) UILabel *badgeLabel;
/// 红心/对勾收藏按钮，点击切换“我喜欢的歌曲”状态。
@property (nonatomic, strong) UIButton *likeButton;
/// 播放进度滑块，仅在正常松手时提交跳转。
@property (nonatomic, strong) UISlider *progressSlider;
/// 左侧当前已播放时间标签（mm:ss）。
@property (nonatomic, strong) UILabel *elapsedLabel;
/// 右侧歌曲总时长标签（mm:ss）。
@property (nonatomic, strong) UILabel *totalLabel;
/// 随机播放开关按钮（绿/灰双态切换）。
@property (nonatomic, strong) UIButton *shuffleButton;
/// 中央圆形播放/暂停主按钮。
@property (nonatomic, strong) UIButton *playPauseButton;
/// 单曲循环开关按钮（repeat / repeat.1 图标与绿/灰双态切换）。
@property (nonatomic, strong) UIButton *repeatButton;
/// 歌词预览卡片内的多行歌词摘要标签（最多展示当前行起连续 4 行）。
@property (nonatomic, strong) UILabel *lyricPreviewLabel;
/// 记录触摸开始时的歌曲；松手前若已切歌，不能将旧滑块的位置提交给新歌。
@property (nonatomic, strong, nullable) SCSongModel *dragSong;

@end

@implementation SCFullPlayerViewController

#pragma mark - Lifecycle

/// 深色播放器页面强制使用浅色状态栏文字，保证顶部时间与电量图标在深色渐变背景上清晰可读。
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
    [self syncSlider];
}

/// CALayer（含 CAGradientLayer）不参与 Auto Layout，必须在 viewDidLayoutSubviews 中将容器最新 bounds 赋给图层 frame，以适配不同屏幕尺寸。
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.bgGradientLayer.frame = self.view.bounds;
}

/// 控制器销毁前移除全部通知观察者，防止产生野指针崩溃。
- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

#pragma mark - UI Setup

/// 初始化三段式全屏背景渐变图层（默认以墨绿深色调平滑过渡至 Spotify 原生底色 #121212）。
- (void)setupGradientBackground {
    _bgGradientLayer = [CAGradientLayer layer];
    _bgGradientLayer.colors = @[
        (id)[SCTheme colorWithHex:0x1E3D2F alpha:1.0].CGColor,
        (id)[SCTheme colorWithHex:0x14241E alpha:1.0].CGColor,
        (id)[SCTheme backgroundColor].CGColor
    ];
    _bgGradientLayer.locations = @[@0.0, @0.55, @1.0];
    // 插入到 layer 树最底层 index 0，确保位于 UIScrollView 及其所有子视图之后。
    [self.view.layer insertSublayer:_bgGradientLayer atIndex:0];
}

/// 搭建完整播放器的滚动容器、顶栏、封面、播控区与歌词预览卡片，并一次性声明 Masonry 约束。
- (void)setupScrollablePlayerUI {
    _scrollView = [[UIScrollView alloc] init];
    _scrollView.showsVerticalScrollIndicator = NO;
    // 及时把触摸交给滑块，避免滚动容器等待判定手势时进度仍在前移。
    _scrollView.delaysContentTouches = NO;
    [self.view addSubview:_scrollView];
    [_scrollView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.edges.equalTo(self.view);
    }];

    // UIScrollView 标准单内容容器写法：edges 贴合 scrollView 决定可滚动范围（contentSize），width 锁定 scrollView 禁止横向滚动。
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

    // 5. 进度条与时间：分别绑定 TouchDown / ValueChanged / 松手或取消三组事件，确保拖动期间平滑更新且松手才触发 Seek。
    _progressSlider = [[UISlider alloc] init];
    _progressSlider.minimumTrackTintColor = [SCTheme textPrimaryColor];
    _progressSlider.maximumTrackTintColor = [[SCTheme textPrimaryColor] colorWithAlphaComponent:0.25];
    _progressSlider.thumbTintColor = [SCTheme textPrimaryColor];
    [_progressSlider addTarget:self action:@selector(handleSliderDown) forControlEvents:UIControlEventTouchDown];
    [_progressSlider addTarget:self action:@selector(handleSliderChanged) forControlEvents:UIControlEventValueChanged];
    [_progressSlider addTarget:self action:@selector(handleSliderUp) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside];
    [_progressSlider addTarget:self action:@selector(handleSliderCancel) forControlEvents:UIControlEventTouchCancel];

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

    // 7. 次级工具栏（下载 / 评论 / 分享 / 队列）
    UIButton *downloadBtn = [self buildControlButton:@"arrow.down.circle" size:20.0 action:@selector(handleDownload)];
    UIButton *commentBtn = [self buildControlButton:@"bubble.left.and.bubble.right" size:20.0 action:@selector(handleComment)];
    UIButton *shareBtn = [self buildControlButton:@"square.and.arrow.up" size:20.0 action:@selector(handleShare)];
    UIButton *queueBtn = [self buildControlButton:@"list.bullet" size:20.0 action:@selector(handleQueue)];

    // 8. 歌词预览圆角卡片（对照 cfab4950...jpg & 图 12）：整张卡片与“显示歌词”按钮均支持点击跳转全屏歌词页。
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
                      downloadBtn, commentBtn, shareBtn, queueBtn, lyricCard];
    for (UIView *v in subs) [content addSubview:v];

    // Masonry 约束统一在初始化阶段创建一次，使用 safeAreaLayoutGuide 避让刘海屏与灵动岛。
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
        // 宽高比 1:1 绑定，自适应不同宽度机型。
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
    [commentBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(shareBtn.mas_left).offset(-12.0);
        make.centerY.equalTo(downloadBtn);
        make.size.mas_equalTo(CGSizeMake(36.0, 36.0));
    }];
    [lyricCard mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(downloadBtn.mas_bottom).offset(22.0);
        make.left.right.equalTo(_coverView);
        // 锚定 content 底部，驱动 UIScrollView 自动计算完整垂直 contentSize。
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

/// 辅助工厂方法：创建统一风格的 SF Symbol 图标按钮并绑定点击事件。
- (UIButton *)buildControlButton:(NSString *)icon size:(CGFloat)size action:(SEL)action {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:size weight:UIImageSymbolWeightMedium];
    [btn setImage:[UIImage systemImageNamed:icon withConfiguration:cfg] forState:UIControlStateNormal];
    btn.tintColor = [SCTheme textPrimaryColor];
    [btn addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return btn;
}

#pragma mark - Notifications & Sync

/// 订阅播放器切歌、播放状态、歌词更新、进度变更与本地收藏库变更通知。
- (void)bindNotifications {
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(syncAll) name:SCPlayerTrackDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(syncAll) name:SCPlayerStateDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(syncAll) name:SCPlayerLyricDidUpdateNotification object:nil];
    [nc addObserver:self selector:@selector(syncAll) name:SCLibraryDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(handleProgress:) name:SCPlayerProgressDidChangeNotification object:nil];
}

/// 全量同步当前歌曲元数据、试听/离线状态徽标、封面主色渐变、收藏按钮、播放模式与歌词预览（主线程调用）。
- (void)syncAll {
    SCMusicPlayerManager *pm = [SCMusicPlayerManager sharedManager];
    SCSongModel *song = pm.currentSong;
    self.sourcePrefixLabel.text = song.albumName.length > 0 ? @"播放自“专辑”" : @"正在播放";
    self.sourceLabel.text = song.albumName.length > 0 ? song.albumName : (song.artistName ?: @"SpotifyClone");
    self.titleLabel.text = song.name ?: @"未选择歌曲";
    self.artistLabel.text = song.artistName ?: @"";

    // 状态徽标优先级：本地离线缓存秒播 > VIP 试听片段标识 > 占位空格（保持下方约束高度稳定不跳动）。
    if (pm.isPlayingOfflineFile) {
        self.badgeLabel.text = @"● 离线音频本地播放";
    } else if (song.isTrial) {
        self.badgeLabel.text = [NSString stringWithFormat:@"● VIP 试听版（%.0f 秒）", song.trialEndSeconds > 0 ? song.trialEndSeconds : 30.0];
    } else {
        self.badgeLabel.text = @" ";
    }

    NSURL *coverURL = [SCURLHelper imageURLWithString:song.coverURL size:640];
    // 使用 __weak 打破 self -> SDWebImage 异步回调 Block -> self 潜在的循环引用风险。
    __weak typeof(self) weakSelf = self;
    [self.coverView sd_setImageWithURL:coverURL
                      placeholderImage:[UIImage systemImageNamed:@"music.note"]
                             completed:^(UIImage * _Nullable image, NSError * _Nullable error, SDImageCacheType cacheType, NSURL * _Nullable imageURL) {
        // 提取封面图像暗调主色（无图或加载失败时回退至默认深绿），同步刷新全屏渐变背景与歌词预览卡配色。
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

    // 同步随机播放与单曲循环的高亮绿状态及图标形态。
    SCPlayMode mode = pm.queueManager.playMode;
    self.shuffleButton.tintColor = (mode == SCPlayModeShuffle) ? [SCTheme brandGreenColor] : [SCTheme textSecondaryColor];
    self.repeatButton.tintColor = (mode == SCPlayModeRepeatOne) ? [SCTheme brandGreenColor] : [SCTheme textSecondaryColor];
    NSString *repIcon = (mode == SCPlayModeRepeatOne) ? @"repeat.1" : @"repeat";
    [self.repeatButton setImage:[UIImage systemImageNamed:repIcon] forState:UIControlStateNormal];

    [self updateLyricPreviewForTime:pm.currentTime];
}

/// 响应播放器周期性进度广播，刷新滑块位置、时间标签及歌词预览；拖拽期间跳过滑块与已播时间赋值，防止与手指滑动打架。
- (void)handleProgress:(NSNotification *)note {
    if (self.dragSong || self.progressSlider.isTracking) return;
    [self syncSlider];
}

/// 暂停时也需要在首次打开或手势取消后立即恢复进度，不依赖下一次周期通知。
- (void)syncSlider {
    SCMusicPlayerManager *pm = SCMusicPlayerManager.sharedManager;
    float maximum = (float)MAX(0, pm.duration);
    if (self.progressSlider.maximumValue != maximum) self.progressSlider.maximumValue = maximum;
    [self.progressSlider setValue:pm.currentTime animated:NO];
    self.elapsedLabel.text = [SCURLHelper formatSeconds:pm.currentTime];
    self.totalLabel.text = [SCURLHelper formatSeconds:pm.duration];
    [self updateLyricPreviewForTime:pm.currentTime];
}

/// 根据当前播放秒数计算 LRC 行索引，更新封面下方的单行实时歌词与卡片内的 4 行预览摘要。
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

/// 收起模态展示的完整播放器页。
- (void)handleClose { [self dismissViewControllerAnimated:YES completion:nil]; }
/// 切换当前曲目的播放/暂停状态。
- (void)handlePlayPause { [[SCMusicPlayerManager sharedManager] togglePlayPause]; }
/// 播放队列中的上一曲。
- (void)handlePrev { [[SCMusicPlayerManager sharedManager] playPrevious]; }
/// 播放队列中的下一曲。
- (void)handleNext { [[SCMusicPlayerManager sharedManager] playNext]; }

/// 在随机播放与列表顺序播放之间切换，并立即刷新按钮高亮态与 Toast 提示。
- (void)handleToggleShuffle {
    SCPlayerQueueManager *qm = [SCMusicPlayerManager sharedManager].queueManager;
    qm.playMode = (qm.playMode == SCPlayModeShuffle) ? SCPlayModeSequential : SCPlayModeShuffle;
    [self syncAll];
    [SCToast showMessage:(qm.playMode == SCPlayModeShuffle) ? @"已开启随机播放" : @"已切换顺序播放"];
}

/// 在单曲循环与列表顺序播放之间切换，并立即刷新图标与 Toast 提示。
- (void)handleToggleRepeat {
    SCPlayerQueueManager *qm = [SCMusicPlayerManager sharedManager].queueManager;
    qm.playMode = (qm.playMode == SCPlayModeRepeatOne) ? SCPlayModeSequential : SCPlayModeRepeatOne;
    [self syncAll];
    [SCToast showMessage:(qm.playMode == SCPlayModeRepeatOne) ? @"已开启单曲循环" : @"已切换列表顺序"];
}

/// 切换当前歌曲的收藏状态（异步写入 WCDB 并触发 SCLibraryDidChangeNotification 通知）。
- (void)handleLike {
    SCSongModel *song = [SCMusicPlayerManager sharedManager].currentSong;
    if (!song) return;
    [[SCLibraryManager sharedManager] toggleLikeSong:song completion:^(BOOL isLiked) {
        [SCToast showMessage:isLiked ? @"已添加到我喜欢的歌曲" : @"已取消喜欢"];
    }];
}

/// 触发当前歌曲的离线音频下载任务。
- (void)handleDownload {
    SCSongModel *song = [SCMusicPlayerManager sharedManager].currentSong;
    if (song) [[SCDownloadManager sharedManager] downloadSong:song];
}

/// 打开当前歌曲评论底部抽屉。
- (void)handleComment {
    SCSongModel *song = [SCMusicPlayerManager sharedManager].currentSong;
    if (song.songId.length == 0) {
        [SCToast showMessage:@"当前没有正在播放的歌曲"];
        return;
    }
    SCCommentSheetViewController *commentVC = [[SCCommentSheetViewController alloc] initWithSongId:song.songId commentCount:0];
    if (@available(iOS 15.0, *)) {
        UISheetPresentationController *sheet = commentVC.sheetPresentationController;
        sheet.detents = @[UISheetPresentationControllerDetent.mediumDetent, UISheetPresentationControllerDetent.largeDetent];
        sheet.prefersGrabberVisible = NO;
        sheet.preferredCornerRadius = 16.0;
    }
    [self presentViewController:commentVC animated:YES completion:nil];
}

/// 调起系统原生分享面板（UIActivityViewController）分享当前歌曲文本。
- (void)handleShare {
    SCSongModel *song = [SCMusicPlayerManager sharedManager].currentSong;
    if (!song) return;
    NSString *text = [NSString stringWithFormat:@"分享一首好歌：《%@》 - %@", song.name, song.artistName];
    UIActivityViewController *shareVC = [[UIActivityViewController alloc] initWithActivityItems:@[text] applicationActivities:nil];
    [self presentViewController:shareVC animated:YES completion:nil];
}

/// 弹出歌曲更多操作菜单（加入歌单、下载等）。
- (void)handleMore {
    SCSongModel *song = [SCMusicPlayerManager sharedManager].currentSong;
    if (song) [SCSongActionHelper presentActionsForSong:song fromViewController:self removablePlaylistId:nil onUpdated:nil];
}

/// 以默认 Sheet 弹窗形式展示当前播放队列（SCPlayQueueViewController）。
- (void)handleQueue {
    SCPlayQueueViewController *vc = [[SCPlayQueueViewController alloc] init];
    [self presentViewController:vc animated:YES completion:nil];
}

/// 以全屏模态形式打开完整实时滚动歌词页（SCLyricViewController）。
- (void)handleOpenFullLyric {
    SCLyricViewController *vc = [[SCLyricViewController alloc] init];
    vc.modalPresentationStyle = UIModalPresentationFullScreen;
    [self presentViewController:vc animated:YES completion:nil];
}

/// 手指按下进度条滑块时开启拖拽锁，阻断后台定时进度对滑块位置的覆盖。
- (void)handleSliderDown { self.dragSong = SCMusicPlayerManager.sharedManager.currentSong; }
/// 拖动滑块过程中仅预览目标时间文本，松手后再一次性 Seek 避免高频卡顿。
- (void)handleSliderChanged { self.elapsedLabel.text = [SCURLHelper formatSeconds:self.progressSlider.value]; }
/// 正常松手只提交一次；取消手势或中途换歌只还原显示。
- (void)handleSliderUp {
    SCMusicPlayerManager *pm = SCMusicPlayerManager.sharedManager;
    if (!self.dragSong || self.dragSong != pm.currentSong) {
        [self handleSliderCancel];
        return;
    }
    self.dragSong = nil;
    [pm seekToTime:self.progressSlider.value];
}

- (void)handleSliderCancel {
    self.dragSong = nil;
    [self syncSlider];
}

@end
