//
//  SCSecondaryPages.m
//  SpotifyClone
//

#import "SCSecondaryPages.h"
#import "../Detail/SCPlaylistDetailViewController.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCURLHelper.h"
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

#pragma mark - SCProfileViewController（1:1 对照实机个人资料截图）

@interface SCProfileViewController () <UITableViewDataSource, UITableViewDelegate>

@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) CAGradientLayer *headerGradientLayer;
@property (nonatomic, strong) UILabel *avatarLabel;
@property (nonatomic, strong) UILabel *nameLabel;
@property (nonatomic, strong) UILabel *followStatsLabel;
@property (nonatomic, strong) UILabel *emptyPlaylistLabel;

@property (nonatomic, copy) NSArray<SCPlaylistModel *> *userPlaylists;
@property (nonatomic, assign) NSInteger followingCount;

@end

@implementation SCProfileViewController

- (UIStatusBarStyle)preferredStatusBarStyle {
    return UIStatusBarStyleLightContent;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme backgroundColor];
    self.userPlaylists = @[];

    [self setupTableView];
    [self setupBackButton];
    [self refreshProfile];

    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(refreshProfile) name:SCUserDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(refreshProfile) name:SCLibraryDidChangeNotification object:nil];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self refreshProfile];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)setupBackButton {
    UIButton *backBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:21.0 weight:UIImageSymbolWeightMedium];
    [backBtn setImage:[UIImage systemImageNamed:@"arrow.left" withConfiguration:cfg] forState:UIControlStateNormal];
    backBtn.tintColor = [SCTheme textPrimaryColor];
    [backBtn addTarget:self action:@selector(handleBack) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:backBtn];

    [backBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.view.mas_safeAreaLayoutGuideTop).offset(6.0);
        make.left.equalTo(self.view.mas_safeAreaLayoutGuideLeft).offset(10.0);
        make.size.mas_equalTo(CGSizeMake(40.0, 40.0));
    }];
}

- (void)setupTableView {
    _tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _tableView.backgroundColor = [SCTheme backgroundColor];
    _tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    _tableView.rowHeight = 68.0;
    _tableView.dataSource = self;
    _tableView.delegate = self;
    _tableView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    _tableView.contentInset = UIEdgeInsetsMake(0, 0, SCMiniPlayerHeight + 36.0, 0);
    _tableView.tableHeaderView = [self buildProfileHeaderView];
    [self.view addSubview:_tableView];

    [_tableView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.edges.equalTo(self.view);
    }];

    _emptyPlaylistLabel = [[UILabel alloc] init];
    _emptyPlaylistLabel.text = @"还没有自建歌单，点右上角「管理」新建一个吧";
    _emptyPlaylistLabel.font = [SCTheme subheadlineFont];
    _emptyPlaylistLabel.textColor = [SCTheme textSecondaryColor];
    _emptyPlaylistLabel.textAlignment = NSTextAlignmentCenter;
    _emptyPlaylistLabel.hidden = YES;
    [self.view addSubview:_emptyPlaylistLabel];
    [_emptyPlaylistLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.centerX.equalTo(self.view);
        make.top.equalTo(self.view).offset(400.0);
        make.left.equalTo(self.view).offset(28.0);
        make.right.equalTo(self.view).offset(-28.0);
    }];
}

- (UIView *)buildProfileHeaderView {
    CGFloat width = CGRectGetWidth(UIScreen.mainScreen.bounds);
    CGFloat safeTop = 54.0;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if ([scene isKindOfClass:[UIWindowScene class]]) {
            UIWindow *firstWin = ((UIWindowScene *)scene).windows.firstObject;
            if (firstWin && firstWin.safeAreaInsets.top > 0) {
                safeTop = firstWin.safeAreaInsets.top;
                break;
            }
        }
    }

    CGFloat headerH = safeTop + 266.0;
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, headerH)];
    header.backgroundColor = [SCTheme backgroundColor];

    // 1. 顶部主题色渐变背景（正式账号蓝渐变 / 游客暖棕渐变，平滑融至 #121212）
    _headerGradientLayer = [CAGradientLayer layer];
    _headerGradientLayer.frame = CGRectMake(0, 0, width, safeTop + 224.0);
    _headerGradientLayer.locations = @[@0.0, @0.62, @1.0];
    _headerGradientLayer.startPoint = CGPointMake(0.5, 0.0);
    _headerGradientLayer.endPoint = CGPointMake(0.5, 1.0);
    [header.layer addSublayer:_headerGradientLayer];

    // 2. 左侧 112x112 大圆头像 + 右侧粗体用户名 & 粉丝/关注数
    _avatarLabel = [[UILabel alloc] init];
    _avatarLabel.font = [UIFont systemFontOfSize:56.0 weight:UIFontWeightHeavy];
    _avatarLabel.textColor = [SCTheme pureBlackColor];
    _avatarLabel.textAlignment = NSTextAlignmentCenter;
    _avatarLabel.layer.cornerRadius = 56.0;
    _avatarLabel.clipsToBounds = YES;
    [header addSubview:_avatarLabel];

    _nameLabel = [[UILabel alloc] init];
    _nameLabel.font = [UIFont systemFontOfSize:26.0 weight:UIFontWeightBold];
    _nameLabel.textColor = [SCTheme textPrimaryColor];
    _nameLabel.numberOfLines = 2;
    [header addSubview:_nameLabel];

    _followStatsLabel = [[UILabel alloc] init];
    _followStatsLabel.font = [SCTheme subheadlineFont];
    _followStatsLabel.textColor = [SCTheme textSecondaryColor];
    [header addSubview:_followStatsLabel];

    // 3. 操作行：「编辑」描边胶囊 + 齿轮设置 + 竖三点更多
    UIButton *editBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [editBtn setTitle:@"编辑" forState:UIControlStateNormal];
    [editBtn setTitleColor:[SCTheme textPrimaryColor] forState:UIControlStateNormal];
    editBtn.titleLabel.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightBold];
    editBtn.layer.cornerRadius = 17.0;
    editBtn.layer.borderWidth = 1.0;
    editBtn.layer.borderColor = [[SCTheme textPrimaryColor] colorWithAlphaComponent:0.45].CGColor;
    editBtn.contentEdgeInsets = UIEdgeInsetsMake(0, 18.0, 0, 18.0);
    [editBtn addTarget:self action:@selector(handleEditNickname) forControlEvents:UIControlEventTouchUpInside];
    [header addSubview:editBtn];

    UIImageSymbolConfiguration *iconCfg = [UIImageSymbolConfiguration configurationWithPointSize:20.0 weight:UIImageSymbolWeightRegular];
    UIButton *settingsBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [settingsBtn setImage:[UIImage systemImageNamed:@"gearshape" withConfiguration:iconCfg] forState:UIControlStateNormal];
    settingsBtn.tintColor = [SCTheme textSecondaryColor];
    [settingsBtn addTarget:self action:@selector(handleOpenSettings) forControlEvents:UIControlEventTouchUpInside];
    [header addSubview:settingsBtn];

    UIButton *moreBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [moreBtn setImage:[UIImage systemImageNamed:@"ellipsis" withConfiguration:iconCfg] forState:UIControlStateNormal];
    moreBtn.tintColor = [SCTheme textSecondaryColor];
    moreBtn.transform = CGAffineTransformMakeRotation(M_PI_2);
    [moreBtn addTarget:self action:@selector(handleMoreActions) forControlEvents:UIControlEventTouchUpInside];
    [header addSubview:moreBtn];

    // 4. 「歌单」标题 + 右侧「✎ 管理」按钮
    UILabel *sectionTitle = [[UILabel alloc] init];
    sectionTitle.text = @"歌单";
    sectionTitle.font = [UIFont systemFontOfSize:20.0 weight:UIFontWeightBold];
    sectionTitle.textColor = [SCTheme textPrimaryColor];
    [header addSubview:sectionTitle];

    UIButton *manageBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    UIImageSymbolConfiguration *penCfg = [UIImageSymbolConfiguration configurationWithPointSize:14.0 weight:UIImageSymbolWeightMedium];
    [manageBtn setImage:[UIImage systemImageNamed:@"pencil" withConfiguration:penCfg] forState:UIControlStateNormal];
    [manageBtn setTitle:@"  管理" forState:UIControlStateNormal];
    manageBtn.tintColor = [SCTheme textPrimaryColor];
    [manageBtn setTitleColor:[SCTheme textPrimaryColor] forState:UIControlStateNormal];
    manageBtn.titleLabel.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightSemibold];
    [manageBtn addTarget:self action:@selector(handleManagePlaylists) forControlEvents:UIControlEventTouchUpInside];
    [header addSubview:manageBtn];

    [_avatarLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(header).offset(safeTop + 52.0);
        make.left.equalTo(header).offset(SCMarginHorizontal);
        make.size.mas_equalTo(CGSizeMake(112.0, 112.0));
    }];
    [_nameLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(_avatarLabel.mas_right).offset(16.0);
        make.right.equalTo(header).offset(-SCMarginHorizontal);
        make.bottom.equalTo(_avatarLabel.mas_centerY).offset(-2.0);
    }];
    [_followStatsLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.right.equalTo(_nameLabel);
        make.top.equalTo(_avatarLabel.mas_centerY).offset(6.0);
    }];
    [editBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_avatarLabel.mas_bottom).offset(20.0);
        make.left.equalTo(header).offset(SCMarginHorizontal);
        make.height.mas_equalTo(34.0);
    }];
    [settingsBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(editBtn.mas_right).offset(18.0);
        make.centerY.equalTo(editBtn);
        make.size.mas_equalTo(CGSizeMake(34.0, 34.0));
    }];
    [moreBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(settingsBtn.mas_right).offset(12.0);
        make.centerY.equalTo(editBtn);
        make.size.mas_equalTo(CGSizeMake(34.0, 34.0));
    }];
    [sectionTitle mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(header).offset(SCMarginHorizontal);
        make.bottom.equalTo(header).offset(-10.0);
    }];
    [manageBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(header).offset(-SCMarginHorizontal);
        make.centerY.equalTo(sectionTitle);
        make.height.mas_equalTo(32.0);
    }];

    return header;
}

- (void)refreshProfile {
    SCUserModel *u = [SCUserManager sharedManager].currentUser;
    BOOL isGuest = u.isGuest;
    UIColor *avatarBg = isGuest ? [SCTheme colorWithHex:0xB46B48 alpha:1.0] : [SCTheme colorWithHex:0x509BF5 alpha:1.0];
    UIColor *topGrad  = isGuest ? [SCTheme colorWithHex:0x6B3D25 alpha:1.0] : [SCTheme colorWithHex:0x3C6DA8 alpha:1.0];
    UIColor *midGrad  = isGuest ? [SCTheme colorWithHex:0x331E14 alpha:1.0] : [SCTheme colorWithHex:0x1E334D alpha:1.0];

    self.avatarLabel.text = u ? [u avatarInitial] : @"G";
    self.avatarLabel.backgroundColor = avatarBg;
    self.nameLabel.text = u.nickname.length > 0 ? u.nickname : @"游客";
    self.headerGradientLayer.colors = @[
        (id)topGrad.CGColor,
        (id)midGrad.CGColor,
        (id)[SCTheme backgroundColor].CGColor
    ];

    __weak typeof(self) weakSelf = self;
    [[SCLibraryManager sharedManager] fetchFavoritesByType:SCFavoriteTargetArtist completion:^(NSArray<SCFavoriteRecord *> *artists) {
        weakSelf.followingCount = (NSInteger)artists.count;
        [weakSelf updateFollowStatsText];
    }];

    [[SCLibraryManager sharedManager] fetchUserPlaylistsWithCompletion:^(NSArray<SCPlaylistModel *> *pls) {
        weakSelf.userPlaylists = pls ?: @[];
        weakSelf.emptyPlaylistLabel.hidden = (weakSelf.userPlaylists.count > 0);
        [weakSelf.tableView reloadData];
    }];
}

- (void)updateFollowStatsText {
    NSDictionary *boldWhite = @{
        NSFontAttributeName: [UIFont systemFontOfSize:13.5 weight:UIFontWeightBold],
        NSForegroundColorAttributeName: [SCTheme textPrimaryColor]
    };
    NSDictionary *mutedGray = @{
        NSFontAttributeName: [UIFont systemFontOfSize:13.5 weight:UIFontWeightRegular],
        NSForegroundColorAttributeName: [SCTheme textSecondaryColor]
    };
    NSMutableAttributedString *attr = [[NSMutableAttributedString alloc] init];
    [attr appendAttributedString:[[NSAttributedString alloc] initWithString:@"0" attributes:boldWhite]];
    [attr appendAttributedString:[[NSAttributedString alloc] initWithString:@" 位粉丝 · " attributes:mutedGray]];
    [attr appendAttributedString:[[NSAttributedString alloc] initWithString:[NSString stringWithFormat:@"%ld", (long)self.followingCount] attributes:boldWhite]];
    [attr appendAttributedString:[[NSAttributedString alloc] initWithString:@" 关注" attributes:mutedGray]];
    self.followStatsLabel.attributedText = attr;
}

#pragma mark - Actions

- (void)handleBack { [self.navigationController popViewControllerAnimated:YES]; }

- (void)handleOpenSettings {
    if (self.onOpenSettingsTap) {
        self.onOpenSettingsTap();
    } else {
        [self.navigationController pushViewController:[[SCSettingsViewController alloc] init] animated:YES];
    }
}

- (void)handleEditNickname {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"编辑个人资料" message:@"修改你的显示名称" preferredStyle:UIAlertControllerStyleAlert];
    alert.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.text = [SCUserManager sharedManager].currentUser.nickname;
        tf.placeholder = @"输入新昵称";
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        NSString *name = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (name.length > 0) {
            [[SCUserManager sharedManager] updateNickname:name completion:^(BOOL ok) {
                [weakSelf refreshProfile];
                [SCToast showMessage:@"个人资料已更新"];
            }];
        }
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)handleMoreActions {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:self.nameLabel.text message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    sheet.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    __weak typeof(self) weakSelf = self;
    [sheet addAction:[UIAlertAction actionWithTitle:@"编辑个人资料" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        [weakSelf handleEditNickname];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"分享个人资料" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        NSString *text = [NSString stringWithFormat:@"来看看 %@ 在 SpotifyClone 上的音乐主页", weakSelf.nameLabel.text ?: @"我"];
        UIActivityViewController *vc = [[UIActivityViewController alloc] initWithActivityItems:@[text] applicationActivities:nil];
        [weakSelf presentViewController:vc animated:YES completion:nil];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)handleManagePlaylists {
    __weak typeof(self) weakSelf = self;
    [SCSongActionHelper presentCreatePlaylistAlertFromViewController:self completion:^(SCPlaylistModel * _Nullable created) {
        if (created) {
            [weakSelf refreshProfile];
            SCPlaylistDetailViewController *detail = [[SCPlaylistDetailViewController alloc] initWithPlaylist:created];
            [weakSelf.navigationController pushViewController:detail animated:YES];
        }
    }];
}

- (void)handlePlaylistRowMore:(UIButton *)sender {
    NSInteger row = sender.tag;
    if (row < 0 || row >= (NSInteger)self.userPlaylists.count) return;
    SCPlaylistModel *pl = self.userPlaylists[row];

    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:pl.name message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    sheet.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    __weak typeof(self) weakSelf = self;
    [sheet addAction:[UIAlertAction actionWithTitle:@"重命名歌单" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        UIAlertController *rename = [UIAlertController alertControllerWithTitle:@"重命名歌单" message:nil preferredStyle:UIAlertControllerStyleAlert];
        rename.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
        [rename addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.text = pl.name; }];
        [rename addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
        [rename addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *ac) {
            NSString *n = [rename.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (n.length > 0) {
                [[SCLibraryManager sharedManager] renamePlaylist:pl toName:n completion:^(BOOL ok) {
                    [weakSelf refreshProfile];
                    [SCToast showMessage:@"歌单名称已更新"];
                }];
            }
        }]];
        [weakSelf presentViewController:rename animated:YES completion:nil];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"分享歌单" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        NSString *text = [NSString stringWithFormat:@"推荐我的歌单：《%@》", pl.name];
        UIActivityViewController *vc = [[UIActivityViewController alloc] initWithActivityItems:@[text] applicationActivities:nil];
        [weakSelf presentViewController:vc animated:YES completion:nil];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"删除歌单" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *a) {
        [[SCLibraryManager sharedManager] deletePlaylistWithId:pl.playlistId completion:^(BOOL ok) {
            [weakSelf refreshProfile];
            [SCToast showMessage:@"已删除歌单"];
        }];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:sheet animated:YES completion:nil];
}

#pragma mark - UITableViewDataSource & Delegate

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.userPlaylists.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"ProfilePlaylistCell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"ProfilePlaylistCell"];
        cell.backgroundColor = [UIColor clearColor];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;

        UIImageView *iv = [[UIImageView alloc] init];
        iv.tag = 701;
        iv.backgroundColor = [SCTheme cardColor];
        iv.layer.cornerRadius = 4.0;
        iv.clipsToBounds = YES;

        UILabel *titleLbl = [[UILabel alloc] init];
        titleLbl.tag = 702;
        titleLbl.font = [UIFont systemFontOfSize:16.0 weight:UIFontWeightSemibold];
        titleLbl.textColor = [SCTheme textPrimaryColor];

        UILabel *subLbl = [[UILabel alloc] init];
        subLbl.tag = 703;
        subLbl.font = [SCTheme subheadlineFont];
        subLbl.textColor = [SCTheme textSecondaryColor];

        UIButton *moreBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        moreBtn.tag = 704;
        [moreBtn setImage:[UIImage systemImageNamed:@"ellipsis"] forState:UIControlStateNormal];
        moreBtn.tintColor = [SCTheme textSecondaryColor];
        moreBtn.transform = CGAffineTransformMakeRotation(M_PI_2);
        [moreBtn addTarget:self action:@selector(handlePlaylistRowMore:) forControlEvents:UIControlEventTouchUpInside];

        [cell.contentView addSubview:iv];
        [cell.contentView addSubview:titleLbl];
        [cell.contentView addSubview:subLbl];
        [cell.contentView addSubview:moreBtn];

        [iv mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(cell.contentView).offset(SCMarginHorizontal);
            make.centerY.equalTo(cell.contentView);
            make.size.mas_equalTo(CGSizeMake(52.0, 52.0));
        }];
        [moreBtn mas_makeConstraints:^(MASConstraintMaker *make) {
            make.right.equalTo(cell.contentView).offset(-10.0);
            make.centerY.equalTo(cell.contentView);
            make.size.mas_equalTo(CGSizeMake(36.0, 36.0));
        }];
        [titleLbl mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(iv.mas_right).offset(12.0);
            make.right.equalTo(moreBtn.mas_left).offset(-8.0);
            make.bottom.equalTo(cell.contentView.mas_centerY).offset(-1.0);
        }];
        [subLbl mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.right.equalTo(titleLbl);
            make.top.equalTo(cell.contentView.mas_centerY).offset(2.0);
        }];
    }

    SCPlaylistModel *pl = self.userPlaylists[indexPath.row];
    UIImageView *iv = [cell.contentView viewWithTag:701];
    UILabel *titleLbl = [cell.contentView viewWithTag:702];
    UILabel *subLbl = [cell.contentView viewWithTag:703];
    UIButton *moreBtn = [cell.contentView viewWithTag:704];
    moreBtn.tag = indexPath.row;

    titleLbl.text = pl.name;
    subLbl.text = pl.trackCount > 0 ? [NSString stringWithFormat:@"0 个人收藏 · %ld 首歌曲", (long)pl.trackCount] : @"0 个人收藏";

    if (pl.coverURL.length > 0) {
        iv.contentMode = UIViewContentModeScaleAspectFill;
        [iv sd_setImageWithURL:[SCURLHelper imageURLWithString:pl.coverURL size:160]];
    } else {
        iv.contentMode = UIViewContentModeCenter;
        UIImageSymbolConfiguration *mCfg = [UIImageSymbolConfiguration configurationWithPointSize:24.0 weight:UIImageSymbolWeightRegular];
        iv.image = [UIImage systemImageNamed:@"music.note" withConfiguration:mCfg];
        iv.tintColor = [SCTheme textSecondaryColor];
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    SCPlaylistModel *pl = self.userPlaylists[indexPath.row];
    [self.navigationController pushViewController:[[SCPlaylistDetailViewController alloc] initWithPlaylist:pl] animated:YES];
}

@end
