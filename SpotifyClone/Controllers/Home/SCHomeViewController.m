//
//  SCHomeViewController.m
//  SpotifyClone
//
//  严格参考 Spotify_product 视觉体系与交互的真实数据首页：
//  - 顶部头像 + 联动胶囊栏（全部 / [音乐 → 弹簧展开 关注中] / 播客 / 有声书）
//  - 「全部 / 音乐」6 大真实在线分区：快捷网格 → 今日推荐 → 推荐电台（三连头像彩卡）→ 收录专辑（带标签）→ 你最爱的艺人 → 为你精选歌单
//  - 「关注中」单列最新发布彩色大卡片：优先拉取 WCDB 已关注艺人的热门单曲，未关注时回退最新推荐新歌
//

#import "SCHomeViewController.h"
#import "../Detail/SCPlaylistDetailViewController.h"
#import "../Detail/SCAlbumDetailViewController.h"
#import "../Detail/SCArtistDetailViewController.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCURLHelper.h"
#import "../../Utils/SCToast.h"
#import "../../Services/SCMusicService.h"
#import "../../Managers/SCUserManager.h"
#import "../../Managers/SCLibraryManager.h"
#import "../../Managers/SCMusicPlayerManager.h"
#import "../../Views/Common/SCMediaCardCell.h"
#import "../../Views/Common/SCSongTableViewCell.h"
#import "../../Views/Home/SCHomeCells.h"
#import <Masonry/Masonry.h>

static NSString *const SCHomeGlobalFooterKind = @"SCHomeGlobalFooter";

@interface SCHomeLoadMoreFooterView : UICollectionReusableView
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, strong) UILabel *statusLabel;
- (void)configureLoading:(BOOL)loading hasMore:(BOOL)hasMore visible:(BOOL)visible;
@end

@implementation SCHomeLoadMoreFooterView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        _spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
        _spinner.color = [SCTheme brandGreenColor];
        _spinner.hidesWhenStopped = YES;

        _statusLabel = [[UILabel alloc] init];
        _statusLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightMedium];
        _statusLabel.textColor = [SCTheme textSecondaryColor];

        UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[_spinner, _statusLabel]];
        stack.axis = UILayoutConstraintAxisHorizontal;
        stack.alignment = UIStackViewAlignmentCenter;
        stack.spacing = 8.0;
        [self addSubview:stack];
        [stack mas_makeConstraints:^(MASConstraintMaker *make) {
            make.center.equalTo(self);
            make.left.greaterThanOrEqualTo(self).offset(16.0);
            make.right.lessThanOrEqualTo(self).offset(-16.0);
        }];
    }
    return self;
}

- (void)configureLoading:(BOOL)loading hasMore:(BOOL)hasMore visible:(BOOL)visible {
    self.hidden = !visible;
    if (!visible) {
        [self.spinner stopAnimating];
        return;
    }
    if (loading) {
        [self.spinner startAnimating];
        self.statusLabel.text = @"正在为你发现更多音乐...";
    } else if (hasMore) {
        [self.spinner stopAnimating];
        self.statusLabel.text = @"继续下滑，探索更多精选歌单";
    } else {
        [self.spinner stopAnimating];
        self.statusLabel.text = @"— 已为你呈现全部精选内容 —";
    }
}

@end

typedef NS_ENUM(NSInteger, SCHomeSectionType) {
    SCHomeSectionTypeShortcutGrid = 0,
    SCHomeSectionTypeTodayPicks,
    SCHomeSectionTypeRadioPicks,
    SCHomeSectionTypeFavoriteAlbums,
    SCHomeSectionTypeFavoriteArtists,
    SCHomeSectionTypeCuratedPlaylists,
    SCHomeSectionTypeFollowingReleases
};

@interface SCHomeViewController () <UICollectionViewDataSource, UICollectionViewDelegate>

@property (nonatomic, strong) UIView *topHeaderView;
@property (nonatomic, strong) UIButton *avatarButton;
@property (nonatomic, strong) UIScrollView *chipScrollView;
@property (nonatomic, strong) UIStackView *chipStackView;

@property (nonatomic, strong) UIButton *allChipButton;
@property (nonatomic, strong) UIView *musicGroupContainer;
@property (nonatomic, strong) UIButton *musicChipButton;
@property (nonatomic, strong) UIButton *followingChipButton;
@property (nonatomic, strong) UIButton *podcastChipButton;
@property (nonatomic, strong) UIButton *audiobookChipButton;

@property (nonatomic, assign) NSInteger selectedFilterIndex; // 0:全部 1:音乐 2:关注中

@property (nonatomic, strong) UICollectionView *collectionView;
@property (nonatomic, strong) UIRefreshControl *refreshControl;
@property (nonatomic, strong) UIActivityIndicatorView *loadingView;
@property (nonatomic, strong) UIView *stateOverlayView;
@property (nonatomic, strong) UILabel *stateTitleLabel;
@property (nonatomic, strong) UIButton *retryButton;

@property (nonatomic, strong, nullable) SCHomeFeedPayload *feed;
@property (nonatomic, copy) NSArray<NSNumber *> *activeSections;
@property (nonatomic, strong) NSMutableDictionary<NSNumber *, NSArray<SCHomeMoreSection *> *> *extraSectionsByFilter;
@property (nonatomic, strong) NSMutableDictionary<NSNumber *, NSNumber *> *nextPageByFilter;
@property (nonatomic, strong) NSMutableDictionary<NSNumber *, NSNumber *> *hasMoreByFilter;
@property (nonatomic, strong) NSMutableSet<NSNumber *> *loadingMoreFilters;
@property (nonatomic, copy) NSArray<SCHomeMoreSection *> *visibleExtraSections;
@property (nonatomic, assign) NSUInteger feedRequestToken;
@property (nonatomic, assign) CFAbsoluteTime lastLoadMoreErrorTime;
@property (nonatomic, weak, nullable) SCHomeLoadMoreFooterView *footerView;

// 「关注中」优先展示 WCDB 已关注艺人的热门单曲，无关注时回退最新推荐新歌
@property (nonatomic, copy) NSArray<SCFavoriteRecord *> *followedArtists;
@property (nonatomic, copy) NSArray<SCSongModel *> *followedArtistSongs;
@property (nonatomic, copy) NSArray<UIColor *> *radioPalette;
@property (nonatomic, copy) NSArray<UIColor *> *releaseCardPalette;

@end

@implementation SCHomeViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme backgroundColor];
    self.selectedFilterIndex = 0;
    self.activeSections = @[];
    self.extraSectionsByFilter = [NSMutableDictionary dictionary];
    self.nextPageByFilter = [NSMutableDictionary dictionary];
    self.hasMoreByFilter = [NSMutableDictionary dictionary];
    self.loadingMoreFilters = [NSMutableSet set];
    self.visibleExtraSections = @[];
    self.followedArtists = @[];
    self.followedArtistSongs = @[];

    self.radioPalette = @[
        [SCTheme colorWithHex:0xFFA276 alpha:1.0], // 暖橘
        [SCTheme colorWithHex:0xFF9EBC alpha:1.0], // 粉红
        [SCTheme colorWithHex:0x94E2AE alpha:1.0], // 薄荷绿
        [SCTheme colorWithHex:0xFACE72 alpha:1.0], // 暖黄
        [SCTheme colorWithHex:0xB2A8F6 alpha:1.0], // 浅紫
        [SCTheme colorWithHex:0x86D4EE alpha:1.0]  // 天蓝
    ];
    self.releaseCardPalette = @[
        [SCTheme colorWithHex:0x2A384A alpha:1.0],
        [SCTheme colorWithHex:0x442A34 alpha:1.0],
        [SCTheme colorWithHex:0x22463A alpha:1.0],
        [SCTheme colorWithHex:0x4A3624 alpha:1.0]
    ];

    [self setupTopHeaderBar];
    [self setupCollectionView];
    [self setupStateOverlay];
    [self bindNotifications];
    [self refreshAvatar];
    [self fetchHomeData];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

#pragma mark - 顶部联动胶囊栏（1:1 复刻 Spotify_product 音乐 → 弹出关注中）

- (void)setupTopHeaderBar {
    self.topHeaderView = [[UIView alloc] init];
    self.topHeaderView.backgroundColor = [SCTheme backgroundColor];
    [self.view addSubview:self.topHeaderView];

    self.avatarButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.avatarButton.layer.cornerRadius = SCHeaderAvatarSize * 0.5;
    self.avatarButton.clipsToBounds = YES;
    self.avatarButton.titleLabel.font = [SCTheme bodyBoldFont];
    [self.avatarButton setTitleColor:[SCTheme pureBlackColor] forState:UIControlStateNormal];
    [self.avatarButton addTarget:self action:@selector(handleAvatarTap) forControlEvents:UIControlEventTouchUpInside];
    [self.topHeaderView addSubview:self.avatarButton];

    self.chipScrollView = [[UIScrollView alloc] init];
    self.chipScrollView.showsHorizontalScrollIndicator = NO;
    self.chipScrollView.alwaysBounceHorizontal = YES;
    [self.topHeaderView addSubview:self.chipScrollView];

    self.chipStackView = [[UIStackView alloc] init];
    self.chipStackView.axis = UILayoutConstraintAxisHorizontal;
    self.chipStackView.spacing = 8.0;
    self.chipStackView.alignment = UIStackViewAlignmentCenter;
    [self.chipScrollView addSubview:self.chipStackView];

    self.allChipButton       = [self buildChipButtonWithTitle:@"全部" tag:0];
    self.musicChipButton     = [self buildChipButtonWithTitle:@"音乐" tag:1];
    self.followingChipButton = [self buildChipButtonWithTitle:@"关注中" tag:2];
    self.podcastChipButton   = [self buildChipButtonWithTitle:@"播客" tag:3];
    self.audiobookChipButton = [self buildChipButtonWithTitle:@"有声书" tag:4];

    self.musicGroupContainer = [[UIView alloc] init];
    self.musicGroupContainer.backgroundColor = [SCTheme cardColor];
    self.musicGroupContainer.layer.cornerRadius = SCChipHeight * 0.5;
    self.musicGroupContainer.clipsToBounds = YES;

    UIStackView *musicInnerStack = [[UIStackView alloc] initWithArrangedSubviews:@[self.musicChipButton, self.followingChipButton]];
    musicInnerStack.axis = UILayoutConstraintAxisHorizontal;
    musicInnerStack.spacing = 0.0;
    musicInnerStack.alignment = UIStackViewAlignmentCenter;
    [self.musicGroupContainer addSubview:musicInnerStack];
    [musicInnerStack mas_makeConstraints:^(MASConstraintMaker *make) {
        make.edges.equalTo(self.musicGroupContainer);
    }];

    [self.chipStackView addArrangedSubview:self.allChipButton];
    [self.chipStackView addArrangedSubview:self.musicGroupContainer];
    [self.chipStackView addArrangedSubview:self.podcastChipButton];
    [self.chipStackView addArrangedSubview:self.audiobookChipButton];

    [self.topHeaderView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.view.mas_safeAreaLayoutGuideTop);
        make.left.right.equalTo(self.view);
        make.height.mas_equalTo(52.0);
    }];
    [self.avatarButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(self.topHeaderView).offset(SCMarginHorizontal);
        make.centerY.equalTo(self.topHeaderView);
        make.size.mas_equalTo(CGSizeMake(SCHeaderAvatarSize, SCHeaderAvatarSize));
    }];
    [self.chipScrollView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(self.avatarButton.mas_right).offset(10.0);
        make.right.top.bottom.equalTo(self.topHeaderView);
    }];
    [self.chipStackView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(self.chipScrollView);
        make.right.equalTo(self.chipScrollView).offset(-SCMarginHorizontal);
        make.top.bottom.equalTo(self.chipScrollView);
        make.height.equalTo(self.chipScrollView);
    }];

    [self updateChipStylesAnimated:NO];
}

- (UIButton *)buildChipButtonWithTitle:(NSString *)title tag:(NSInteger)tag {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    btn.tag = tag;
    [btn setTitle:title forState:UIControlStateNormal];
    btn.titleLabel.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightMedium];
    btn.layer.cornerRadius = SCChipHeight * 0.5;
    btn.contentEdgeInsets = UIEdgeInsetsMake(0, 16.0, 0, 16.0);
    [btn addTarget:self action:@selector(handleChipTapped:) forControlEvents:UIControlEventTouchUpInside];
    [btn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.height.mas_equalTo(SCChipHeight);
    }];
    return btn;
}

- (void)updateChipStylesAnimated:(BOOL)animated {
    BOOL isAll       = (self.selectedFilterIndex == 0);
    BOOL isMusic     = (self.selectedFilterIndex == 1);
    BOOL isFollowing = (self.selectedFilterIndex == 2);
    BOOL showFollowing = (isMusic || isFollowing);

    void (^applyChanges)(void) = ^{
        self.allChipButton.backgroundColor = isAll ? [SCTheme brandGreenColor] : [SCTheme cardColor];
        [self.allChipButton setTitleColor:(isAll ? [SCTheme pureBlackColor] : [SCTheme textPrimaryColor]) forState:UIControlStateNormal];

        self.followingChipButton.hidden = !showFollowing;
        self.followingChipButton.alpha = showFollowing ? 1.0 : 0.0;

        UIColor *activeSubGreen = [SCTheme colorWithHex:0x169C44 alpha:1.0];
        self.musicGroupContainer.backgroundColor = isFollowing ? activeSubGreen : [SCTheme cardColor];
        self.musicChipButton.backgroundColor = showFollowing ? [SCTheme brandGreenColor] : [UIColor clearColor];
        [self.musicChipButton setTitleColor:(showFollowing ? [SCTheme pureBlackColor] : [SCTheme textPrimaryColor]) forState:UIControlStateNormal];
        self.followingChipButton.backgroundColor = [UIColor clearColor];
        [self.followingChipButton setTitleColor:(isFollowing ? [SCTheme pureBlackColor] : [SCTheme textPrimaryColor]) forState:UIControlStateNormal];

        self.podcastChipButton.backgroundColor = [SCTheme cardColor];
        [self.podcastChipButton setTitleColor:[SCTheme textPrimaryColor] forState:UIControlStateNormal];
        self.audiobookChipButton.backgroundColor = [SCTheme cardColor];
        [self.audiobookChipButton setTitleColor:[SCTheme textPrimaryColor] forState:UIControlStateNormal];

        [self.topHeaderView layoutIfNeeded];
    };

    if (animated) {
        [UIView animateWithDuration:0.24
                              delay:0
             usingSpringWithDamping:0.9
              initialSpringVelocity:0.4
                            options:UIViewAnimationOptionCurveEaseInOut
                         animations:applyChanges
                         completion:nil];
    } else {
        applyChanges();
    }
}

#pragma mark - UICollectionView + CompositionalLayout

- (void)setupCollectionView {
    UICollectionViewCompositionalLayout *layout = [self buildCompositionalLayout];
    _collectionView = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:layout];
    _collectionView.backgroundColor = [SCTheme backgroundColor];
    _collectionView.dataSource = self;
    _collectionView.delegate = self;
    _collectionView.showsVerticalScrollIndicator = NO;
    _collectionView.contentInset = UIEdgeInsetsMake(6.0, 0, SCMiniPlayerHeight + 34.0, 0);

    [_collectionView registerClass:[SCQuickAccessCell class] forCellWithReuseIdentifier:@"QuickCell"];
    [_collectionView registerClass:[SCHomeTagMediaCardCell class] forCellWithReuseIdentifier:@"TagMediaCell"];
    [_collectionView registerClass:[SCHomeRadioCardCell class] forCellWithReuseIdentifier:@"RadioCell"];
    [_collectionView registerClass:[SCHomeArtistCircleCell class] forCellWithReuseIdentifier:@"ArtistCircleCell"];
    [_collectionView registerClass:[SCHomeReleaseCardCell class] forCellWithReuseIdentifier:@"ReleaseCardCell"];
    [_collectionView registerClass:[SCSectionHeaderView class]
        forSupplementaryViewOfKind:UICollectionElementKindSectionHeader
               withReuseIdentifier:@"Header"];
    [_collectionView registerClass:[SCHomeLoadMoreFooterView class]
        forSupplementaryViewOfKind:SCHomeGlobalFooterKind
               withReuseIdentifier:@"GlobalFooter"];

    _refreshControl = [[UIRefreshControl alloc] init];
    _refreshControl.tintColor = [SCTheme brandGreenColor];
    [_refreshControl addTarget:self action:@selector(fetchHomeData) forControlEvents:UIControlEventValueChanged];
    _collectionView.refreshControl = _refreshControl;

    [self.view addSubview:_collectionView];
    [_collectionView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.topHeaderView.mas_bottom);
        make.left.right.bottom.equalTo(self.view);
    }];

    _loadingView = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleLarge];
    _loadingView.color = [SCTheme brandGreenColor];
    [self.view addSubview:_loadingView];
    [_loadingView mas_makeConstraints:^(MASConstraintMaker *make) { make.center.equalTo(_collectionView); }];
}

- (void)setupStateOverlay {
    _stateOverlayView = [[UIView alloc] init];
    _stateOverlayView.backgroundColor = [SCTheme backgroundColor];
    _stateOverlayView.hidden = YES;
    [self.view addSubview:_stateOverlayView];
    [_stateOverlayView mas_makeConstraints:^(MASConstraintMaker *make) { make.edges.equalTo(_collectionView); }];

    _stateTitleLabel = [[UILabel alloc] init];
    _stateTitleLabel.font = [SCTheme bodyFont];
    _stateTitleLabel.textColor = [SCTheme textSecondaryColor];
    _stateTitleLabel.textAlignment = NSTextAlignmentCenter;
    _stateTitleLabel.numberOfLines = 0;

    _retryButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [_retryButton setTitle:@"重新加载" forState:UIControlStateNormal];
    [_retryButton setTitleColor:[SCTheme pureBlackColor] forState:UIControlStateNormal];
    _retryButton.titleLabel.font = [SCTheme subheadlineBoldFont];
    _retryButton.backgroundColor = [SCTheme textPrimaryColor];
    _retryButton.layer.cornerRadius = 20.0;
    [_retryButton addTarget:self action:@selector(fetchHomeData) forControlEvents:UIControlEventTouchUpInside];

    [_stateOverlayView addSubview:_stateTitleLabel];
    [_stateOverlayView addSubview:_retryButton];

    [_stateTitleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.centerY.equalTo(_stateOverlayView).offset(-28.0);
        make.left.equalTo(_stateOverlayView).offset(32.0);
        make.right.equalTo(_stateOverlayView).offset(-32.0);
    }];
    [_retryButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_stateTitleLabel.mas_bottom).offset(20.0);
        make.centerX.equalTo(_stateOverlayView);
        make.size.mas_equalTo(CGSizeMake(128.0, 40.0));
    }];
}

- (UICollectionViewCompositionalLayout *)buildCompositionalLayout {
    UICollectionViewCompositionalLayoutConfiguration *config = [[UICollectionViewCompositionalLayoutConfiguration alloc] init];
    NSCollectionLayoutSize *footerSize = [NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension fractionalWidthDimension:1.0]
                                                                        heightDimension:[NSCollectionLayoutDimension absoluteDimension:56.0]];
    NSCollectionLayoutBoundarySupplementaryItem *footer = [NSCollectionLayoutBoundarySupplementaryItem boundarySupplementaryItemWithLayoutSize:footerSize
                                                                                                                                  elementKind:SCHomeGlobalFooterKind
                                                                                                                                    alignment:NSRectAlignmentBottom];
    config.boundarySupplementaryItems = @[footer];

    __weak typeof(self) weakSelf = self;
    return [[UICollectionViewCompositionalLayout alloc] initWithSectionProvider:^NSCollectionLayoutSection * _Nullable(NSInteger sectionIndex, id<NSCollectionLayoutEnvironment> env) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || sectionIndex < 0) return nil;
        NSInteger baseCount = (NSInteger)strongSelf.activeSections.count;
        if (sectionIndex < baseCount) {
            SCHomeSectionType type = (SCHomeSectionType)[strongSelf.activeSections[sectionIndex] integerValue];
            switch (type) {
                case SCHomeSectionTypeShortcutGrid:
                    return [strongSelf shortcutGridSectionLayout];
                case SCHomeSectionTypeTodayPicks:
                case SCHomeSectionTypeRadioPicks:
                case SCHomeSectionTypeCuratedPlaylists:
                    return [strongSelf horizontalCardSectionWithWidth:152.0 height:206.0];
                case SCHomeSectionTypeFavoriteAlbums:
                    return [strongSelf horizontalCardSectionWithWidth:152.0 height:222.0];
                case SCHomeSectionTypeFavoriteArtists:
                    return [strongSelf horizontalCardSectionWithWidth:146.0 height:186.0];
                case SCHomeSectionTypeFollowingReleases:
                    return [strongSelf releaseCardListSectionLayout];
            }
        }
        NSInteger extraIndex = sectionIndex - baseCount;
        if (extraIndex >= (NSInteger)strongSelf.visibleExtraSections.count) return nil;
        SCHomeMoreSection *extra = strongSelf.visibleExtraSections[extraIndex];
        switch (extra.style) {
            case SCHomeMoreSectionStylePlaylist:
                return [strongSelf horizontalCardSectionWithWidth:152.0 height:206.0];
            case SCHomeMoreSectionStyleAlbum:
                return [strongSelf horizontalCardSectionWithWidth:152.0 height:222.0];
            case SCHomeMoreSectionStyleArtist:
                return [strongSelf horizontalCardSectionWithWidth:146.0 height:186.0];
        }
    } configuration:config];
}

- (NSCollectionLayoutSection *)shortcutGridSectionLayout {
    NSCollectionLayoutSize *itemSize = [NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension fractionalWidthDimension:0.5]
                                                                      heightDimension:[NSCollectionLayoutDimension absoluteDimension:56.0]];
    NSCollectionLayoutItem *item = [NSCollectionLayoutItem itemWithLayoutSize:itemSize];
    NSCollectionLayoutSize *groupSize = [NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension fractionalWidthDimension:1.0]
                                                                       heightDimension:[NSCollectionLayoutDimension absoluteDimension:56.0]];
    NSCollectionLayoutGroup *group = [NSCollectionLayoutGroup horizontalGroupWithLayoutSize:groupSize subitem:item count:2];
    group.interItemSpacing = [NSCollectionLayoutSpacing fixedSpacing:8.0];

    NSCollectionLayoutSection *section = [NSCollectionLayoutSection sectionWithGroup:group];
    section.interGroupSpacing = 8.0;
    section.contentInsets = NSDirectionalEdgeInsetsMake(6.0, SCMarginHorizontal, 16.0, SCMarginHorizontal);
    return section;
}

- (NSCollectionLayoutSection *)horizontalCardSectionWithWidth:(CGFloat)width height:(CGFloat)height {
    NSCollectionLayoutSize *itemSize = [NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension absoluteDimension:width]
                                                                      heightDimension:[NSCollectionLayoutDimension absoluteDimension:height]];
    NSCollectionLayoutItem *item = [NSCollectionLayoutItem itemWithLayoutSize:itemSize];
    NSCollectionLayoutGroup *group = [NSCollectionLayoutGroup horizontalGroupWithLayoutSize:itemSize subitems:@[item]];
    NSCollectionLayoutSection *section = [NSCollectionLayoutSection sectionWithGroup:group];
    section.orthogonalScrollingBehavior = UICollectionLayoutSectionOrthogonalScrollingBehaviorContinuous;
    section.interGroupSpacing = 12.0;
    section.contentInsets = NSDirectionalEdgeInsetsMake(4.0, SCMarginHorizontal, 18.0, SCMarginHorizontal);
    section.boundarySupplementaryItems = @[[self buildHeaderItemWithHeight:42.0]];
    return section;
}

- (NSCollectionLayoutSection *)releaseCardListSectionLayout {
    NSCollectionLayoutSize *itemSize = [NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension fractionalWidthDimension:1.0]
                                                                      heightDimension:[NSCollectionLayoutDimension absoluteDimension:196.0]];
    NSCollectionLayoutItem *item = [NSCollectionLayoutItem itemWithLayoutSize:itemSize];
    NSCollectionLayoutGroup *group = [NSCollectionLayoutGroup verticalGroupWithLayoutSize:itemSize subitems:@[item]];
    NSCollectionLayoutSection *section = [NSCollectionLayoutSection sectionWithGroup:group];
    section.interGroupSpacing = 14.0;
    section.contentInsets = NSDirectionalEdgeInsetsMake(6.0, SCMarginHorizontal, 24.0, SCMarginHorizontal);
    section.boundarySupplementaryItems = @[[self buildHeaderItemWithHeight:42.0]];
    return section;
}

- (NSCollectionLayoutBoundarySupplementaryItem *)buildHeaderItemWithHeight:(CGFloat)h {
    NSCollectionLayoutSize *headerSize = [NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension fractionalWidthDimension:1.0]
                                                                        heightDimension:[NSCollectionLayoutDimension absoluteDimension:h]];
    return [NSCollectionLayoutBoundarySupplementaryItem boundarySupplementaryItemWithLayoutSize:headerSize
                                                                                    elementKind:UICollectionElementKindSectionHeader
                                                                                      alignment:NSRectAlignmentTop];
}

#pragma mark - 数据拉取与分区构建

- (void)bindNotifications {
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refreshAvatar) name:SCUserDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadVisibleCells) name:SCPlayerTrackDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(handleLibraryDidChange) name:SCLibraryDidChangeNotification object:nil];
}

- (void)refreshAvatar {
    SCUserModel *u = [SCUserManager sharedManager].currentUser;
    [self.avatarButton setTitle:(u ? [u avatarInitial] : @"G") forState:UIControlStateNormal];
    self.avatarButton.backgroundColor = u.isGuest ? [SCTheme colorWithHex:0xB46B48 alpha:1.0] : [SCTheme colorWithHex:0x509BF5 alpha:1.0];
}

- (void)reloadVisibleCells {
    [self.collectionView reloadData];
}

- (void)handleLibraryDidChange {
    [self loadFollowedArtistsAndSongs];
    if (self.selectedFilterIndex == 2) {
        [self.collectionView reloadData];
    }
}

- (void)fetchHomeData {
    if (!self.feed) [self.loadingView startAnimating];
    self.stateOverlayView.hidden = YES;
    self.feedRequestToken += 1;
    NSUInteger token = self.feedRequestToken;

    __weak typeof(self) weakSelf = self;
    [SCMusicService fetchHomeFeedWithCompletion:^(SCHomeFeedPayload * _Nullable payload, NSError * _Nullable error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || strongSelf.feedRequestToken != token) return;
        [strongSelf.loadingView stopAnimating];
        [strongSelf.refreshControl endRefreshing];

        if (error || !payload) {
            strongSelf.stateTitleLabel.text = error.localizedDescription ?: @"无法加载首页推荐，请确认本机网易云 API 已启动";
            strongSelf.retryButton.hidden = NO;
            strongSelf.stateOverlayView.hidden = NO;
            return;
        }
        [strongSelf.extraSectionsByFilter removeAllObjects];
        [strongSelf.nextPageByFilter removeAllObjects];
        [strongSelf.hasMoreByFilter removeAllObjects];
        [strongSelf.loadingMoreFilters removeAllObjects];
        strongSelf.lastLoadMoreErrorTime = 0;
        strongSelf.feed = payload;
        [strongSelf rebuildSections];
    }];
    [self loadFollowedArtistsAndSongs];
}

/// 优先拉取 WCDB 已关注艺人的真实热门单曲（最多并发查 4 位艺人，交替聚合最新单曲）
- (void)loadFollowedArtistsAndSongs {
    __weak typeof(self) weakSelf = self;
    [[SCLibraryManager sharedManager] fetchFavoritesByType:SCFavoriteTargetArtist completion:^(NSArray<SCFavoriteRecord *> *records) {
        weakSelf.followedArtists = records ?: @[];
        if (weakSelf.followedArtists.count == 0) {
            weakSelf.followedArtistSongs = @[];
            if (weakSelf.selectedFilterIndex == 2) [weakSelf rebuildSections];
            return;
        }

        NSInteger limitArtists = MIN((NSInteger)weakSelf.followedArtists.count, 4);
        dispatch_group_t group = dispatch_group_create();
        NSMutableArray<NSArray<SCSongModel *> *> *buckets = [NSMutableArray arrayWithCapacity:limitArtists];
        for (NSInteger i = 0; i < limitArtists; i++) [buckets addObject:@[]];

        for (NSInteger i = 0; i < limitArtists; i++) {
            SCFavoriteRecord *rec = weakSelf.followedArtists[i];
            dispatch_group_enter(group);
            [SCMusicService fetchArtistDetailWithId:rec.targetId completion:^(SCArtistModel * _Nullable artist,
                                                                              NSArray<SCSongModel *> * _Nullable hotSongs,
                                                                              NSArray<SCAlbumModel *> * _Nullable albums,
                                                                              NSString * _Nullable fullDesc,
                                                                              NSError * _Nullable error) {
                if (hotSongs.count > 0) {
                    NSInteger take = MIN((NSInteger)hotSongs.count, 3);
                    buckets[i] = [hotSongs subarrayWithRange:NSMakeRange(0, take)];
                }
                dispatch_group_leave(group);
            }];
        }

        dispatch_group_notify(group, dispatch_get_main_queue(), ^{
            NSMutableArray<SCSongModel *> *merged = [NSMutableArray array];
            NSMutableSet<NSString *> *seen = [NSMutableSet set];
            for (NSInteger round = 0; round < 3; round++) {
                for (NSArray<SCSongModel *> *b in buckets) {
                    if (round < (NSInteger)b.count) {
                        SCSongModel *s = b[round];
                        if (s.songId.length > 0 && ![seen containsObject:s.songId]) {
                            [seen addObject:s.songId];
                            [merged addObject:s];
                        }
                    }
                }
            }
            weakSelf.followedArtistSongs = merged;
            if (weakSelf.selectedFilterIndex == 2) {
                [weakSelf rebuildSections];
            }
        });
    }];
}

- (NSArray<SCSongModel *> *)currentReleaseSongs {
    if (self.followedArtistSongs.count > 0) {
        return self.followedArtistSongs;
    }
    NSArray<SCSongModel *> *fallback = self.feed.listenSongs ?: @[];
    return fallback.count > 8 ? [fallback subarrayWithRange:NSMakeRange(0, 8)] : fallback;
}

- (void)rebuildSections {
    NSMutableArray<NSNumber *> *secs = [NSMutableArray array];
    if (self.selectedFilterIndex == 2) {
        if ([self currentReleaseSongs].count > 0) {
            [secs addObject:@(SCHomeSectionTypeFollowingReleases)];
        }
    } else if (self.feed) {
        if (self.feed.quickPlaylists.count >= 2)       [secs addObject:@(SCHomeSectionTypeShortcutGrid)];
        if (self.feed.listenSongs.count > 0)           [secs addObject:@(SCHomeSectionTypeTodayPicks)];
        if (self.feed.topArtists.count >= 3)           [secs addObject:@(SCHomeSectionTypeRadioPicks)];
        if (self.feed.latestAlbums.count > 0)          [secs addObject:@(SCHomeSectionTypeFavoriteAlbums)];
        if (self.feed.topArtists.count > 0)            [secs addObject:@(SCHomeSectionTypeFavoriteArtists)];
        if (self.feed.recommendedPlaylists.count > 0)  [secs addObject:@(SCHomeSectionTypeCuratedPlaylists)];
    }

    self.activeSections = secs;
    if (self.selectedFilterIndex == 2) {
        self.visibleExtraSections = @[];
    } else {
        self.visibleExtraSections = self.extraSectionsByFilter[@(self.selectedFilterIndex)] ?: @[];
    }
    self.stateOverlayView.hidden = (secs.count > 0 || self.feed != nil);
    [self.collectionView reloadData];
    [self updateFooterState];
}

- (void)loadMoreSections {
    NSInteger filterIndex = self.selectedFilterIndex;
    if (filterIndex == 2 || self.activeSections.count == 0) return;

    NSNumber *key = @(filterIndex);
    BOOL hasMore = self.hasMoreByFilter[key] ? self.hasMoreByFilter[key].boolValue : YES;
    if ([self.loadingMoreFilters containsObject:key] || !hasMore) return;

    NSInteger requestingPage = self.nextPageByFilter[key] ? self.nextPageByFilter[key].integerValue : 1;
    NSUInteger token = self.feedRequestToken;
    [self.loadingMoreFilters addObject:key];
    [self updateFooterState];

    __weak typeof(self) weakSelf = self;
    [SCMusicService fetchHomeMoreSectionsForPage:requestingPage
                                     filterIndex:filterIndex
                                      completion:^(NSArray<SCHomeMoreSection *> * _Nullable newSections, BOOL moreAvailable, NSError * _Nullable error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || strongSelf.feedRequestToken != token) return;
        [strongSelf.loadingMoreFilters removeObject:key];

        if (error) {
            strongSelf.lastLoadMoreErrorTime = CFAbsoluteTimeGetCurrent();
            if (strongSelf.selectedFilterIndex == filterIndex) {
                [strongSelf updateFooterState];
                [SCToast showMessage:error.localizedDescription ?: @"加载更多推荐失败"];
            }
            return;
        }

        strongSelf.lastLoadMoreErrorTime = 0;
        strongSelf.nextPageByFilter[key] = @(requestingPage + 1);
        strongSelf.hasMoreByFilter[key] = @(moreAvailable);

        if (newSections.count > 0) {
            NSMutableArray<SCHomeMoreSection *> *merged = [NSMutableArray arrayWithArray:strongSelf.extraSectionsByFilter[key] ?: @[]];
            [merged addObjectsFromArray:newSections];
            strongSelf.extraSectionsByFilter[key] = [merged copy];

            if (strongSelf.selectedFilterIndex == filterIndex) {
                NSInteger baseCount = (NSInteger)strongSelf.activeSections.count;
                NSInteger oldTotal = baseCount + (NSInteger)strongSelf.visibleExtraSections.count;
                strongSelf.visibleExtraSections = [merged copy];
                NSInteger newTotal = baseCount + (NSInteger)strongSelf.visibleExtraSections.count;

                if (strongSelf.collectionView.numberOfSections == oldTotal &&
                    newTotal == oldTotal + (NSInteger)newSections.count) {
                    NSIndexSet *added = [NSIndexSet indexSetWithIndexesInRange:NSMakeRange(oldTotal, newSections.count)];
                    [UIView performWithoutAnimation:^{
                        [strongSelf.collectionView performBatchUpdates:^{
                            [strongSelf.collectionView insertSections:added];
                        } completion:nil];
                    }];
                } else {
                    [strongSelf.collectionView reloadData];
                }
            }
        }

        if (strongSelf.selectedFilterIndex == filterIndex) {
            [strongSelf updateFooterState];
        }
    }];
}

- (void)updateFooterState {
    if (self.selectedFilterIndex == 2 || self.activeSections.count == 0) {
        [self.footerView configureLoading:NO hasMore:NO visible:NO];
        return;
    }
    NSNumber *key = @(self.selectedFilterIndex);
    BOOL hasMore = self.hasMoreByFilter[key] ? self.hasMoreByFilter[key].boolValue : YES;
    BOOL loading = [self.loadingMoreFilters containsObject:key];
    [self.footerView configureLoading:loading hasMore:hasMore visible:YES];
}

#pragma mark - 顶部交互事件

- (void)handleAvatarTap {
    if (self.onAvatarTap) self.onAvatarTap();
}

- (void)handleChipTapped:(UIButton *)sender {
    if (sender.tag == 3 || sender.tag == 4) {
        NSString *name = (sender.tag == 3) ? @"播客" : @"有声书";
        [self presentFrostedUnsupportedAlertForChannel:name];
        return;
    }

    NSInteger targetIndex = sender.tag;
    if (self.selectedFilterIndex == targetIndex) {
        if (targetIndex == 2) targetIndex = 1;
        else if (targetIndex == 1) targetIndex = 0;
        else return;
    }
    self.selectedFilterIndex = targetIndex;
    [self updateChipStylesAnimated:YES];
    [self rebuildSections];
    [self.collectionView setContentOffset:CGPointMake(0, -self.collectionView.contentInset.top) animated:YES];
}

/// 原生深色毛玻璃警示框（保持当前首页不清空）
- (void)presentFrostedUnsupportedAlertForChannel:(NSString *)channelName {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"「%@」暂未支持", channelName]
                                                                   message:@"当前本地网易云 API 仅提供音乐曲库内容，欢迎继续畅听推荐音乐。"
                                                            preferredStyle:UIAlertControllerStyleAlert];
    alert.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    [alert addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

#pragma mark - UICollectionViewDataSource

- (NSInteger)numberOfSectionsInCollectionView:(UICollectionView *)collectionView {
    return (NSInteger)(self.activeSections.count + self.visibleExtraSections.count);
}

- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section {
    NSInteger baseCount = (NSInteger)self.activeSections.count;
    if (section >= baseCount) {
        SCHomeMoreSection *extra = self.visibleExtraSections[section - baseCount];
        return (NSInteger)extra.items.count;
    }
    SCHomeSectionType type = (SCHomeSectionType)[self.activeSections[section] integerValue];
    switch (type) {
        case SCHomeSectionTypeShortcutGrid:      return MIN((NSInteger)self.feed.quickPlaylists.count, 6);
        case SCHomeSectionTypeTodayPicks:        return (NSInteger)self.feed.listenSongs.count;
        case SCHomeSectionTypeRadioPicks:        return MIN((NSInteger)self.feed.topArtists.count, 6);
        case SCHomeSectionTypeFavoriteAlbums:    return (NSInteger)self.feed.latestAlbums.count;
        case SCHomeSectionTypeFavoriteArtists:   return (NSInteger)self.feed.topArtists.count;
        case SCHomeSectionTypeCuratedPlaylists:  return (NSInteger)self.feed.recommendedPlaylists.count;
        case SCHomeSectionTypeFollowingReleases: return (NSInteger)[self currentReleaseSongs].count;
    }
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath {
    NSInteger baseCount = (NSInteger)self.activeSections.count;
    if (indexPath.section >= baseCount) {
        SCHomeMoreSection *extra = self.visibleExtraSections[indexPath.section - baseCount];
        switch (extra.style) {
            case SCHomeMoreSectionStylePlaylist: {
                SCHomeTagMediaCardCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"TagMediaCell" forIndexPath:indexPath];
                SCPlaylistModel *pl = extra.items[indexPath.item];
                NSString *sub = pl.trackCount > 0
                    ? [NSString stringWithFormat:@"歌单・%ld 首歌曲", (long)pl.trackCount]
                    : [NSString stringWithFormat:@"歌单・播放 %@", [SCURLHelper formatPlayCount:pl.playCount]];
                [cell configureWithTitle:pl.name subtitle:sub tagText:nil imageURL:pl.coverURL];
                return cell;
            }
            case SCHomeMoreSectionStyleAlbum: {
                SCHomeTagMediaCardCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"TagMediaCell" forIndexPath:indexPath];
                SCAlbumModel *al = extra.items[indexPath.item];
                NSString *tag = (al.songCount > 0 && al.songCount <= 5) ? @"EP" : @"专辑";
                [cell configureWithTitle:al.name subtitle:al.artistName tagText:tag imageURL:al.coverURL];
                return cell;
            }
            case SCHomeMoreSectionStyleArtist: {
                SCHomeArtistCircleCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"ArtistCircleCell" forIndexPath:indexPath];
                SCArtistModel *ar = extra.items[indexPath.item];
                [cell configureWithName:ar.name imageURL:ar.avatarURL];
                return cell;
            }
        }
    }
    SCHomeSectionType type = (SCHomeSectionType)[self.activeSections[indexPath.section] integerValue];
    switch (type) {
        case SCHomeSectionTypeShortcutGrid: {
            SCQuickAccessCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"QuickCell" forIndexPath:indexPath];
            SCPlaylistModel *pl = self.feed.quickPlaylists[indexPath.item];
            [cell configureWithTitle:pl.name imageURL:pl.coverURL];
            return cell;
        }
        case SCHomeSectionTypeTodayPicks: {
            SCHomeTagMediaCardCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"TagMediaCell" forIndexPath:indexPath];
            SCSongModel *song = self.feed.listenSongs[indexPath.item];
            [cell configureWithTitle:song.name subtitle:song.artistName tagText:nil imageURL:song.coverURL];
            return cell;
        }
        case SCHomeSectionTypeRadioPicks: {
            SCHomeRadioCardCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"RadioCell" forIndexPath:indexPath];
            NSArray<SCArtistModel *> *artists = self.feed.topArtists;
            NSInteger count = (NSInteger)artists.count;
            SCArtistModel *center = artists[indexPath.item % count];
            SCArtistModel *left = artists[(indexPath.item + 1) % count];
            SCArtistModel *right = artists[(indexPath.item + 2) % count];
            NSString *desc = [NSString stringWithFormat:@"%@、%@、%@ 等相似艺人", center.name, left.name, right.name];
            UIColor *color = self.radioPalette[indexPath.item % self.radioPalette.count];
            [cell configureWithArtistName:center.name
                              description:desc
                           centerImageURL:center.avatarURL
                             leftImageURL:left.avatarURL
                            rightImageURL:right.avatarURL
                                cardColor:color];
            return cell;
        }
        case SCHomeSectionTypeFavoriteAlbums: {
            SCHomeTagMediaCardCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"TagMediaCell" forIndexPath:indexPath];
            SCAlbumModel *al = self.feed.latestAlbums[indexPath.item];
            NSString *tag = (al.songCount > 0 && al.songCount <= 5) ? @"EP" : @"专辑";
            [cell configureWithTitle:al.name subtitle:al.artistName tagText:tag imageURL:al.coverURL];
            return cell;
        }
        case SCHomeSectionTypeFavoriteArtists: {
            SCHomeArtistCircleCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"ArtistCircleCell" forIndexPath:indexPath];
            SCArtistModel *ar = self.feed.topArtists[indexPath.item];
            [cell configureWithName:ar.name imageURL:ar.avatarURL];
            return cell;
        }
        case SCHomeSectionTypeCuratedPlaylists: {
            SCHomeTagMediaCardCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"TagMediaCell" forIndexPath:indexPath];
            SCPlaylistModel *pl = self.feed.recommendedPlaylists[indexPath.item];
            NSString *sub = pl.trackCount > 0
                ? [NSString stringWithFormat:@"歌单・%ld 首歌曲", (long)pl.trackCount]
                : [NSString stringWithFormat:@"歌单・播放 %@", [SCURLHelper formatPlayCount:pl.playCount]];
            [cell configureWithTitle:pl.name subtitle:sub tagText:nil imageURL:pl.coverURL];
            return cell;
        }
        case SCHomeSectionTypeFollowingReleases: {
            SCHomeReleaseCardCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"ReleaseCardCell" forIndexPath:indexPath];
            NSArray<SCSongModel *> *list = [self currentReleaseSongs];
            SCSongModel *song = list[indexPath.item];
            UIColor *fallback = self.releaseCardPalette[indexPath.item % self.releaseCardPalette.count];
            BOOL isLiked = [[SCLibraryManager sharedManager] isSongLiked:song.songId];
            [cell configureWithSong:song fallbackColor:fallback isLiked:isLiked];

            __weak typeof(self) weakSelf = self;
            cell.onPlayTap = ^{
                [[SCMusicPlayerManager sharedManager] playSongs:list startIndex:indexPath.item];
            };
            cell.onLikeTap = ^{
                [[SCLibraryManager sharedManager] toggleLikeSong:song completion:^(BOOL liked) {
                    [SCToast showMessage:(liked ? @"已添加到「我喜欢的歌曲」" : @"已取消喜欢")];
                    [weakSelf.collectionView reloadData];
                }];
            };
            cell.onMoreTap = ^{
                [SCSongActionHelper presentActionsForSong:song fromViewController:weakSelf removablePlaylistId:nil onUpdated:nil];
            };
            return cell;
        }
    }
}

- (UICollectionReusableView *)collectionView:(UICollectionView *)collectionView
           viewForSupplementaryElementOfKind:(NSString *)kind
                                 atIndexPath:(NSIndexPath *)indexPath {
    if ([kind isEqualToString:SCHomeGlobalFooterKind]) {
        SCHomeLoadMoreFooterView *footer = [collectionView dequeueReusableSupplementaryViewOfKind:kind
                                                                              withReuseIdentifier:@"GlobalFooter"
                                                                                     forIndexPath:indexPath];
        self.footerView = footer;
        [self updateFooterState];
        return footer;
    }
    SCSectionHeaderView *header = [collectionView dequeueReusableSupplementaryViewOfKind:kind withReuseIdentifier:@"Header" forIndexPath:indexPath];
    NSInteger baseCount = (NSInteger)self.activeSections.count;
    if (indexPath.section >= baseCount) {
        SCHomeMoreSection *extra = self.visibleExtraSections[indexPath.section - baseCount];
        [header configureWithTitle:extra.title subtitle:nil actionTitle:nil];
        return header;
    }
    SCHomeSectionType type = (SCHomeSectionType)[self.activeSections[indexPath.section] integerValue];
    switch (type) {
        case SCHomeSectionTypeTodayPicks:
            [header configureWithTitle:@"今日推荐" subtitle:nil actionTitle:nil];
            break;
        case SCHomeSectionTypeRadioPicks:
            [header configureWithTitle:@"推荐电台" subtitle:nil actionTitle:nil];
            break;
        case SCHomeSectionTypeFavoriteAlbums:
            [header configureWithTitle:@"收录你喜爱歌曲的专辑" subtitle:nil actionTitle:nil];
            break;
        case SCHomeSectionTypeFavoriteArtists:
            [header configureWithTitle:@"你最爱的艺人" subtitle:nil actionTitle:nil];
            break;
        case SCHomeSectionTypeCuratedPlaylists:
            [header configureWithTitle:@"为你精选歌单" subtitle:nil actionTitle:nil];
            break;
        case SCHomeSectionTypeFollowingReleases: {
            NSString *title = self.followedArtistSongs.count > 0 ? @"关注艺人的最新发布" : @"最新发行推荐";
            [header configureWithTitle:title subtitle:nil actionTitle:nil];
            break;
        }
        default:
            [header configureWithTitle:@"" subtitle:nil actionTitle:nil];
            break;
    }
    return header;
}

#pragma mark - UIScrollViewDelegate & UICollectionViewDelegate

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    if (self.selectedFilterIndex == 2 || self.activeSections.count == 0) {
        return;
    }
    NSNumber *key = @(self.selectedFilterIndex);
    BOOL hasMore = self.hasMoreByFilter[key] ? self.hasMoreByFilter[key].boolValue : YES;
    if ([self.loadingMoreFilters containsObject:key] || !hasMore) {
        return;
    }
    if (self.lastLoadMoreErrorTime > 0 && (CFAbsoluteTimeGetCurrent() - self.lastLoadMoreErrorTime) < 3.0) {
        return;
    }
    CGFloat visibleHeight = CGRectGetHeight(scrollView.bounds);
    CGFloat contentHeight = scrollView.contentSize.height;
    if (visibleHeight <= 0 || contentHeight <= visibleHeight) {
        return;
    }
    if (scrollView.contentOffset.y + visibleHeight >= contentHeight - 280.0) {
        [self loadMoreSections];
    }
}

- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
    NSInteger baseCount = (NSInteger)self.activeSections.count;
    if (indexPath.section >= baseCount) {
        SCHomeMoreSection *extra = self.visibleExtraSections[indexPath.section - baseCount];
        switch (extra.style) {
            case SCHomeMoreSectionStylePlaylist: {
                SCPlaylistModel *pl = extra.items[indexPath.item];
                [self.navigationController pushViewController:[[SCPlaylistDetailViewController alloc] initWithPlaylist:pl] animated:YES];
                break;
            }
            case SCHomeMoreSectionStyleAlbum: {
                SCAlbumModel *al = extra.items[indexPath.item];
                [self.navigationController pushViewController:[[SCAlbumDetailViewController alloc] initWithAlbum:al] animated:YES];
                break;
            }
            case SCHomeMoreSectionStyleArtist: {
                SCArtistModel *ar = extra.items[indexPath.item];
                [self.navigationController pushViewController:[[SCArtistDetailViewController alloc] initWithArtist:ar] animated:YES];
                break;
            }
        }
        return;
    }
    SCHomeSectionType type = (SCHomeSectionType)[self.activeSections[indexPath.section] integerValue];
    switch (type) {
        case SCHomeSectionTypeShortcutGrid: {
            SCPlaylistModel *pl = self.feed.quickPlaylists[indexPath.item];
            [self.navigationController pushViewController:[[SCPlaylistDetailViewController alloc] initWithPlaylist:pl] animated:YES];
            break;
        }
        case SCHomeSectionTypeTodayPicks: {
            [[SCMusicPlayerManager sharedManager] playSongs:self.feed.listenSongs startIndex:indexPath.item];
            break;
        }
        case SCHomeSectionTypeRadioPicks: {
            SCArtistModel *ar = self.feed.topArtists[indexPath.item % self.feed.topArtists.count];
            [self.navigationController pushViewController:[[SCArtistDetailViewController alloc] initWithArtist:ar] animated:YES];
            break;
        }
        case SCHomeSectionTypeFavoriteAlbums: {
            SCAlbumModel *al = self.feed.latestAlbums[indexPath.item];
            [self.navigationController pushViewController:[[SCAlbumDetailViewController alloc] initWithAlbum:al] animated:YES];
            break;
        }
        case SCHomeSectionTypeFavoriteArtists: {
            SCArtistModel *ar = self.feed.topArtists[indexPath.item];
            [self.navigationController pushViewController:[[SCArtistDetailViewController alloc] initWithArtist:ar] animated:YES];
            break;
        }
        case SCHomeSectionTypeCuratedPlaylists: {
            SCPlaylistModel *pl = self.feed.recommendedPlaylists[indexPath.item];
            [self.navigationController pushViewController:[[SCPlaylistDetailViewController alloc] initWithPlaylist:pl] animated:YES];
            break;
        }
        case SCHomeSectionTypeFollowingReleases: {
            NSArray<SCSongModel *> *list = [self currentReleaseSongs];
            [[SCMusicPlayerManager sharedManager] playSongs:list startIndex:indexPath.item];
            break;
        }
    }
}

@end
