//
//  SCSecondaryPages.m
//  SpotifyClone
//
//  架构层级：MVC - Controller 层（侧边抽屉二级功能页面集合）。
//  包含三个轻量级独立页面控制器：
//  1. SCRecentPlayViewController：最近播放历史列表（读取 WCDB 按 userId 隔离的最近 50 条播放记录，支持整队列续播）。
//  2. SCSettingsViewController：设置和隐私页面（展示当前账号/API 地址/缓存体积，支持异步清理 SDWebImage 磁盘缓存及回调触发登出）。
//  3. SCProfileViewController：个人资料页（1:1 对照实机截图：自定义渐变头部、游客/正式账号双色调切换、
//     WCDB 自建歌单 CRUD、`0 位粉丝 · N 关注` 富文本拼装、以及齿轮回调跨路由跳转设置页）。
//

#import "SCSecondaryPages.h"
#import "SCAvatarMediaViewControllers.h"
#import "../Detail/SCPlaylistDetailViewController.h"
#import "../Download/SCDownloadViewController.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCURLHelper.h"
#import "../../Utils/SCToast.h"
#import "../../Services/SCAPIConstants.h"
#import "../../Services/SCSocialAPIClient.h"
#import "../../Managers/SCUserManager.h"
#import "../../Managers/SCLibraryManager.h"
#import "../../Managers/SCMusicPlayerManager.h"
#import "../../Managers/SCDownloadManager.h"
#import "../../Views/Common/SCSongTableViewCell.h"
#import <Masonry/Masonry.h>
#import <SDWebImage/SDWebImage.h>
#import <PhotosUI/PhotosUI.h>

#pragma mark - SCRecentPlayViewController

@interface SCRecentPlayViewController () <UITableViewDataSource, UITableViewDelegate>
/// 最近播放曲目列表（复用 SCSongTableViewCell）。
@property (nonatomic, strong) UITableView *tableView;
/// 最近播放数据源，使用 copy 保护内部不可变性。
@property (nonatomic, copy) NSArray<SCSongModel *> *songs;
/// 无播放记录时的居中引导提示。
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
    // 底部留出 MiniPlayer 高度，确保末尾歌曲不被全局迷你播放条遮挡。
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

    // 异步从 WCDB 查询当前用户的最近 50 条播放历史，回调在主线程更新 UI；使用 __weak 防止循环引用。
    __weak typeof(self) weakSelf = self;
    [[SCLibraryManager sharedManager] fetchPlayHistoryWithLimit:50 completion:^(NSArray<SCSongModel *> *songs) {
        weakSelf.songs = songs;
        weakSelf.emptyLabel.hidden = (songs.count > 0);
        [weakSelf.tableView reloadData];
    }];
}

/// 返回上一级页面。
- (void)handleBack { [self.navigationController popViewControllerAnimated:YES]; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return (NSInteger)self.songs.count; }

/// 渲染最近播放歌曲行，标注当前正播高亮与本地离线缓存状态，并绑定“更多”操作弹窗回调。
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

/// 点击任意最近播放歌曲时，以整份历史列表为队列从选中行开始播放。
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [[SCMusicPlayerManager sharedManager] playSongs:self.songs startIndex:indexPath.row];
}

@end

#pragma mark - SCSettingsViewController

/// 设置页「账号与切换」专用单元格（支持已添加账号行与「+ 添加账号」入口行，Masonry 约束仅创建一次）。
@interface SCSettingsAccountCell : UITableViewCell
@property (nonatomic, strong) UILabel *avatarLabel;
@property (nonatomic, strong) UIImageView *avatarImageView;
@property (nonatomic, strong) UIView *plusCircle;
@property (nonatomic, strong) UILabel *nameLabel;
@property (nonatomic, strong) UILabel *subLabel;
@property (nonatomic, strong) UIImageView *trailingIcon;

- (void)configureWithAccount:(SCUserModel *)account isCurrent:(BOOL)isCurrent;
- (void)configureAsAddAccount;
@end

@implementation SCSettingsAccountCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.selectionStyle = UITableViewCellSelectionStyleNone;

        _avatarLabel = [[UILabel alloc] init];
        _avatarLabel.font = [UIFont systemFontOfSize:16.0 weight:UIFontWeightBold];
        _avatarLabel.textColor = [SCTheme textPrimaryColor];
        _avatarLabel.textAlignment = NSTextAlignmentCenter;
        _avatarLabel.layer.cornerRadius = 19.0;
        _avatarLabel.clipsToBounds = YES;

        _avatarImageView = [[UIImageView alloc] init];
        _avatarImageView.contentMode = UIViewContentModeScaleAspectFill;
        _avatarImageView.layer.cornerRadius = 19.0;
        _avatarImageView.clipsToBounds = YES;
        _avatarImageView.hidden = YES;

        _plusCircle = [[UIView alloc] init];
        _plusCircle.backgroundColor = [SCTheme cardColor];
        _plusCircle.layer.cornerRadius = 19.0;
        _plusCircle.hidden = YES;
        UIImageView *plusIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"plus"]];
        plusIcon.tintColor = [SCTheme textPrimaryColor];
        [_plusCircle addSubview:plusIcon];

        _nameLabel = [[UILabel alloc] init];
        _nameLabel.font = [SCTheme bodyBoldFont];
        _nameLabel.textColor = [SCTheme textPrimaryColor];

        _subLabel = [[UILabel alloc] init];
        _subLabel.font = [SCTheme captionFont];
        _subLabel.textColor = [SCTheme textSecondaryColor];

        _trailingIcon = [[UIImageView alloc] init];
        _trailingIcon.contentMode = UIViewContentModeScaleAspectFit;

        [self.contentView addSubview:_avatarLabel];
        [self.contentView addSubview:_avatarImageView];
        [self.contentView addSubview:_plusCircle];
        [self.contentView addSubview:_nameLabel];
        [self.contentView addSubview:_subLabel];
        [self.contentView addSubview:_trailingIcon];

        [_avatarLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(self.contentView).offset(SCMarginHorizontal);
            make.centerY.equalTo(self.contentView);
            make.size.mas_equalTo(CGSizeMake(38.0, 38.0));
        }];
        [_avatarImageView mas_makeConstraints:^(MASConstraintMaker *make) { make.edges.equalTo(_avatarLabel); }];
        [_plusCircle mas_makeConstraints:^(MASConstraintMaker *make) { make.edges.equalTo(_avatarLabel); }];
        [plusIcon mas_makeConstraints:^(MASConstraintMaker *make) {
            make.center.equalTo(_plusCircle);
            make.size.mas_equalTo(CGSizeMake(16.0, 16.0));
        }];
        [_trailingIcon mas_makeConstraints:^(MASConstraintMaker *make) {
            make.right.equalTo(self.contentView).offset(-SCMarginHorizontal);
            make.centerY.equalTo(self.contentView);
            make.size.mas_equalTo(CGSizeMake(18.0, 18.0));
        }];
        [_nameLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(_avatarLabel.mas_right).offset(12.0);
            make.right.equalTo(_trailingIcon.mas_left).offset(-10.0);
            make.bottom.equalTo(self.contentView.mas_centerY).offset(-1.0);
        }];
        [_subLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.right.equalTo(_nameLabel);
            make.top.equalTo(self.contentView.mas_centerY).offset(2.0);
        }];
    }
    return self;
}

- (void)configureWithAccount:(SCUserModel *)account isCurrent:(BOOL)isCurrent {
    _plusCircle.hidden = YES;
    UIImage *avatarImg = [[SCUserManager sharedManager] avatarImageForUserId:account.userId];
    if (avatarImg) {
        _avatarImageView.image = avatarImg;
        _avatarImageView.hidden = NO;
        _avatarLabel.hidden = YES;
    } else {
        _avatarImageView.image = nil;
        _avatarImageView.hidden = YES;
        _avatarLabel.hidden = NO;
        _avatarLabel.text = [account avatarInitial];
        _avatarLabel.backgroundColor = account.isGuest ? [SCTheme colorWithHex:0xB46B48 alpha:1.0] : [SCTheme colorWithHex:0x509BF5 alpha:1.0];
    }

    _nameLabel.text = account.nickname.length > 0 ? account.nickname : (account.isGuest ? @"游客 (Guest)" : account.userId);
    if (isCurrent) {
        _subLabel.text = account.isGuest ? @"当前使用中 · 游客模式（数据保留）" : @"当前使用中";
        _subLabel.textColor = [SCTheme brandGreenColor];
        _trailingIcon.image = [UIImage systemImageNamed:@"checkmark.circle.fill"];
        _trailingIcon.tintColor = [SCTheme brandGreenColor];
    } else {
        _subLabel.text = account.isGuest ? @"游客身份 · 点击切换" : @"点击切换账号";
        _subLabel.textColor = [SCTheme textSecondaryColor];
        _trailingIcon.image = [UIImage systemImageNamed:@"arrow.left.arrow.right"];
        _trailingIcon.tintColor = [SCTheme textSecondaryColor];
    }
}

- (void)configureAsAddAccount {
    _avatarLabel.hidden = YES;
    _avatarImageView.hidden = YES;
    _plusCircle.hidden = NO;
    _nameLabel.text = @"添加账号";
    _subLabel.text = @"登录或注册新账号，支持一键切换";
    _subLabel.textColor = [SCTheme textSecondaryColor];
    _trailingIcon.image = [UIImage systemImageNamed:@"chevron.right"];
    _trailingIcon.tintColor = [SCTheme textMutedColor];
}

@end

@interface SCSettingsViewController () <UITableViewDataSource, UITableViewDelegate>
/// 设置项分组列表。
@property (nonatomic, strong) UITableView *tableView;
/// 本地已保存可切换的账号列表（含当前账号）。
@property (nonatomic, copy) NSArray<SCUserModel *> *savedAccounts;
/// 结构化设置项数组，每项为包含 title / detail / id 的字典。
@property (nonatomic, copy) NSArray<NSDictionary *> *rows;
@end

@implementation SCSettingsViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme backgroundColor];
    self.savedAccounts = @[];

    UIButton *backBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [backBtn setImage:[UIImage systemImageNamed:@"chevron.left"] forState:UIControlStateNormal];
    backBtn.tintColor = [SCTheme textPrimaryColor];
    [backBtn addTarget:self action:@selector(handleBack) forControlEvents:UIControlEventTouchUpInside];

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.text = @"设置和隐私";
    titleLabel.font = [SCTheme pageTitleFont];
    titleLabel.textColor = [SCTheme textPrimaryColor];

    _tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStyleGrouped];
    _tableView.backgroundColor = [UIColor clearColor];
    _tableView.separatorColor = [SCTheme separatorColor];
    _tableView.dataSource = self;
    _tableView.delegate = self;
    _tableView.contentInset = UIEdgeInsetsMake(0, 0, SCMiniPlayerHeight + 24.0, 0);
    [_tableView registerClass:[SCSettingsAccountCell class] forCellReuseIdentifier:@"AccountCell"];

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
        make.top.equalTo(backBtn.mas_bottom).offset(8.0);
        make.left.right.bottom.equalTo(self.view);
    }];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadRows) name:SCUserDidChangeNotification object:nil];
    [self reloadRows];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

/// 汇总已添加账号列表、API 地址及 SDWebImage 磁盘缓存占用，刷新列表。
- (void)reloadRows {
    NSUInteger imgSize = [[SDImageCache sharedImageCache] totalDiskSize];
    NSString *cacheStr = [NSString stringWithFormat:@"%.1f MB（点击清理）", imgSize / (1024.0 * 1024.0)];
    self.rows = @[
        @{@"title": @"本地网易云 API 地址", @"detail": [SCAPIConstants baseURLString], @"id": @"api"},
        @{@"title": @"Go 社交后端地址（点击修改）", @"detail": [SCSocialAPIClient baseURLString], @"id": @"social_api"},
        @{@"title": @"主题外观", @"detail": @"Spotify 原生深色主题（#121212）", @"id": @"theme"},
        @{@"title": @"清理图片缓存", @"detail": cacheStr, @"id": @"cache"},
        @{@"title": @"关于 SpotifyClone", @"detail": @"v1.0 · Objective-C + Masonry + WCDB + AVPlayer", @"id": @"about"},
        @{@"title": @"退出登录", @"detail": @"退出当前账号（保留其他已添加账号）", @"id": @"logout"}
    ];
    [self.tableView reloadData];

    __weak typeof(self) weakSelf = self;
    [[SCUserManager sharedManager] fetchSavedAccountsWithCompletion:^(NSArray<SCUserModel *> *accounts) {
        weakSelf.savedAccounts = accounts ?: @[];
        [weakSelf.tableView reloadData];
    }];
}

/// 返回上一级页面。
- (void)handleBack { [self.navigationController popViewControllerAnimated:YES]; }

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 2; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (section == 0) ? (NSInteger)(self.savedAccounts.count + 1) : (NSInteger)self.rows.count;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return (indexPath.section == 0) ? 62.0 : 60.0;
}

- (nullable NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return (section == 0) ? @"账号与切换" : @"应用与隐私";
}

- (void)tableView:(UITableView *)tableView willDisplayHeaderView:(UIView *)view forSection:(NSInteger)section {
    if ([view isKindOfClass:[UITableViewHeaderFooterView class]]) {
        UITableViewHeaderFooterView *hf = (UITableViewHeaderFooterView *)view;
        hf.textLabel.font = [SCTheme subheadlineBoldFont];
        hf.textLabel.textColor = [SCTheme textSecondaryColor];
    }
}

/// 渲染账号切换行与常规设置行。
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) {
        SCSettingsAccountCell *cell = [tableView dequeueReusableCellWithIdentifier:@"AccountCell" forIndexPath:indexPath];
        if (indexPath.row < (NSInteger)self.savedAccounts.count) {
            SCUserModel *acc = self.savedAccounts[indexPath.row];
            BOOL isCurrent = [acc.userId isEqualToString:[SCUserManager sharedManager].currentUser.userId];
            [cell configureWithAccount:acc isCurrent:isCurrent];
        } else {
            [cell configureAsAddAccount];
        }
        return cell;
    }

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

/// 响应账号切换/添加账号以及缓存清理、社交后端地址修改、退出登录。
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) {
        if (indexPath.row < (NSInteger)self.savedAccounts.count) {
            SCUserModel *acc = self.savedAccounts[indexPath.row];
            if ([acc.userId isEqualToString:[SCUserManager sharedManager].currentUser.userId]) {
                return;
            }
            if (self.onSwitchAccount) {
                self.onSwitchAccount(acc);
            }
        } else if (self.onAddAccountTap) {
            self.onAddAccountTap();
        }
        return;
    }

    NSString *rowId = self.rows[indexPath.row][@"id"];
    if ([rowId isEqualToString:@"cache"]) {
        __weak typeof(self) weakSelf = self;
        [[SDImageCache sharedImageCache] clearDiskOnCompletion:^{
            [SCToast showMessage:@"已清理封面图片缓存"];
            [weakSelf reloadRows];
        }];
    } else if ([rowId isEqualToString:@"social_api"]) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"社交后端地址"
                                                                       message:@"模拟器使用 http://localhost:8080；真机可填 http://<Mac局域网IP>:8080"
                                                                preferredStyle:UIAlertControllerStyleAlert];
        alert.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
        [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
            tf.text = [SCSocialAPIClient baseURLString];
            tf.textColor = [SCTheme textPrimaryColor];
            tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
            tf.autocorrectionType = UITextAutocorrectionTypeNo;
        }];
        __weak typeof(self) weakSelf = self;
        [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
        [alert addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            NSString *val = alert.textFields.firstObject.text ?: @"";
            [SCSocialAPIClient setBaseURLString:val];
            [SCToast showMessage:@"已更新社交后端地址"];
            [weakSelf reloadRows];
        }]];
        [self presentViewController:alert animated:YES completion:nil];
    } else if ([rowId isEqualToString:@"logout"]) {
        if (self.onLogoutTap) self.onLogoutTap();
    }
}

@end

#pragma mark - SCProfileViewController（1:1 对照实机个人资料截图）

@interface SCProfileViewController () <UITableViewDataSource, UITableViewDelegate, PHPickerViewControllerDelegate>

/// 主体列表，顶部挂载自定义渐变个人资料卡作为 tableHeaderView，下方固定展示「我的喜欢」「我的下载」及自建歌单。
@property (nonatomic, strong) UITableView *tableView;
/// 个人资料头部的垂直渐变层，正式账号呈蓝色渐变，游客模式呈暖棕色渐变（自定义头像时动态提取主色），底部融合至 #121212。
@property (nonatomic, strong) CAGradientLayer *headerGradientLayer;
/// 可点击的 112x112 圆形头像容器（点击弹出查看/更换菜单）。
@property (nonatomic, strong) UIControl *avatarContainer;
/// 112x112 圆形首字母头像标签（未设置自定义头像时显示）。
@property (nonatomic, strong) UILabel *avatarLabel;
/// 112x112 圆形自定义头像图片视图（设置自定义头像时显示）。
@property (nonatomic, strong) UIImageView *avatarImageView;
/// 用户昵称标签（最多两行）。
@property (nonatomic, strong) UILabel *nameLabel;
/// 粉丝与关注统计富文本标签（格式：`0 位粉丝 · N 关注`）。
@property (nonatomic, strong) UILabel *followStatsLabel;

/// 当前用户自建歌单列表（按 userId 从 WCDB 隔离读取）。
@property (nonatomic, copy) NSArray<SCPlaylistModel *> *userPlaylists;
/// 当前用户关注的艺人数量（来源于 WCDB 收藏表中类型为 SCFavoriteTargetArtist 的记录数）。
@property (nonatomic, assign) NSInteger followingCount;
/// 当前用户喜欢的歌曲数量（用于置顶「我的喜欢」副标题）。
@property (nonatomic, assign) NSInteger likedSongsCount;
/// 当前用户已下载歌曲数量（用于置顶「我的下载」副标题）。
@property (nonatomic, assign) NSInteger downloadsCount;

@end

@implementation SCProfileViewController

#pragma mark - Lifecycle

/// 深色个人资料页使用浅色状态栏图标与文字。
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

    // 监听用户信息变更（如修改昵称/头像）、曲库变更（如增删歌单、喜欢、关注艺人）及下载变更，及时刷新资料页。
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(refreshProfile) name:SCUserDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(refreshProfile) name:SCLibraryDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(refreshProfile) name:SCDownloadDidUpdateNotification object:nil];
}

/// 每次页面重新出现时刷新一次资料与歌单数，确保从歌单详情页增删歌曲后返回时曲目数保持最新。
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self refreshProfile];
}

/// 销毁前移除观察者防止野指针崩溃。
- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

#pragma mark - UI Setup

/// 在 tableView 上方叠加悬浮返回按钮，保证内容全屏延伸至状态栏下方时仍可稳定返回。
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
    // 关闭系统自动安全区顶部内边距调整，使顶部渐变头图能够完全贴合屏幕最顶端（状态栏后方）。
    _tableView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    _tableView.contentInset = UIEdgeInsetsMake(0, 0, SCMiniPlayerHeight + 36.0, 0);
    _tableView.tableHeaderView = [self buildProfileHeaderView];
    [self.view addSubview:_tableView];

    [_tableView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.edges.equalTo(self.view);
    }];
}

/// 构建个人资料页顶部渐变 Header（含圆头像、昵称、统计、编辑/齿轮/更多操作行及「歌单 / 管理」栏）。
- (UIView *)buildProfileHeaderView {
    CGFloat width = CGRectGetWidth(UIScreen.mainScreen.bounds);
    // 预设兜底安全区顶部高度，随后尝试从当前活跃 UIWindowScene 读取真实 safeAreaInsets.top（适配灵动岛/刘海屏）。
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

    // 2. 左侧可点击 112x112 大圆头像（支持自定义图片或默认字母）+ 右下角相机徽章 + 右侧粗体用户名 & 粉丝/关注数
    _avatarContainer = [[UIControl alloc] init];
    _avatarContainer.layer.cornerRadius = 56.0;
    _avatarContainer.clipsToBounds = YES;
    [_avatarContainer addTarget:self action:@selector(handleAvatarTap) forControlEvents:UIControlEventTouchUpInside];
    [header addSubview:_avatarContainer];

    _avatarLabel = [[UILabel alloc] init];
    _avatarLabel.font = [UIFont systemFontOfSize:56.0 weight:UIFontWeightHeavy];
    _avatarLabel.textColor = [SCTheme pureBlackColor];
    _avatarLabel.textAlignment = NSTextAlignmentCenter;
    _avatarLabel.userInteractionEnabled = NO;
    [_avatarContainer addSubview:_avatarLabel];

    _avatarImageView = [[UIImageView alloc] init];
    _avatarImageView.contentMode = UIViewContentModeScaleAspectFill;
    _avatarImageView.clipsToBounds = YES;
    _avatarImageView.hidden = YES;
    _avatarImageView.userInteractionEnabled = NO;
    [_avatarContainer addSubview:_avatarImageView];

    UIView *cameraBadge = [[UIView alloc] init];
    cameraBadge.backgroundColor = [SCTheme cardColor];
    cameraBadge.layer.cornerRadius = 14.0;
    cameraBadge.layer.borderWidth = 2.0;
    cameraBadge.layer.borderColor = [SCTheme backgroundColor].CGColor;
    cameraBadge.userInteractionEnabled = NO;
    UIImageSymbolConfiguration *camCfg = [UIImageSymbolConfiguration configurationWithPointSize:12.0 weight:UIImageSymbolWeightSemibold];
    UIImageView *camIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"camera.fill" withConfiguration:camCfg]];
    camIcon.tintColor = [SCTheme textPrimaryColor];
    [cameraBadge addSubview:camIcon];
    [header addSubview:cameraBadge];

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
    // 将横向三点图标旋转 90 度变成竖三点，1:1 还原 Spotify 个人资料页操作栏视觉。
    moreBtn.transform = CGAffineTransformMakeRotation(M_PI_2);
    [moreBtn addTarget:self action:@selector(handleMoreActions) forControlEvents:UIControlEventTouchUpInside];
    [header addSubview:moreBtn];

    // 4. 「歌单」标题 + 右侧「+ 创建歌单」按钮
    UILabel *sectionTitle = [[UILabel alloc] init];
    sectionTitle.text = @"歌单";
    sectionTitle.font = [UIFont systemFontOfSize:20.0 weight:UIFontWeightBold];
    sectionTitle.textColor = [SCTheme textPrimaryColor];
    [header addSubview:sectionTitle];

    UIButton *createPlaylistBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    UIImageSymbolConfiguration *plusCfg = [UIImageSymbolConfiguration configurationWithPointSize:14.0 weight:UIImageSymbolWeightSemibold];
    [createPlaylistBtn setImage:[UIImage systemImageNamed:@"plus" withConfiguration:plusCfg] forState:UIControlStateNormal];
    [createPlaylistBtn setTitle:@" 创建歌单" forState:UIControlStateNormal];
    createPlaylistBtn.tintColor = [SCTheme textPrimaryColor];
    [createPlaylistBtn setTitleColor:[SCTheme textPrimaryColor] forState:UIControlStateNormal];
    createPlaylistBtn.titleLabel.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightSemibold];
    [createPlaylistBtn addTarget:self action:@selector(handleManagePlaylists) forControlEvents:UIControlEventTouchUpInside];
    [header addSubview:createPlaylistBtn];

    [_avatarContainer mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(header).offset(safeTop + 52.0);
        make.left.equalTo(header).offset(SCMarginHorizontal);
        make.size.mas_equalTo(CGSizeMake(112.0, 112.0));
    }];
    [_avatarLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.edges.equalTo(_avatarContainer);
    }];
    [_avatarImageView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.edges.equalTo(_avatarContainer);
    }];
    [cameraBadge mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(_avatarContainer).offset(-2.0);
        make.bottom.equalTo(_avatarContainer).offset(-2.0);
        make.size.mas_equalTo(CGSizeMake(28.0, 28.0));
    }];
    [camIcon mas_makeConstraints:^(MASConstraintMaker *make) {
        make.center.equalTo(cameraBadge);
    }];
    [_nameLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(_avatarContainer.mas_right).offset(16.0);
        make.right.equalTo(header).offset(-SCMarginHorizontal);
        make.bottom.equalTo(_avatarContainer.mas_centerY).offset(-2.0);
    }];
    [_followStatsLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.right.equalTo(_nameLabel);
        make.top.equalTo(_avatarContainer.mas_centerY).offset(6.0);
    }];
    [editBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_avatarContainer.mas_bottom).offset(20.0);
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
    [createPlaylistBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(header).offset(-SCMarginHorizontal);
        make.centerY.equalTo(sectionTitle);
        make.height.mas_equalTo(32.0);
    }];

    return header;
}

#pragma mark - Data Refresh

/// 从 SCUserManager、WCDB 与下载管理器刷新头像、渐变色、关注艺人数、喜欢/下载计数与自建歌单列表。
- (void)refreshProfile {
    SCUserModel *u = [SCUserManager sharedManager].currentUser;
    BOOL isGuest = u.isGuest;
    // 游客与正式账号区分视觉主题：游客为暖棕色调，正式账号为 Spotify 经典天蓝渐变。
    UIColor *avatarBg = isGuest ? [SCTheme colorWithHex:0xB46B48 alpha:1.0] : [SCTheme colorWithHex:0x509BF5 alpha:1.0];
    UIColor *topGrad  = isGuest ? [SCTheme colorWithHex:0x6B3D25 alpha:1.0] : [SCTheme colorWithHex:0x3C6DA8 alpha:1.0];
    UIColor *midGrad  = isGuest ? [SCTheme colorWithHex:0x331E14 alpha:1.0] : [SCTheme colorWithHex:0x1E334D alpha:1.0];

    UIImage *avatarImg = [[SCUserManager sharedManager] currentUserAvatarImage];
    if (avatarImg) {
        self.avatarImageView.image = avatarImg;
        self.avatarImageView.hidden = NO;
        self.avatarLabel.hidden = YES;
        topGrad = [SCTheme dominantDarkTintFromImage:avatarImg fallback:topGrad];
        midGrad = [topGrad colorWithAlphaComponent:0.55];
    } else {
        self.avatarImageView.image = nil;
        self.avatarImageView.hidden = YES;
        self.avatarLabel.hidden = NO;
        self.avatarLabel.text = u ? [u avatarInitial] : @"G";
        self.avatarLabel.backgroundColor = avatarBg;
    }

    self.nameLabel.text = u.nickname.length > 0 ? u.nickname : @"游客";
    self.headerGradientLayer.colors = @[
        (id)topGrad.CGColor,
        (id)midGrad.CGColor,
        (id)[SCTheme backgroundColor].CGColor
    ];

    __weak typeof(self) weakSelf = self;
    // 异步读取关注歌手总数、喜欢的歌曲数、已下载歌曲数与自建歌单列表。
    [[SCLibraryManager sharedManager] fetchFavoritesByType:SCFavoriteTargetArtist completion:^(NSArray<SCFavoriteRecord *> *artists) {
        weakSelf.followingCount = (NSInteger)artists.count;
        [weakSelf updateFollowStatsText];
    }];
    [[SCLibraryManager sharedManager] fetchLikedSongsWithCompletion:^(NSArray<SCSongModel *> *songs) {
        weakSelf.likedSongsCount = (NSInteger)songs.count;
        [weakSelf.tableView reloadData];
    }];
    [[SCDownloadManager sharedManager] fetchCurrentUserDownloadsWithCompletion:^(NSArray<SCDownloadModel *> *downloads) {
        weakSelf.downloadsCount = (NSInteger)downloads.count;
        [weakSelf.tableView reloadData];
    }];
    [[SCLibraryManager sharedManager] fetchUserPlaylistsWithCompletion:^(NSArray<SCPlaylistModel *> *pls) {
        weakSelf.userPlaylists = pls ?: @[];
        [weakSelf.tableView reloadData];
    }];
}

/// 使用 NSMutableAttributedString 分段拼装 `0 位粉丝 · N 关注` 富文本（数字加粗纯白，文字常规次白）。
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

/// 返回上一级页面。
- (void)handleBack { [self.navigationController popViewControllerAnimated:YES]; }

/// 点击齿轮图标：优先触发上层路由注入的 onOpenSettingsTap 跨模块跳转（如收起资料页并切换设置页），否则降级在当前栈内直接 push 设置页。
- (void)handleOpenSettings {
    if (self.onOpenSettingsTap) {
        self.onOpenSettingsTap();
    } else {
        [self.navigationController pushViewController:[[SCSettingsViewController alloc] init] animated:YES];
    }
}

/// 弹出深色模式输入框弹窗，校验非空后持久化修改当前用户昵称。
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

/// 点击头像：弹出深色菜单，支持查看高清头像、从相册选择并编辑更换头像、以及恢复默认头像。
- (void)handleAvatarTap {
    SCUserManager *um = [SCUserManager sharedManager];
    SCUserModel *u = um.currentUser;
    UIImage *avatarImg = [um currentUserAvatarImage];
    UIColor *fallbackColor = u.isGuest ? [SCTheme colorWithHex:0xB46B48 alpha:1.0] : [SCTheme colorWithHex:0x509BF5 alpha:1.0];
    NSString *initial = u ? [u avatarInitial] : @"G";

    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"个人头像" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    sheet.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    __weak typeof(self) weakSelf = self;
    [sheet addAction:[UIAlertAction actionWithTitle:@"查看头像" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        SCAvatarPreviewViewController *preview = [[SCAvatarPreviewViewController alloc] initWithAvatarImage:avatarImg
                                                                                          fallbackInitial:initial
                                                                                            fallbackColor:fallbackColor];
        preview.onChangeAvatarTap = ^{
            [weakSelf openPhotoLibraryPicker];
        };
        [weakSelf presentViewController:preview animated:YES completion:nil];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"从相册更换头像" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        [weakSelf openPhotoLibraryPicker];
    }]];
    if (avatarImg) {
        [sheet addAction:[UIAlertAction actionWithTitle:@"恢复默认头像" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *a) {
            [[SCUserManager sharedManager] updateCurrentUserAvatarImage:nil completion:^(BOOL ok) {
                [SCToast showMessage:(ok ? @"已恢复默认头像" : @"恢复失败，请重试")];
            }];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:sheet animated:YES completion:nil];
}

/// 调起系统原生相册选择器（PHPickerViewController，免全量相册权限弹窗，iOS 15+ 推荐）。
- (void)openPhotoLibraryPicker {
    PHPickerConfiguration *config = [[PHPickerConfiguration alloc] init];
    config.selectionLimit = 1;
    config.filter = [PHPickerFilter imagesFilter];
    PHPickerViewController *picker = [[PHPickerViewController alloc] initWithConfiguration:config];
    picker.delegate = self;
    picker.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    [self presentViewController:picker animated:YES completion:nil];
}

#pragma mark - PHPickerViewControllerDelegate

- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results {
    __weak typeof(self) weakSelf = self;
    [picker dismissViewControllerAnimated:YES completion:^{
        PHPickerResult *first = results.firstObject;
        if (!first) return;
        NSItemProvider *provider = first.itemProvider;

        void (^presentCropper)(UIImage *) = ^(UIImage *image) {
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) strongSelf = weakSelf;
                if (!strongSelf) return;
                if (!image) {
                    [SCToast showMessage:@"无法读取所选图片，请换一张重试"];
                    return;
                }
                SCAvatarCropViewController *cropVC = [[SCAvatarCropViewController alloc] initWithSourceImage:image];
                cropVC.onComplete = ^(UIImage *croppedImage) {
                    [[SCUserManager sharedManager] updateCurrentUserAvatarImage:croppedImage completion:^(BOOL ok) {
                        [SCToast showMessage:(ok ? @"头像已更新" : @"保存头像失败，请重试")];
                    }];
                };
                [strongSelf presentViewController:cropVC animated:YES completion:nil];
            });
        };

        if ([provider canLoadObjectOfClass:[UIImage class]]) {
            [provider loadObjectOfClass:[UIImage class] completionHandler:^(__kindof id<NSItemProviderReading> _Nullable object, NSError * _Nullable error) {
                UIImage *img = [object isKindOfClass:[UIImage class]] ? (UIImage *)object : nil;
                if (img && !error) {
                    presentCropper(img);
                } else {
                    [provider loadDataRepresentationForTypeIdentifier:@"public.image" completionHandler:^(NSData * _Nullable data, __unused NSError * _Nullable dataErr) {
                        presentCropper(data ? [UIImage imageWithData:data] : nil);
                    }];
                }
            }];
        } else {
            [provider loadDataRepresentationForTypeIdentifier:@"public.image" completionHandler:^(NSData * _Nullable data, __unused NSError * _Nullable dataErr) {
                presentCropper(data ? [UIImage imageWithData:data] : nil);
            }];
        }
    }];
}

/// 弹出底部 ActionSheet（编辑个人资料 / 更换头像 / 系统分享个人资料主页）。
- (void)handleMoreActions {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:self.nameLabel.text message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    sheet.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    __weak typeof(self) weakSelf = self;
    [sheet addAction:[UIAlertAction actionWithTitle:@"编辑个人资料" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        [weakSelf handleEditNickname];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"更换头像" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        [weakSelf openPhotoLibraryPicker];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"分享个人资料" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        NSString *text = [NSString stringWithFormat:@"来看看 %@ 在 SpotifyClone 上的音乐主页", weakSelf.nameLabel.text ?: @"我"];
        UIActivityViewController *vc = [[UIActivityViewController alloc] initWithActivityItems:@[text] applicationActivities:nil];
        [weakSelf presentViewController:vc animated:YES completion:nil];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:sheet animated:YES completion:nil];
}

/// 点击「✎ 管理」按钮唤起新建歌单弹窗，创建成功后刷新列表并自动跳转到新歌单详情页。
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

/// 点击单行歌单右侧竖三点按钮，弹出该歌单的重命名、分享、删除（Destructive 红色）操作菜单。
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
    // 顶部固定两行：「我的喜欢」和「我的下载」
    return 2 + (NSInteger)self.userPlaylists.count;
}

/// 构建或复用个人歌单单元格：Masonry 约束仅在首次创建 cell 时声明一次，复用时取消旧图片加载并重置背景色与 tag。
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

    UIImageView *iv = [cell.contentView viewWithTag:701];
    UILabel *titleLbl = [cell.contentView viewWithTag:702];
    UILabel *subLbl = [cell.contentView viewWithTag:703];
    UIButton *moreBtn = nil;
    for (UIView *sub in cell.contentView.subviews) {
        if ([sub isKindOfClass:[UIButton class]]) {
            moreBtn = (UIButton *)sub;
            break;
        }
    }
    [iv sd_cancelCurrentImageLoad];

    if (indexPath.row == 0) {
        iv.backgroundColor = [SCTheme colorWithHex:0x5237D1 alpha:1.0];
        iv.contentMode = UIViewContentModeCenter;
        UIImageSymbolConfiguration *hCfg = [UIImageSymbolConfiguration configurationWithPointSize:22.0 weight:UIImageSymbolWeightBold];
        iv.image = [UIImage systemImageNamed:@"heart.fill" withConfiguration:hCfg];
        iv.tintColor = [SCTheme textPrimaryColor];
        titleLbl.text = @"我的喜欢";
        subLbl.text = [NSString stringWithFormat:@"歌单 · %ld 首歌曲", (long)self.likedSongsCount];
        moreBtn.hidden = YES;
        return cell;
    }

    if (indexPath.row == 1) {
        iv.backgroundColor = [SCTheme colorWithHex:0x1E4D32 alpha:1.0];
        iv.contentMode = UIViewContentModeCenter;
        UIImageSymbolConfiguration *dCfg = [UIImageSymbolConfiguration configurationWithPointSize:22.0 weight:UIImageSymbolWeightBold];
        iv.image = [UIImage systemImageNamed:@"arrow.down.circle.fill" withConfiguration:dCfg];
        iv.tintColor = [SCTheme brandGreenColor];
        titleLbl.text = @"我的下载";
        subLbl.text = [NSString stringWithFormat:@"已下载 · %ld 首歌曲", (long)self.downloadsCount];
        moreBtn.hidden = YES;
        return cell;
    }

    NSInteger playlistIdx = indexPath.row - 2;
    SCPlaylistModel *pl = self.userPlaylists[playlistIdx];
    iv.backgroundColor = [SCTheme cardColor];
    moreBtn.hidden = NO;
    moreBtn.tag = playlistIdx;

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

/// 点击「我的喜欢」/「我的下载」或自建歌单行，跳转到对应详情页。
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.row == 0) {
        [self.navigationController pushViewController:[SCPlaylistDetailViewController likedSongsController] animated:YES];
        return;
    }
    if (indexPath.row == 1) {
        [self.navigationController pushViewController:[[SCDownloadViewController alloc] init] animated:YES];
        return;
    }
    NSInteger playlistIdx = indexPath.row - 2;
    if (playlistIdx >= 0 && playlistIdx < (NSInteger)self.userPlaylists.count) {
        SCPlaylistModel *pl = self.userPlaylists[playlistIdx];
        [self.navigationController pushViewController:[[SCPlaylistDetailViewController alloc] initWithPlaylist:pl] animated:YES];
    }
}

@end
