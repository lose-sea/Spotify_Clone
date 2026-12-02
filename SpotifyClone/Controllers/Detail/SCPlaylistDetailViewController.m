//
//  SCPlaylistDetailViewController.m
//  SpotifyClone
//

#import "SCPlaylistDetailViewController.h"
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

@interface SCPlaylistDetailViewController () <UITableViewDataSource, UITableViewDelegate>

@property (nonatomic, strong) SCPlaylistModel *playlist;
@property (nonatomic, assign) BOOL isLikedSongsMode;
@property (nonatomic, copy) NSArray<SCSongModel *> *songs;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIActivityIndicatorView *loadingView;
@property (nonatomic, strong) UILabel *emptyLabel;
@property (nonatomic, strong) UIImageView *headerCoverView;
@property (nonatomic, strong) UILabel *headerTitleLabel;
@property (nonatomic, strong) UILabel *headerMetaLabel;
@property (nonatomic, strong) UIButton *favButton;

@end

@implementation SCPlaylistDetailViewController

- (instancetype)initWithPlaylist:(SCPlaylistModel *)playlist {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _playlist = playlist;
        _songs = @[];
    }
    return self;
}

+ (instancetype)likedSongsController {
    SCPlaylistModel *liked = [[SCPlaylistModel alloc] init];
    liked.playlistId = @"__liked_songs__";
    liked.name = @"我喜欢的歌曲";
    liked.creatorName = @"个人收藏";
    liked.desc = @"你点亮喜欢的全部曲目";
    SCPlaylistDetailViewController *vc = [[SCPlaylistDetailViewController alloc] initWithPlaylist:liked];
    vc.isLikedSongsMode = YES;
    return vc;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme backgroundColor];
    [self setupTableView];
    [self setupTopBar];
    [self bindNotifications];
    [self loadData];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)setupTopBar {
    UIButton *backBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    backBtn.backgroundColor = [[SCTheme pureBlackColor] colorWithAlphaComponent:0.45];
    backBtn.layer.cornerRadius = 18.0;
    backBtn.tintColor = [SCTheme textPrimaryColor];
    [backBtn setImage:[UIImage systemImageNamed:@"chevron.left"] forState:UIControlStateNormal];
    [backBtn addTarget:self action:@selector(handleBack) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:backBtn];

    [backBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.view.mas_safeAreaLayoutGuideTop).offset(8.0);
        make.left.equalTo(self.view.mas_safeAreaLayoutGuideLeft).offset(16.0);
        make.size.mas_equalTo(CGSizeMake(36.0, 36.0));
    }];

    if (self.playlist.isUserCreated) {
        UIButton *moreBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        moreBtn.backgroundColor = [[SCTheme pureBlackColor] colorWithAlphaComponent:0.45];
        moreBtn.layer.cornerRadius = 18.0;
        moreBtn.tintColor = [SCTheme textPrimaryColor];
        [moreBtn setImage:[UIImage systemImageNamed:@"ellipsis"] forState:UIControlStateNormal];
        [moreBtn addTarget:self action:@selector(handlePlaylistManage) forControlEvents:UIControlEventTouchUpInside];
        [self.view addSubview:moreBtn];

        [moreBtn mas_makeConstraints:^(MASConstraintMaker *make) {
            make.top.equalTo(backBtn);
            make.right.equalTo(self.view.mas_safeAreaLayoutGuideRight).offset(-16.0);
            make.size.mas_equalTo(CGSizeMake(36.0, 36.0));
        }];
    }
}

- (void)setupTableView {
    _tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _tableView.backgroundColor = [SCTheme backgroundColor];
    _tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    _tableView.dataSource = self;
    _tableView.delegate = self;
    _tableView.rowHeight = 64.0;
    _tableView.contentInset = UIEdgeInsetsMake(0, 0, SCMiniPlayerHeight + 28.0, 0);
    [_tableView registerClass:[SCSongTableViewCell class] forCellReuseIdentifier:@"SongCell"];
    _tableView.tableHeaderView = [self buildHeaderView];
    [self.view addSubview:_tableView];

    [_tableView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.edges.equalTo(self.view);
    }];

    _loadingView = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleLarge];
    _loadingView.color = [SCTheme brandGreenColor];
    [self.view addSubview:_loadingView];
    [_loadingView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.center.equalTo(self.view);
    }];

    _emptyLabel = [[UILabel alloc] init];
    _emptyLabel.text = @"此歌单暂无歌曲，去主页或搜索页添加喜欢的音乐吧";
    _emptyLabel.textColor = [SCTheme textSecondaryColor];
    _emptyLabel.font = [SCTheme subheadlineFont];
    _emptyLabel.textAlignment = NSTextAlignmentCenter;
    _emptyLabel.numberOfLines = 2;
    _emptyLabel.hidden = YES;
    [self.view addSubview:_emptyLabel];
    [_emptyLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.centerX.equalTo(self.view);
        make.centerY.equalTo(self.view).offset(140.0);
        make.left.equalTo(self.view).offset(32.0);
        make.right.equalTo(self.view).offset(-32.0);
    }];
}

- (UIView *)buildHeaderView {
    CGFloat width = CGRectGetWidth(UIScreen.mainScreen.bounds);
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, 404.0)];
    header.backgroundColor = [SCTheme backgroundColor];

    CAGradientLayer *grad = [CAGradientLayer layer];
    grad.frame = header.bounds;
    UIColor *topTint = self.isLikedSongsMode ? [SCTheme colorWithHex:0x3F2B96 alpha:1.0] : [SCTheme colorWithHex:0x4A2338 alpha:1.0];
    grad.colors = @[(id)topTint.CGColor, (id)[SCTheme backgroundColor].CGColor];
    grad.locations = @[@0.0, @0.85];
    [header.layer addSublayer:grad];

    _headerCoverView = [[UIImageView alloc] init];
    _headerCoverView.contentMode = UIViewContentModeScaleAspectFill;
    _headerCoverView.layer.cornerRadius = SCCornerRadiusMedium;
    _headerCoverView.clipsToBounds = YES;
    _headerCoverView.backgroundColor = self.isLikedSongsMode ? [SCTheme colorWithHex:0x5237D1 alpha:1.0] : [SCTheme cardColor];
    if (self.isLikedSongsMode) {
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:72.0 weight:UIImageSymbolWeightBold];
        _headerCoverView.image = [UIImage systemImageNamed:@"heart.fill" withConfiguration:cfg];
        _headerCoverView.tintColor = [SCTheme textPrimaryColor];
        _headerCoverView.contentMode = UIViewContentModeCenter;
    }

    _headerTitleLabel = [[UILabel alloc] init];
    _headerTitleLabel.font = [SCTheme pageTitleFont];
    _headerTitleLabel.textColor = [SCTheme textPrimaryColor];
    _headerTitleLabel.numberOfLines = 2;

    _headerMetaLabel = [[UILabel alloc] init];
    _headerMetaLabel.font = [SCTheme subheadlineFont];
    _headerMetaLabel.textColor = [SCTheme textSecondaryColor];
    _headerMetaLabel.numberOfLines = 2;

    UIButton *playAllBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    playAllBtn.backgroundColor = [SCTheme brandGreenColor];
    playAllBtn.layer.cornerRadius = 26.0;
    UIImageSymbolConfiguration *pCfg = [UIImageSymbolConfiguration configurationWithPointSize:20.0 weight:UIImageSymbolWeightBold];
    [playAllBtn setImage:[UIImage systemImageNamed:@"play.fill" withConfiguration:pCfg] forState:UIControlStateNormal];
    playAllBtn.tintColor = [SCTheme pureBlackColor];
    [playAllBtn addTarget:self action:@selector(handlePlayAll) forControlEvents:UIControlEventTouchUpInside];

    UIButton *shuffleBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [shuffleBtn setImage:[UIImage systemImageNamed:@"shuffle"] forState:UIControlStateNormal];
    shuffleBtn.tintColor = [SCTheme textSecondaryColor];
    [shuffleBtn addTarget:self action:@selector(handleShufflePlay) forControlEvents:UIControlEventTouchUpInside];

    _favButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [_favButton addTarget:self action:@selector(handleToggleFavorite) forControlEvents:UIControlEventTouchUpInside];
    _favButton.hidden = (self.isLikedSongsMode || self.playlist.isUserCreated);

    [header addSubview:_headerCoverView];
    [header addSubview:_headerTitleLabel];
    [header addSubview:_headerMetaLabel];
    [header addSubview:playAllBtn];
    [header addSubview:shuffleBtn];
    [header addSubview:_favButton];

    [_headerCoverView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(header).offset(64.0);
        make.centerX.equalTo(header);
        make.size.mas_equalTo(CGSizeMake(196.0, 196.0));
    }];
    [_headerTitleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_headerCoverView.mas_bottom).offset(18.0);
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
    [shuffleBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(playAllBtn.mas_left).offset(-12.0);
        make.centerY.equalTo(playAllBtn);
        make.size.mas_equalTo(CGSizeMake(40.0, 40.0));
    }];
    [_favButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(header).offset(SCMarginHorizontal);
        make.centerY.equalTo(playAllBtn);
        make.size.mas_equalTo(CGSizeMake(40.0, 40.0));
    }];

    [self updateHeaderUI];
    return header;
}

- (void)updateHeaderUI {
    self.headerTitleLabel.text = self.playlist.name;
    NSString *countStr = [NSString stringWithFormat:@"%@ · %ld 首歌曲",
                          self.playlist.creatorName ?: @"SpotifyClone",
                          (long)(self.songs.count > 0 ? self.songs.count : self.playlist.trackCount)];
    self.headerMetaLabel.text = self.playlist.desc.length > 0 ? [NSString stringWithFormat:@"%@\n%@", self.playlist.desc, countStr] : countStr;

    if (!self.isLikedSongsMode) {
        NSURL *url = [SCURLHelper imageURLWithString:self.playlist.coverURL size:480];
        [self.headerCoverView sd_setImageWithURL:url placeholderImage:[UIImage systemImageNamed:@"music.note.list"]];
        self.headerCoverView.tintColor = [SCTheme textMutedColor];
    }

    BOOL fav = [[SCLibraryManager sharedManager] isPlaylistFavorited:self.playlist.playlistId];
    [self.favButton setImage:[UIImage systemImageNamed:(fav ? @"checkmark.circle.fill" : @"plus.circle")] forState:UIControlStateNormal];
    self.favButton.tintColor = fav ? [SCTheme brandGreenColor] : [SCTheme textSecondaryColor];
}

- (void)bindNotifications {
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadVisibleState) name:SCPlayerTrackDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(handleLibraryUpdate) name:SCLibraryDidChangeNotification object:nil];
}

- (void)reloadVisibleState {
    [self.tableView reloadData];
}

- (void)handleLibraryUpdate {
    [self updateHeaderUI];
    if (self.isLikedSongsMode || self.playlist.isUserCreated) {
        [self loadData];
    }
}

- (void)loadData {
    __weak typeof(self) weakSelf = self;
    if (self.isLikedSongsMode) {
        [[SCLibraryManager sharedManager] fetchLikedSongsWithCompletion:^(NSArray<SCSongModel *> *songs) {
            weakSelf.songs = songs;
            weakSelf.emptyLabel.hidden = (songs.count > 0);
            [weakSelf updateHeaderUI];
            [weakSelf.tableView reloadData];
        }];
        return;
    }
    if (self.playlist.isUserCreated) {
        [[SCLibraryManager sharedManager] fetchSongsInPlaylistId:self.playlist.playlistId completion:^(NSArray<SCSongModel *> *songs) {
            weakSelf.songs = songs;
            if (songs.firstObject.coverURL.length > 0 && weakSelf.playlist.coverURL.length == 0) {
                weakSelf.playlist.coverURL = songs.firstObject.coverURL;
            }
            weakSelf.emptyLabel.hidden = (songs.count > 0);
            [weakSelf updateHeaderUI];
            [weakSelf.tableView reloadData];
        }];
        return;
    }

    [self.loadingView startAnimating];
    [SCMusicService fetchPlaylistDetailWithId:self.playlist.playlistId completion:^(SCPlaylistModel * _Nullable detail, NSArray<SCSongModel *> * _Nullable songs, NSError * _Nullable error) {
        [weakSelf.loadingView stopAnimating];
        if (error && songs.count == 0) {
            [SCToast showMessage:error.localizedDescription];
            weakSelf.emptyLabel.text = error.localizedDescription;
            weakSelf.emptyLabel.hidden = NO;
            return;
        }
        if (detail) weakSelf.playlist = detail;
        weakSelf.songs = songs ?: @[];
        weakSelf.emptyLabel.hidden = (weakSelf.songs.count > 0);
        [weakSelf updateHeaderUI];
        [weakSelf.tableView reloadData];
    }];
}

#pragma mark - Actions

- (void)handleBack {
    [self.navigationController popViewControllerAnimated:YES];
}

- (void)handlePlayAll {
    if (self.songs.count == 0) return;
    [[SCMusicPlayerManager sharedManager] playSongs:self.songs startIndex:0];
}

- (void)handleShufflePlay {
    if (self.songs.count == 0) return;
    [SCMusicPlayerManager sharedManager].queueManager.playMode = SCPlayModeShuffle;
    NSInteger randomIdx = (NSInteger)arc4random_uniform((uint32_t)self.songs.count);
    [[SCMusicPlayerManager sharedManager] playSongs:self.songs startIndex:randomIdx];
    [SCToast showMessage:@"已开启随机播放"];
}

- (void)handleToggleFavorite {
    [[SCLibraryManager sharedManager] toggleFavoritePlaylist:self.playlist completion:^(BOOL isFavorited) {
        [SCToast showMessage:isFavorited ? @"已收藏歌单至音乐库" : @"已取消收藏歌单"];
    }];
}

- (void)handlePlaylistManage {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:self.playlist.name message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    sheet.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    __weak typeof(self) weakSelf = self;

    [sheet addAction:[UIAlertAction actionWithTitle:@"重命名歌单" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        UIAlertController *rename = [UIAlertController alertControllerWithTitle:@"重命名歌单" message:nil preferredStyle:UIAlertControllerStyleAlert];
        rename.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
        [rename addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.text = weakSelf.playlist.name; }];
        [rename addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
        [rename addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a2) {
            NSString *newName = rename.textFields.firstObject.text ?: @"";
            if (newName.length > 0) {
                [[SCLibraryManager sharedManager] renamePlaylist:weakSelf.playlist toName:newName completion:^(BOOL ok) {
                    [weakSelf updateHeaderUI];
                }];
            }
        }]];
        [weakSelf presentViewController:rename animated:YES completion:nil];
    }]];

    [sheet addAction:[UIAlertAction actionWithTitle:@"删除此歌单" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *a) {
        [[SCLibraryManager sharedManager] deletePlaylistWithId:weakSelf.playlist.playlistId completion:^(BOOL ok) {
            [SCToast showMessage:@"已删除歌单"];
            [weakSelf.navigationController popViewControllerAnimated:YES];
        }];
    }]];

    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:sheet animated:YES completion:nil];
}

#pragma mark - UITableView

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.songs.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    SCSongTableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"SongCell" forIndexPath:indexPath];
    SCSongModel *song = self.songs[indexPath.row];
    NSString *playingId = [SCMusicPlayerManager sharedManager].currentSong.songId;
    BOOL isOffline = ([[SCDownloadManager sharedManager] localAudioURLForSongId:song.songId] != nil);
    [cell configureWithSong:song index:0 isCurrentPlaying:[playingId isEqualToString:song.songId] isOffline:isOffline];

    __weak typeof(self) weakSelf = self;
    cell.onMoreTap = ^{
        [SCSongActionHelper presentActionsForSong:song
                               fromViewController:weakSelf
                              removablePlaylistId:(weakSelf.playlist.isUserCreated ? weakSelf.playlist.playlistId : nil)
                                        onUpdated:^{ [weakSelf loadData]; }];
    };
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [[SCMusicPlayerManager sharedManager] playSongs:self.songs startIndex:indexPath.row];
}

@end
