//
//  SCHomeViewController.m
//  SpotifyClone
//

#import "SCHomeViewController.h"
#import "../Detail/SCPlaylistDetailViewController.h"
#import "../Detail/SCAlbumDetailViewController.h"
#import "../Detail/SCArtistDetailViewController.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCURLHelper.h"
#import "../../Services/SCMusicService.h"
#import "../../Managers/SCUserManager.h"
#import "../../Managers/SCLibraryManager.h"
#import "../../Managers/SCMusicPlayerManager.h"
#import "../../Views/Common/SCMediaCardCell.h"
#import "../../Views/Common/SCSongTableViewCell.h"
#import <Masonry/Masonry.h>

typedef NS_ENUM(NSInteger, SCHomeSection) {
    SCHomeSectionQuickAccess = 0,
    SCHomeSectionStartListening,
    SCHomeSectionRecommended,
    SCHomeSectionTopArtists,
    SCHomeSectionNewAlbums,
    SCHomeSectionTopLists,
    SCHomeSectionCount
};

@interface SCHomeViewController () <UICollectionViewDataSource, UICollectionViewDelegate>

@property (nonatomic, strong) UIButton *avatarButton;
@property (nonatomic, strong) NSArray<UIButton *> *chipButtons;
@property (nonatomic, assign) NSInteger selectedChipIndex; // 0:全部 1:音乐 2:关注中 3:播客 4:有声书

@property (nonatomic, strong) UICollectionView *collectionView;
@property (nonatomic, strong) UIRefreshControl *refreshControl;
@property (nonatomic, strong) UIActivityIndicatorView *loadingView;
@property (nonatomic, strong) UIView *stateOverlayView;
@property (nonatomic, strong) UILabel *stateTitleLabel;
@property (nonatomic, strong) UIButton *retryButton;

@property (nonatomic, strong, nullable) SCHomeFeedPayload *feed;
@property (nonatomic, copy) NSArray<SCFavoriteRecord *> *followedArtists;

@end

@implementation SCHomeViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme backgroundColor];
    self.followedArtists = @[];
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

#pragma mark - UI Setup

- (void)setupTopHeaderBar {
    UIView *headerBar = [[UIView alloc] init];
    headerBar.backgroundColor = [SCTheme backgroundColor];
    [self.view addSubview:headerBar];
    [headerBar mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.view.mas_safeAreaLayoutGuideTop);
        make.left.right.equalTo(self.view);
        make.height.mas_equalTo(52.0);
    }];

    _avatarButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _avatarButton.layer.cornerRadius = SCHeaderAvatarSize * 0.5;
    _avatarButton.clipsToBounds = YES;
    _avatarButton.titleLabel.font = [SCTheme bodyBoldFont];
    [_avatarButton setTitleColor:[SCTheme pureBlackColor] forState:UIControlStateNormal];
    [_avatarButton addTarget:self action:@selector(handleAvatarTap) forControlEvents:UIControlEventTouchUpInside];
    [headerBar addSubview:_avatarButton];

    [_avatarButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(headerBar).offset(SCMarginHorizontal);
        make.centerY.equalTo(headerBar);
        make.size.mas_equalTo(CGSizeMake(SCHeaderAvatarSize, SCHeaderAvatarSize));
    }];

    UIScrollView *chipScroll = [[UIScrollView alloc] init];
    chipScroll.showsHorizontalScrollIndicator = NO;
    [headerBar addSubview:chipScroll];
    [chipScroll mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(_avatarButton.mas_right).offset(10.0);
        make.right.top.bottom.equalTo(headerBar);
    }];

    NSArray<NSString *> *titles = @[@"全部", @"音乐", @"关注中", @"播客", @"有声书"];
    NSMutableArray<UIButton *> *buttons = [NSMutableArray arrayWithCapacity:titles.count];
    UIStackView *chipStack = [[UIStackView alloc] init];
    chipStack.axis = UILayoutConstraintAxisHorizontal;
    chipStack.spacing = 8.0;
    chipStack.alignment = UIStackViewAlignmentCenter;
    [chipScroll addSubview:chipStack];

    for (NSInteger i = 0; i < (NSInteger)titles.count; i++) {
        UIButton *chip = [UIButton buttonWithType:UIButtonTypeSystem];
        chip.tag = i;
        [chip setTitle:titles[i] forState:UIControlStateNormal];
        chip.titleLabel.font = [SCTheme subheadlineBoldFont];
        chip.layer.cornerRadius = SCChipHeight * 0.5;
        chip.contentEdgeInsets = UIEdgeInsetsMake(0, 16.0, 0, 16.0);
        [chip addTarget:self action:@selector(handleChipTapped:) forControlEvents:UIControlEventTouchUpInside];
        [chip mas_makeConstraints:^(MASConstraintMaker *make) { make.height.mas_equalTo(SCChipHeight); }];
        [chipStack addArrangedSubview:chip];
        [buttons addObject:chip];
    }
    self.chipButtons = buttons;

    [chipStack mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(chipScroll);
        make.right.equalTo(chipScroll).offset(-SCMarginHorizontal);
        make.centerY.equalTo(chipScroll);
        make.height.equalTo(chipScroll);
    }];

    [self updateChipStyles];
}

- (void)setupCollectionView {
    UICollectionViewCompositionalLayout *layout = [self buildCompositionalLayout];
    _collectionView = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:layout];
    _collectionView.backgroundColor = [SCTheme backgroundColor];
    _collectionView.dataSource = self;
    _collectionView.delegate = self;
    _collectionView.showsVerticalScrollIndicator = NO;
    _collectionView.contentInset = UIEdgeInsetsMake(8.0, 0, SCMiniPlayerHeight + 28.0, 0);

    [_collectionView registerClass:[SCQuickAccessCell class] forCellWithReuseIdentifier:@"QuickCell"];
    [_collectionView registerClass:[SCHomeSongRowCell class] forCellWithReuseIdentifier:@"SongRowCell"];
    [_collectionView registerClass:[SCMediaCardCell class] forCellWithReuseIdentifier:@"CardCell"];
    [_collectionView registerClass:[SCSectionHeaderView class]
        forSupplementaryViewOfKind:UICollectionElementKindSectionHeader
               withReuseIdentifier:@"Header"];

    _refreshControl = [[UIRefreshControl alloc] init];
    _refreshControl.tintColor = [SCTheme brandGreenColor];
    [_refreshControl addTarget:self action:@selector(fetchHomeData) forControlEvents:UIControlEventValueChanged];
    _collectionView.refreshControl = _refreshControl;

    [self.view addSubview:_collectionView];
    [_collectionView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.view.mas_safeAreaLayoutGuideTop).offset(52.0);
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
    __weak typeof(self) weakSelf = self;
    return [[UICollectionViewCompositionalLayout alloc] initWithSectionProvider:^NSCollectionLayoutSection * _Nullable(NSInteger sectionIndex, id<NSCollectionLayoutEnvironment> env) {
        // 关注中模式仅展示圆形艺人卡网格
        if (weakSelf.selectedChipIndex == 2) {
            return [weakSelf buildHorizontalCardSectionWithWidth:140.0 height:190.0 hasHeader:YES];
        }
        switch ((SCHomeSection)sectionIndex) {
            case SCHomeSectionQuickAccess: {
                NSCollectionLayoutSize *itemSize = [NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension fractionalWidthDimension:0.5]
                                                                                  heightDimension:[NSCollectionLayoutDimension absoluteDimension:56.0]];
                NSCollectionLayoutItem *item = [NSCollectionLayoutItem itemWithLayoutSize:itemSize];
                NSCollectionLayoutSize *groupSize = [NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension fractionalWidthDimension:1.0]
                                                                                   heightDimension:[NSCollectionLayoutDimension absoluteDimension:56.0]];
                NSCollectionLayoutGroup *group = [NSCollectionLayoutGroup horizontalGroupWithLayoutSize:groupSize subitem:item count:2];
                group.interItemSpacing = [NSCollectionLayoutSpacing fixedSpacing:8.0];

                NSCollectionLayoutSection *sec = [NSCollectionLayoutSection sectionWithGroup:group];
                sec.interGroupSpacing = 8.0;
                sec.contentInsets = NSDirectionalEdgeInsetsMake(4.0, SCMarginHorizontal, 20.0, SCMarginHorizontal);
                return sec;
            }
            case SCHomeSectionStartListening: {
                // 对照截图 58c4f651...jpg：每列 3 首垂直排列，横向分页滚动！
                NSCollectionLayoutSize *itemSize = [NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension fractionalWidthDimension:1.0]
                                                                                  heightDimension:[NSCollectionLayoutDimension absoluteDimension:60.0]];
                NSCollectionLayoutItem *item = [NSCollectionLayoutItem itemWithLayoutSize:itemSize];
                NSCollectionLayoutSize *colSize = [NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension fractionalWidthDimension:0.86]
                                                                                 heightDimension:[NSCollectionLayoutDimension absoluteDimension:188.0]];
                NSCollectionLayoutGroup *colGroup = [NSCollectionLayoutGroup verticalGroupWithLayoutSize:colSize subitem:item count:3];
                colGroup.interItemSpacing = [NSCollectionLayoutSpacing fixedSpacing:4.0];

                NSCollectionLayoutSection *sec = [NSCollectionLayoutSection sectionWithGroup:colGroup];
                sec.orthogonalScrollingBehavior = UICollectionLayoutSectionOrthogonalScrollingBehaviorGroupPaging;
                sec.interGroupSpacing = 12.0;
                sec.contentInsets = NSDirectionalEdgeInsetsMake(8.0, SCMarginHorizontal, 24.0, SCMarginHorizontal);
                sec.boundarySupplementaryItems = @[[weakSelf buildHeaderItemWithHeight:48.0]];
                return sec;
            }
            case SCHomeSectionTopArtists:
                return [weakSelf buildHorizontalCardSectionWithWidth:140.0 height:180.0 hasHeader:YES];
            default:
                return [weakSelf buildHorizontalCardSectionWithWidth:152.0 height:206.0 hasHeader:YES];
        }
    }];
}

- (NSCollectionLayoutSection *)buildHorizontalCardSectionWithWidth:(CGFloat)w height:(CGFloat)h hasHeader:(BOOL)hasHeader {
    NSCollectionLayoutSize *size = [NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension absoluteDimension:w]
                                                                heightDimension:[NSCollectionLayoutDimension absoluteDimension:h]];
    NSCollectionLayoutItem *item = [NSCollectionLayoutItem itemWithLayoutSize:size];
    NSCollectionLayoutGroup *group = [NSCollectionLayoutGroup horizontalGroupWithLayoutSize:size subitems:@[item]];
    NSCollectionLayoutSection *sec = [NSCollectionLayoutSection sectionWithGroup:group];
    sec.orthogonalScrollingBehavior = UICollectionLayoutSectionOrthogonalScrollingBehaviorContinuous;
    sec.interGroupSpacing = 12.0;
    sec.contentInsets = NSDirectionalEdgeInsetsMake(10.0, SCMarginHorizontal, 24.0, SCMarginHorizontal);
    if (hasHeader) {
        sec.boundarySupplementaryItems = @[[self buildHeaderItemWithHeight:36.0]];
    }
    return sec;
}

- (NSCollectionLayoutBoundarySupplementaryItem *)buildHeaderItemWithHeight:(CGFloat)h {
    NSCollectionLayoutSize *headerSize = [NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension fractionalWidthDimension:1.0]
                                                                        heightDimension:[NSCollectionLayoutDimension absoluteDimension:h]];
    return [NSCollectionLayoutBoundarySupplementaryItem boundarySupplementaryItemWithLayoutSize:headerSize
                                                                                    elementKind:UICollectionElementKindSectionHeader
                                                                                      alignment:NSRectAlignmentTop];
}

#pragma mark - Data & Notifications

- (void)bindNotifications {
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refreshAvatar) name:SCUserDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadForPlayerOrLibrary) name:SCPlayerTrackDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(loadFollowedArtists) name:SCLibraryDidChangeNotification object:nil];
}

- (void)refreshAvatar {
    SCUserModel *u = [SCUserManager sharedManager].currentUser;
    [self.avatarButton setTitle:(u ? [u avatarInitial] : @"G") forState:UIControlStateNormal];
    self.avatarButton.backgroundColor = u.isGuest ? [SCTheme colorWithHex:0xB46B48 alpha:1.0] : [SCTheme colorWithHex:0x509BF5 alpha:1.0];
}

- (void)reloadForPlayerOrLibrary {
    [self.collectionView reloadData];
}

- (void)fetchHomeData {
    if (!self.feed) [self.loadingView startAnimating];
    self.stateOverlayView.hidden = YES;

    __weak typeof(self) weakSelf = self;
    [SCMusicService fetchHomeFeedWithCompletion:^(SCHomeFeedPayload * _Nullable payload, NSError * _Nullable error) {
        [weakSelf.loadingView stopAnimating];
        [weakSelf.refreshControl endRefreshing];

        if (error || !payload) {
            weakSelf.stateTitleLabel.text = error.localizedDescription ?: @"无法加载首页推荐，请确认本机网易云 API 已启动";
            weakSelf.retryButton.hidden = NO;
            weakSelf.stateOverlayView.hidden = NO;
            return;
        }
        weakSelf.feed = payload;
        [weakSelf applyChipFilter];
    }];
    [self loadFollowedArtists];
}

- (void)loadFollowedArtists {
    __weak typeof(self) weakSelf = self;
    [[SCLibraryManager sharedManager] fetchFavoritesByType:SCFavoriteTargetArtist completion:^(NSArray<SCFavoriteRecord *> *records) {
        weakSelf.followedArtists = records;
        if (weakSelf.selectedChipIndex == 2) {
            [weakSelf applyChipFilter];
        }
    }];
}

- (void)handleAvatarTap {
    if (self.onAvatarTap) self.onAvatarTap();
}

- (void)handleChipTapped:(UIButton *)sender {
    self.selectedChipIndex = sender.tag;
    [self updateChipStyles];
    [self applyChipFilter];
}

- (void)updateChipStyles {
    for (UIButton *chip in self.chipButtons) {
        BOOL selected = (chip.tag == self.selectedChipIndex);
        chip.backgroundColor = selected ? [SCTheme brandGreenColor] : [SCTheme cardColor];
        [chip setTitleColor:(selected ? [SCTheme pureBlackColor] : [SCTheme textPrimaryColor]) forState:UIControlStateNormal];
    }
}

- (void)applyChipFilter {
    if (self.selectedChipIndex == 3 || self.selectedChipIndex == 4) {
        NSString *name = (self.selectedChipIndex == 3) ? @"播客" : @"有声书";
        self.stateTitleLabel.text = [NSString stringWithFormat:@"「%@」频道暂未支持\n本地网易云 API 当前仅提供音乐曲库内容", name];
        self.retryButton.hidden = YES;
        self.stateOverlayView.hidden = NO;
        return;
    }
    if (self.selectedChipIndex == 2 && self.followedArtists.count == 0) {
        self.stateTitleLabel.text = @"你还没有关注任何艺人\n去主页或搜索页点进艺人主页点击「关注」即可在此查看";
        self.retryButton.hidden = YES;
        self.stateOverlayView.hidden = NO;
        return;
    }
    self.stateOverlayView.hidden = (self.feed != nil || self.selectedChipIndex == 2);
    [self.collectionView reloadData];
}

#pragma mark - UICollectionViewDataSource

- (NSInteger)numberOfSectionsInCollectionView:(UICollectionView *)collectionView {
    if (self.selectedChipIndex == 2) return 1;
    return self.feed ? SCHomeSectionCount : 0;
}

- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section {
    if (self.selectedChipIndex == 2) return (NSInteger)self.followedArtists.count;
    switch ((SCHomeSection)section) {
        case SCHomeSectionQuickAccess:    return (NSInteger)self.feed.quickPlaylists.count;
        case SCHomeSectionStartListening: return (NSInteger)self.feed.listenSongs.count;
        case SCHomeSectionRecommended:    return (NSInteger)self.feed.recommendedPlaylists.count;
        case SCHomeSectionTopArtists:     return (NSInteger)self.feed.topArtists.count;
        case SCHomeSectionNewAlbums:      return (NSInteger)self.feed.latestAlbums.count;
        case SCHomeSectionTopLists:       return (NSInteger)self.feed.topLists.count;
        default: return 0;
    }
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath {
    if (self.selectedChipIndex == 2) {
        SCMediaCardCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"CardCell" forIndexPath:indexPath];
        SCFavoriteRecord *rec = self.followedArtists[indexPath.item];
        [cell configureWithTitle:rec.title subtitle:@"已关注艺人" imageURL:rec.coverURL isCircle:YES];
        return cell;
    }

    switch ((SCHomeSection)indexPath.section) {
        case SCHomeSectionQuickAccess: {
            SCQuickAccessCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"QuickCell" forIndexPath:indexPath];
            SCPlaylistModel *pl = self.feed.quickPlaylists[indexPath.item];
            [cell configureWithTitle:pl.name imageURL:pl.coverURL];
            return cell;
        }
        case SCHomeSectionStartListening: {
            SCHomeSongRowCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"SongRowCell" forIndexPath:indexPath];
            SCSongModel *song = self.feed.listenSongs[indexPath.item];
            BOOL playing = [[SCMusicPlayerManager sharedManager].currentSong.songId isEqualToString:song.songId];
            [cell configureWithSong:song isCurrentPlaying:playing];
            __weak typeof(self) weakSelf = self;
            cell.onMoreTap = ^{ [SCSongActionHelper presentActionsForSong:song fromViewController:weakSelf removablePlaylistId:nil onUpdated:nil]; };
            return cell;
        }
        case SCHomeSectionRecommended: {
            SCMediaCardCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"CardCell" forIndexPath:indexPath];
            SCPlaylistModel *pl = self.feed.recommendedPlaylists[indexPath.item];
            NSString *sub = [NSString stringWithFormat:@"播放 %@ · %ld 首", [SCURLHelper formatPlayCount:pl.playCount], (long)pl.trackCount];
            [cell configureWithTitle:pl.name subtitle:sub imageURL:pl.coverURL isCircle:NO];
            return cell;
        }
        case SCHomeSectionTopArtists: {
            SCMediaCardCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"CardCell" forIndexPath:indexPath];
            SCArtistModel *ar = self.feed.topArtists[indexPath.item];
            [cell configureWithTitle:ar.name subtitle:@"" imageURL:ar.avatarURL isCircle:YES];
            return cell;
        }
        case SCHomeSectionNewAlbums: {
            SCMediaCardCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"CardCell" forIndexPath:indexPath];
            SCAlbumModel *alb = self.feed.latestAlbums[indexPath.item];
            [cell configureWithTitle:alb.name subtitle:alb.artistName imageURL:alb.coverURL isCircle:NO];
            return cell;
        }
        case SCHomeSectionTopLists: {
            SCMediaCardCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"CardCell" forIndexPath:indexPath];
            SCPlaylistModel *pl = self.feed.topLists[indexPath.item];
            [cell configureWithTitle:pl.name subtitle:pl.desc imageURL:pl.coverURL isCircle:NO];
            return cell;
        }
        default:
            return [collectionView dequeueReusableCellWithReuseIdentifier:@"CardCell" forIndexPath:indexPath];
    }
}

- (UICollectionReusableView *)collectionView:(UICollectionView *)collectionView viewForSupplementaryElementOfKind:(NSString *)kind atIndexPath:(NSIndexPath *)indexPath {
    SCSectionHeaderView *header = [collectionView dequeueReusableSupplementaryViewOfKind:kind withReuseIdentifier:@"Header" forIndexPath:indexPath];
    if (self.selectedChipIndex == 2) {
        [header configureWithTitle:@"你关注的艺人" subtitle:nil actionTitle:nil];
        return header;
    }
    switch ((SCHomeSection)indexPath.section) {
        case SCHomeSectionStartListening:
            [header configureWithTitle:@"开始收听" subtitle:@"体验根据你的音乐品味打造的专属歌曲" actionTitle:nil];
            break;
        case SCHomeSectionRecommended:
            [header configureWithTitle:@"今日推荐" subtitle:nil actionTitle:nil];
            break;
        case SCHomeSectionTopArtists:
            [header configureWithTitle:@"你最爱的艺人" subtitle:nil actionTitle:nil];
            break;
        case SCHomeSectionNewAlbums:
            [header configureWithTitle:@"收录你喜爱歌曲的专辑" subtitle:nil actionTitle:nil];
            break;
        case SCHomeSectionTopLists:
            [header configureWithTitle:@"热门排行榜" subtitle:nil actionTitle:nil];
            break;
        default:
            [header configureWithTitle:@"" subtitle:nil actionTitle:nil];
            break;
    }
    return header;
}

#pragma mark - UICollectionViewDelegate

- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
    if (self.selectedChipIndex == 2) {
        SCFavoriteRecord *rec = self.followedArtists[indexPath.item];
        SCArtistModel *ar = [[SCArtistModel alloc] init];
        ar.artistId = rec.targetId;
        ar.name = rec.title;
        ar.avatarURL = rec.coverURL;
        [self.navigationController pushViewController:[[SCArtistDetailViewController alloc] initWithArtist:ar] animated:YES];
        return;
    }

    switch ((SCHomeSection)indexPath.section) {
        case SCHomeSectionQuickAccess: {
            SCPlaylistModel *pl = self.feed.quickPlaylists[indexPath.item];
            [self.navigationController pushViewController:[[SCPlaylistDetailViewController alloc] initWithPlaylist:pl] animated:YES];
            break;
        }
        case SCHomeSectionStartListening:
            [[SCMusicPlayerManager sharedManager] playSongs:self.feed.listenSongs startIndex:indexPath.item];
            break;
        case SCHomeSectionRecommended: {
            SCPlaylistModel *pl = self.feed.recommendedPlaylists[indexPath.item];
            [self.navigationController pushViewController:[[SCPlaylistDetailViewController alloc] initWithPlaylist:pl] animated:YES];
            break;
        }
        case SCHomeSectionTopArtists: {
            SCArtistModel *ar = self.feed.topArtists[indexPath.item];
            [self.navigationController pushViewController:[[SCArtistDetailViewController alloc] initWithArtist:ar] animated:YES];
            break;
        }
        case SCHomeSectionNewAlbums: {
            SCAlbumModel *alb = self.feed.latestAlbums[indexPath.item];
            [self.navigationController pushViewController:[[SCAlbumDetailViewController alloc] initWithAlbum:alb] animated:YES];
            break;
        }
        case SCHomeSectionTopLists: {
            SCPlaylistModel *pl = self.feed.topLists[indexPath.item];
            [self.navigationController pushViewController:[[SCPlaylistDetailViewController alloc] initWithPlaylist:pl] animated:YES];
            break;
        }
        default: break;
    }
}

@end
