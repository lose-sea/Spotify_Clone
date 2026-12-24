//
//  SCListeningStatsViewController.m
//  SpotifyClone
//
//  全深色主题收听统计页面实现：
//  - 严格使用 SCTheme 设计 Token，无浅色模式分支
//  - 严格遵循 Masonry 单次约束纪律，渐变层在 viewDidLayoutSubviews 更新 frame
//  - 底部 contentInset 预留 SCMiniPlayerHeight，避免悬浮迷你播放器遮挡末尾内容
//

#import "SCListeningStatsViewController.h"
#import "../Detail/SCArtistDetailViewController.h"
#import "../../Managers/SCListeningStatsManager.h"
#import "../../Managers/SCMusicPlayerManager.h"
#import "../../Models/SCArtistModel.h"
#import "../../Views/Settings/SCListeningStatsCharts.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCURLHelper.h"
#import "../../Utils/SCToast.h"
#import <Masonry/Masonry.h>
#import <SDWebImage/SDWebImage.h>

@interface SCListeningStatsViewController () <UIScrollViewDelegate>

@property (nonatomic, strong) SCListeningStatsSnapshot *snapshot;
@property (nonatomic, assign) SCListeningChartRange currentRange;
@property (nonatomic, assign) BOOL didPickInitialRange;

@property (nonatomic, strong) CAGradientLayer *ambientGradientLayer;
@property (nonatomic, strong) UIColor *ambientTintColor;
@property (nonatomic, copy, nullable) NSString *lastAmbientCoverURL;

@property (nonatomic, strong) UIView *navBar;
@property (nonatomic, strong) UIView *navBarBgView;
@property (nonatomic, strong) UILabel *navTitleLabel;
@property (nonatomic, strong) UIView *navDivider;
@property (nonatomic, strong) UIButton *moreButton;

@property (nonatomic, strong) UIScrollView *scrollView;
@property (nonatomic, strong) UIStackView *contentStack;

@property (nonatomic, strong) UILabel *heroSubtitleLabel;

@property (nonatomic, copy) NSArray<UIButton *> *rangeButtons;
@property (nonatomic, strong) UIView *rangeIndicatorView;
@property (nonatomic, strong) MASConstraint *indicatorLeftConstraint;

@property (nonatomic, strong) UILabel *focusValueLabel;
@property (nonatomic, strong) UILabel *focusUnitLabel;
@property (nonatomic, strong) UILabel *focusDetailLabel;
@property (nonatomic, strong) SCListeningCurveChartView *curveChartView;

@property (nonatomic, strong) UILabel *summaryMinutesLabel;
@property (nonatomic, strong) UILabel *summaryPlaysLabel;
@property (nonatomic, strong) UILabel *summaryPersonaLabel;

@property (nonatomic, strong) UILabel *peakHourLabel;
@property (nonatomic, strong) SCAcousticRhythmView *rhythmView;
@property (nonatomic, copy) NSArray<UILabel *> *periodPercentLabels;
@property (nonatomic, copy) NSArray<UILabel *> *periodNameLabels;

@property (nonatomic, strong) UIView *artistsSection;
@property (nonatomic, strong) UIStackView *artistsStack;

@property (nonatomic, strong) UILabel *tracksCountLabel;
@property (nonatomic, strong) UIStackView *tracksStack;
@property (nonatomic, strong) UIView *emptyStateCard;

@end

@implementation SCListeningStatsViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme backgroundColor];
    self.ambientTintColor = [SCTheme colorWithHex:0x192B20 alpha:1.0];
    self.currentRange = SCListeningChartRange7Days;

    [self setupAmbientGradient];
    [self setupScrollViewAndContent];
    [self setupNavBar];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(handleStatsUpdated)
                                                 name:SCListeningStatsDidUpdateNotification
                                               object:nil];

    [self reloadDataAnimated:YES];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadDataAnimated:NO];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.ambientGradientLayer.frame = CGRectMake(0, 0, CGRectGetWidth(self.view.bounds), 320.0);
    [CATransaction commit];
    [self updateRangeIndicatorPositionAnimated:NO];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

#pragma mark - Setup UI

- (void)setupAmbientGradient {
    _ambientGradientLayer = [CAGradientLayer layer];
    _ambientGradientLayer.startPoint = CGPointMake(0.5, 0.0);
    _ambientGradientLayer.endPoint = CGPointMake(0.5, 1.0);
    _ambientGradientLayer.locations = @[@0.0, @0.6, @1.0];
    [self applyAmbientGradientColor:self.ambientTintColor animated:NO];
    [self.view.layer addSublayer:_ambientGradientLayer];
}

- (void)applyAmbientGradientColor:(UIColor *)tint animated:(BOOL)animated {
    self.ambientTintColor = tint ?: [SCTheme colorWithHex:0x192B20 alpha:1.0];
    NSArray *colors = @[
        (__bridge id)[self.ambientTintColor colorWithAlphaComponent:0.85].CGColor,
        (__bridge id)[self.ambientTintColor colorWithAlphaComponent:0.25].CGColor,
        (__bridge id)[SCTheme backgroundColor].CGColor
    ];
    if (animated) {
        CABasicAnimation *anim = [CABasicAnimation animationWithKeyPath:@"colors"];
        anim.fromValue = self.ambientGradientLayer.colors;
        anim.toValue = colors;
        anim.duration = 0.35;
        [self.ambientGradientLayer addAnimation:anim forKey:@"tintFade"];
    }
    self.ambientGradientLayer.colors = colors;
}

- (void)setupNavBar {
    _navBar = [[UIView alloc] init];
    [self.view addSubview:_navBar];

    _navBarBgView = [[UIView alloc] init];
    _navBarBgView.backgroundColor = [[SCTheme backgroundColor] colorWithAlphaComponent:0.95];
    _navBarBgView.alpha = 0.0;
    [_navBar addSubview:_navBarBgView];

    UIButton *backBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    UIImageSymbolConfiguration *symCfg = [UIImageSymbolConfiguration configurationWithPointSize:18.0 weight:UIImageSymbolWeightSemibold];
    [backBtn setImage:[UIImage systemImageNamed:@"chevron.left" withConfiguration:symCfg] forState:UIControlStateNormal];
    backBtn.tintColor = [SCTheme textPrimaryColor];
    [backBtn addTarget:self action:@selector(handleBack) forControlEvents:UIControlEventTouchUpInside];
    [_navBar addSubview:backBtn];

    _navTitleLabel = [[UILabel alloc] init];
    _navTitleLabel.text = @"收听统计";
    _navTitleLabel.font = [SCTheme bodyBoldFont];
    _navTitleLabel.textColor = [SCTheme textPrimaryColor];
    _navTitleLabel.alpha = 0.0;
    [_navBar addSubview:_navTitleLabel];

    _moreButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [_moreButton setImage:[UIImage systemImageNamed:@"ellipsis" withConfiguration:symCfg] forState:UIControlStateNormal];
    _moreButton.tintColor = [SCTheme textPrimaryColor];
    [_moreButton addTarget:self action:@selector(handleMoreTap) forControlEvents:UIControlEventTouchUpInside];
    [_navBar addSubview:_moreButton];

    _navDivider = [[UIView alloc] init];
    _navDivider.backgroundColor = [SCTheme separatorColor];
    _navDivider.alpha = 0.0;
    [_navBar addSubview:_navDivider];

    [_navBar mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.left.right.equalTo(self.view);
        make.bottom.equalTo(self.view.mas_safeAreaLayoutGuideTop).offset(48.0);
    }];
    [_navBarBgView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.edges.equalTo(_navBar);
    }];
    [backBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(_navBar.mas_safeAreaLayoutGuideLeft).offset(8.0);
        make.bottom.equalTo(_navBar).offset(-4.0);
        make.size.mas_equalTo(CGSizeMake(40.0, 40.0));
    }];
    [_navTitleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.centerX.equalTo(_navBar);
        make.centerY.equalTo(backBtn);
    }];
    [_moreButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(_navBar.mas_safeAreaLayoutGuideRight).offset(-8.0);
        make.centerY.equalTo(backBtn);
        make.size.mas_equalTo(CGSizeMake(40.0, 40.0));
    }];
    [_navDivider mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.right.bottom.equalTo(_navBar);
        make.height.mas_equalTo(0.5);
    }];
}

- (void)setupScrollViewAndContent {
    _scrollView = [[UIScrollView alloc] init];
    _scrollView.showsVerticalScrollIndicator = NO;
    _scrollView.delegate = self;
    _scrollView.alwaysBounceVertical = YES;
    _scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    // 底部为悬浮 MiniPlayer 预留安全滚动空间，确保单曲排行最后一项可完整点击
    _scrollView.contentInset = UIEdgeInsetsMake(0, 0, SCMiniPlayerHeight + 36.0, 0);
    [self.view addSubview:_scrollView];

    [_scrollView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.edges.equalTo(self.view);
    }];

    UIView *container = [[UIView alloc] init];
    [_scrollView addSubview:container];
    [container mas_makeConstraints:^(MASConstraintMaker *make) {
        make.edges.equalTo(_scrollView);
        make.width.equalTo(_scrollView);
    }];

    _contentStack = [[UIStackView alloc] init];
    _contentStack.axis = UILayoutConstraintAxisVertical;
    _contentStack.spacing = 24.0;
    [container addSubview:_contentStack];

    [_contentStack mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(container).offset(self.topContentPadding);
        make.left.right.equalTo(container);
        make.bottom.equalTo(container).offset(-24.0);
    }];

    [self buildHeaderSection];
    [self buildChartSection];
    [self buildSummaryStripSection];
    [self buildRhythmSection];
    [self buildArtistsSection];
    [self buildTracksSection];
}

- (CGFloat)topContentPadding {
    CGFloat topSafe = 59.0;
    UIWindow *window = self.view.window;
    if (!window) {
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if ([scene isKindOfClass:[UIWindowScene class]] && scene.activationState == UISceneActivationStateForegroundActive) {
                UIWindowScene *ws = (UIWindowScene *)scene;
                topSafe = ws.windows.firstObject.safeAreaInsets.top;
                break;
            }
        }
    } else {
        topSafe = window.safeAreaInsets.top;
    }
    return MAX(44.0, topSafe) + 56.0;
}

- (void)buildHeaderSection {
    UIView *header = [[UIView alloc] init];

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.text = @"收听统计";
    titleLabel.font = [SCTheme heroTitleFont];
    titleLabel.textColor = [SCTheme textPrimaryColor];

    _heroSubtitleLabel = [[UILabel alloc] init];
    _heroSubtitleLabel.font = [SCTheme subheadlineFont];
    _heroSubtitleLabel.textColor = [SCTheme textSecondaryColor];
    _heroSubtitleLabel.numberOfLines = 2;

    [header addSubview:titleLabel];
    [header addSubview:_heroSubtitleLabel];

    [titleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(header);
        make.left.equalTo(header).offset(SCMarginHorizontal);
        make.right.equalTo(header).offset(-SCMarginHorizontal);
    }];
    [_heroSubtitleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(titleLabel.mas_bottom).offset(6.0);
        make.left.right.equalTo(titleLabel);
        make.bottom.equalTo(header);
    }];

    [self.contentStack addArrangedSubview:header];
    [self.contentStack setCustomSpacing:20.0 afterView:header];
}

- (void)buildChartSection {
    UIView *section = [[UIView alloc] init];

    // 1. 下划线维度切换栏
    UIView *tabBar = [[UIView alloc] init];
    UIView *tabBottomLine = [[UIView alloc] init];
    tabBottomLine.backgroundColor = [SCTheme separatorColor];
    [tabBar addSubview:tabBottomLine];

    NSArray<NSString *> *titles = @[@"近 7 日", @"24 小时", @"近 14 日"];
    NSMutableArray<UIButton *> *buttons = [NSMutableArray arrayWithCapacity:3];
    UIStackView *tabStack = [[UIStackView alloc] init];
    tabStack.axis = UILayoutConstraintAxisHorizontal;
    tabStack.distribution = UIStackViewDistributionFillEqually;
    [tabBar addSubview:tabStack];

    for (NSInteger i = 0; i < (NSInteger)titles.count; i++) {
        UIButton *btn = [UIButton buttonWithType:UIButtonTypeCustom];
        btn.tag = i;
        [btn setTitle:titles[i] forState:UIControlStateNormal];
        btn.titleLabel.font = [SCTheme subheadlineBoldFont];
        [btn addTarget:self action:@selector(handleRangeTabTap:) forControlEvents:UIControlEventTouchUpInside];
        [tabStack addArrangedSubview:btn];
        [buttons addObject:btn];
    }
    self.rangeButtons = [buttons copy];

    _rangeIndicatorView = [[UIView alloc] init];
    _rangeIndicatorView.backgroundColor = [SCTheme brandGreenColor];
    _rangeIndicatorView.layer.cornerRadius = 1.5;
    [tabBar addSubview:_rangeIndicatorView];

    // 2. 选中节点主数值读数
    _focusValueLabel = [[UILabel alloc] init];
    _focusValueLabel.font = [UIFont monospacedDigitSystemFontOfSize:40.0 weight:UIFontWeightBold];
    _focusValueLabel.textColor = [SCTheme textPrimaryColor];
    _focusValueLabel.text = @"0";

    _focusUnitLabel = [[UILabel alloc] init];
    _focusUnitLabel.font = [SCTheme bodyFont];
    _focusUnitLabel.textColor = [SCTheme textSecondaryColor];
    _focusUnitLabel.text = @"分钟";

    _focusDetailLabel = [[UILabel alloc] init];
    _focusDetailLabel.font = [SCTheme subheadlineFont];
    _focusDetailLabel.textColor = [SCTheme textSecondaryColor];
    _focusDetailLabel.text = @"今天 · 播放 0 次";

    // 3. 交互曲线图
    _curveChartView = [[SCListeningCurveChartView alloc] init];
    __weak typeof(self) weakSelf = self;
    _curveChartView.onSelectPoint = ^(__unused NSInteger index, SCListeningChartPoint *point) {
        [weakSelf updateFocusReadoutWithPoint:point];
    };

    [section addSubview:tabBar];
    [section addSubview:_focusValueLabel];
    [section addSubview:_focusUnitLabel];
    [section addSubview:_focusDetailLabel];
    [section addSubview:_curveChartView];

    [tabBar mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(section);
        make.left.equalTo(section).offset(SCMarginHorizontal);
        make.right.equalTo(section).offset(-SCMarginHorizontal);
        make.height.mas_equalTo(38.0);
    }];
    [tabStack mas_makeConstraints:^(MASConstraintMaker *make) {
        make.edges.equalTo(tabBar);
    }];
    [tabBottomLine mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.right.bottom.equalTo(tabBar);
        make.height.mas_equalTo(0.5);
    }];
    [_rangeIndicatorView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.bottom.equalTo(tabBar);
        make.height.mas_equalTo(2.5);
        make.width.mas_equalTo(48.0);
        self.indicatorLeftConstraint = make.left.equalTo(tabBar).offset(0);
    }];
    [_focusValueLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(tabBar.mas_bottom).offset(20.0);
        make.left.equalTo(section).offset(SCMarginHorizontal);
    }];
    [_focusUnitLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(_focusValueLabel.mas_right).offset(6.0);
        make.lastBaseline.equalTo(_focusValueLabel).offset(-4.0);
    }];
    [_focusDetailLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_focusValueLabel.mas_bottom).offset(4.0);
        make.left.equalTo(_focusValueLabel);
        make.right.equalTo(section).offset(-SCMarginHorizontal);
    }];
    [_curveChartView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_focusDetailLabel.mas_bottom).offset(12.0);
        make.left.equalTo(section).offset(SCMarginHorizontal);
        make.right.equalTo(section).offset(-SCMarginHorizontal);
        make.height.mas_equalTo(176.0);
        make.bottom.equalTo(section);
    }];

    [self.contentStack addArrangedSubview:section];
    [self.contentStack setCustomSpacing:18.0 afterView:section];
}

- (void)buildSummaryStripSection {
    UIView *wrapper = [[UIView alloc] init];

    UIView *topLine = [[UIView alloc] init];
    topLine.backgroundColor = [SCTheme separatorColor];
    UIView *bottomLine = [[UIView alloc] init];
    bottomLine.backgroundColor = [SCTheme separatorColor];

    _summaryMinutesLabel = [self makeSummaryValueLabel];
    _summaryPlaysLabel = [self makeSummaryValueLabel];
    _summaryPersonaLabel = [self makeSummaryValueLabel];

    UIView *col1 = [self makeSummaryColumnWithTitle:@"累计聆听" valueLabel:_summaryMinutesLabel];
    UIView *col2 = [self makeSummaryColumnWithTitle:@"播放次数" valueLabel:_summaryPlaysLabel];
    UIView *col3 = [self makeSummaryColumnWithTitle:@"活跃时段" valueLabel:_summaryPersonaLabel];

    UIView *vLine1 = [[UIView alloc] init];
    vLine1.backgroundColor = [SCTheme separatorColor];
    UIView *vLine2 = [[UIView alloc] init];
    vLine2.backgroundColor = [SCTheme separatorColor];

    [wrapper addSubview:topLine];
    [wrapper addSubview:bottomLine];
    [wrapper addSubview:col1];
    [wrapper addSubview:col2];
    [wrapper addSubview:col3];
    [wrapper addSubview:vLine1];
    [wrapper addSubview:vLine2];

    [topLine mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(wrapper);
        make.left.equalTo(wrapper).offset(SCMarginHorizontal);
        make.right.equalTo(wrapper).offset(-SCMarginHorizontal);
        make.height.mas_equalTo(0.5);
    }];
    [col1 mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(topLine.mas_bottom).offset(14.0);
        make.left.equalTo(topLine);
        make.bottom.equalTo(bottomLine.mas_top).offset(-14.0);
    }];
    [col2 mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.bottom.equalTo(col1);
        make.left.equalTo(col1.mas_right);
        make.width.equalTo(col1);
    }];
    [col3 mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.bottom.equalTo(col1);
        make.left.equalTo(col2.mas_right);
        make.right.equalTo(topLine);
        make.width.equalTo(col1);
    }];
    [vLine1 mas_makeConstraints:^(MASConstraintMaker *make) {
        make.centerY.equalTo(col1);
        make.centerX.equalTo(col1.mas_right);
        make.width.mas_equalTo(0.5);
        make.height.mas_equalTo(28.0);
    }];
    [vLine2 mas_makeConstraints:^(MASConstraintMaker *make) {
        make.centerY.equalTo(col2);
        make.centerX.equalTo(col2.mas_right);
        make.width.mas_equalTo(0.5);
        make.height.mas_equalTo(28.0);
    }];
    [bottomLine mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.right.equalTo(topLine);
        make.bottom.equalTo(wrapper);
        make.height.mas_equalTo(0.5);
    }];

    [self.contentStack addArrangedSubview:wrapper];
}

- (void)buildRhythmSection {
    UIView *section = [[UIView alloc] init];

    UILabel *sectionTitle = [[UILabel alloc] init];
    sectionTitle.text = @"时段分布";
    sectionTitle.font = [SCTheme sectionTitleFont];
    sectionTitle.textColor = [SCTheme textPrimaryColor];

    _peakHourLabel = [[UILabel alloc] init];
    _peakHourLabel.font = [SCTheme captionFont];
    _peakHourLabel.textColor = [SCTheme textSecondaryColor];

    UIView *card = [[UIView alloc] init];
    card.backgroundColor = [SCTheme surfaceElevatedColor];
    card.layer.cornerRadius = 18.0;
    card.layer.borderWidth = 0.5;
    card.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.06].CGColor;

    _rhythmView = [[SCAcousticRhythmView alloc] init];

    UIView *divider = [[UIView alloc] init];
    divider.backgroundColor = [SCTheme separatorColor];

    UIStackView *periodRow = [[UIStackView alloc] init];
    periodRow.axis = UILayoutConstraintAxisHorizontal;
    periodRow.distribution = UIStackViewDistributionFillEqually;

    NSArray<NSString *> *names = @[@"清晨", @"午后", @"傍晚", @"深夜"];
    NSArray<NSString *> *ranges = @[@"05-11", @"11-17", @"17-22", @"22-05"];
    NSMutableArray<UILabel *> *pctLabels = [NSMutableArray arrayWithCapacity:4];
    NSMutableArray<UILabel *> *nameLabels = [NSMutableArray arrayWithCapacity:4];

    for (NSInteger i = 0; i < 4; i++) {
        UIView *col = [[UIView alloc] init];
        UILabel *pct = [[UILabel alloc] init];
        pct.font = [UIFont monospacedDigitSystemFontOfSize:17.0 weight:UIFontWeightBold];
        pct.textColor = [SCTheme textPrimaryColor];
        pct.textAlignment = NSTextAlignmentCenter;
        pct.text = @"0%";

        UILabel *name = [[UILabel alloc] init];
        name.font = [SCTheme captionFont];
        name.textColor = [SCTheme textSecondaryColor];
        name.textAlignment = NSTextAlignmentCenter;
        name.text = [NSString stringWithFormat:@"%@ %@", names[i], ranges[i]];

        [col addSubview:pct];
        [col addSubview:name];
        [pct mas_makeConstraints:^(MASConstraintMaker *make) {
            make.top.left.right.equalTo(col);
        }];
        [name mas_makeConstraints:^(MASConstraintMaker *make) {
            make.top.equalTo(pct.mas_bottom).offset(4.0);
            make.left.right.bottom.equalTo(col);
        }];

        [periodRow addArrangedSubview:col];
        [pctLabels addObject:pct];
        [nameLabels addObject:name];
    }
    self.periodPercentLabels = [pctLabels copy];
    self.periodNameLabels = [nameLabels copy];

    [card addSubview:_rhythmView];
    [card addSubview:divider];
    [card addSubview:periodRow];

    [section addSubview:sectionTitle];
    [section addSubview:_peakHourLabel];
    [section addSubview:card];

    [sectionTitle mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(section);
        make.left.equalTo(section).offset(SCMarginHorizontal);
    }];
    [_peakHourLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.centerY.equalTo(sectionTitle);
        make.right.equalTo(section).offset(-SCMarginHorizontal);
    }];
    [card mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(sectionTitle.mas_bottom).offset(12.0);
        make.left.equalTo(section).offset(SCMarginHorizontal);
        make.right.equalTo(section).offset(-SCMarginHorizontal);
        make.bottom.equalTo(section);
    }];
    [_rhythmView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(card).offset(16.0);
        make.left.equalTo(card).offset(14.0);
        make.right.equalTo(card).offset(-14.0);
        make.height.mas_equalTo(108.0);
    }];
    [divider mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_rhythmView.mas_bottom).offset(14.0);
        make.left.equalTo(card).offset(14.0);
        make.right.equalTo(card).offset(-14.0);
        make.height.mas_equalTo(0.5);
    }];
    [periodRow mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(divider.mas_bottom).offset(14.0);
        make.left.equalTo(card).offset(8.0);
        make.right.equalTo(card).offset(-8.0);
        make.bottom.equalTo(card).offset(-16.0);
    }];

    [self.contentStack addArrangedSubview:section];
}

- (void)buildArtistsSection {
    _artistsSection = [[UIView alloc] init];

    UILabel *sectionTitle = [[UILabel alloc] init];
    sectionTitle.text = @"常听歌手";
    sectionTitle.font = [SCTheme sectionTitleFont];
    sectionTitle.textColor = [SCTheme textPrimaryColor];

    UIScrollView *hScroll = [[UIScrollView alloc] init];
    hScroll.showsHorizontalScrollIndicator = NO;
    hScroll.contentInset = UIEdgeInsetsMake(0, SCMarginHorizontal, 0, SCMarginHorizontal);

    _artistsStack = [[UIStackView alloc] init];
    _artistsStack.axis = UILayoutConstraintAxisHorizontal;
    _artistsStack.spacing = 14.0;
    [hScroll addSubview:_artistsStack];

    [_artistsStack mas_makeConstraints:^(MASConstraintMaker *make) {
        make.edges.equalTo(hScroll);
        make.height.equalTo(hScroll);
    }];

    [_artistsSection addSubview:sectionTitle];
    [_artistsSection addSubview:hScroll];

    [sectionTitle mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_artistsSection);
        make.left.equalTo(_artistsSection).offset(SCMarginHorizontal);
    }];
    [hScroll mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(sectionTitle.mas_bottom).offset(12.0);
        make.left.right.bottom.equalTo(_artistsSection);
        make.height.mas_equalTo(116.0);
    }];

    [self.contentStack addArrangedSubview:_artistsSection];
}

- (void)buildTracksSection {
    UIView *section = [[UIView alloc] init];

    UILabel *sectionTitle = [[UILabel alloc] init];
    sectionTitle.text = @"单曲排行";
    sectionTitle.font = [SCTheme sectionTitleFont];
    sectionTitle.textColor = [SCTheme textPrimaryColor];

    _tracksCountLabel = [[UILabel alloc] init];
    _tracksCountLabel.font = [SCTheme captionFont];
    _tracksCountLabel.textColor = [SCTheme textSecondaryColor];

    _tracksStack = [[UIStackView alloc] init];
    _tracksStack.axis = UILayoutConstraintAxisVertical;
    _tracksStack.spacing = 10.0;

    _emptyStateCard = [self buildEmptyStateCard];

    UIStackView *bodyStack = [[UIStackView alloc] initWithArrangedSubviews:@[_tracksStack, _emptyStateCard]];
    bodyStack.axis = UILayoutConstraintAxisVertical;
    bodyStack.spacing = 0.0;

    [section addSubview:sectionTitle];
    [section addSubview:_tracksCountLabel];
    [section addSubview:bodyStack];

    [sectionTitle mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(section);
        make.left.equalTo(section).offset(SCMarginHorizontal);
    }];
    [_tracksCountLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.centerY.equalTo(sectionTitle);
        make.right.equalTo(section).offset(-SCMarginHorizontal);
    }];
    [bodyStack mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(sectionTitle.mas_bottom).offset(12.0);
        make.left.equalTo(section).offset(SCMarginHorizontal);
        make.right.equalTo(section).offset(-SCMarginHorizontal);
        make.bottom.equalTo(section);
    }];

    [self.contentStack addArrangedSubview:section];
}

- (UIView *)buildEmptyStateCard {
    UIView *card = [[UIView alloc] init];
    card.backgroundColor = [SCTheme surfaceElevatedColor];
    card.layer.cornerRadius = 18.0;
    card.layer.borderWidth = 0.5;
    card.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.06].CGColor;

    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:34.0 weight:UIImageSymbolWeightLight];
    UIImageView *iconIv = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"music.note.list" withConfiguration:cfg]];
    iconIv.tintColor = [SCTheme textMutedColor];
    iconIv.contentMode = UIViewContentModeScaleAspectFit;

    UILabel *titleLbl = [[UILabel alloc] init];
    titleLbl.text = @"还没有收听统计";
    titleLbl.font = [SCTheme bodyBoldFont];
    titleLbl.textColor = [SCTheme textPrimaryColor];
    titleLbl.textAlignment = NSTextAlignmentCenter;

    UILabel *descLbl = [[UILabel alloc] init];
    descLbl.text = @"播放歌曲后，这里会自动统计你的听歌曲线、活跃时段和常听排行";
    descLbl.font = [SCTheme subheadlineFont];
    descLbl.textColor = [SCTheme textSecondaryColor];
    descLbl.textAlignment = NSTextAlignmentCenter;
    descLbl.numberOfLines = 0;

    UIButton *discoverBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    discoverBtn.backgroundColor = [SCTheme brandGreenColor];
    discoverBtn.layer.cornerRadius = 21.0;
    [discoverBtn setTitle:@"去首页发现音乐" forState:UIControlStateNormal];
    [discoverBtn setTitleColor:[SCTheme pureBlackColor] forState:UIControlStateNormal];
    discoverBtn.titleLabel.font = [SCTheme subheadlineBoldFont];
    [discoverBtn addTarget:self action:@selector(handleDiscoverTap) forControlEvents:UIControlEventTouchUpInside];

    [card addSubview:iconIv];
    [card addSubview:titleLbl];
    [card addSubview:descLbl];
    [card addSubview:discoverBtn];

    [iconIv mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(card).offset(28.0);
        make.centerX.equalTo(card);
        make.size.mas_equalTo(CGSizeMake(40.0, 40.0));
    }];
    [titleLbl mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(iconIv.mas_bottom).offset(12.0);
        make.left.equalTo(card).offset(20.0);
        make.right.equalTo(card).offset(-20.0);
    }];
    [descLbl mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(titleLbl.mas_bottom).offset(6.0);
        make.left.equalTo(card).offset(24.0);
        make.right.equalTo(card).offset(-24.0);
    }];
    [discoverBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(descLbl.mas_bottom).offset(18.0);
        make.centerX.equalTo(card);
        make.width.mas_equalTo(164.0);
        make.height.mas_equalTo(42.0);
        make.bottom.equalTo(card).offset(-28.0);
    }];
    return card;
}

#pragma mark - Data Binding

- (void)handleStatsUpdated {
    [self reloadDataAnimated:NO];
}

- (void)reloadDataAnimated:(BOOL)animated {
    SCListeningStatsSnapshot *snap = [[SCListeningStatsManager sharedManager] currentSnapshot];
    self.snapshot = snap;

    BOOL hasData = (snap.totalPlayCount > 0 || snap.totalMinutes > 0.001);
    self.moreButton.hidden = !hasData;

    if (!self.didPickInitialRange) {
        self.didPickInitialRange = YES;
        if (snap.activeDaysCount >= 2) {
            self.currentRange = SCListeningChartRange7Days;
        } else if (hasData) {
            self.currentRange = SCListeningChartRangeHourly;
        } else {
            self.currentRange = SCListeningChartRange7Days;
        }
    }

    if (hasData) {
        self.heroSubtitleLabel.text = [NSString stringWithFormat:@"共记录 %ld 次播放 · %@ · %@", (long)snap.totalPlayCount, snap.personaTitle, snap.personaSummary];
    } else {
        self.heroSubtitleLabel.text = snap.personaSummary;
    }

    [self updateRangeButtonsUI];
    [self updateRangeIndicatorPositionAnimated:NO];
    [self bindChartForCurrentRangeAnimated:animated];

    // 3 列摘要
    self.summaryMinutesLabel.text = [self formatSummaryMinutes:snap.totalMinutes];
    self.summaryPlaysLabel.text = [NSString stringWithFormat:@"%ld 次", (long)snap.totalPlayCount];
    self.summaryPersonaLabel.text = snap.personaTitle;

    // 24 小时声波分布
    if (snap.peakHour >= 0) {
        self.peakHourLabel.text = [NSString stringWithFormat:@"高峰 %02ld:00", (long)snap.peakHour];
    } else {
        self.peakHourLabel.text = @"暂无高峰";
    }
    [self.rhythmView configureWithHourlyMinutes:snap.hourlyMinutes24
                                    hourlyPlays:snap.hourlyPlays24
                                       peakHour:snap.peakHour];
    for (NSInteger i = 0; i < 4; i++) {
        NSInteger share = (i < (NSInteger)snap.periodShares.count) ? snap.periodShares[i].integerValue : 0;
        BOOL isDominant = (hasData && i == snap.dominantPeriodIndex);
        self.periodPercentLabels[i].text = [NSString stringWithFormat:@"%ld%%", (long)share];
        self.periodPercentLabels[i].textColor = isDominant ? [SCTheme brandGreenColor] : [SCTheme textPrimaryColor];
        self.periodNameLabels[i].textColor = isDominant ? [SCTheme textPrimaryColor] : [SCTheme textSecondaryColor];
    }

    // 常听歌手
    [self rebuildArtistsList:snap.topArtists];

    // 单曲排行
    [self rebuildTracksList:snap.topTracks];
}

- (void)bindChartForCurrentRangeAnimated:(BOOL)animated {
    NSArray<SCListeningChartPoint *> *points = [self pointsForRange:self.currentRange];
    [self.curveChartView configureWithPoints:points animated:animated];

    NSInteger defaultIdx = (NSInteger)points.count - 1;
    for (NSInteger i = 0; i < (NSInteger)points.count; i++) {
        if (points[i].isHighlighted) {
            defaultIdx = i;
            break;
        }
    }
    if (points.count > 0) {
        [self.curveChartView selectIndex:defaultIdx notify:NO];
        [self updateFocusReadoutWithPoint:points[MAX(0, defaultIdx)]];
    } else {
        self.focusValueLabel.text = @"0";
        self.focusUnitLabel.text = @"分钟";
        self.focusDetailLabel.text = @"暂无数据";
    }
}

- (NSArray<SCListeningChartPoint *> *)pointsForRange:(SCListeningChartRange)range {
    if (!self.snapshot) return @[];
    switch (range) {
        case SCListeningChartRange7Days:
            return self.snapshot.points7Days ?: @[];
        case SCListeningChartRangeHourly:
            return self.snapshot.pointsHourly ?: @[];
        case SCListeningChartRange14Days:
            return self.snapshot.points14Days ?: @[];
    }
}

- (void)updateFocusReadoutWithPoint:(SCListeningChartPoint *)point {
    if (!point) return;
    double mins = MAX(0.0, point.minutes);
    if (mins >= 60.0) {
        self.focusValueLabel.text = [NSString stringWithFormat:@"%.1f", mins / 60.0];
        self.focusUnitLabel.text = @"小时";
    } else if (mins > 0 && mins < 1.0) {
        self.focusValueLabel.text = [NSString stringWithFormat:@"%.0f", round(mins * 60.0)];
        self.focusUnitLabel.text = @"秒";
    } else {
        self.focusValueLabel.text = [NSString stringWithFormat:@"%.0f", mins];
        self.focusUnitLabel.text = @"分钟";
    }
    self.focusDetailLabel.text = [NSString stringWithFormat:@"%@ · 播放 %ld 次", point.detailLabel ?: @"", (long)point.playCount];
}

- (void)updateRangeButtonsUI {
    for (UIButton *btn in self.rangeButtons) {
        BOOL active = (btn.tag == (NSInteger)self.currentRange);
        [btn setTitleColor:active ? [SCTheme textPrimaryColor] : [SCTheme textSecondaryColor] forState:UIControlStateNormal];
        btn.titleLabel.font = active ? [SCTheme subheadlineBoldFont] : [SCTheme subheadlineFont];
    }
}

- (void)updateRangeIndicatorPositionAnimated:(BOOL)animated {
    if (self.rangeButtons.count == 0 || (NSInteger)self.currentRange >= (NSInteger)self.rangeButtons.count) return;
    UIButton *btn = self.rangeButtons[(NSInteger)self.currentRange];
    CGFloat btnW = CGRectGetWidth(btn.bounds);
    if (btnW <= 0) return;

    CGFloat targetLeft = CGRectGetMinX(btn.frame) + (btnW - 48.0) * 0.5;
    self.indicatorLeftConstraint.offset(targetLeft);
    if (animated) {
        [UIView animateWithDuration:0.25 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
            [btn.superview.superview layoutIfNeeded];
        } completion:nil];
    }
}

- (void)rebuildArtistsList:(NSArray<SCListeningTopArtistItem *> *)artists {
    for (UIView *v in [self.artistsStack.arrangedSubviews copy]) {
        [self.artistsStack removeArrangedSubview:v];
        [v removeFromSuperview];
    }

    self.artistsSection.hidden = (artists.count == 0);
    if (artists.count == 0) return;

    for (NSInteger i = 0; i < (NSInteger)artists.count; i++) {
        SCListeningTopArtistItem *item = artists[i];
        UIControl *col = [[UIControl alloc] init];
        col.tag = i;
        [col addTarget:self action:@selector(handleArtistTap:) forControlEvents:UIControlEventTouchUpInside];

        UIImageView *avatar = [[UIImageView alloc] init];
        avatar.backgroundColor = [SCTheme cardColor];
        avatar.layer.cornerRadius = 34.0;
        avatar.clipsToBounds = YES;
        avatar.contentMode = UIViewContentModeScaleAspectFill;
        avatar.userInteractionEnabled = NO;
        UIImage *placeholder = [UIImage systemImageNamed:@"music.mic"];
        NSURL *url = [SCURLHelper imageURLWithString:item.avatarURL size:200];
        if (url) {
            [avatar sd_setImageWithURL:url placeholderImage:placeholder];
        } else {
            avatar.image = placeholder;
            avatar.tintColor = [SCTheme textMutedColor];
            avatar.contentMode = UIViewContentModeCenter;
        }

        UILabel *nameLbl = [[UILabel alloc] init];
        nameLbl.text = item.artistName;
        nameLbl.font = [SCTheme subheadlineBoldFont];
        nameLbl.textColor = [SCTheme textPrimaryColor];
        nameLbl.textAlignment = NSTextAlignmentCenter;

        UILabel *metaLbl = [[UILabel alloc] init];
        metaLbl.text = [NSString stringWithFormat:@"%ld次 · %@", (long)item.playCount, [self formatCompactSeconds:item.totalSeconds]];
        metaLbl.font = [SCTheme captionFont];
        metaLbl.textColor = [SCTheme textSecondaryColor];
        metaLbl.textAlignment = NSTextAlignmentCenter;

        [col addSubview:avatar];
        [col addSubview:nameLbl];
        [col addSubview:metaLbl];

        [col mas_makeConstraints:^(MASConstraintMaker *make) {
            make.width.mas_equalTo(84.0);
        }];
        [avatar mas_makeConstraints:^(MASConstraintMaker *make) {
            make.top.centerX.equalTo(col);
            make.size.mas_equalTo(CGSizeMake(68.0, 68.0));
        }];
        [nameLbl mas_makeConstraints:^(MASConstraintMaker *make) {
            make.top.equalTo(avatar.mas_bottom).offset(8.0);
            make.left.right.equalTo(col);
        }];
        [metaLbl mas_makeConstraints:^(MASConstraintMaker *make) {
            make.top.equalTo(nameLbl.mas_bottom).offset(2.0);
            make.left.right.equalTo(col);
        }];

        [self.artistsStack addArrangedSubview:col];
    }
}

- (void)rebuildTracksList:(NSArray<SCListeningTopTrackItem *> *)tracks {
    for (UIView *v in [self.tracksStack.arrangedSubviews copy]) {
        [self.tracksStack removeArrangedSubview:v];
        [v removeFromSuperview];
    }

    BOOL isEmpty = (tracks.count == 0);
    self.tracksStack.hidden = isEmpty;
    self.emptyStateCard.hidden = !isEmpty;
    self.tracksCountLabel.text = isEmpty ? @"" : [NSString stringWithFormat:@"Top %lu", (unsigned long)tracks.count];
    if (isEmpty) {
        self.lastAmbientCoverURL = nil;
        [self applyAmbientGradientColor:[SCTheme colorWithHex:0x192B20 alpha:1.0] animated:YES];
        return;
    }

    NSInteger maxPlays = MAX(1, tracks.firstObject.playCount);
    for (NSInteger i = 0; i < (NSInteger)tracks.count; i++) {
        SCListeningTopTrackItem *item = tracks[i];
        SCSongModel *song = item.song;
        BOOL isTopOne = (i == 0);

        UIControl *row = [[UIControl alloc] init];
        row.tag = i;
        row.backgroundColor = [SCTheme surfaceElevatedColor];
        row.layer.cornerRadius = 12.0;
        [row addTarget:self action:@selector(handleTrackTap:) forControlEvents:UIControlEventTouchUpInside];

        UILabel *rankLbl = [[UILabel alloc] init];
        rankLbl.text = [NSString stringWithFormat:@"%ld", (long)(i + 1)];
        rankLbl.font = [UIFont monospacedDigitSystemFontOfSize:16.0 weight:UIFontWeightBold];
        rankLbl.textColor = isTopOne ? [SCTheme brandGreenColor] : [SCTheme textSecondaryColor];
        rankLbl.textAlignment = NSTextAlignmentCenter;

        UIImageView *coverIv = [[UIImageView alloc] init];
        coverIv.backgroundColor = [SCTheme cardColor];
        coverIv.layer.cornerRadius = 6.0;
        coverIv.clipsToBounds = YES;
        coverIv.contentMode = UIViewContentModeScaleAspectFill;
        coverIv.userInteractionEnabled = NO;
        NSURL *coverURL = [SCURLHelper imageURLWithString:song.coverURL size:160];
        if (coverURL) {
            __weak typeof(self) weakSelf = self;
            NSString *rawURL = song.coverURL;
            [coverIv sd_setImageWithURL:coverURL
                       placeholderImage:nil
                              completed:^(UIImage * _Nullable image, __unused NSError * _Nullable error, __unused SDImageCacheType cacheType, __unused NSURL * _Nullable imageURL) {
                if (isTopOne && image && ![rawURL isEqualToString:weakSelf.lastAmbientCoverURL]) {
                    weakSelf.lastAmbientCoverURL = rawURL;
                    UIColor *tint = [SCTheme dominantDarkTintFromImage:image fallback:[SCTheme colorWithHex:0x192B20 alpha:1.0]];
                    [weakSelf applyAmbientGradientColor:tint animated:YES];
                }
            }];
        }

        UILabel *titleLbl = [[UILabel alloc] init];
        titleLbl.text = song.name.length > 0 ? song.name : @"未知歌曲";
        titleLbl.font = [SCTheme bodyBoldFont];
        titleLbl.textColor = [SCTheme textPrimaryColor];

        UILabel *artistLbl = [[UILabel alloc] init];
        artistLbl.text = song.artistName.length > 0 ? song.artistName : @"未知歌手";
        artistLbl.font = [SCTheme captionFont];
        artistLbl.textColor = [SCTheme textSecondaryColor];

        UIView *barTrack = [[UIView alloc] init];
        barTrack.backgroundColor = [SCTheme cardColor];
        barTrack.layer.cornerRadius = 1.5;
        barTrack.userInteractionEnabled = NO;

        UIView *barFill = [[UIView alloc] init];
        barFill.backgroundColor = isTopOne ? [SCTheme brandGreenColor] : [[SCTheme textSecondaryColor] colorWithAlphaComponent:0.55];
        barFill.layer.cornerRadius = 1.5;
        barFill.userInteractionEnabled = NO;
        [barTrack addSubview:barFill];

        UILabel *playsLbl = [[UILabel alloc] init];
        playsLbl.text = [NSString stringWithFormat:@"%ld 次", (long)item.playCount];
        playsLbl.font = [UIFont monospacedDigitSystemFontOfSize:13.0 weight:UIFontWeightSemibold];
        playsLbl.textColor = [SCTheme textPrimaryColor];
        playsLbl.textAlignment = NSTextAlignmentRight;

        UILabel *durLbl = [[UILabel alloc] init];
        durLbl.text = [self formatCompactSeconds:item.totalSeconds];
        durLbl.font = [UIFont monospacedDigitSystemFontOfSize:11.0 weight:UIFontWeightRegular];
        durLbl.textColor = [SCTheme textMutedColor];
        durLbl.textAlignment = NSTextAlignmentRight;

        [row addSubview:rankLbl];
        [row addSubview:coverIv];
        [row addSubview:titleLbl];
        [row addSubview:artistLbl];
        [row addSubview:barTrack];
        [row addSubview:playsLbl];
        [row addSubview:durLbl];

        CGFloat ratio = MIN(1.0, MAX(0.1, (CGFloat)item.playCount / (CGFloat)maxPlays));

        [row mas_makeConstraints:^(MASConstraintMaker *make) {
            make.height.mas_equalTo(68.0);
        }];
        [rankLbl mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(row).offset(10.0);
            make.centerY.equalTo(row);
            make.width.mas_equalTo(22.0);
        }];
        [coverIv mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(rankLbl.mas_right).offset(8.0);
            make.centerY.equalTo(row);
            make.size.mas_equalTo(CGSizeMake(46.0, 46.0));
        }];
        [playsLbl mas_makeConstraints:^(MASConstraintMaker *make) {
            make.right.equalTo(row).offset(-12.0);
            make.bottom.equalTo(row.mas_centerY).offset(-1.0);
            make.width.mas_greaterThanOrEqualTo(48.0);
        }];
        [durLbl mas_makeConstraints:^(MASConstraintMaker *make) {
            make.right.equalTo(playsLbl);
            make.top.equalTo(row.mas_centerY).offset(3.0);
        }];
        [titleLbl mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(coverIv.mas_right).offset(12.0);
            make.right.lessThanOrEqualTo(playsLbl.mas_left).offset(-10.0);
            make.top.equalTo(coverIv).offset(1.0);
        }];
        [artistLbl mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.right.equalTo(titleLbl);
            make.top.equalTo(titleLbl.mas_bottom).offset(2.0);
        }];
        [barTrack mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(titleLbl);
            make.right.equalTo(playsLbl.mas_left).offset(-12.0);
            make.bottom.equalTo(coverIv).offset(-1.0);
            make.height.mas_equalTo(3.0);
        }];
        [barFill mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.top.bottom.equalTo(barTrack);
            make.width.equalTo(barTrack).multipliedBy(ratio);
        }];

        [self.tracksStack addArrangedSubview:row];
    }
}

#pragma mark - Actions

- (void)handleBack {
    [self.navigationController popViewControllerAnimated:YES];
}

- (void)handleDiscoverTap {
    [self.navigationController popViewControllerAnimated:YES];
}

- (void)handleRangeTabTap:(UIButton *)sender {
    SCListeningChartRange newRange = (SCListeningChartRange)sender.tag;
    if (newRange == self.currentRange) return;
    self.currentRange = newRange;
    [self updateRangeButtonsUI];
    [self updateRangeIndicatorPositionAnimated:YES];
    [self bindChartForCurrentRangeAnimated:YES];
}

- (void)handleArtistTap:(UIControl *)sender {
    NSInteger idx = sender.tag;
    if (idx < 0 || idx >= (NSInteger)self.snapshot.topArtists.count) return;
    SCListeningTopArtistItem *item = self.snapshot.topArtists[idx];
    if (item.artistId.length == 0) {
        [SCToast showMessage:@"暂无该歌手详情页"];
        return;
    }
    SCArtistModel *artist = [[SCArtistModel alloc] init];
    artist.artistId = item.artistId;
    artist.name = item.artistName;
    artist.avatarURL = item.avatarURL ?: @"";
    SCArtistDetailViewController *vc = [[SCArtistDetailViewController alloc] initWithArtist:artist];
    [self.navigationController pushViewController:vc animated:YES];
}

- (void)handleTrackTap:(UIControl *)sender {
    NSInteger idx = sender.tag;
    NSArray<SCListeningTopTrackItem *> *tracks = self.snapshot.topTracks;
    if (idx < 0 || idx >= (NSInteger)tracks.count) return;

    NSMutableArray<SCSongModel *> *queue = [NSMutableArray arrayWithCapacity:tracks.count];
    for (SCListeningTopTrackItem *item in tracks) {
        if (item.song) [queue addObject:item.song];
    }
    if (queue.count == 0) return;
    [[SCMusicPlayerManager sharedManager] playSongs:queue startIndex:idx];
}

- (void)handleMoreTap {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:nil
                                                                   message:nil
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    [sheet addAction:[UIAlertAction actionWithTitle:@"清空当前账号收听统计" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *action) {
        [weakSelf confirmClearStats];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)confirmClearStats {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"清空收听统计"
                                                                   message:@"将清空当前账号的收听曲线、时段分布和排行记录，不影响收藏和歌单。"
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"清空" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *action) {
        [[SCListeningStatsManager sharedManager] clearCurrentUserStats];
        [weakSelf reloadDataAnimated:NO];
        [SCToast showMessage:@"已清空收听统计"];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

#pragma mark - UIScrollViewDelegate

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    CGFloat offsetY = scrollView.contentOffset.y;
    CGFloat progress = MIN(1.0, MAX(0.0, (offsetY - 24.0) / 36.0));
    self.navBarBgView.alpha = progress;
    self.navTitleLabel.alpha = progress;
    self.navDivider.alpha = progress;
}

#pragma mark - Helpers

- (UILabel *)makeSummaryValueLabel {
    UILabel *lbl = [[UILabel alloc] init];
    lbl.font = [UIFont monospacedDigitSystemFontOfSize:17.0 weight:UIFontWeightBold];
    lbl.textColor = [SCTheme textPrimaryColor];
    lbl.textAlignment = NSTextAlignmentCenter;
    lbl.adjustsFontSizeToFitWidth = YES;
    lbl.minimumScaleFactor = 0.75;
    return lbl;
}

- (UIView *)makeSummaryColumnWithTitle:(NSString *)title valueLabel:(UILabel *)valueLabel {
    UIView *col = [[UIView alloc] init];
    UILabel *titleLbl = [[UILabel alloc] init];
    titleLbl.text = title;
    titleLbl.font = [SCTheme captionFont];
    titleLbl.textColor = [SCTheme textSecondaryColor];
    titleLbl.textAlignment = NSTextAlignmentCenter;

    [col addSubview:valueLabel];
    [col addSubview:titleLbl];
    [valueLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.left.right.equalTo(col);
    }];
    [titleLbl mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(valueLabel.mas_bottom).offset(4.0);
        make.left.right.bottom.equalTo(col);
    }];
    return col;
}

- (NSString *)formatSummaryMinutes:(NSTimeInterval)minutes {
    if (minutes >= 60.0) {
        return [NSString stringWithFormat:@"%.1f 小时", minutes / 60.0];
    }
    if (minutes > 0 && minutes < 1.0) {
        return [NSString stringWithFormat:@"%.0f 秒", round(minutes * 60.0)];
    }
    return [NSString stringWithFormat:@"%.0f 分钟", minutes];
}

- (NSString *)formatCompactSeconds:(NSTimeInterval)seconds {
    if (seconds <= 0.5) return @"<1分";
    if (seconds < 60.0) return [NSString stringWithFormat:@"%.0f秒", round(seconds)];
    if (seconds < 3600.0) return [NSString stringWithFormat:@"%.0f分", round(seconds / 60.0)];
    return [NSString stringWithFormat:@"%.1f小时", seconds / 3600.0];
}

@end
