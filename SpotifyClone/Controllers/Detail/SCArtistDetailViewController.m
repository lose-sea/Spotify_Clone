//
//  SCArtistDetailViewController.m
//  SpotifyClone
//
//  艺人详情页实现：
//  - 顶部大图渐变（Edge-to-Edge 无状态栏内边距）+ 艺人名 + 紧贴艺人名下方的 3 行精简简介（点击可展开完整简介）+ 关注/播放操作行
//  - 采用 UITableViewStyleGrouped 阻止 Section Header 吸顶，避免悬浮返回按钮被分区标题遮挡
//  - Section 0：热门歌曲（带序号、封面、离线标识与更多菜单）
//  - Section 1：专辑与单曲（带 56×56 真实封面、毫秒时间戳转换的发行年份与曲目数归类）
//

#import "SCArtistDetailViewController.h"
#import "SCAlbumDetailViewController.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCURLHelper.h"
#import "../../Utils/SCToast.h"
#import "../../Services/SCMusicService.h"
#import "../../Managers/SCLibraryManager.h"
#import "../../Managers/SCMusicPlayerManager.h"
#import "../../Managers/SCDownloadManager.h"
#import "../../Views/Common/SCSongTableViewCell.h"
#import <Masonry/Masonry.h>
#import <SDWebImage/SDWebImage.h>

static const CGFloat kSCArtistHeroHeight = 288.0;

#pragma mark - 专辑与单曲行 Cell（带 56×56 真实封面 + 发行年份/类型）

/// 艺人详情页「专辑与单曲」分区专用单元格
@interface SCArtistAlbumCell : UITableViewCell
/// 使用专辑模型填充封面、名称及「年份 · 类型 · 曲目数」元信息
- (void)configureWithAlbum:(SCAlbumModel *)album;
@end

@implementation SCArtistAlbumCell {
    /// 56×56 专辑方图封面
    UIImageView *_coverView;
    /// 专辑标题
    UILabel *_titleLabel;
    /// 发行年份、专辑类型（单曲/EP/专辑）与曲目数
    UILabel *_metaLabel;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        // 右侧展示系统披露箭头，提示可点击进入专辑详情页
        self.accessoryType = UITableViewCellAccessoryDisclosureIndicator;

        _coverView = [[UIImageView alloc] init];
        _coverView.contentMode = UIViewContentModeScaleAspectFill;
        _coverView.backgroundColor = [SCTheme cardColor];
        _coverView.layer.cornerRadius = SCCornerRadiusSmall;
        _coverView.clipsToBounds = YES;

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.font = [SCTheme bodyBoldFont];
        _titleLabel.textColor = [SCTheme textPrimaryColor];

        _metaLabel = [[UILabel alloc] init];
        _metaLabel.font = [SCTheme subheadlineFont];
        _metaLabel.textColor = [SCTheme textSecondaryColor];

        [self.contentView addSubview:_coverView];
        [self.contentView addSubview:_titleLabel];
        [self.contentView addSubview:_metaLabel];

        // Masonry 约束仅在 initWithStyle: 创建一次，严禁在 configureWithAlbum: 重复调用 mas_makeConstraints
        [_coverView mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(self.contentView).offset(SCMarginHorizontal);
            make.centerY.equalTo(self.contentView);
            make.size.mas_equalTo(CGSizeMake(56.0, 56.0));
        }];
        [_titleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(_coverView.mas_right).offset(12.0);
            make.right.equalTo(self.contentView).offset(-12.0);
            make.bottom.equalTo(self.contentView.mas_centerY).offset(-1.0);
        }];
        [_metaLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.right.equalTo(_titleLabel);
            make.top.equalTo(self.contentView.mas_centerY).offset(3.0);
        }];
    }
    return self;
}

- (void)configureWithAlbum:(SCAlbumModel *)album {
    _titleLabel.text = album.name ?: @"";
    NSURL *url = [SCURLHelper imageURLWithString:album.coverURL size:200];
    [_coverView sd_setImageWithURL:url placeholderImage:[UIImage systemImageNamed:@"opticaldisc"]];
    _coverView.tintColor = [SCTheme textMutedColor];

    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    if (album.publishTime > 0) {
        // 网易云 API 的 publishTime 为毫秒时间戳，需除以 1000.0 转换为 NSTimeInterval（秒）
        NSDate *date = [NSDate dateWithTimeIntervalSince1970:(album.publishTime / 1000.0)];
        NSCalendar *cal = [NSCalendar currentCalendar];
        NSInteger year = [cal component:NSCalendarUnitYear fromDate:date];
        if (year >= 1950 && year <= 2100) {
            [parts addObject:[NSString stringWithFormat:@"%ld", (long)year]];
        }
    }
    // 依据曲目数量自动归类为单曲（1~3 首）、EP（4~6 首）或完整专辑
    NSString *kind = (album.songCount > 0 && album.songCount <= 3) ? @"单曲" : ((album.songCount > 3 && album.songCount <= 6) ? @"EP" : @"专辑");
    [parts addObject:kind];
    if (album.songCount > 0) {
        [parts addObject:[NSString stringWithFormat:@"%ld 首", (long)album.songCount]];
    }
    _metaLabel.text = [parts componentsJoinedByString:@" · "];
}

@end

#pragma mark - 加载骨架屏占位 Cell（空框占位 + 呼吸微光动画）

/// 艺人详情页数据加载期间展示的深色空框占位行，防止空白等待或分区标题重叠
@interface SCArtistSkeletonCell : UITableViewCell
/// 切换歌曲行（48×48）或专辑行（56×56）占位框尺寸并启动呼吸微光动画
- (void)configureForAlbumStyle:(BOOL)isAlbum;
@end

@implementation SCArtistSkeletonCell {
    UIView *_coverPlaceholder;
    UIView *_titlePlaceholder;
    UIView *_subtitlePlaceholder;
    MASConstraint *_coverWidthConstraint;
    MASConstraint *_coverHeightConstraint;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.selectionStyle = UITableViewCellSelectionStyleNone;

        _coverPlaceholder = [[UIView alloc] init];
        _coverPlaceholder.backgroundColor = [SCTheme cardColor];
        _coverPlaceholder.layer.cornerRadius = SCCornerRadiusSmall;
        _coverPlaceholder.clipsToBounds = YES;

        _titlePlaceholder = [[UIView alloc] init];
        _titlePlaceholder.backgroundColor = [SCTheme cardColor];
        _titlePlaceholder.layer.cornerRadius = SCCornerRadiusSmall;

        _subtitlePlaceholder = [[UIView alloc] init];
        _subtitlePlaceholder.backgroundColor = [SCTheme cardColor];
        _subtitlePlaceholder.layer.cornerRadius = SCCornerRadiusSmall;

        [self.contentView addSubview:_coverPlaceholder];
        [self.contentView addSubview:_titlePlaceholder];
        [self.contentView addSubview:_subtitlePlaceholder];

        [_coverPlaceholder mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(self.contentView).offset(SCMarginHorizontal);
            make.centerY.equalTo(self.contentView);
            _coverWidthConstraint = make.width.mas_equalTo(48.0);
            _coverHeightConstraint = make.height.mas_equalTo(48.0);
        }];
        [_titlePlaceholder mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(_coverPlaceholder.mas_right).offset(12.0);
            make.bottom.equalTo(self.contentView.mas_centerY).offset(-2.0);
            make.width.equalTo(self.contentView).multipliedBy(0.58);
            make.height.mas_equalTo(14.0);
        }];
        [_subtitlePlaceholder mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(_titlePlaceholder);
            make.top.equalTo(self.contentView.mas_centerY).offset(4.0);
            make.width.equalTo(self.contentView).multipliedBy(0.36);
            make.height.mas_equalTo(11.0);
        }];
    }
    return self;
}

- (void)prepareForReuse {
    [super prepareForReuse];
    [self stopPulseAnimation];
}

- (void)willMoveToWindow:(UIWindow *)newWindow {
    [super willMoveToWindow:newWindow];
    if (!newWindow) {
        [self stopPulseAnimation];
    } else {
        [self startPulseAnimation];
    }
}

- (void)configureForAlbumStyle:(BOOL)isAlbum {
    CGFloat size = isAlbum ? 56.0 : 48.0;
    _coverWidthConstraint.mas_equalTo(size);
    _coverHeightConstraint.mas_equalTo(size);
    [self startPulseAnimation];
}

- (void)startPulseAnimation {
    NSArray<UIView *> *boxes = @[_coverPlaceholder, _titlePlaceholder, _subtitlePlaceholder];
    for (UIView *box in boxes) {
        if ([box.layer animationForKey:@"sc.skeleton.pulse"]) continue;
        CABasicAnimation *pulse = [CABasicAnimation animationWithKeyPath:@"opacity"];
        pulse.fromValue = @1.0;
        pulse.toValue = @0.45;
        pulse.duration = 0.85;
        pulse.autoreverses = YES;
        pulse.repeatCount = HUGE_VALF;
        pulse.removedOnCompletion = NO;
        [box.layer addAnimation:pulse forKey:@"sc.skeleton.pulse"];
    }
}

- (void)stopPulseAnimation {
    [_coverPlaceholder.layer removeAnimationForKey:@"sc.skeleton.pulse"];
    [_titlePlaceholder.layer removeAnimationForKey:@"sc.skeleton.pulse"];
    [_subtitlePlaceholder.layer removeAnimationForKey:@"sc.skeleton.pulse"];
}

@end

#pragma mark - SCArtistDetailViewController

@interface SCArtistDetailViewController () <UITableViewDataSource, UITableViewDelegate>

/// 当前展示的艺人模型（异步请求详情后会被更完整的数据替换）
@property (nonatomic, strong) SCArtistModel *artist;
/// 艺人热门歌曲列表（最多截取前 10 首）
@property (nonatomic, copy) NSArray<SCSongModel *> *hotSongs;
/// 艺人专辑/单曲列表
@property (nonatomic, copy) NSArray<SCAlbumModel *> *albums;
/// 艺人完整简介文本（用于顶部 3 行截断展示与弹窗全文阅读）
@property (nonatomic, copy) NSString *bioText;

/// 顶部固定导航栏（覆盖状态栏与灵动岛安全区，避免艺人照片与摄像头/状态栏重叠）
@property (nonatomic, strong) UIView *topNavBar;
/// 顶部导航栏居中艺人名称标题
@property (nonatomic, strong) UILabel *navTitleLabel;
/// 主列表（采用 UITableViewStyleGrouped 避免分区头吸顶遮挡顶部返回按钮）
@property (nonatomic, strong) UITableView *tableView;
/// 持有 tableHeaderView 引用，便于根据简介行数动态调整其 frame 高度
@property (nonatomic, strong) UIView *headerContainer;
/// 顶部 288pt 高艺人写真/头像大图
@property (nonatomic, strong) UIImageView *heroView;
/// 艺人头图底部融黑渐变层（在 viewDidLayoutSubviews 同步更新 frame）
@property (nonatomic, strong) CAGradientLayer *heroGradientLayer;
/// 叠加于大图底部的艺人名称大字标题
@property (nonatomic, strong) UILabel *nameLabel;
/// 紧贴艺人名称下方的 3 行简介标签（支持点击弹出全文 Alert）
@property (nonatomic, strong) UILabel *bioLabel;
/// 关注/已关注切换按钮
@property (nonatomic, strong) UIButton *followButton;
/// 详情数据请求中标志（YES 时在歌曲与专辑分区展示骨架屏占位框）
@property (nonatomic, assign) BOOL isLoading;

@end

@implementation SCArtistDetailViewController

/// 初始化艺人详情页并初始化各集合属性，防止异步返回前访问为 nil
- (instancetype)initWithArtist:(SCArtistModel *)artist {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _artist = artist;
        _hotSongs = @[];
        _albums = @[];
        _bioText = @"";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme backgroundColor];
    [self setupUI];
    [self loadArtist];
    // 监听播放器切歌通知以同步热门歌曲行的绿色高亮状态
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadRows) name:SCPlayerTrackDidChangeNotification object:nil];
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }
- (void)reloadRows { [self.tableView reloadData]; }

#pragma mark - UI 构建

/// 构建安全区顶部固定导航栏与下方沉浸式列表
- (void)setupUI {
    self.topNavBar = [[UIView alloc] init];
    self.topNavBar.backgroundColor = [SCTheme backgroundColor];
    [self.view addSubview:self.topNavBar];

    UIButton *backBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    backBtn.tintColor = [SCTheme textPrimaryColor];
    UIImageSymbolConfiguration *backCfg = [UIImageSymbolConfiguration configurationWithPointSize:17.0 weight:UIImageSymbolWeightSemibold];
    [backBtn setImage:[UIImage systemImageNamed:@"chevron.left" withConfiguration:backCfg] forState:UIControlStateNormal];
    [backBtn addTarget:self action:@selector(handleBack) forControlEvents:UIControlEventTouchUpInside];
    [self.topNavBar addSubview:backBtn];

    self.navTitleLabel = [[UILabel alloc] init];
    self.navTitleLabel.font = [SCTheme bodyBoldFont];
    self.navTitleLabel.textColor = [SCTheme textPrimaryColor];
    self.navTitleLabel.textAlignment = NSTextAlignmentCenter;
    self.navTitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    self.navTitleLabel.text = self.artist.name.length > 0 ? self.artist.name : @"艺人";
    [self.topNavBar addSubview:self.navTitleLabel];

    UIView *separator = [[UIView alloc] init];
    separator.backgroundColor = [SCTheme separatorColor];
    [self.topNavBar addSubview:separator];

    [self.topNavBar mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.left.right.equalTo(self.view);
        make.bottom.equalTo(self.view.mas_safeAreaLayoutGuideTop).offset(48.0);
    }];
    [backBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(self.topNavBar.mas_safeAreaLayoutGuideLeft).offset(12.0);
        make.top.equalTo(self.view.mas_safeAreaLayoutGuideTop).offset(6.0);
        make.size.mas_equalTo(CGSizeMake(36.0, 36.0));
    }];
    [self.navTitleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.centerY.equalTo(backBtn);
        make.centerX.equalTo(self.topNavBar);
        make.left.greaterThanOrEqualTo(self.topNavBar).offset(56.0);
        make.right.lessThanOrEqualTo(self.topNavBar).offset(-56.0);
    }];
    [separator mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.right.bottom.equalTo(self.topNavBar);
        make.height.mas_equalTo(0.5);
    }];

    // 使用 Grouped 样式避免分区头吸顶；顶部锚定在 topNavBar 下方，彻底避开灵动岛与前置摄像头区域
    _tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStyleGrouped];
    _tableView.backgroundColor = [SCTheme backgroundColor];
    _tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    _tableView.dataSource = self;
    _tableView.delegate = self;
    _tableView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    if (@available(iOS 15.0, *)) {
        _tableView.sectionHeaderTopPadding = 0.0;
    }
    _tableView.contentInset = UIEdgeInsetsMake(0, 0, SCMiniPlayerHeight + 34.0, 0);
    [_tableView registerClass:[SCSongTableViewCell class] forCellReuseIdentifier:@"SongCell"];
    [_tableView registerClass:[SCArtistAlbumCell class] forCellReuseIdentifier:@"AlbumCell"];
    [_tableView registerClass:[SCArtistSkeletonCell class] forCellReuseIdentifier:@"SkeletonCell"];
    _tableView.tableHeaderView = [self buildHeader];
    [self.view addSubview:_tableView];
    [_tableView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.topNavBar.mas_bottom);
        make.left.right.bottom.equalTo(self.view);
    }];
    [self.view bringSubviewToFront:self.topNavBar];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    // CALayer 不参与 Auto Layout，需在布局完成后同步渐变层尺寸，并根据实际宽度更新顶对齐裁剪比例
    self.heroGradientLayer.frame = self.heroView.bounds;
    if (self.heroView.image) {
        [self updateHeroImageCropForImage:self.heroView.image];
    }
}

/// 构建艺人头部视图：288pt 顶部渐变大图 + 艺人名 + 3 行简介 + 关注/播放行
- (UIView *)buildHeader {
    CGFloat w = CGRectGetWidth(UIScreen.mainScreen.bounds);
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, 424.0)];
    header.backgroundColor = [SCTheme backgroundColor];
    self.headerContainer = header;

    _heroView = [[UIImageView alloc] init];
    _heroView.contentMode = UIViewContentModeScaleAspectFill;
    _heroView.clipsToBounds = YES;
    _heroView.backgroundColor = [SCTheme cardColor];
    // 顶部大图固定高度 288pt，仅保留底部 52%~100% 渐变融合至主题背景色，突出白色大号艺人名
    self.heroGradientLayer = [CAGradientLayer layer];
    self.heroGradientLayer.colors = @[
        (id)[UIColor clearColor].CGColor,
        (id)[SCTheme backgroundColor].CGColor
    ];
    self.heroGradientLayer.locations = @[@0.52, @1.0];
    [_heroView.layer addSublayer:self.heroGradientLayer];

    _nameLabel = [[UILabel alloc] init];
    _nameLabel.font = [UIFont systemFontOfSize:34.0 weight:UIFontWeightHeavy];
    _nameLabel.textColor = [SCTheme textPrimaryColor];

    // 紧贴艺人名称下方、关注/播放按钮上方的 3 行精简简介（点击可看全文）
    _bioLabel = [[UILabel alloc] init];
    _bioLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightRegular];
    _bioLabel.textColor = [SCTheme textSecondaryColor];
    _bioLabel.numberOfLines = 3;
    _bioLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    _bioLabel.userInteractionEnabled = YES;
    UITapGestureRecognizer *bioTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleShowFullBio)];
    [_bioLabel addGestureRecognizer:bioTap];

    _followButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _followButton.titleLabel.font = [SCTheme subheadlineBoldFont];
    _followButton.layer.cornerRadius = 16.0;
    _followButton.layer.borderWidth = 1.0;
    [_followButton addTarget:self action:@selector(handleFollow) forControlEvents:UIControlEventTouchUpInside];

    UIButton *playBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    playBtn.backgroundColor = [SCTheme brandGreenColor];
    playBtn.layer.cornerRadius = 25.0;
    [playBtn setImage:[UIImage systemImageNamed:@"play.fill"] forState:UIControlStateNormal];
    playBtn.tintColor = [SCTheme pureBlackColor];
    [playBtn addTarget:self action:@selector(handlePlayHot) forControlEvents:UIControlEventTouchUpInside];

    [header addSubview:_heroView];
    [header addSubview:_nameLabel];
    [header addSubview:_bioLabel];
    [header addSubview:_followButton];
    [header addSubview:playBtn];

    [_heroView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.left.right.equalTo(header);
        make.height.mas_equalTo(kSCArtistHeroHeight);
    }];
    [_nameLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(header).offset(SCMarginHorizontal);
        make.right.equalTo(header).offset(-SCMarginHorizontal);
        make.bottom.equalTo(_heroView).offset(-8.0);
    }];
    [_bioLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_heroView.mas_bottom).offset(4.0);
        make.left.equalTo(header).offset(SCMarginHorizontal);
        make.right.equalTo(header).offset(-76.0);
    }];
    [_followButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(header).offset(SCMarginHorizontal);
        make.top.equalTo(_bioLabel.mas_bottom).offset(14.0);
        make.height.mas_equalTo(32.0);
        make.width.mas_equalTo(88.0);
    }];
    [playBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(header).offset(-SCMarginHorizontal);
        make.centerY.equalTo(_followButton);
        make.size.mas_equalTo(CGSizeMake(50.0, 50.0));
    }];

    [self refreshHeader];
    return header;
}

/// 刷新艺人头部数据与关注态，并根据简介文本实际渲染高度动态重算 tableHeaderView 高度
- (void)refreshHeader {
    self.nameLabel.text = self.artist.name;
    self.navTitleLabel.text = self.artist.name.length > 0 ? self.artist.name : @"艺人";
    __weak typeof(self) weakSelf = self;
    [self.heroView sd_setImageWithURL:[SCURLHelper imageURLWithString:self.artist.avatarURL size:640]
                            completed:^(UIImage * _Nullable image, NSError * _Nullable error, SDImageCacheType cacheType, NSURL * _Nullable imageURL) {
        [weakSelf updateHeroImageCropForImage:image];
    }];

    // 将简介中的换行符压缩为空格，保证 3 行摘要紧凑排版不留大片空白
    NSString *cleanBio = [self.bioText stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    cleanBio = [cleanBio stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
    self.bioLabel.text = cleanBio.length > 0 ? cleanBio : @"";

    BOOL followed = [[SCLibraryManager sharedManager] isArtistFollowed:self.artist.artistId];
    [self.followButton setTitle:(followed ? @"已关注" : @"关注") forState:UIControlStateNormal];
    [self.followButton setTitleColor:(followed ? [SCTheme brandGreenColor] : [SCTheme textPrimaryColor]) forState:UIControlStateNormal];
    self.followButton.layer.borderColor = (followed ? [SCTheme brandGreenColor] : [SCTheme textMutedColor]).CGColor;

    // 根据简介实际 0~3 行高度平滑调整 header 高度（上限 54pt 约等于 13pt 字体的 3 行高度）
    CGFloat w = CGRectGetWidth(self.headerContainer.bounds) > 0 ? CGRectGetWidth(self.headerContainer.bounds) : CGRectGetWidth(UIScreen.mainScreen.bounds);
    CGFloat bioWidth = MAX(120.0, w - SCMarginHorizontal - 76.0);
    CGFloat bioH = 0.0;
    if (cleanBio.length > 0) {
        CGRect rect = [cleanBio boundingRectWithSize:CGSizeMake(bioWidth, 54.0)
                                             options:NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingUsesFontLeading
                                          attributes:@{NSFontAttributeName: self.bioLabel.font}
                                             context:nil];
        bioH = ceil(MIN(rect.size.height, 54.0));
    }
    CGFloat targetH = kSCArtistHeroHeight + 4.0 + bioH + 14.0 + 50.0 + 14.0;
    if (fabs(CGRectGetHeight(self.headerContainer.frame) - targetH) > 1.0) {
        // 修改 tableHeaderView 的 frame 后必须重新赋值给 tableView.tableHeaderView，UITableView 才会重新计算内容区偏移
        CGRect f = self.headerContainer.frame;
        f.size.height = targetH;
        self.headerContainer.frame = f;
        self.tableView.tableHeaderView = self.headerContainer;
    }
}

/// 当头像为 1:1 正方形或竖图时，从图片顶部（y=0）开始取可见比例区域，防止人物头顶被居中裁剪
- (void)updateHeroImageCropForImage:(nullable UIImage *)image {
    if (!image || image.size.width <= 0.0 || image.size.height <= 0.0) {
        self.heroView.layer.contentsRect = CGRectMake(0.0, 0.0, 1.0, 1.0);
        return;
    }
    CGFloat viewW = CGRectGetWidth(self.heroView.bounds) > 0.0 ? CGRectGetWidth(self.heroView.bounds) : CGRectGetWidth(UIScreen.mainScreen.bounds);
    CGFloat viewAspect = viewW / kSCArtistHeroHeight;
    CGFloat imgAspect = image.size.width / image.size.height;
    if (imgAspect < viewAspect) {
        CGFloat visibleRatio = MAX(0.1, MIN(1.0, imgAspect / viewAspect));
        self.heroView.layer.contentsRect = CGRectMake(0.0, 0.0, 1.0, visibleRatio);
    } else {
        self.heroView.layer.contentsRect = CGRectMake(0.0, 0.0, 1.0, 1.0);
    }
}

#pragma mark - 数据加载

/// 并发拉取或聚合艺人详情、热门歌曲、专辑列表及完整简介
- (void)loadArtist {
    self.isLoading = YES;
    [self.tableView reloadData];

    __weak typeof(self) weakSelf = self;
    [SCMusicService fetchArtistDetailWithId:self.artist.artistId completion:^(SCArtistModel * _Nullable artist, NSArray<SCSongModel *> * _Nullable hotSongs, NSArray<SCAlbumModel *> * _Nullable albums, NSString * _Nullable fullDesc, NSError * _Nullable error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        strongSelf.isLoading = NO;

        if (error && hotSongs.count == 0) {
            [strongSelf.tableView reloadData];
            [SCToast showMessage:error.localizedDescription];
            return;
        }
        if (artist) strongSelf.artist = artist;
        // 热门歌曲分区最多展示前 10 首代表作，与 Spotify 艺人页保持一致
        strongSelf.hotSongs = hotSongs.count > 10 ? [hotSongs subarrayWithRange:NSMakeRange(0, 10)] : (hotSongs ?: @[]);
        strongSelf.albums = albums ?: @[];
        strongSelf.bioText = fullDesc ?: @"";
        [strongSelf refreshHeader];
        [strongSelf.tableView reloadData];
    }];
}

#pragma mark - 用户交互事件

- (void)handleBack { [self.navigationController popViewControllerAnimated:YES]; }

/// 从第 1 首开始播放艺人热门歌曲
- (void)handlePlayHot { if (self.hotSongs.count > 0) [[SCMusicPlayerManager sharedManager] playSongs:self.hotSongs startIndex:0]; }

/// 切换关注状态并写入 WCDB
- (void)handleFollow {
    __weak typeof(self) weakSelf = self;
    [[SCLibraryManager sharedManager] toggleFollowArtist:self.artist completion:^(BOOL isFollowed) {
        [weakSelf refreshHeader];
        [SCToast showMessage:isFollowed ? @"已关注该艺人" : @"已取消关注"];
    }];
}

/// 点击 3 行截断简介时弹出深色风格弹窗展示艺人完整简介
- (void)handleShowFullBio {
    if (self.bioText.length == 0) return;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"关于 %@", self.artist.name ?: @"艺人"]
                                                                   message:self.bioText
                                                            preferredStyle:UIAlertControllerStyleAlert];
    alert.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    [alert addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

#pragma mark - UITableView

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 2; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (self.isLoading) {
        return (section == 0) ? 5 : 3;
    }
    if (section == 0) return (NSInteger)self.hotSongs.count;
    return (NSInteger)self.albums.count;
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    if (!self.isLoading) {
        if (section == 0 && self.hotSongs.count == 0) return [[UIView alloc] init];
        if (section == 1 && self.albums.count == 0) return [[UIView alloc] init];
    }
    UIView *v = [[UIView alloc] init];
    v.backgroundColor = [SCTheme backgroundColor];
    v.clipsToBounds = YES;
    UILabel *l = [[UILabel alloc] init];
    l.font = [SCTheme sectionTitleFont];
    l.textColor = [SCTheme textPrimaryColor];
    l.text = (section == 0) ? @"热门歌曲" : @"专辑与单曲";
    [v addSubview:l];
    [l mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(v).offset(SCMarginHorizontal);
        make.centerY.equalTo(v);
    }];
    return v;
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    if (self.isLoading) return 44.0;
    // 在 UITableViewStyleGrouped 中返回 0.0 会触发系统默认分组间距，因此用极小正数 0.01 消除空分区的头部高度
    if (section == 0 && self.hotSongs.count == 0) return 0.01;
    if (section == 1 && self.albums.count == 0) return 0.01;
    return 44.0;
}

- (CGFloat)tableView:(UITableView *)tableView heightForFooterInSection:(NSInteger)section {
    if (section == 0 && (self.isLoading || self.hotSongs.count > 0)) {
        return 14.0;
    }
    return 0.01;
}

- (UIView *)tableView:(UITableView *)tableView viewForFooterInSection:(NSInteger)section {
    return [[UIView alloc] init];
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return (indexPath.section == 1) ? 70.0 : 64.0;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (self.isLoading) {
        SCArtistSkeletonCell *cell = [tableView dequeueReusableCellWithIdentifier:@"SkeletonCell" forIndexPath:indexPath];
        [cell configureForAlbumStyle:(indexPath.section == 1)];
        return cell;
    }
    if (indexPath.section == 0) {
        SCSongTableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"SongCell" forIndexPath:indexPath];
        SCSongModel *song = self.hotSongs[indexPath.row];
        NSString *playingId = [SCMusicPlayerManager sharedManager].currentSong.songId;
        BOOL isOffline = ([[SCDownloadManager sharedManager] localAudioURLForSongId:song.songId] != nil);
        [cell configureWithSong:song index:(indexPath.row + 1) isCurrentPlaying:[playingId isEqualToString:song.songId] isOffline:isOffline];
        __weak typeof(self) weakSelf = self;
        cell.onMoreTap = ^{
            [SCSongActionHelper presentActionsForSong:song fromViewController:weakSelf removablePlaylistId:nil onUpdated:nil];
        };
        return cell;
    }
    SCArtistAlbumCell *cell = [tableView dequeueReusableCellWithIdentifier:@"AlbumCell" forIndexPath:indexPath];
    [cell configureWithAlbum:self.albums[indexPath.row]];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (self.isLoading) return;
    if (indexPath.section == 0) {
        [[SCMusicPlayerManager sharedManager] playSongs:self.hotSongs startIndex:indexPath.row];
    } else if (indexPath.section == 1) {
        SCAlbumDetailViewController *vc = [[SCAlbumDetailViewController alloc] initWithAlbum:self.albums[indexPath.row]];
        [self.navigationController pushViewController:vc animated:YES];
    }
}

@end
