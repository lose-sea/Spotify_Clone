//
//  SCSecondaryPages.m
//  SpotifyClone
//

#import "SCSecondaryPages.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCToast.h"
#import "../../Services/SCAPIConstants.h"
#import "../../Managers/SCUserManager.h"
#import "../../Managers/SCLibraryManager.h"
#import "../../Managers/SCMusicPlayerManager.h"
#import "../../Managers/SCDownloadManager.h"
#import "../../Views/Common/SCSongTableViewCell.h"
#import <Masonry/Masonry.h>
#import <SDWebImage/SDWebImage.h>

#pragma mark - SCRecentPlayViewController

@interface SCRecentPlayViewController () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, copy) NSArray<SCSongModel *> *songs;
@property (nonatomic, strong) UILabel *emptyLabel;
@end

@implementation SCRecentPlayViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme backgroundColor];
    self.songs = @[];

    UIButton *backBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [backBtn setImage:[UIImage systemImageNamed:@"chevron.left"] forState:UIControlStateNormal];
    backBtn.tintColor = [SCTheme textPrimaryColor];
    [backBtn addTarget:self action:@selector(handleBack) forControlEvents:UIControlEventTouchUpInside];

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.text = @"最近播放";
    titleLabel.font = [SCTheme pageTitleFont];
    titleLabel.textColor = [SCTheme textPrimaryColor];

    _tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _tableView.backgroundColor = [UIColor clearColor];
    _tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    _tableView.rowHeight = 64.0;
    _tableView.dataSource = self;
    _tableView.delegate = self;
    _tableView.contentInset = UIEdgeInsetsMake(0, 0, SCMiniPlayerHeight + 24.0, 0);
    [_tableView registerClass:[SCSongTableViewCell class] forCellReuseIdentifier:@"SongCell"];

    _emptyLabel = [[UILabel alloc] init];
    _emptyLabel.text = @"还没有播放记录，快去主页点一首歌试试";
    _emptyLabel.font = [SCTheme subheadlineFont];
    _emptyLabel.textColor = [SCTheme textSecondaryColor];

    [self.view addSubview:backBtn];
    [self.view addSubview:titleLabel];
    [self.view addSubview:_tableView];
    [self.view addSubview:_emptyLabel];

    [backBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.view.mas_safeAreaLayoutGuideTop).offset(8.0);
        make.left.equalTo(self.view.mas_safeAreaLayoutGuideLeft).offset(8.0);
        make.size.mas_equalTo(CGSizeMake(40.0, 40.0));
    }];
    [titleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.centerY.equalTo(backBtn);
        make.left.equalTo(backBtn.mas_right).offset(6.0);
    }];
    [_tableView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(backBtn.mas_bottom).offset(12.0);
        make.left.right.bottom.equalTo(self.view);
    }];
    [_emptyLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.center.equalTo(_tableView);
    }];

    __weak typeof(self) weakSelf = self;
    [[SCLibraryManager sharedManager] fetchPlayHistoryWithLimit:50 completion:^(NSArray<SCSongModel *> *songs) {
        weakSelf.songs = songs;
        weakSelf.emptyLabel.hidden = (songs.count > 0);
        [weakSelf.tableView reloadData];
    }];
}

- (void)handleBack { [self.navigationController popViewControllerAnimated:YES]; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return (NSInteger)self.songs.count; }

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    SCSongTableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"SongCell" forIndexPath:indexPath];
    SCSongModel *song = self.songs[indexPath.row];
    NSString *playingId = [SCMusicPlayerManager sharedManager].currentSong.songId;
    BOOL isOffline = ([[SCDownloadManager sharedManager] localAudioURLForSongId:song.songId] != nil);
    [cell configureWithSong:song index:0 isCurrentPlaying:[playingId isEqualToString:song.songId] isOffline:isOffline];
    __weak typeof(self) weakSelf = self;
    cell.onMoreTap = ^{ [SCSongActionHelper presentActionsForSong:song fromViewController:weakSelf removablePlaylistId:nil onUpdated:nil]; };
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [[SCMusicPlayerManager sharedManager] playSongs:self.songs startIndex:indexPath.row];
}

@end

#pragma mark - SCSettingsViewController

@interface SCSettingsViewController () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, copy) NSArray<NSDictionary *> *rows;
@end

@implementation SCSettingsViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme backgroundColor];

    UIButton *backBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [backBtn setImage:[UIImage systemImageNamed:@"chevron.left"] forState:UIControlStateNormal];
    backBtn.tintColor = [SCTheme textPrimaryColor];
    [backBtn addTarget:self action:@selector(handleBack) forControlEvents:UIControlEventTouchUpInside];

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.text = @"设置和隐私";
    titleLabel.font = [SCTheme pageTitleFont];
    titleLabel.textColor = [SCTheme textPrimaryColor];

    _tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _tableView.backgroundColor = [UIColor clearColor];
    _tableView.separatorColor = [SCTheme separatorColor];
    _tableView.rowHeight = 60.0;
    _tableView.dataSource = self;
    _tableView.delegate = self;

    [self.view addSubview:backBtn];
    [self.view addSubview:titleLabel];
    [self.view addSubview:_tableView];

    [backBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.view.mas_safeAreaLayoutGuideTop).offset(8.0);
        make.left.equalTo(self.view.mas_safeAreaLayoutGuideLeft).offset(8.0);
        make.size.mas_equalTo(CGSizeMake(40.0, 40.0));
    }];
    [titleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.centerY.equalTo(backBtn);
        make.left.equalTo(backBtn.mas_right).offset(6.0);
    }];
    [_tableView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(backBtn.mas_bottom).offset(12.0);
        make.left.right.bottom.equalTo(self.view);
    }];

    [self reloadRows];
}

- (void)reloadRows {
    SCUserModel *u = [SCUserManager sharedManager].currentUser;
    NSUInteger imgSize = [[SDImageCache sharedImageCache] totalDiskSize];
    NSString *cacheStr = [NSString stringWithFormat:@"%.1f MB（点击清理）", imgSize / (1024.0 * 1024.0)];
    self.rows = @[
        @{@"title": @"当前账号", @"detail": u.isGuest ? @"游客模式（本地数据退出后保留）" : (u.email ?: @"未登录"), @"id": @"account"},
        @{@"title": @"本地网易云 API 地址", @"detail": [SCAPIConstants baseURLString], @"id": @"api"},
        @{@"title": @"主题外观", @"detail": @"Spotify 原生深色主题（#121212）", @"id": @"theme"},
        @{@"title": @"清理图片缓存", @"detail": cacheStr, @"id": @"cache"},
        @{@"title": @"关于 SpotifyClone", @"detail": @"v1.0 · Objective-C + Masonry + WCDB + AVPlayer", @"id": @"about"},
        @{@"title": @"退出登录", @"detail": @"切换其他账号或游客登录", @"id": @"logout"}
    ];
    [self.tableView reloadData];
}

- (void)handleBack { [self.navigationController popViewControllerAnimated:YES]; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return (NSInteger)self.rows.count; }

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"SetCell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"SetCell"];
        cell.backgroundColor = [UIColor clearColor];
        cell.textLabel.font = [SCTheme bodyBoldFont];
        cell.detailTextLabel.font = [SCTheme captionFont];
        cell.detailTextLabel.textColor = [SCTheme textSecondaryColor];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    }
    NSDictionary *item = self.rows[indexPath.row];
    cell.textLabel.text = item[@"title"];
    cell.textLabel.textColor = [item[@"id"] isEqualToString:@"logout"] ? [SCTheme errorColor] : [SCTheme textPrimaryColor];
    cell.detailTextLabel.text = item[@"detail"];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    NSString *rowId = self.rows[indexPath.row][@"id"];
    if ([rowId isEqualToString:@"cache"]) {
        __weak typeof(self) weakSelf = self;
        [[SDImageCache sharedImageCache] clearDiskOnCompletion:^{
            [SCToast showMessage:@"已清理封面图片缓存"];
            [weakSelf reloadRows];
        }];
    } else if ([rowId isEqualToString:@"logout"]) {
        if (self.onLogoutTap) self.onLogoutTap();
    }
}

@end

#pragma mark - SCProfileViewController

@interface SCProfileViewController ()
@property (nonatomic, strong) UILabel *avatarLabel;
@property (nonatomic, strong) UILabel *nameLabel;
@property (nonatomic, strong) UILabel *emailLabel;
@property (nonatomic, strong) UILabel *statsLabel;
@end

@implementation SCProfileViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme backgroundColor];

    UIButton *backBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [backBtn setImage:[UIImage systemImageNamed:@"chevron.left"] forState:UIControlStateNormal];
    backBtn.tintColor = [SCTheme textPrimaryColor];
    [backBtn addTarget:self action:@selector(handleBack) forControlEvents:UIControlEventTouchUpInside];

    _avatarLabel = [[UILabel alloc] init];
    _avatarLabel.font = [UIFont systemFontOfSize:42.0 weight:UIFontWeightBold];
    _avatarLabel.textColor = [SCTheme pureBlackColor];
    _avatarLabel.textAlignment = NSTextAlignmentCenter;
    _avatarLabel.layer.cornerRadius = 52.0;
    _avatarLabel.clipsToBounds = YES;

    _nameLabel = [[UILabel alloc] init];
    _nameLabel.font = [SCTheme heroTitleFont];
    _nameLabel.textColor = [SCTheme textPrimaryColor];
    _nameLabel.textAlignment = NSTextAlignmentCenter;

    _emailLabel = [[UILabel alloc] init];
    _emailLabel.font = [SCTheme subheadlineFont];
    _emailLabel.textColor = [SCTheme textSecondaryColor];
    _emailLabel.textAlignment = NSTextAlignmentCenter;

    _statsLabel = [[UILabel alloc] init];
    _statsLabel.font = [SCTheme bodyFont];
    _statsLabel.textColor = [SCTheme textPrimaryColor];
    _statsLabel.textAlignment = NSTextAlignmentCenter;
    _statsLabel.numberOfLines = 2;

    UIButton *editBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [editBtn setTitle:@"修改昵称" forState:UIControlStateNormal];
    [editBtn setTitleColor:[SCTheme textPrimaryColor] forState:UIControlStateNormal];
    editBtn.titleLabel.font = [SCTheme subheadlineBoldFont];
    editBtn.layer.cornerRadius = 18.0;
    editBtn.layer.borderWidth = 1.0;
    editBtn.layer.borderColor = [SCTheme textMutedColor].CGColor;
    [editBtn addTarget:self action:@selector(handleEditNickname) forControlEvents:UIControlEventTouchUpInside];

    [self.view addSubview:backBtn];
    [self.view addSubview:_avatarLabel];
    [self.view addSubview:_nameLabel];
    [self.view addSubview:_emailLabel];
    [self.view addSubview:_statsLabel];
    [self.view addSubview:editBtn];

    [backBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.view.mas_safeAreaLayoutGuideTop).offset(8.0);
        make.left.equalTo(self.view.mas_safeAreaLayoutGuideLeft).offset(8.0);
        make.size.mas_equalTo(CGSizeMake(40.0, 40.0));
    }];
    [_avatarLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(backBtn.mas_bottom).offset(28.0);
        make.centerX.equalTo(self.view);
        make.size.mas_equalTo(CGSizeMake(104.0, 104.0));
    }];
    [_nameLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_avatarLabel.mas_bottom).offset(16.0);
        make.left.equalTo(self.view).offset(24.0);
        make.right.equalTo(self.view).offset(-24.0);
    }];
    [_emailLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_nameLabel.mas_bottom).offset(6.0);
        make.left.right.equalTo(_nameLabel);
    }];
    [editBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_emailLabel.mas_bottom).offset(20.0);
        make.centerX.equalTo(self.view);
        make.size.mas_equalTo(CGSizeMake(120.0, 36.0));
    }];
    [_statsLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(editBtn.mas_bottom).offset(28.0);
        make.left.right.equalTo(_nameLabel);
    }];

    [self refreshProfile];
}

- (void)refreshProfile {
    SCUserModel *u = [SCUserManager sharedManager].currentUser;
    self.avatarLabel.text = u ? [u avatarInitial] : @"G";
    self.avatarLabel.backgroundColor = u.isGuest ? [SCTheme colorWithHex:0xB46B48 alpha:1.0] : [SCTheme colorWithHex:0x509BF5 alpha:1.0];
    self.nameLabel.text = u.nickname ?: @"游客";
    self.emailLabel.text = u.isGuest ? @"游客模式 · 本地数据已持久化" : (u.email ?: @"");

    __weak typeof(self) weakSelf = self;
    [[SCLibraryManager sharedManager] fetchLikedSongsWithCompletion:^(NSArray<SCSongModel *> *liked) {
        [[SCLibraryManager sharedManager] fetchUserPlaylistsWithCompletion:^(NSArray<SCPlaylistModel *> *pls) {
            weakSelf.statsLabel.text = [NSString stringWithFormat:@"%ld 首喜欢的歌曲  ·  %ld 个自建歌单", (long)liked.count, (long)pls.count];
        }];
    }];
}

- (void)handleBack { [self.navigationController popViewControllerAnimated:YES]; }

- (void)handleEditNickname {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"修改昵称" message:nil preferredStyle:UIAlertControllerStyleAlert];
    alert.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.text = [SCUserManager sharedManager].currentUser.nickname;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        NSString *name = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (name.length > 0) {
            [[SCUserManager sharedManager] updateNickname:name completion:^(BOOL ok) {
                [weakSelf refreshProfile];
                [SCToast showMessage:@"昵称已更新"];
            }];
        }
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end
