//
//  SCArtistDetailViewController.m
//  SpotifyClone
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

@interface SCArtistDetailViewController () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) SCArtistModel *artist;
@property (nonatomic, copy) NSArray<SCSongModel *> *hotSongs;
@property (nonatomic, copy) NSArray<SCAlbumModel *> *albums;
@property (nonatomic, copy) NSString *bioText;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIImageView *heroView;
@property (nonatomic, strong) UILabel *nameLabel;
@property (nonatomic, strong) UIButton *followButton;
@end

@implementation SCArtistDetailViewController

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
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadRows) name:SCPlayerTrackDidChangeNotification object:nil];
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }
- (void)reloadRows { [self.tableView reloadData]; }

- (void)setupUI {
    _tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _tableView.backgroundColor = [SCTheme backgroundColor];
    _tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    _tableView.dataSource = self;
    _tableView.delegate = self;
    _tableView.contentInset = UIEdgeInsetsMake(0, 0, SCMiniPlayerHeight + 28.0, 0);
    [_tableView registerClass:[SCSongTableViewCell class] forCellReuseIdentifier:@"SongCell"];
    [_tableView registerClass:[UITableViewCell class] forCellReuseIdentifier:@"AlbumCell"];
    _tableView.tableHeaderView = [self buildHeader];
    [self.view addSubview:_tableView];
    [_tableView mas_makeConstraints:^(MASConstraintMaker *make) { make.edges.equalTo(self.view); }];

    UIButton *backBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    backBtn.backgroundColor = [[SCTheme pureBlackColor] colorWithAlphaComponent:0.5];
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
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, 330.0)];

    _heroView = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, w, 260.0)];
    _heroView.contentMode = UIViewContentModeScaleAspectFill;
    _heroView.clipsToBounds = YES;
    _heroView.backgroundColor = [SCTheme cardColor];
    CAGradientLayer *grad = [CAGradientLayer layer];
    grad.frame = _heroView.bounds;
    grad.colors = @[(id)[UIColor clearColor].CGColor, (id)[SCTheme backgroundColor].CGColor];
    grad.locations = @[@0.4, @1.0];
    [_heroView.layer addSublayer:grad];

    _nameLabel = [[UILabel alloc] init];
    _nameLabel.font = [UIFont systemFontOfSize:34.0 weight:UIFontWeightHeavy];
    _nameLabel.textColor = [SCTheme textPrimaryColor];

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
    [header addSubview:_followButton];
    [header addSubview:playBtn];

    [_nameLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(header).offset(SCMarginHorizontal);
        make.right.equalTo(header).offset(-SCMarginHorizontal);
        make.bottom.equalTo(_heroView).offset(-10.0);
    }];
    [_followButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(header).offset(SCMarginHorizontal);
        make.top.equalTo(_heroView.mas_bottom).offset(14.0);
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

- (void)refreshHeader {
    self.nameLabel.text = self.artist.name;
    [self.heroView sd_setImageWithURL:[SCURLHelper imageURLWithString:self.artist.avatarURL size:640]];
    BOOL followed = [[SCLibraryManager sharedManager] isArtistFollowed:self.artist.artistId];
    [self.followButton setTitle:(followed ? @"已关注" : @"关注") forState:UIControlStateNormal];
    [self.followButton setTitleColor:(followed ? [SCTheme brandGreenColor] : [SCTheme textPrimaryColor]) forState:UIControlStateNormal];
    self.followButton.layer.borderColor = (followed ? [SCTheme brandGreenColor] : [SCTheme textMutedColor]).CGColor;
}

- (void)loadArtist {
    __weak typeof(self) weakSelf = self;
    [SCMusicService fetchArtistDetailWithId:self.artist.artistId completion:^(SCArtistModel * _Nullable artist, NSArray<SCSongModel *> * _Nullable hotSongs, NSArray<SCAlbumModel *> * _Nullable albums, NSString * _Nullable fullDesc, NSError * _Nullable error) {
        if (error && hotSongs.count == 0) {
            [SCToast showMessage:error.localizedDescription];
            return;
        }
        if (artist) weakSelf.artist = artist;
        weakSelf.hotSongs = hotSongs.count > 10 ? [hotSongs subarrayWithRange:NSMakeRange(0, 10)] : (hotSongs ?: @[]);
        weakSelf.albums = albums ?: @[];
        weakSelf.bioText = fullDesc ?: @"";
        [weakSelf refreshHeader];
        [weakSelf.tableView reloadData];
    }];
}

- (void)handleBack { [self.navigationController popViewControllerAnimated:YES]; }
- (void)handlePlayHot { if (self.hotSongs.count > 0) [[SCMusicPlayerManager sharedManager] playSongs:self.hotSongs startIndex:0]; }
- (void)handleFollow {
    __weak typeof(self) weakSelf = self;
    [[SCLibraryManager sharedManager] toggleFollowArtist:self.artist completion:^(BOOL isFollowed) {
        [weakSelf refreshHeader];
        [SCToast showMessage:isFollowed ? @"已关注该艺人" : @"已取消关注"];
    }];
}

#pragma mark - UITableView

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 3; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return (NSInteger)self.hotSongs.count;
    if (section == 1) return (NSInteger)self.albums.count;
    return self.bioText.length > 0 ? 1 : 0;
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    UIView *v = [[UIView alloc] init];
    v.backgroundColor = [SCTheme backgroundColor];
    UILabel *l = [[UILabel alloc] init];
    l.font = [SCTheme sectionTitleFont];
    l.textColor = [SCTheme textPrimaryColor];
    l.text = (section == 0) ? @"热门歌曲" : (section == 1 ? @"专辑与单曲" : @"关于艺人");
    [v addSubview:l];
    [l mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(v).offset(SCMarginHorizontal);
        make.centerY.equalTo(v);
    }];
    return v;
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section { return 42.0; }

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 2) return UITableViewAutomaticDimension;
    return 64.0;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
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
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"AlbumCell" forIndexPath:indexPath];
    cell.backgroundColor = [UIColor clearColor];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    if (indexPath.section == 1) {
        SCAlbumModel *alb = self.albums[indexPath.row];
        cell.textLabel.text = alb.name;
        cell.textLabel.textColor = [SCTheme textPrimaryColor];
        cell.textLabel.font = [SCTheme bodyBoldFont];
        cell.textLabel.numberOfLines = 1;
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    } else {
        cell.textLabel.text = self.bioText;
        cell.textLabel.textColor = [SCTheme textSecondaryColor];
        cell.textLabel.font = [SCTheme subheadlineFont];
        cell.textLabel.numberOfLines = 8;
        cell.accessoryType = UITableViewCellAccessoryNone;
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 0) {
        [[SCMusicPlayerManager sharedManager] playSongs:self.hotSongs startIndex:indexPath.row];
    } else if (indexPath.section == 1) {
        SCAlbumDetailViewController *vc = [[SCAlbumDetailViewController alloc] initWithAlbum:self.albums[indexPath.row]];
        [self.navigationController pushViewController:vc animated:YES];
    }
}

@end
