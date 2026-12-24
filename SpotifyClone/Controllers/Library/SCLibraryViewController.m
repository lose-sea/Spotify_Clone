//
//  SCLibraryViewController.m
//  SpotifyClone
//
//  严格对照用户实机截图（音乐库界面）还原（MVC + Manager + WCDB 架构）：
//  - 架构职责：聚合本地多源用户数据（WCDB 多账号隔离）并统一呈现为可筛选、可排序、可切换列表/网格的媒体库；
//    不直接拼装 SQL，而是通过 SCLibraryManager 与 SCDownloadManager 并发读取 6 类数据源后再装配为 SCLibraryItem 列表。
//  - 顶栏：头像 +「音乐库」+ 右侧「放大镜搜索」与「+ 新建歌单」
//  - 筛选 Chip 栏：顶部筛选「歌单」与「艺人」（选中时左出圆形 ✕ 重置键，再次点击恢复全部）
//  - 排序与视图切换栏（左：↕ 最近播放/按名称；右：⊞ 列表/双列网格切换）
//  - 内容区：自建歌单（空歌单为深灰音符方块 +「歌单 · 用户名」）、收藏歌单、我喜欢的歌曲、已关注艺人 + 最近听的艺人（最多 5 个）
//  - 底部快捷入口：「+ 添加艺人」「+ 添加播客」「+ 添加活动和场馆」「+ 导入你的音乐」
//  - 关键工程要点：dispatch_group 6 路并发聚合、播放历史艺人提取去重与上限裁剪、
//    单选 Chip 折叠交互、以及列表/网格双复用 ID（"ListCell"/"GridCell"）保障 Cell 复用时不发生 Masonry 约束冲突。
//

#import "SCLibraryViewController.h"
#import "../Detail/SCPlaylistDetailViewController.h"
#import "../Detail/SCAlbumDetailViewController.h"
#import "../Detail/SCArtistDetailViewController.h"
#import "../Detail/SCRadioDetailViewController.h"
#import "../Home/SCHomeViewController.h"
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

/// 音乐库中从最近播放历史提取并展示的未关注艺人上限（避免历史曲目过多稀释核心歌单入口）
static const NSInteger kSCMaxRecentArtistsInLibrary = 5;

/// 音乐库列表统一视图模型（ViewModel）：
/// 将异构的 6 类真实数据（红心歌曲、离线下载、自建歌单、收藏歌单、关注艺人、最近听艺人）与 4 类快捷操作行
/// 抽象为同构条目，供单一 UICollectionViewDataSource 统一渲染与点击路由
@interface SCLibraryItem : NSObject
/// 条目业务类型标识：liked / downloads / userPlaylist / favPlaylist / favArtist / recentArtist / addArtist / addPodcast / addEvent / importMusic
@property (nonatomic, copy) NSString *kind; // liked / downloads / userPlaylist / favPlaylist / favArtist / recentArtist / addArtist / addPodcast / addEvent / importMusic
/// 主标题（歌单名、艺人名或操作文案）
@property (nonatomic, copy) NSString *title;
/// 副标题（如「歌单 · 12 首歌曲」「艺人 · 最近常听」，快捷操作行为 nil）
@property (nonatomic, copy) NSString *subtitle;
/// 封面/头像远程或缩略图 URL 字符串
@property (nonatomic, copy) NSString *imageURL;
/// 封面是否裁切为正圆形（艺人头像及「添加艺人」入口为 YES，歌单与功能入口为圆角方形）
@property (nonatomic, assign) BOOL isCircle;
/// 是否为底部「+」快捷操作行（渲染为深灰底加号占位图标）
@property (nonatomic, assign) BOOL isActionRow;
/// 透传原始业务模型（SCPlaylistModel / SCFavoriteRecord / SCArtistModel），用于点击跳转详情页时免二次查库
@property (nonatomic, strong, nullable) id payload;
@end

@implementation SCLibraryItem
@end

@interface SCLibraryViewController () <UICollectionViewDataSource, UICollectionViewDelegateFlowLayout>

/// 左上角用户头像按钮（显示首字母，点击触发 onAvatarTap 呼出左侧抽屉）
@property (nonatomic, strong) UIButton *avatarButton;
/// 筛选激活时出现在最左侧的圆形 ✕ 重置按钮（默认隐藏，借助 UIStackView 自动折叠占位）
@property (nonatomic, strong) UIButton *resetChipButton;
/// 顶部筛选胶囊按钮数组（下标 0=歌单，1=艺人）
@property (nonatomic, strong) NSArray<UIButton *> *chipButtons;
/// 当前选中的筛选下标（哨兵值 -1 表示未筛选/全部，0=歌单，1=艺人）
@property (nonatomic, assign) NSInteger selectedChip; // -1:全部 0:歌单 1:艺人
/// 排序切换按钮（切换「最近播放」与「按名称」本地排序）
@property (nonatomic, strong) UIButton *sortButton;
/// 布局模式切换按钮（在单列列表与双列网格之间切换）
@property (nonatomic, strong) UIButton *layoutToggleButton;
/// 是否开启按标题本地化字典序排序（NO 为默认聚合顺序/最近播放顺序）
@property (nonatomic, assign) BOOL sortByName;
/// 当前是否为双列网格模式（YES=双列网格，NO=单列列表）
@property (nonatomic, assign) BOOL isGridMode;

/// 音乐库主内容列表（采用 UICollectionViewFlowLayout + sizeForItemAtIndexPath 动态计算单列/双列尺寸）
@property (nonatomic, strong) UICollectionView *collectionView;
/// 当前过滤、排序并装配完成的展示条目快照（使用 copy 保证数据不可变）
@property (nonatomic, copy) NSArray<SCLibraryItem *> *displayItems;

@end

@implementation SCLibraryViewController

/// 控制器初始化：设置默认筛选态为全部（-1），搭建顶部栏与列表，注册跨模块数据同步通知
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme backgroundColor];
    self.selectedChip = -1;
    self.displayItems = @[];
    [self setupHeaderAndToolbar];
    [self setupCollectionView];
    [self refreshAvatar];
    [self reloadLibrary];

    // 监听账号切换、曲库收藏/歌单变更、切歌（更新最近播放艺人）以及离线下载进度变更
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(refreshAvatar) name:SCUserDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(reloadLibrary) name:SCLibraryDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(reloadLibrary) name:SCPlayerTrackDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(reloadLibrary) name:SCDownloadDidUpdateNotification object:nil];
}

/// 每次页面即将可见时重新聚合一次本地数据，确保从详情页返回或 Tab 切换时计数与排序实时最新
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadLibrary];
}

/// 销毁时移除全部通知监听，防止野指针或无效回调
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }

/// 根据当前账号（游客 / 正式用户）更新左上角头像字母与区分色
- (void)refreshAvatar {
    SCUserModel *u = [SCUserManager sharedManager].currentUser;
    [self.avatarButton setTitle:(u ? [u avatarInitial] : @"G") forState:UIControlStateNormal];
    self.avatarButton.backgroundColor = u.isGuest ? [SCTheme colorWithHex:0xB46B48 alpha:1.0] : [SCTheme colorWithHex:0x509BF5 alpha:1.0];
}

/// 搭建三段式固定顶栏：1) 头像与操作按钮栏  2) 筛选 Chip 滚动栏  3) 分割线与排序/视图切换栏
/// @note 所有视图与 Masonry 约束均在此一次性创建完成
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

    NSArray<NSString *> *chips = @[@"歌单", @"艺人", @"播客与有声书"];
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

/// 初始化音乐库主 UICollectionView
/// @note 关键工程纪律：分别为单列模式注册 "ListCell"、双列网格注册 "GridCell" 两套独立复用标识，
///       因为两种布局下子视图的 Masonry 约束截然不同，隔离复用池可彻底杜绝切换视图模式时的约束冲突
- (void)setupCollectionView {
    UICollectionViewFlowLayout *layout = [[UICollectionViewFlowLayout alloc] init];
    layout.minimumLineSpacing = 12.0;
    layout.minimumInteritemSpacing = 12.0;

    _collectionView = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:layout];
    _collectionView.backgroundColor = [SCTheme backgroundColor];
    _collectionView.dataSource = self;
    _collectionView.delegate = self;
    // 左右留白交由 contentInset 统一控制，底部预留 MiniPlayer 悬浮条空间
    _collectionView.contentInset = UIEdgeInsetsMake(6.0, SCMarginHorizontal, SCMiniPlayerHeight + 34.0, SCMarginHorizontal);
    [_collectionView registerClass:[UICollectionViewCell class] forCellWithReuseIdentifier:@"ListCell"];
    [_collectionView registerClass:[UICollectionViewCell class] forCellWithReuseIdentifier:@"GridCell"];
    [self.view addSubview:_collectionView];

    [_collectionView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_avatarButton.mas_bottom).offset(98.0);
        make.left.right.bottom.equalTo(self.view);
    }];
}

/// 使用 dispatch_group 并发聚合 6 类本地用户数据源，汇总后在主线程过滤、去重、排序并刷新列表
/// @note 6 路数据源（均按当前 userId 在 WCDB 中隔离查询）：
///       1) 红心歌曲  2) 自建歌单  3) 收藏歌单  4) 已关注艺人  5) 最近 40 条播放历史  6) 离线下载歌曲
- (void)reloadLibrary {
    dispatch_group_t group = dispatch_group_create();
    __block NSArray<SCSongModel *> *likedSongs = @[];
    __block NSArray<SCPlaylistModel *> *userPlaylists = @[];
    __block NSArray<SCFavoriteRecord *> *favPlaylists = @[];
    __block NSArray<SCFavoriteRecord *> *favArtists = @[];
    __block NSArray<SCFavoriteRecord *> *favRadios = @[];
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
    [lm fetchFavoritesByType:SCFavoriteTargetRadio completion:^(NSArray<SCFavoriteRecord *> *r) { favRadios = r; dispatch_group_leave(group); }];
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
            // 同时记录 targetId 与小写艺人名作为双重去重键，兼容历史记录缺失 artistId 的情况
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
                // 合唱曲目形如 "艺人A / 艺人B"，截取主艺人名称并去除首尾空白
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

        // 2.5 播客与有声书订阅
        if (showAll || weakSelf.selectedChip == 2) {
            for (SCFavoriteRecord *rec in favRadios) {
                SCLibraryItem *it = [[SCLibraryItem alloc] init];
                it.kind = @"favRadio";
                it.title = rec.title;
                it.subtitle = rec.subtitle.length > 0 ? rec.subtitle : @"播客";
                it.imageURL = rec.coverURL;
                it.payload = rec;
                [contentItems addObject:it];
            }
        }

        // 若用户切换为「按名称」排序，仅对媒体内容项做 localizedCompare 排序（底部快捷入口始终固定沉底）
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
        if (showAll || weakSelf.selectedChip == 2) {
            SCLibraryItem *addPod = [[SCLibraryItem alloc] init];
            addPod.kind = @"addPodcast";
            addPod.title = @"添加播客";
            addPod.isActionRow = YES;
            [contentItems addObject:addPod];
        }
        if (showAll) {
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

/// 点击左上角头像，通知外层宿主打开左侧抽屉
- (void)handleAvatarTap { if (self.onAvatarTap) self.onAvatarTap(); }

/// 点击顶部放大镜按钮，直接切换至 Tab 1「搜索」页
- (void)handleJumpToSearch {
    self.tabBarController.selectedIndex = 1;
}

/// 点击顶部「+」按钮：弹出新建歌单弹窗，创建成功后刷新列表并直接推进新歌单详情页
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

/// 点击筛选胶囊：再次点击已选中的胶囊等价于取消筛选（回到哨兵值 -1 全部）
- (void)handleChipTap:(UIButton *)sender {
    self.selectedChip = (self.selectedChip == sender.tag) ? -1 : sender.tag;
    [self updateChipStyles];
    [self reloadLibrary];
}

/// 点击左侧圆形 ✕ 重置按钮：恢复全部视图
- (void)handleResetChip {
    self.selectedChip = -1;
    [self updateChipStyles];
    [self reloadLibrary];
}

/// 同步筛选胶囊视觉状态：
/// 选中某筛选后，左侧 ✕ 按钮显示，未选中的其它胶囊自动 hidden（UIStackView 自动收拢空间），选中胶囊转为品牌绿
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

/// 切换排序方式（「最近播放」↔「按名称」）并重新聚合列表
- (void)handleToggleSort {
    self.sortByName = !self.sortByName;
    [self.sortButton setTitle:(self.sortByName ? @"  按名称" : @"  最近播放") forState:UIControlStateNormal];
    [self reloadLibrary];
}

/// 切换内容区排版模式（单列列表 ↔ 双列网格），更新切换图标并刷新 collectionView 以切换 ReuseIdentifier
- (void)handleToggleLayoutMode {
    self.isGridMode = !self.isGridMode;
    NSString *icon = self.isGridMode ? @"list.bullet" : @"square.grid.2x2";
    [self.layoutToggleButton setImage:[UIImage systemImageNamed:icon] forState:UIControlStateNormal];
    [self.collectionView reloadData];
}

/// 弹出深色主题适配的原生提示弹窗（用于暂未支持的功能入口）
- (void)presentFrostedAlertWithTitle:(NSString *)title message:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    alert.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    [alert addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

#pragma mark - UICollectionView

/// 返回当前筛选/排序后的展示条目总数
- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section {
    return (NSInteger)self.displayItems.count;
}

/// 根据 isGridMode 动态计算单列行高（68pt）或双列等宽网格卡片尺寸（正方形封面 + 46pt 文本区）
- (CGSize)collectionView:(UICollectionView *)collectionView layout:(UICollectionViewLayout *)collectionViewLayout sizeForItemAtIndexPath:(NSIndexPath *)indexPath {
    CGFloat contentW = CGRectGetWidth(collectionView.bounds) - SCMarginHorizontal * 2;
    if (self.isGridMode) {
        // 使用 floor 向下取整防止浮点误差导致两列总宽超出 1pt 而被迫换行成单列
        CGFloat colW = floor((contentW - 12.0) * 0.5);
        return CGSizeMake(colW, colW + 46.0);
    }
    return CGSizeMake(contentW, 68.0);
}

/// 组装或复用音乐库 Cell：
/// @note 严格遵循 Cell 复用与 Masonry 约束核心原则：
///       1. 列表模式（"ListCell"）与网格模式（"GridCell"）使用两套独立 ReuseIdentifier，避免不同模式的布局约束互相污染；
///       2. 子视图创建与 mas_makeConstraints 仅在首次初始化（if (!iv)）时执行一次，绝不在复用阶段重复添加约束；
///       3. 每次出队后均在 if (!iv) 之外完整重置文本、对齐方式、圆角、背景色与图片，彻底消除复用脏数据残留。
- (UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath {
    SCLibraryItem *item = self.displayItems[indexPath.item];
    NSString *reuseId = self.isGridMode ? @"GridCell" : @"ListCell";
    UICollectionViewCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:reuseId forIndexPath:indexPath];

    UIImageView *iv = [cell.contentView viewWithTag:401];
    UILabel *t = [cell.contentView viewWithTag:402];
    UILabel *s = [cell.contentView viewWithTag:403];

    // 仅在 Cell 实例首次创建时初始化子视图并建立唯一一次 Masonry 约束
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

    // 以下属性每次复用都必须显式覆盖赋值，防止旧数据样式串行
    t.text = item.title;
    s.text = item.subtitle ?: @"";
    s.hidden = (item.subtitle.length == 0);
    // 网格模式下圆形艺人卡标题居中对齐，符合 Spotify 原生视觉规范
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

/// 根据 SCLibraryItem.kind 路由至对应页面或交互（歌单详情 / 艺人详情 / 离线下载管理 / 搜索页 / 未支持弹窗）
- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
    SCLibraryItem *item = self.displayItems[indexPath.item];
    if ([item.kind isEqualToString:@"addArtist"]) {
        self.tabBarController.selectedIndex = 1;
        [SCToast showMessage:@"请在搜索页查找并关注你喜欢的艺人"];
    } else if ([item.kind isEqualToString:@"addPodcast"]) {
        if (self.tabBarController.viewControllers.count > 0) {
            UIViewController *tab0 = self.tabBarController.viewControllers[0];
            SCHomeViewController *homeVC = nil;
            if ([tab0 isKindOfClass:[UINavigationController class]]) {
                UIViewController *root = ((UINavigationController *)tab0).viewControllers.firstObject;
                if ([root isKindOfClass:[SCHomeViewController class]]) {
                    homeVC = (SCHomeViewController *)root;
                }
            } else if ([tab0 isKindOfClass:[SCHomeViewController class]]) {
                homeVC = (SCHomeViewController *)tab0;
            }
            if (homeVC) {
                [homeVC selectFilterIndex:3];
            }
            self.tabBarController.selectedIndex = 0;
            [SCToast showMessage:@"已为你打开热门播客频道"];
        }
    } else if ([item.kind isEqualToString:@"favRadio"]) {
        SCFavoriteRecord *rec = item.payload;
        SCRadioModel *radio = [[SCRadioModel alloc] init];
        radio.radioId = rec.targetId;
        radio.name = rec.title;
        radio.coverURL = rec.coverURL;
        if ([rec.subtitle containsString:@" · "]) {
            NSArray<NSString *> *parts = [rec.subtitle componentsSeparatedByString:@" · "];
            radio.category = parts.firstObject ?: @"播客";
            radio.creatorName = parts.count > 1 ? parts[1] : @"播客主播";
        } else {
            radio.category = [rec.subtitle containsString:@"有声书"] ? @"有声书" : @"播客";
            radio.creatorName = @"播客主播";
        }
        [self.navigationController pushViewController:[[SCRadioDetailViewController alloc] initWithRadio:radio] animated:YES];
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
        // 将收藏表记录 SCFavoriteRecord 转换为歌单详情页所需的 SCPlaylistModel 载荷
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
        // 历史歌曲自带有效的 artistId 时直达艺人详情页，缺失 ID 时跳转搜索页供用户检索
        if (ar.artistId.length > 0) {
            [self.navigationController pushViewController:[[SCArtistDetailViewController alloc] initWithArtist:ar] animated:YES];
        } else {
            self.tabBarController.selectedIndex = 1;
        }
    }
}

@end
