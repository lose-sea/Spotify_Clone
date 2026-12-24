//
//  SCRadioDetailViewController.m
//  SpotifyClone
//
//  播客 / 有声书节目详情与分集播放页实现。
//  - 风格对齐 SCPlaylistDetailViewController（居中 196x196 圆角封面 + 动态深色渐变头 + 绿色大播放按钮）。
//  - 分集列表复用 SCSongTableViewCell，支持点击直接播放、查看在播高亮、离线标识与分页加载。
//

#import "SCRadioDetailViewController.h"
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

static const NSInteger kSCRadioPageLimit = 30;

@interface SCRadioDetailViewController () <UITableViewDataSource, UITableViewDelegate>

@property (nonatomic, strong) SCRadioModel *radio;
@property (nonatomic, strong) NSMutableArray<SCSongModel *> *episodes;
@property (nonatomic, assign) BOOL hasMore;
@property (nonatomic, assign) NSInteger totalCount;
@property (nonatomic, assign) BOOL isLoadingPage;

@property (nonatomic, strong) UIView *topNavBar;
@property (nonatomic, strong) UILabel *navTitleLabel;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIActivityIndicatorView *loadingView;
@property (nonatomic, strong) UILabel *emptyLabel;
@property (nonatomic, strong) UIButton *retryButton;

@property (nonatomic, strong) CAGradientLayer *headerGradient;
@property (nonatomic, strong) UIImageView *headerCoverView;
@property (nonatomic, strong) UILabel *headerTitleLabel;
@property (nonatomic, strong) UILabel *headerMetaLabel;
@property (nonatomic, strong) UIButton *favButton;

@end

@implementation SCRadioDetailViewController

- (instancetype)initWithRadio:(SCRadioModel *)radio {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _radio = radio;
        _episodes = [NSMutableArray array];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme backgroundColor];
    [self setupTopBar];
    [self setupTableView];
    [self bindNotifications];
    [self loadInitialData];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

#pragma mark - UI 构建

- (void)setupTopBar {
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
    self.navTitleLabel.text = self.radio.name.length > 0 ? self.radio.name : ([self.radio isAudiobook] ? @"有声书" : @"播客");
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
}

- (void)setupTableView {
    _tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _tableView.backgroundColor = [SCTheme backgroundColor];
    _tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    _tableView.dataSource = self;
    _tableView.delegate = self;
    _tableView.rowHeight = 64.0;
    _tableView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    _tableView.contentInset = UIEdgeInsetsMake(0, 0, SCMiniPlayerHeight + 30.0, 0);
    [_tableView registerClass:[SCSongTableViewCell class] forCellReuseIdentifier:@"SongCell"];
    _tableView.tableHeaderView = [self buildHeaderView];
    [self.view addSubview:_tableView];

    [_tableView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.topNavBar.mas_bottom);
        make.left.right.bottom.equalTo(self.view);
    }];
    [self.view bringSubviewToFront:self.topNavBar];

    _loadingView = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleLarge];
    _loadingView.color = [SCTheme brandGreenColor];
    [self.view addSubview:_loadingView];
    [_loadingView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.centerX.equalTo(self.view);
        make.centerY.equalTo(self.view).offset(120.0);
    }];

    _emptyLabel = [[UILabel alloc] init];
    _emptyLabel.font = [SCTheme subheadlineFont];
    _emptyLabel.textColor = [SCTheme textSecondaryColor];
    _emptyLabel.textAlignment = NSTextAlignmentCenter;
    _emptyLabel.numberOfLines = 0;
    _emptyLabel.hidden = YES;
    [self.view addSubview:_emptyLabel];
    [_emptyLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.centerX.equalTo(self.view);
        make.centerY.equalTo(self.view).offset(130.0);
        make.left.equalTo(self.view).offset(32.0);
        make.right.equalTo(self.view).offset(-32.0);
    }];

    _retryButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [_retryButton setTitle:@"重新加载" forState:UIControlStateNormal];
    [_retryButton setTitleColor:[SCTheme pureBlackColor] forState:UIControlStateNormal];
    _retryButton.titleLabel.font = [SCTheme subheadlineBoldFont];
    _retryButton.backgroundColor = [SCTheme textPrimaryColor];
    _retryButton.layer.cornerRadius = 20.0;
    _retryButton.hidden = YES;
    [_retryButton addTarget:self action:@selector(loadInitialData) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_retryButton];
    [_retryButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_emptyLabel.mas_bottom).offset(16.0);
        make.centerX.equalTo(self.view);
        make.size.mas_equalTo(CGSizeMake(128.0, 40.0));
    }];
}

- (UIView *)buildHeaderView {
    CGFloat width = CGRectGetWidth(UIScreen.mainScreen.bounds);
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, 376.0)];
    header.backgroundColor = [SCTheme backgroundColor];

    CAGradientLayer *grad = [CAGradientLayer layer];
    grad.frame = header.bounds;
    UIColor *defaultTint = [self defaultHeaderTint];
    grad.colors = @[(id)defaultTint.CGColor, (id)[SCTheme backgroundColor].CGColor];
    grad.locations = @[@0.0, @0.85];
    [header.layer addSublayer:grad];
    self.headerGradient = grad;

    _headerCoverView = [[UIImageView alloc] init];
    _headerCoverView.contentMode = UIViewContentModeScaleAspectFill;
    _headerCoverView.layer.cornerRadius = SCCornerRadiusMedium;
    _headerCoverView.clipsToBounds = YES;
    _headerCoverView.backgroundColor = [SCTheme cardColor];

    _headerTitleLabel = [[UILabel alloc] init];
    _headerTitleLabel.font = [SCTheme pageTitleFont];
    _headerTitleLabel.textColor = [SCTheme textPrimaryColor];
    _headerTitleLabel.numberOfLines = 2;

    _headerMetaLabel = [[UILabel alloc] init];
    _headerMetaLabel.font = [SCTheme subheadlineFont];
    _headerMetaLabel.textColor = [SCTheme textSecondaryColor];
    _headerMetaLabel.numberOfLines = 3;

    UIButton *playAllBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    playAllBtn.backgroundColor = [SCTheme brandGreenColor];
    playAllBtn.layer.cornerRadius = 26.0;
    UIImageSymbolConfiguration *pCfg = [UIImageSymbolConfiguration configurationWithPointSize:20.0 weight:UIImageSymbolWeightBold];
    [playAllBtn setImage:[UIImage systemImageNamed:@"play.fill" withConfiguration:pCfg] forState:UIControlStateNormal];
    playAllBtn.tintColor = [SCTheme pureBlackColor];
    [playAllBtn addTarget:self action:@selector(handlePlayAll) forControlEvents:UIControlEventTouchUpInside];

    _favButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [_favButton addTarget:self action:@selector(handleToggleFavorite) forControlEvents:UIControlEventTouchUpInside];

    [header addSubview:_headerCoverView];
    [header addSubview:_headerTitleLabel];
    [header addSubview:_headerMetaLabel];
    [header addSubview:playAllBtn];
    [header addSubview:_favButton];

    [_headerCoverView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(header).offset(20.0);
        make.centerX.equalTo(header);
        make.size.mas_equalTo(CGSizeMake(196.0, 196.0));
    }];
    [_headerTitleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_headerCoverView.mas_bottom).offset(16.0);
        make.left.equalTo(header).offset(SCMarginHorizontal);
        make.right.equalTo(header).offset(-SCMarginHorizontal);
    }];
    [_headerMetaLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_headerTitleLabel.mas_bottom).offset(6.0);
        make.left.right.equalTo(_headerTitleLabel);
    }];
    [playAllBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(header).offset(-SCMarginHorizontal);
        make.bottom.equalTo(header).offset(-12.0);
        make.size.mas_equalTo(CGSizeMake(52.0, 52.0));
    }];
    [_favButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(header).offset(SCMarginHorizontal);
        make.centerY.equalTo(playAllBtn);
        make.size.mas_equalTo(CGSizeMake(40.0, 40.0));
    }];

    [self updateHeaderUI];
    return header;
}

- (UIColor *)defaultHeaderTint {
    return [self.radio isAudiobook]
        ? [SCTheme colorWithHex:0x1E3264 alpha:1.0]
        : [SCTheme colorWithHex:0x006450 alpha:1.0];
}

- (void)updateHeaderUI {
    self.headerTitleLabel.text = self.radio.name ?: @"";
    self.navTitleLabel.text = self.radio.name.length > 0 ? self.radio.name : ([self.radio isAudiobook] ? @"有声书" : @"播客");

    NSString *categoryLabel = self.radio.category.length > 0
        ? self.radio.category
        : ([self.radio isAudiobook] ? @"有声书" : @"播客");
    NSInteger displayCount = self.totalCount > 0 ? self.totalCount : self.radio.programCount;
    NSString *countStr = displayCount > 0
        ? [NSString stringWithFormat:@"%ld 期", (long)displayCount]
        : [NSString stringWithFormat:@"%ld 期", (long)self.episodes.count];
    NSString *meta = [NSString stringWithFormat:@"%@ · %@ · %@",
                      self.radio.creatorName.length > 0 ? self.radio.creatorName : @"播客主播",
                      categoryLabel,
                      countStr];
    self.headerMetaLabel.text = self.radio.desc.length > 0
        ? [NSString stringWithFormat:@"%@\n%@", self.radio.desc, meta]
        : meta;

    NSURL *url = [SCURLHelper imageURLWithString:self.radio.coverURL size:480];
    UIColor *fallback = [self defaultHeaderTint];
    __weak typeof(self) weakSelf = self;
    [self.headerCoverView sd_setImageWithURL:url
                            placeholderImage:[UIImage systemImageNamed:@"mic.circle.fill"]
                                   completed:^(UIImage * _Nullable image, NSError * _Nullable error, SDImageCacheType cacheType, NSURL * _Nullable imageURL) {
        UIColor *dominant = [SCTheme dominantDarkTintFromImage:image fallback:fallback];
        weakSelf.headerGradient.colors = @[(id)dominant.CGColor, (id)[SCTheme backgroundColor].CGColor];
    }];
    self.headerCoverView.tintColor = [SCTheme textMutedColor];

    BOOL fav = [[SCLibraryManager sharedManager] isRadioFavorited:self.radio.radioId];
    [self.favButton setImage:[UIImage systemImageNamed:(fav ? @"checkmark.circle.fill" : @"plus.circle")] forState:UIControlStateNormal];
    self.favButton.tintColor = fav ? [SCTheme brandGreenColor] : [SCTheme textSecondaryColor];
}

#pragma mark - 通知与数据加载

- (void)bindNotifications {
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadVisibleState) name:SCPlayerTrackDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(handleLibraryUpdate) name:SCLibraryDidChangeNotification object:nil];
}

- (void)reloadVisibleState {
    [self.tableView reloadData];
}

- (void)handleLibraryUpdate {
    [self updateHeaderUI];
}

- (void)loadInitialData {
    self.emptyLabel.hidden = YES;
    self.retryButton.hidden = YES;
    if (self.episodes.count == 0) {
        [self.loadingView startAnimating];
    }
    self.isLoadingPage = YES;

    __weak typeof(self) weakSelf = self;
    [SCMusicService fetchRadioDetailWithId:self.radio.radioId
                                     limit:kSCRadioPageLimit
                                    offset:0
                                completion:^(SCRadioModel * _Nullable radio,
                                             NSArray<SCSongModel *> * _Nullable episodes,
                                             BOOL hasMore,
                                             NSInteger totalCount,
                                             NSError * _Nullable error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        strongSelf.isLoadingPage = NO;
        [strongSelf.loadingView stopAnimating];

        if (radio) {
            // 保留列表页带入的分类兜底信息，详情字段非空时覆盖
            if (radio.category.length == 0 && strongSelf.radio.category.length > 0) {
                radio.category = strongSelf.radio.category;
            }
            if (radio.categoryId == 0 && strongSelf.radio.categoryId > 0) {
                radio.categoryId = strongSelf.radio.categoryId;
            }
            strongSelf.radio = radio;
        }

        if (error && episodes.count == 0) {
            strongSelf.emptyLabel.text = error.localizedDescription ?: @"无法加载节目列表，请稍后重试";
            strongSelf.emptyLabel.hidden = NO;
            strongSelf.retryButton.hidden = NO;
            [strongSelf updateHeaderUI];
            [strongSelf.tableView reloadData];
            return;
        }

        [strongSelf.episodes removeAllObjects];
        if (episodes.count > 0) {
            [strongSelf.episodes addObjectsFromArray:episodes];
        }
        strongSelf.hasMore = hasMore;
        strongSelf.totalCount = totalCount > 0 ? totalCount : (strongSelf.radio.programCount > 0 ? strongSelf.radio.programCount : (NSInteger)strongSelf.episodes.count);
        if (strongSelf.episodes.count == 0) {
            strongSelf.emptyLabel.text = @"该节目暂无可播放分集";
            strongSelf.emptyLabel.hidden = NO;
            strongSelf.retryButton.hidden = YES;
        }
        [strongSelf updateHeaderUI];
        [strongSelf.tableView reloadData];
    }];
}

- (void)loadMoreEpisodes {
    if (self.isLoadingPage || !self.hasMore) return;
    self.isLoadingPage = YES;
    [self.tableView reloadData];

    __weak typeof(self) weakSelf = self;
    [SCMusicService fetchRadioProgramsWithId:self.radio.radioId
                                       limit:kSCRadioPageLimit
                                      offset:(NSInteger)self.episodes.count
                                  completion:^(NSArray<SCSongModel *> * _Nullable list,
                                               BOOL more,
                                               NSInteger count,
                                               NSError * _Nullable error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        strongSelf.isLoadingPage = NO;
        if (error) {
            [SCToast showMessage:error.localizedDescription ?: @"加载更多节目失败"];
            [strongSelf.tableView reloadData];
            return;
        }
        for (SCSongModel *ep in list) {
            if (ep.coverURL.length == 0 && strongSelf.radio.coverURL.length > 0) {
                ep.coverURL = strongSelf.radio.coverURL;
            }
            if (ep.albumName.length == 0 && strongSelf.radio.name.length > 0) {
                ep.albumName = strongSelf.radio.name;
            }
        }
        if (list.count > 0) {
            [strongSelf.episodes addObjectsFromArray:list];
        }
        strongSelf.hasMore = more && list.count > 0;
        if (count > 0) {
            strongSelf.totalCount = count;
        }
        [strongSelf updateHeaderUI];
        [strongSelf.tableView reloadData];
    }];
}

#pragma mark - 交互事件

- (void)handleBack {
    [self.navigationController popViewControllerAnimated:YES];
}

- (void)handlePlayAll {
    if (self.episodes.count == 0) {
        [SCToast showMessage:@"暂无可播放的节目"];
        return;
    }
    [[SCMusicPlayerManager sharedManager] playSongs:[self.episodes copy] startIndex:0];
}

- (void)handleToggleFavorite {
    __weak typeof(self) weakSelf = self;
    [[SCLibraryManager sharedManager] toggleFavoriteRadio:self.radio completion:^(BOOL isFavorited) {
        NSString *msg = isFavorited
            ? ([weakSelf.radio isAudiobook] ? @"已将有声书加入音乐库" : @"已订阅播客至音乐库")
            : @"已取消订阅";
        [SCToast showMessage:msg];
        [weakSelf updateHeaderUI];
    }];
}

#pragma mark - UITableViewDataSource & UITableViewDelegate

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.episodes.count + (self.hasMore ? 1 : 0);
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.row >= (NSInteger)self.episodes.count) {
        UITableViewCell *moreCell = [tableView dequeueReusableCellWithIdentifier:@"LoadMoreCell"];
        if (!moreCell) {
            moreCell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"LoadMoreCell"];
            moreCell.backgroundColor = [UIColor clearColor];
            moreCell.selectionStyle = UITableViewCellSelectionStyleNone;
            moreCell.textLabel.font = [SCTheme subheadlineBoldFont];
            moreCell.textLabel.textAlignment = NSTextAlignmentCenter;
        }
        moreCell.textLabel.text = self.isLoadingPage ? @"正在加载更多节目..." : @"点击加载更多节目";
        moreCell.textLabel.textColor = [SCTheme brandGreenColor];
        return moreCell;
    }

    SCSongTableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"SongCell" forIndexPath:indexPath];
    SCSongModel *ep = self.episodes[indexPath.row];
    BOOL playing = [[SCMusicPlayerManager sharedManager].currentSong.songId isEqualToString:ep.songId];
    BOOL offline = ([[SCDownloadManager sharedManager] localAudioURLForSongId:ep.songId] != nil);
    [cell configureWithSong:ep index:(indexPath.row + 1) isCurrentPlaying:playing isOffline:offline];
    __weak typeof(self) weakSelf = self;
    cell.onMoreTap = ^{
        [SCSongActionHelper presentActionsForSong:ep fromViewController:weakSelf removablePlaylistId:nil onUpdated:nil];
    };
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.row >= (NSInteger)self.episodes.count) {
        [self loadMoreEpisodes];
        return;
    }
    [[SCMusicPlayerManager sharedManager] playSongs:[self.episodes copy] startIndex:indexPath.row];
}

@end
