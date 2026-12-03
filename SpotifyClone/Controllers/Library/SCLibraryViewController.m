//
//  SCLibraryViewController.m
//  SpotifyClone
//
//  严格对照用户实机截图（音乐库界面）还原：
//  - 顶栏：头像 +「音乐库」+ 右侧「放大镜搜索」与「+ 新建歌单」
//  - 筛选 Chip 栏：顶部筛选「歌单」与「艺人」（选中时左出圆形 ✕ 重置键，再次点击恢复全部）
//  - 排序与视图切换栏（左：↕ 最近播放/按名称；右：⊞ 列表/双列网格切换）
//  - 内容区：自建歌单（空歌单为深灰音符方块 +「歌单 · 用户名」）、收藏歌单、我喜欢的歌曲、已关注艺人 + 最近听的艺人（最多 5 个）
//  - 底部快捷入口：「+ 添加艺人」「+ 添加播客」「+ 添加活动和场馆」「+ 导入你的音乐」
//

#import "SCLibraryViewController.h"
#import "../Detail/SCPlaylistDetailViewController.h"
#import "../Detail/SCAlbumDetailViewController.h"
#import "../Detail/SCArtistDetailViewController.h"
#import "../Download/SCDownloadViewController.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCURLHelper.h"
#import "../../Utils/SCToast.h"
#import "../../Managers/SCUserManager.h"
#import "../../Managers/SCLibraryManager.h"
#import "../../Managers/SCMusicPlayerManager.h"
#import "../../Managers/SCDownloadManager.h"
#import "../../Views/Common/SCSongTableViewCell.h"
#import <Masonry/Masonry.h>
#import <SDWebImage/SDWebImage.h>

static const NSInteger kSCMaxRecentArtistsInLibrary = 5;

@interface SCLibraryItem : NSObject
@property (nonatomic, copy) NSString *kind; // liked / downloads / userPlaylist / favPlaylist / favArtist / recentArtist / addArtist / addPodcast / addEvent / importMusic
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, copy) NSString *imageURL;
@property (nonatomic, assign) BOOL isCircle;
@property (nonatomic, assign) BOOL isActionRow;
@property (nonatomic, strong, nullable) id payload;
@end

@implementation SCLibraryItem
@end

@interface SCLibraryViewController () <UICollectionViewDataSource, UICollectionViewDelegateFlowLayout>

@property (nonatomic, strong) UIButton *avatarButton;
@property (nonatomic, strong) UIButton *resetChipButton;
@property (nonatomic, strong) NSArray<UIButton *> *chipButtons;
@property (nonatomic, assign) NSInteger selectedChip; // -1:全部 0:歌单 1:艺人
@property (nonatomic, strong) UIButton *sortButton;
@property (nonatomic, strong) UIButton *layoutToggleButton;
@property (nonatomic, assign) BOOL sortByName;
@property (nonatomic, assign) BOOL isGridMode;

@property (nonatomic, strong) UICollectionView *collectionView;
@property (nonatomic, copy) NSArray<SCLibraryItem *> *displayItems;

@end

@implementation SCLibraryViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme backgroundColor];
    self.selectedChip = -1;
    self.displayItems = @[];
    [self setupHeaderAndToolbar];
    [self setupCollectionView];
    [self refreshAvatar];
    [self reloadLibrary];

    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(refreshAvatar) name:SCUserDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(reloadLibrary) name:SCLibraryDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(reloadLibrary) name:SCPlayerTrackDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(reloadLibrary) name:SCDownloadDidUpdateNotification object:nil];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadLibrary];
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }

- (void)refreshAvatar {
    SCUserModel *u = [SCUserManager sharedManager].currentUser;
    [self.avatarButton setTitle:(u ? [u avatarInitial] : @"G") forState:UIControlStateNormal];
    self.avatarButton.backgroundColor = u.isGuest ? [SCTheme colorWithHex:0xB46B48 alpha:1.0] : [SCTheme colorWithHex:0x509BF5 alpha:1.0];
}

- (void)setupHeaderAndToolbar {
    // 1. 顶部栏（头像 + 音乐库 + 搜索 + 加号）
    _avatarButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _avatarButton.layer.cornerRadius = SCHeaderAvatarSize * 0.5;
    _avatarButton.clipsToBounds = YES;
    _avatarButton.titleLabel.font = [SCTheme bodyBoldFont];
    [_avatarButton setTitleColor:[SCTheme pureBlackColor] forState:UIControlStateNormal];
    [_avatarButton addTarget:self action:@selector(handleAvatarTap) forControlEvents:UIControlEventTouchUpInside];

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.text = @"音乐库";
    titleLabel.font = [SCTheme pageTitleFont];
    titleLabel.textColor = [SCTheme textPrimaryColor];

    UIImageSymbolConfiguration *iconCfg = [UIImageSymbolConfiguration configurationWithPointSize:21.0 weight:UIImageSymbolWeightRegular];
    UIButton *addBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [addBtn setImage:[UIImage systemImageNamed:@"plus" withConfiguration:iconCfg] forState:UIControlStateNormal];
    addBtn.tintColor = [SCTheme textPrimaryColor];
    [addBtn addTarget:self action:@selector(handleCreatePlaylist) forControlEvents:UIControlEventTouchUpInside];

    UIButton *searchBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [searchBtn setImage:[UIImage systemImageNamed:@"magnifyingglass" withConfiguration:iconCfg] forState:UIControlStateNormal];
    searchBtn.tintColor = [SCTheme textPrimaryColor];
    [searchBtn addTarget:self action:@selector(handleJumpToSearch) forControlEvents:UIControlEventTouchUpInside];

    [self.view addSubview:_avatarButton];
    [self.view addSubview:titleLabel];
    [self.view addSubview:addBtn];
    [self.view addSubview:searchBtn];

    [_avatarButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.view.mas_safeAreaLayoutGuideTop).offset(10.0);
        make.left.equalTo(self.view).offset(SCMarginHorizontal);
        make.size.mas_equalTo(CGSizeMake(SCHeaderAvatarSize, SCHeaderAvatarSize));
    }];
    [titleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.centerY.equalTo(_avatarButton);
        make.left.equalTo(_avatarButton.mas_right).offset(12.0);
    }];
    [addBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.centerY.equalTo(_avatarButton);
        make.right.equalTo(self.view).offset(-SCMarginHorizontal);
        make.size.mas_equalTo(CGSizeMake(36.0, 36.0));
    }];
    [searchBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.centerY.equalTo(_avatarButton);
        make.right.equalTo(addBtn.mas_left).offset(-10.0);
        make.size.mas_equalTo(CGSizeMake(36.0, 36.0));
    }];

    // 2. 筛选 Chip 行（严格对照截图：「歌单」「艺人」，选中时左侧出现圆形 ✕ 重置按钮）
    UIStackView *chipStack = [[UIStackView alloc] init];
    chipStack.axis = UILayoutConstraintAxisHorizontal;
    chipStack.spacing = 8.0;
    chipStack.alignment = UIStackViewAlignmentCenter;

    _resetChipButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [_resetChipButton setImage:[UIImage systemImageNamed:@"xmark"] forState:UIControlStateNormal];
    _resetChipButton.tintColor = [SCTheme textPrimaryColor];
    _resetChipButton.backgroundColor = [SCTheme cardColor];
    _resetChipButton.layer.cornerRadius = 15.0;
    _resetChipButton.hidden = YES;
    [_resetChipButton addTarget:self action:@selector(handleResetChip) forControlEvents:UIControlEventTouchUpInside];
    [_resetChipButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.size.mas_equalTo(CGSizeMake(30.0, 30.0));
    }];
    [chipStack addArrangedSubview:_resetChipButton];

    NSArray<NSString *> *chips = @[@"歌单", @"艺人"];
    NSMutableArray<UIButton *> *btns = [NSMutableArray array];
    for (NSInteger i = 0; i < (NSInteger)chips.count; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.tag = i;
        [b setTitle:chips[i] forState:UIControlStateNormal];
        b.titleLabel.font = [SCTheme subheadlineBoldFont];
        b.layer.cornerRadius = 15.0;
        b.contentEdgeInsets = UIEdgeInsetsMake(0, 16.0, 0, 16.0);
        [b addTarget:self action:@selector(handleChipTap:) forControlEvents:UIControlEventTouchUpInside];
        [b mas_makeConstraints:^(MASConstraintMaker *make) { make.height.mas_equalTo(30.0); }];
        [chipStack addArrangedSubview:b];
        [btns addObject:b];
    }
    self.chipButtons = btns;

    UIScrollView *chipScroll = [[UIScrollView alloc] init];
    chipScroll.showsHorizontalScrollIndicator = NO;
    [chipScroll addSubview:chipStack];
    [self.view addSubview:chipScroll];

    [chipScroll mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_avatarButton.mas_bottom).offset(14.0);
        make.left.right.equalTo(self.view);
        make.height.mas_equalTo(34.0);
    }];
    [chipStack mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(chipScroll).offset(SCMarginHorizontal);
        make.right.equalTo(chipScroll).offset(-SCMarginHorizontal);
        make.centerY.equalTo(chipScroll);
    }];
    [self updateChipStyles];

    // 3. 分割线 + 排序与网格切换栏（↕ 最近播放  /  ⊞）
    UIView *divider = [[UIView alloc] init];
    divider.backgroundColor = [SCTheme separatorColor];
    [self.view addSubview:divider];
    [divider mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(chipScroll.mas_bottom).offset(8.0);
        make.left.right.equalTo(self.view);
        make.height.mas_equalTo(0.5);
    }];

    UIView *sortBar = [[UIView alloc] init];
    [self.view addSubview:sortBar];
    [sortBar mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(divider.mas_bottom);
        make.left.right.equalTo(self.view);
        make.height.mas_equalTo(42.0);
    }];

    _sortButton = [UIButton buttonWithType:UIButtonTypeSystem];
    UIImageSymbolConfiguration *sCfg = [UIImageSymbolConfiguration configurationWithPointSize:13.0 weight:UIImageSymbolWeightSemibold];
    [_sortButton setImage:[UIImage systemImageNamed:@"arrow.up.arrow.down" withConfiguration:sCfg] forState:UIControlStateNormal];
    [_sortButton setTitle:@"  最近播放" forState:UIControlStateNormal];
    _sortButton.tintColor = [SCTheme textPrimaryColor];
    [_sortButton setTitleColor:[SCTheme textPrimaryColor] forState:UIControlStateNormal];
    _sortButton.titleLabel.font = [SCTheme subheadlineBoldFont];
    [_sortButton addTarget:self action:@selector(handleToggleSort) forControlEvents:UIControlEventTouchUpInside];

    _layoutToggleButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [_layoutToggleButton setImage:[UIImage systemImageNamed:@"square.grid.2x2"] forState:UIControlStateNormal];
    _layoutToggleButton.tintColor = [SCTheme textPrimaryColor];
    [_layoutToggleButton addTarget:self action:@selector(handleToggleLayoutMode) forControlEvents:UIControlEventTouchUpInside];

    [sortBar addSubview:_sortButton];
    [sortBar addSubview:_layoutToggleButton];

    [_sortButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(sortBar).offset(SCMarginHorizontal);
        make.centerY.equalTo(sortBar);
    }];
    [_layoutToggleButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(sortBar).offset(-SCMarginHorizontal);
        make.centerY.equalTo(sortBar);
        make.size.mas_equalTo(CGSizeMake(32.0, 32.0));
    }];
}

- (void)setupCollectionView {
    UICollectionViewFlowLayout *layout = [[UICollectionViewFlowLayout alloc] init];
    layout.minimumLineSpacing = 12.0;
    layout.minimumInteritemSpacing = 12.0;

    _collectionView = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:layout];
    _collectionView.backgroundColor = [SCTheme backgroundColor];
    _collectionView.dataSource = self;
    _collectionView.delegate = self;
    _collectionView.contentInset = UIEdgeInsetsMake(6.0, SCMarginHorizontal, SCMiniPlayerHeight + 34.0, SCMarginHorizontal);
    [_collectionView registerClass:[UICollectionViewCell class] forCellWithReuseIdentifier:@"ListCell"];
    [_collectionView registerClass:[UICollectionViewCell class] forCellWithReuseIdentifier:@"GridCell"];
    [self.view addSubview:_collectionView];

    [_collectionView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_avatarButton.mas_bottom).offset(98.0);
        make.left.right.bottom.equalTo(self.view);
    }];
}

- (void)reloadLibrary {
    dispatch_group_t group = dispatch_group_create();
    __block NSArray<SCSongModel *> *likedSongs = @[];
    __block NSArray<SCPlaylistModel *> *userPlaylists = @[];
    __block NSArray<SCFavoriteRecord *> *favPlaylists = @[];
    __block NSArray<SCFavoriteRecord *> *favArtists = @[];
    __block NSArray<SCSongModel *> *playHistory = @[];
    __block NSArray<SCDownloadModel *> *downloads = @[];

    SCLibraryManager *lm = [SCLibraryManager sharedManager];
    dispatch_group_enter(group);
    [lm fetchLikedSongsWithCompletion:^(NSArray<SCSongModel *> *songs) { likedSongs = songs; dispatch_group_leave(group); }];
    dispatch_group_enter(group);
    [lm fetchUserPlaylistsWithCompletion:^(NSArray<SCPlaylistModel *> *pls) { userPlaylists = pls; dispatch_group_leave(group); }];
    dispatch_group_enter(group);
    [lm fetchFavoritesByType:SCFavoriteTargetPlaylist completion:^(NSArray<SCFavoriteRecord *> *r) { favPlaylists = r; dispatch_group_leave(group); }];
    dispatch_group_enter(group);
    [lm fetchFavoritesByType:SCFavoriteTargetArtist completion:^(NSArray<SCFavoriteRecord *> *r) { favArtists = r; dispatch_group_leave(group); }];
    dispatch_group_enter(group);
    [lm fetchPlayHistoryWithLimit:40 completion:^(NSArray<SCSongModel *> *songs) { playHistory = songs; dispatch_group_leave(group); }];
    dispatch_group_enter(group);
    [[SCDownloadManager sharedManager] fetchCurrentUserDownloadsWithCompletion:^(NSArray<SCDownloadModel *> *d) { downloads = d; dispatch_group_leave(group); }];

    __weak typeof(self) weakSelf = self;
    dispatch_group_notify(group, dispatch_get_main_queue(), ^{
        NSMutableArray<SCLibraryItem *> *contentItems = [NSMutableArray array];
        BOOL showAll = (weakSelf.selectedChip == -1);
        NSString *currentNick = [SCUserManager sharedManager].currentUser.nickname ?: @"我";

        // 1. 歌单类（置顶常驻「我喜欢的歌曲」与「本地离线下载」+ 自建歌单 + 收藏歌单）
        if (showAll || weakSelf.selectedChip == 0) {
            SCLibraryItem *liked = [[SCLibraryItem alloc] init];
            liked.kind = @"liked";
            liked.title = @"我喜欢的歌曲";
            liked.subtitle = [NSString stringWithFormat:@"歌单 · %ld 首歌曲", (long)likedSongs.count];
            [contentItems addObject:liked];

            SCLibraryItem *dl = [[SCLibraryItem alloc] init];
            dl.kind = @"downloads";
            dl.title = @"本地离线下载";
            dl.subtitle = [NSString stringWithFormat:@"已下载 · %ld 首歌曲", (long)downloads.count];
            [contentItems addObject:dl];

            for (SCPlaylistModel *pl in userPlaylists) {
                SCLibraryItem *it = [[SCLibraryItem alloc] init];
                it.kind = @"userPlaylist";
                it.title = pl.name;
                it.subtitle = [NSString stringWithFormat:@"歌单 · %@", pl.creatorName.length > 0 ? pl.creatorName : currentNick];
                it.imageURL = pl.coverURL;
                it.payload = pl;
                [contentItems addObject:it];
            }

            for (SCFavoriteRecord *rec in favPlaylists) {
                SCLibraryItem *it = [[SCLibraryItem alloc] init];
                it.kind = @"favPlaylist";
                it.title = rec.title;
                it.subtitle = rec.subtitle.length > 0 ? [NSString stringWithFormat:@"歌单 · %@", rec.subtitle] : @"歌单";
                it.imageURL = rec.coverURL;
                it.payload = rec;
                [contentItems addObject:it];
            }
        }

        // 2. 艺人类（已关注艺人 + 最近听过的艺人，最近听的艺人最多显示 5 个并自动去重）
        if (showAll || weakSelf.selectedChip == 1) {
            NSMutableSet<NSString *> *seenArtistKeys = [NSMutableSet set];
            for (SCFavoriteRecord *rec in favArtists) {
                SCLibraryItem *it = [[SCLibraryItem alloc] init];
                it.kind = @"favArtist";
                it.title = rec.title;
                it.subtitle = @"艺人";
                it.imageURL = rec.coverURL;
                it.isCircle = YES;
                it.payload = rec;
                [contentItems addObject:it];
                if (rec.targetId.length > 0) [seenArtistKeys addObject:rec.targetId];
                if (rec.title.length > 0) [seenArtistKeys addObject:rec.title.lowercaseString];
            }

            NSInteger recentArtistCount = 0;
            for (SCSongModel *song in playHistory) {
                if (recentArtistCount >= kSCMaxRecentArtistsInLibrary) break;
                NSString *artistName = song.artistName;
                if (artistName.length == 0) continue;
                NSString *primaryName = [[artistName componentsSeparatedByString:@"/"] firstObject] ?: artistName;
                primaryName = [primaryName stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
                if (primaryName.length == 0) continue;

                NSString *aid = song.artistId ?: @"";
                if ((aid.length > 0 && [seenArtistKeys containsObject:aid]) ||
                    [seenArtistKeys containsObject:primaryName.lowercaseString]) {
                    continue;
                }
                if (aid.length > 0) [seenArtistKeys addObject:aid];
                [seenArtistKeys addObject:primaryName.lowercaseString];

                SCArtistModel *ar = [[SCArtistModel alloc] init];
                ar.artistId = aid;
                ar.name = primaryName;
                ar.avatarURL = song.coverURL;

                SCLibraryItem *it = [[SCLibraryItem alloc] init];
                it.kind = @"recentArtist";
                it.title = primaryName;
                it.subtitle = @"艺人 · 最近常听";
                it.imageURL = song.coverURL;
                it.isCircle = YES;
                it.payload = ar;
                [contentItems addObject:it];
                recentArtistCount++;
            }
        }

        if (weakSelf.sortByName) {
            [contentItems sortUsingComparator:^NSComparisonResult(SCLibraryItem *a, SCLibraryItem *b) {
                return [a.title localizedCompare:b.title];
            }];
        }

        // 3. 底部快捷入口（严格对齐用户截图 2）
        if (showAll || weakSelf.selectedChip == 1) {
            SCLibraryItem *addArtist = [[SCLibraryItem alloc] init];
            addArtist.kind = @"addArtist";
            addArtist.title = @"添加艺人";
            addArtist.isCircle = YES;
            addArtist.isActionRow = YES;
            [contentItems addObject:addArtist];
        }
        if (showAll) {
            SCLibraryItem *addPod = [[SCLibraryItem alloc] init];
            addPod.kind = @"addPodcast";
            addPod.title = @"添加播客";
            addPod.isActionRow = YES;
            [contentItems addObject:addPod];

            SCLibraryItem *addEvent = [[SCLibraryItem alloc] init];
            addEvent.kind = @"addEvent";
            addEvent.title = @"添加活动和场馆";
            addEvent.isActionRow = YES;
            [contentItems addObject:addEvent];

            SCLibraryItem *importItem = [[SCLibraryItem alloc] init];
            importItem.kind = @"importMusic";
            importItem.title = @"导入你的音乐";
            importItem.isActionRow = YES;
            [contentItems addObject:importItem];
        }

        weakSelf.displayItems = contentItems;
        [weakSelf.collectionView reloadData];
    });
}

#pragma mark - Actions

- (void)handleAvatarTap { if (self.onAvatarTap) self.onAvatarTap(); }

- (void)handleJumpToSearch {
    self.tabBarController.selectedIndex = 1;
}

- (void)handleCreatePlaylist {
    __weak typeof(self) weakSelf = self;
    [SCSongActionHelper presentCreatePlaylistAlertFromViewController:self completion:^(SCPlaylistModel * _Nullable created) {
        if (created) {
            [weakSelf reloadLibrary];
            SCPlaylistDetailViewController *detail = [[SCPlaylistDetailViewController alloc] initWithPlaylist:created];
            [weakSelf.navigationController pushViewController:detail animated:YES];
        }
    }];
}

- (void)handleChipTap:(UIButton *)sender {
    self.selectedChip = (self.selectedChip == sender.tag) ? -1 : sender.tag;
    [self updateChipStyles];
    [self reloadLibrary];
}

- (void)handleResetChip {
    self.selectedChip = -1;
    [self updateChipStyles];
    [self reloadLibrary];
}

- (void)updateChipStyles {
    BOOL hasFilter = (self.selectedChip != -1);
    self.resetChipButton.hidden = !hasFilter;
    for (UIButton *b in self.chipButtons) {
        BOOL sel = (b.tag == self.selectedChip);
        b.hidden = (hasFilter && !sel);
        b.backgroundColor = sel ? [SCTheme brandGreenColor] : [SCTheme cardColor];
        [b setTitleColor:(sel ? [SCTheme pureBlackColor] : [SCTheme textPrimaryColor]) forState:UIControlStateNormal];
    }
}

- (void)handleToggleSort {
    self.sortByName = !self.sortByName;
    [self.sortButton setTitle:(self.sortByName ? @"  按名称" : @"  最近播放") forState:UIControlStateNormal];
    [self reloadLibrary];
}

- (void)handleToggleLayoutMode {
    self.isGridMode = !self.isGridMode;
    NSString *icon = self.isGridMode ? @"list.bullet" : @"square.grid.2x2";
    [self.layoutToggleButton setImage:[UIImage systemImageNamed:icon] forState:UIControlStateNormal];
    [self.collectionView reloadData];
}

- (void)presentFrostedAlertWithTitle:(NSString *)title message:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    alert.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    [alert addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

#pragma mark - UICollectionView

- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section {
    return (NSInteger)self.displayItems.count;
}

- (CGSize)collectionView:(UICollectionView *)collectionView layout:(UICollectionViewLayout *)collectionViewLayout sizeForItemAtIndexPath:(NSIndexPath *)indexPath {
    CGFloat contentW = CGRectGetWidth(collectionView.bounds) - SCMarginHorizontal * 2;
    if (self.isGridMode) {
        CGFloat colW = floor((contentW - 12.0) * 0.5);
        return CGSizeMake(colW, colW + 46.0);
    }
    return CGSizeMake(contentW, 68.0);
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath {
    SCLibraryItem *item = self.displayItems[indexPath.item];
    NSString *reuseId = self.isGridMode ? @"GridCell" : @"ListCell";
    UICollectionViewCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:reuseId forIndexPath:indexPath];

    UIImageView *iv = [cell.contentView viewWithTag:401];
    UILabel *t = [cell.contentView viewWithTag:402];
    UILabel *s = [cell.contentView viewWithTag:403];

    if (!iv) {
        iv = [[UIImageView alloc] init];
        iv.tag = 401;
        iv.clipsToBounds = YES;
        iv.backgroundColor = [SCTheme cardColor];

        t = [[UILabel alloc] init];
        t.tag = 402;
        t.font = [SCTheme bodyBoldFont];
        t.textColor = [SCTheme textPrimaryColor];

        s = [[UILabel alloc] init];
        s.tag = 403;
        s.font = [SCTheme subheadlineFont];
        s.textColor = [SCTheme textSecondaryColor];

        [cell.contentView addSubview:iv];
        [cell.contentView addSubview:t];
        [cell.contentView addSubview:s];

        if (self.isGridMode) {
            [iv mas_makeConstraints:^(MASConstraintMaker *make) {
                make.top.left.right.equalTo(cell.contentView);
                make.height.equalTo(iv.mas_width);
            }];
            [t mas_makeConstraints:^(MASConstraintMaker *make) {
                make.top.equalTo(iv.mas_bottom).offset(8.0);
                make.left.right.equalTo(cell.contentView);
            }];
            [s mas_makeConstraints:^(MASConstraintMaker *make) {
                make.top.equalTo(t.mas_bottom).offset(2.0);
                make.left.right.equalTo(cell.contentView);
            }];
        } else {
            [iv mas_makeConstraints:^(MASConstraintMaker *make) {
                make.left.centerY.equalTo(cell.contentView);
                make.size.mas_equalTo(CGSizeMake(64.0, 64.0));
            }];
            [t mas_makeConstraints:^(MASConstraintMaker *make) {
                make.left.equalTo(iv.mas_right).offset(14.0);
                make.right.equalTo(cell.contentView);
                make.bottom.equalTo(cell.contentView.mas_centerY).offset(-1.0);
            }];
            [s mas_makeConstraints:^(MASConstraintMaker *make) {
                make.left.right.equalTo(t);
                make.top.equalTo(cell.contentView.mas_centerY).offset(2.0);
            }];
        }
    }

    t.text = item.title;
    s.text = item.subtitle ?: @"";
    s.hidden = (item.subtitle.length == 0);
    t.textAlignment = (self.isGridMode && item.isCircle) ? NSTextAlignmentCenter : NSTextAlignmentLeft;
    s.textAlignment = t.textAlignment;

    CGFloat side = self.isGridMode ? floor((CGRectGetWidth(collectionView.bounds) - SCMarginHorizontal * 2 - 12.0) * 0.5) : 64.0;
    iv.layer.cornerRadius = item.isCircle ? (side * 0.5) : SCCornerRadiusSmall;

    if (item.isActionRow) {
        iv.backgroundColor = [SCTheme cardColor];
        iv.contentMode = UIViewContentModeCenter;
        UIImageSymbolConfiguration *pCfg = [UIImageSymbolConfiguration configurationWithPointSize:26.0 weight:UIImageSymbolWeightLight];
        iv.image = [UIImage systemImageNamed:@"plus" withConfiguration:pCfg];
        iv.tintColor = [SCTheme textSecondaryColor];
    } else if ([item.kind isEqualToString:@"liked"]) {
        iv.backgroundColor = [SCTheme colorWithHex:0x5237D1 alpha:1.0];
        iv.contentMode = UIViewContentModeCenter;
        UIImageSymbolConfiguration *hCfg = [UIImageSymbolConfiguration configurationWithPointSize:24.0 weight:UIImageSymbolWeightBold];
        iv.image = [UIImage systemImageNamed:@"heart.fill" withConfiguration:hCfg];
        iv.tintColor = [SCTheme textPrimaryColor];
    } else if ([item.kind isEqualToString:@"downloads"]) {
        iv.backgroundColor = [SCTheme colorWithHex:0x1E4D32 alpha:1.0];
        iv.contentMode = UIViewContentModeCenter;
        UIImageSymbolConfiguration *dCfg = [UIImageSymbolConfiguration configurationWithPointSize:24.0 weight:UIImageSymbolWeightBold];
        iv.image = [UIImage systemImageNamed:@"arrow.down.circle.fill" withConfiguration:dCfg];
        iv.tintColor = [SCTheme brandGreenColor];
    } else if ([item.kind isEqualToString:@"userPlaylist"] && item.imageURL.length == 0) {
        // 严格对照截图 2：空自建歌单显示深灰底 + 居中音符图标
        iv.backgroundColor = [SCTheme cardColor];
        iv.contentMode = UIViewContentModeCenter;
        UIImageSymbolConfiguration *mCfg = [UIImageSymbolConfiguration configurationWithPointSize:26.0 weight:UIImageSymbolWeightRegular];
        iv.image = [UIImage systemImageNamed:@"music.note" withConfiguration:mCfg];
        iv.tintColor = [SCTheme textSecondaryColor];
    } else {
        iv.backgroundColor = [SCTheme cardColor];
        iv.contentMode = UIViewContentModeScaleAspectFill;
        [iv sd_setImageWithURL:[SCURLHelper imageURLWithString:item.imageURL size:240]
              placeholderImage:[UIImage systemImageNamed:item.isCircle ? @"person.fill" : @"music.note"]];
        iv.tintColor = [SCTheme textMutedColor];
    }
    return cell;
}

- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
    SCLibraryItem *item = self.displayItems[indexPath.item];
    if ([item.kind isEqualToString:@"addArtist"]) {
        self.tabBarController.selectedIndex = 1;
        [SCToast showMessage:@"请在搜索页查找并关注你喜欢的艺人"];
    } else if ([item.kind isEqualToString:@"addPodcast"]) {
        [self presentFrostedAlertWithTitle:@"「添加播客」暂未支持" message:@"本地网易云 API 当前仅提供音乐曲库内容。"];
    } else if ([item.kind isEqualToString:@"addEvent"]) {
        [self presentFrostedAlertWithTitle:@"「活动和场馆」暂未支持" message:@"现场活动与场馆功能当前版本暂未开放。"];
    } else if ([item.kind isEqualToString:@"importMusic"]) {
        [self.navigationController pushViewController:[[SCDownloadViewController alloc] init] animated:YES];
    } else if ([item.kind isEqualToString:@"liked"]) {
        [self.navigationController pushViewController:[SCPlaylistDetailViewController likedSongsController] animated:YES];
    } else if ([item.kind isEqualToString:@"downloads"]) {
        [self.navigationController pushViewController:[[SCDownloadViewController alloc] init] animated:YES];
    } else if ([item.kind isEqualToString:@"userPlaylist"]) {
        [self.navigationController pushViewController:[[SCPlaylistDetailViewController alloc] initWithPlaylist:item.payload] animated:YES];
    } else if ([item.kind isEqualToString:@"favPlaylist"]) {
        SCFavoriteRecord *rec = item.payload;
        SCPlaylistModel *pl = [[SCPlaylistModel alloc] init];
        pl.playlistId = rec.targetId;
        pl.name = rec.title;
        pl.creatorName = rec.subtitle;
        pl.coverURL = rec.coverURL;
        [self.navigationController pushViewController:[[SCPlaylistDetailViewController alloc] initWithPlaylist:pl] animated:YES];
    } else if ([item.kind isEqualToString:@"favArtist"]) {
        SCFavoriteRecord *rec = item.payload;
        SCArtistModel *ar = [[SCArtistModel alloc] init];
        ar.artistId = rec.targetId;
        ar.name = rec.title;
        ar.avatarURL = rec.coverURL;
        [self.navigationController pushViewController:[[SCArtistDetailViewController alloc] initWithArtist:ar] animated:YES];
    } else if ([item.kind isEqualToString:@"recentArtist"]) {
        SCArtistModel *ar = item.payload;
        if (ar.artistId.length > 0) {
            [self.navigationController pushViewController:[[SCArtistDetailViewController alloc] initWithArtist:ar] animated:YES];
        } else {
            self.tabBarController.selectedIndex = 1;
        }
    }
}

@end
