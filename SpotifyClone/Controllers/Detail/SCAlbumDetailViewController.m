//
//  SCAlbumDetailViewController.m
//  SpotifyClone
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

@interface SCAlbumDetailViewController () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) SCAlbumModel *album;
@property (nonatomic, copy) NSArray<SCSongModel *> *songs;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIButton *favButton;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *metaLabel;
@property (nonatomic, strong) UIImageView *coverView;
@end

@implementation SCAlbumDetailViewController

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
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadRows) name:SCPlayerTrackDidChangeNotification object:nil];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)reloadRows { [self.tableView reloadData]; }

- (void)setupUI {
    _tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _tableView.backgroundColor = [SCTheme backgroundColor];
    _tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    _tableView.dataSource = self;
    _tableView.delegate = self;
    _tableView.rowHeight = 64.0;
    _tableView.contentInset = UIEdgeInsetsMake(0, 0, SCMiniPlayerHeight + 28.0, 0);
    [_tableView registerClass:[SCSongTableViewCell class] forCellReuseIdentifier:@"SongCell"];
    _tableView.tableHeaderView = [self buildHeader];
    [self.view addSubview:_tableView];
    [_tableView mas_makeConstraints:^(MASConstraintMaker *make) { make.edges.equalTo(self.view); }];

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
}

- (UIView *)buildHeader {
    CGFloat w = CGRectGetWidth(UIScreen.mainScreen.bounds);
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, 390.0)];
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
        make.top.equalTo(header).offset(64.0);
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

- (void)refreshHeader {
    self.titleLabel.text = self.album.name;
    self.metaLabel.text = [NSString stringWithFormat:@"专辑 · %@ · %ld 首", self.album.artistName, (long)(self.songs.count ?: self.album.songCount)];
    [self.coverView sd_setImageWithURL:[SCURLHelper imageURLWithString:self.album.coverURL size:480] placeholderImage:[UIImage systemImageNamed:@"opticaldisc"]];
    BOOL fav = [[SCLibraryManager sharedManager] isAlbumFavorited:self.album.albumId];
    [self.favButton setImage:[UIImage systemImageNamed:(fav ? @"checkmark.circle.fill" : @"plus.circle")] forState:UIControlStateNormal];
    self.favButton.tintColor = fav ? [SCTheme brandGreenColor] : [SCTheme textSecondaryColor];
}

- (void)loadAlbum {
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

- (void)handleBack { [self.navigationController popViewControllerAnimated:YES]; }
- (void)handlePlayAll { if (self.songs.count > 0) [[SCMusicPlayerManager sharedManager] playSongs:self.songs startIndex:0]; }
- (void)handleFav {
    __weak typeof(self) weakSelf = self;
    [[SCLibraryManager sharedManager] toggleFavoriteAlbum:self.album completion:^(BOOL isFavorited) {
        [weakSelf refreshHeader];
        [SCToast showMessage:isFavorited ? @"已收藏专辑" : @"已取消收藏"];
    }];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return (NSInteger)self.songs.count; }

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    SCSongTableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"SongCell" forIndexPath:indexPath];
    SCSongModel *song = self.songs[indexPath.row];
    NSString *playingId = [SCMusicPlayerManager sharedManager].currentSong.songId;
    BOOL isOffline = ([[SCDownloadManager sharedManager] localAudioURLForSongId:song.songId] != nil);
    [cell configureWithSong:song index:(indexPath.row + 1) isCurrentPlaying:[playingId isEqualToString:song.songId] isOffline:isOffline];
    __weak typeof(self) weakSelf = self;
    cell.onMoreTap = ^{
        [SCSongActionHelper presentActionsForSong:song fromViewController:weakSelf removablePlaylistId:nil onUpdated:nil];
    };
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [[SCMusicPlayerManager sharedManager] playSongs:self.songs startIndex:indexPath.row];
}

@end
