//
//  SCAlbumDetailViewController.m
//  SpotifyClone
//
//  专辑详情页实现：
//  - 顶部居中 196×196 圆角专辑封面 + 固定深海蓝渐变背景（CAGradientLayer）
//  - 专辑名、艺人/曲目数元信息、左下收藏钮（⊕/✓）、右下绿色播放大圆按钮
//  - 曲目列表复用 SCSongTableViewCell，支持离线缓存图标提示、更多操作菜单与整张专辑队列点播
//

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

#pragma mark - 私有扩展

@interface SCAlbumDetailViewController () <UITableViewDataSource, UITableViewDelegate>
/// 当前展示的专辑模型（详情接口返回后会更新为完整字段版本）
@property (nonatomic, strong) SCAlbumModel *album;
/// 专辑曲目列表（使用 copy 保护不可变数组语义，防止外部传入 NSMutableArray 被意外篡改）
@property (nonatomic, copy) NSArray<SCSongModel *> *songs;
/// 顶部固定导航栏（避开状态栏与灵动岛安全区，展示返回按钮与当前专辑名）
@property (nonatomic, strong) UIView *topNavBar;
/// 顶部导航栏居中专辑标题
@property (nonatomic, strong) UILabel *navTitleLabel;
/// 主滚动列表（包含 tableHeaderView 头部与曲目行）
@property (nonatomic, strong) UITableView *tableView;
/// 专辑收藏切换按钮（未收藏显示 + 圆圈，已收藏显示绿色对勾）
@property (nonatomic, strong) UIButton *favButton;
/// 专辑名称标签
@property (nonatomic, strong) UILabel *titleLabel;
/// 元信息标签（格式：专辑 · 艺人名 · N 首）
@property (nonatomic, strong) UILabel *metaLabel;
/// 专辑封面图视图
@property (nonatomic, strong) UIImageView *coverView;
@end

@implementation SCAlbumDetailViewController

/// 初始化专辑详情页，预设空曲目数组避免后续数据访问越界或判空遗漏
- (instancetype)initWithAlbum:(SCAlbumModel *)album {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _album = album;
        _songs = @[];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme backgroundColor];
    [self setupUI];
    [self loadAlbum];
    // 监听播放器切歌通知，实时刷新列表当前播放曲目的绿色高亮状态
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadRows) name:SCPlayerTrackDidChangeNotification object:nil];
}

- (void)dealloc {
    // 控制器销毁前注销通知中心观察者，防止向已释放对象发送消息导致崩溃
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

/// 切歌后刷新可见行的高亮态
- (void)reloadRows { [self.tableView reloadData]; }

#pragma mark - UI 构建

/// 构建安全区顶部固定导航栏与下方 UITableView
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
    self.navTitleLabel.text = self.album.name.length > 0 ? self.album.name : @"专辑";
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

    _tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _tableView.backgroundColor = [SCTheme backgroundColor];
    _tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    _tableView.dataSource = self;
    _tableView.delegate = self;
    _tableView.rowHeight = 64.0;
    _tableView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    // 底部留出 MiniPlayer 高度与安全缓冲间距，避免最后一行歌曲被悬浮迷你播放器遮挡
    _tableView.contentInset = UIEdgeInsetsMake(0, 0, SCMiniPlayerHeight + 28.0, 0);
    [_tableView registerClass:[SCSongTableViewCell class] forCellReuseIdentifier:@"SongCell"];
    _tableView.tableHeaderView = [self buildHeader];
    [self.view addSubview:_tableView];
    [_tableView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.topNavBar.mas_bottom);
        make.left.right.bottom.equalTo(self.view);
    }];
    [self.view bringSubviewToFront:self.topNavBar];
}

/// 构建专辑详情顶部渐变 Header（Masonry 约束仅在此处创建一次，不依赖 layoutSubviews 重复添加）
- (UIView *)buildHeader {
    CGFloat w = CGRectGetWidth(UIScreen.mainScreen.bounds);
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, 346.0)];
    // tableHeaderView 具有固定初始高度 346pt，可直接以 header.bounds 设定渐变层 frame
    CAGradientLayer *grad = [CAGradientLayer layer];
    grad.frame = header.bounds;
    grad.colors = @[(id)[SCTheme colorWithHex:0x2B3B4E alpha:1.0].CGColor, (id)[SCTheme backgroundColor].CGColor];
    [header.layer addSublayer:grad];

    _coverView = [[UIImageView alloc] init];
    _coverView.contentMode = UIViewContentModeScaleAspectFill;
    _coverView.layer.cornerRadius = SCCornerRadiusMedium;
    _coverView.clipsToBounds = YES;
    _coverView.backgroundColor = [SCTheme cardColor];

    _titleLabel = [[UILabel alloc] init];
    _titleLabel.font = [SCTheme pageTitleFont];
    _titleLabel.textColor = [SCTheme textPrimaryColor];
    _titleLabel.numberOfLines = 2;

    _metaLabel = [[UILabel alloc] init];
    _metaLabel.font = [SCTheme subheadlineFont];
    _metaLabel.textColor = [SCTheme textSecondaryColor];

    UIButton *playBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    playBtn.backgroundColor = [SCTheme brandGreenColor];
    playBtn.layer.cornerRadius = 26.0;
    [playBtn setImage:[UIImage systemImageNamed:@"play.fill"] forState:UIControlStateNormal];
    playBtn.tintColor = [SCTheme pureBlackColor];
    [playBtn addTarget:self action:@selector(handlePlayAll) forControlEvents:UIControlEventTouchUpInside];

    _favButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [_favButton addTarget:self action:@selector(handleFav) forControlEvents:UIControlEventTouchUpInside];

    [header addSubview:_coverView];
    [header addSubview:_titleLabel];
    [header addSubview:_metaLabel];
    [header addSubview:playBtn];
    [header addSubview:_favButton];

    [_coverView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(header).offset(20.0);
        make.centerX.equalTo(header);
        make.size.mas_equalTo(CGSizeMake(196.0, 196.0));
    }];
    [_titleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_coverView.mas_bottom).offset(16.0);
        make.left.equalTo(header).offset(SCMarginHorizontal);
        make.right.equalTo(header).offset(-SCMarginHorizontal);
    }];
    [_metaLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_titleLabel.mas_bottom).offset(6.0);
        make.left.right.equalTo(_titleLabel);
    }];
    [playBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(header).offset(-SCMarginHorizontal);
        make.bottom.equalTo(header).offset(-12.0);
        make.size.mas_equalTo(CGSizeMake(52.0, 52.0));
    }];
    [_favButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(header).offset(SCMarginHorizontal);
        make.centerY.equalTo(playBtn);
        make.size.mas_equalTo(CGSizeMake(40.0, 40.0));
    }];

    [self refreshHeader];
    return header;
}

/// 根据当前 album 模型与 WCDB 收藏状态刷新头部标题、元信息、封面与收藏按钮图标
- (void)refreshHeader {
    self.titleLabel.text = self.album.name;
    self.navTitleLabel.text = self.album.name.length > 0 ? self.album.name : @"专辑";
    self.metaLabel.text = [NSString stringWithFormat:@"专辑 · %@ · %ld 首", self.album.artistName, (long)(self.songs.count ?: self.album.songCount)];
    [self.coverView sd_setImageWithURL:[SCURLHelper imageURLWithString:self.album.coverURL size:480] placeholderImage:[UIImage systemImageNamed:@"opticaldisc"]];
    BOOL fav = [[SCLibraryManager sharedManager] isAlbumFavorited:self.album.albumId];
    [self.favButton setImage:[UIImage systemImageNamed:(fav ? @"checkmark.circle.fill" : @"plus.circle")] forState:UIControlStateNormal];
    self.favButton.tintColor = fav ? [SCTheme brandGreenColor] : [SCTheme textSecondaryColor];
}

#pragma mark - 数据加载

/// 通过 SCMusicService 异步请求专辑详情及曲目列表（网络层在主线程回调）
- (void)loadAlbum {
    // 使用 __weak 防止网络请求未结束时返回上一页导致 self 无法释放
    __weak typeof(self) weakSelf = self;
    [SCMusicService fetchAlbumDetailWithId:self.album.albumId completion:^(SCAlbumModel * _Nullable album, NSArray<SCSongModel *> * _Nullable songs, NSError * _Nullable error) {
        if (error) {
            [SCToast showMessage:error.localizedDescription];
            return;
        }
        if (album) weakSelf.album = album;
        weakSelf.songs = songs ?: @[];
        [weakSelf refreshHeader];
        [weakSelf.tableView reloadData];
    }];
}

#pragma mark - 用户交互事件

/// 返回上一页
- (void)handleBack { [self.navigationController popViewControllerAnimated:YES]; }

/// 从第 1 首开始播放整张专辑
- (void)handlePlayAll { if (self.songs.count > 0) [[SCMusicPlayerManager sharedManager] playSongs:self.songs startIndex:0]; }

/// 切换专辑收藏状态，写入 WCDB 并同步更新头部按钮样式与 Toast 提示
- (void)handleFav {
    __weak typeof(self) weakSelf = self;
    [[SCLibraryManager sharedManager] toggleFavoriteAlbum:self.album completion:^(BOOL isFavorited) {
        [weakSelf refreshHeader];
        [SCToast showMessage:isFavorited ? @"已收藏专辑" : @"已取消收藏"];
    }];
}

#pragma mark - UITableViewDataSource & UITableViewDelegate

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return (NSInteger)self.songs.count; }

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    SCSongTableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"SongCell" forIndexPath:indexPath];
    SCSongModel *song = self.songs[indexPath.row];
    NSString *playingId = [SCMusicPlayerManager sharedManager].currentSong.songId;
    // 检查沙盒中是否已有该歌曲的完整离线音频文件，用于显示已下载标记
    BOOL isOffline = ([[SCDownloadManager sharedManager] localAudioURLForSongId:song.songId] != nil);
    [cell configureWithSong:song index:(indexPath.row + 1) isCurrentPlaying:[playingId isEqualToString:song.songId] isOffline:isOffline];
    // 使用 __weak 捕获 self，避免 cell.onMoreTap -> self -> tableView -> cell 的强引用环
    __weak typeof(self) weakSelf = self;
    cell.onMoreTap = ^{
        [SCSongActionHelper presentActionsForSong:song fromViewController:weakSelf removablePlaylistId:nil onUpdated:nil];
    };
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    // 将整张专辑设为播放队列并从用户点击的曲目索引开始播放
    [[SCMusicPlayerManager sharedManager] playSongs:self.songs startIndex:indexPath.row];
}

@end
