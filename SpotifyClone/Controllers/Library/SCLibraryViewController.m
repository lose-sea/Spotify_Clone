//
//  SCLibraryViewController.m
//  SpotifyClone
//

#import "SCLibraryViewController.h"
#import "../Detail/SCPlaylistDetailViewController.h"
#import "../Detail/SCAlbumDetailViewController.h"
#import "../Detail/SCArtistDetailViewController.h"
#import "../Download/SCDownloadViewController.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCURLHelper.h"
#import "../../Managers/SCUserManager.h"
#import "../../Managers/SCLibraryManager.h"
#import "../../Managers/SCDownloadManager.h"
#import "../../Views/Common/SCSongTableViewCell.h"
#import <Masonry/Masonry.h>
#import <SDWebImage/SDWebImage.h>

@interface SCLibraryItem : NSObject
@property (nonatomic, copy) NSString *kind; // liked / downloads / userPlaylist / favPlaylist / favAlbum / favArtist
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, copy) NSString *imageURL;
@property (nonatomic, assign) BOOL isCircle;
@property (nonatomic, strong, nullable) id payload;
@end

@implementation SCLibraryItem
@end

@interface SCLibraryViewController () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UIButton *avatarButton;
@property (nonatomic, strong) NSArray<UIButton *> *chipButtons;
@property (nonatomic, assign) NSInteger selectedChip; // 0:全部 1:歌单 2:艺人 3:专辑 4:已下载
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, copy) NSArray<SCLibraryItem *> *displayItems;
@end

@implementation SCLibraryViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme backgroundColor];
    self.displayItems = @[];
    [self setupHeader];
    [self setupTable];
    [self refreshAvatar];
    [self reloadLibrary];

    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(refreshAvatar) name:SCUserDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(reloadLibrary) name:SCLibraryDidChangeNotification object:nil];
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

- (void)setupHeader {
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

    UIButton *addBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:20.0 weight:UIImageSymbolWeightMedium];
    [addBtn setImage:[UIImage systemImageNamed:@"plus" withConfiguration:cfg] forState:UIControlStateNormal];
    addBtn.tintColor = [SCTheme textPrimaryColor];
    [addBtn addTarget:self action:@selector(handleCreatePlaylist) forControlEvents:UIControlEventTouchUpInside];

    [self.view addSubview:_avatarButton];
    [self.view addSubview:titleLabel];
    [self.view addSubview:addBtn];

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

    NSArray<NSString *> *chips = @[@"全部", @"歌单", @"艺人", @"专辑", @"已下载"];
    UIStackView *stack = [[UIStackView alloc] init];
    stack.axis = UILayoutConstraintAxisHorizontal;
    stack.spacing = 8.0;
    NSMutableArray<UIButton *> *btns = [NSMutableArray array];
    for (NSInteger i = 0; i < (NSInteger)chips.count; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.tag = i;
        [b setTitle:chips[i] forState:UIControlStateNormal];
        b.titleLabel.font = [SCTheme subheadlineBoldFont];
        b.layer.cornerRadius = 15.0;
        b.contentEdgeInsets = UIEdgeInsetsMake(0, 14.0, 0, 14.0);
        [b addTarget:self action:@selector(handleChipTap:) forControlEvents:UIControlEventTouchUpInside];
        [b mas_makeConstraints:^(MASConstraintMaker *make) { make.height.mas_equalTo(30.0); }];
        [stack addArrangedSubview:b];
        [btns addObject:b];
    }
    self.chipButtons = btns;

    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.showsHorizontalScrollIndicator = NO;
    [scroll addSubview:stack];
    [self.view addSubview:scroll];

    [scroll mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_avatarButton.mas_bottom).offset(14.0);
        make.left.right.equalTo(self.view);
        make.height.mas_equalTo(34.0);
    }];
    [stack mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(scroll).offset(SCMarginHorizontal);
        make.right.equalTo(scroll).offset(-SCMarginHorizontal);
        make.centerY.equalTo(scroll);
    }];
    [self updateChipStyles];
}

- (void)setupTable {
    _tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _tableView.backgroundColor = [SCTheme backgroundColor];
    _tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    _tableView.rowHeight = 72.0;
    _tableView.dataSource = self;
    _tableView.delegate = self;
    _tableView.contentInset = UIEdgeInsetsMake(8.0, 0, SCMiniPlayerHeight + 30.0, 0);
    [self.view addSubview:_tableView];

    [_tableView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_avatarButton.mas_bottom).offset(56.0);
        make.left.right.bottom.equalTo(self.view);
    }];
}

- (void)reloadLibrary {
    dispatch_group_t group = dispatch_group_create();
    __block NSArray<SCSongModel *> *likedSongs = @[];
    __block NSArray<SCPlaylistModel *> *userPlaylists = @[];
    __block NSArray<SCFavoriteRecord *> *favPlaylists = @[];
    __block NSArray<SCFavoriteRecord *> *favAlbums = @[];
    __block NSArray<SCFavoriteRecord *> *favArtists = @[];
    __block NSArray<SCDownloadModel *> *downloads = @[];

    SCLibraryManager *lm = [SCLibraryManager sharedManager];
    dispatch_group_enter(group);
    [lm fetchLikedSongsWithCompletion:^(NSArray<SCSongModel *> *songs) { likedSongs = songs; dispatch_group_leave(group); }];
    dispatch_group_enter(group);
    [lm fetchUserPlaylistsWithCompletion:^(NSArray<SCPlaylistModel *> *pls) { userPlaylists = pls; dispatch_group_leave(group); }];
    dispatch_group_enter(group);
    [lm fetchFavoritesByType:SCFavoriteTargetPlaylist completion:^(NSArray<SCFavoriteRecord *> *r) { favPlaylists = r; dispatch_group_leave(group); }];
    dispatch_group_enter(group);
    [lm fetchFavoritesByType:SCFavoriteTargetAlbum completion:^(NSArray<SCFavoriteRecord *> *r) { favAlbums = r; dispatch_group_leave(group); }];
    dispatch_group_enter(group);
    [lm fetchFavoritesByType:SCFavoriteTargetArtist completion:^(NSArray<SCFavoriteRecord *> *r) { favArtists = r; dispatch_group_leave(group); }];
    dispatch_group_enter(group);
    [[SCDownloadManager sharedManager] fetchCurrentUserDownloadsWithCompletion:^(NSArray<SCDownloadModel *> *d) { downloads = d; dispatch_group_leave(group); }];

    __weak typeof(self) weakSelf = self;
    dispatch_group_notify(group, dispatch_get_main_queue(), ^{
        NSMutableArray<SCLibraryItem *> *items = [NSMutableArray array];

        if (weakSelf.selectedChip == 0 || weakSelf.selectedChip == 1) {
            SCLibraryItem *liked = [[SCLibraryItem alloc] init];
            liked.kind = @"liked";
            liked.title = @"我喜欢的歌曲";
            liked.subtitle = [NSString stringWithFormat:@"置顶歌单 · %ld 首歌曲", (long)likedSongs.count];
            [items addObject:liked];
        }

        if (weakSelf.selectedChip == 0 || weakSelf.selectedChip == 4) {
            SCLibraryItem *dl = [[SCLibraryItem alloc] init];
            dl.kind = @"downloads";
            dl.title = @"本地离线下载";
            dl.subtitle = [NSString stringWithFormat:@"已缓存 · %ld 条记录", (long)downloads.count];
            [items addObject:dl];
        }

        if (weakSelf.selectedChip == 0 || weakSelf.selectedChip == 1) {
            for (SCPlaylistModel *pl in userPlaylists) {
                SCLibraryItem *it = [[SCLibraryItem alloc] init];
                it.kind = @"userPlaylist";
                it.title = pl.name;
                it.subtitle = [NSString stringWithFormat:@"自建歌单 · %ld 首", (long)pl.trackCount];
                it.imageURL = pl.coverURL;
                it.payload = pl;
                [items addObject:it];
            }
            for (SCFavoriteRecord *rec in favPlaylists) {
                SCLibraryItem *it = [[SCLibraryItem alloc] init];
                it.kind = @"favPlaylist";
                it.title = rec.title;
                it.subtitle = [NSString stringWithFormat:@"收藏歌单 · %@", rec.subtitle];
                it.imageURL = rec.coverURL;
                it.payload = rec;
                [items addObject:it];
            }
        }

        if (weakSelf.selectedChip == 0 || weakSelf.selectedChip == 2) {
            for (SCFavoriteRecord *rec in favArtists) {
                SCLibraryItem *it = [[SCLibraryItem alloc] init];
                it.kind = @"favArtist";
                it.title = rec.title;
                it.subtitle = @"艺人";
                it.imageURL = rec.coverURL;
                it.isCircle = YES;
                it.payload = rec;
                [items addObject:it];
            }
        }

        if (weakSelf.selectedChip == 0 || weakSelf.selectedChip == 3) {
            for (SCFavoriteRecord *rec in favAlbums) {
                SCLibraryItem *it = [[SCLibraryItem alloc] init];
                it.kind = @"favAlbum";
                it.title = rec.title;
                it.subtitle = [NSString stringWithFormat:@"专辑 · %@", rec.subtitle];
                it.imageURL = rec.coverURL;
                it.payload = rec;
                [items addObject:it];
            }
        }

        weakSelf.displayItems = items;
        [weakSelf.tableView reloadData];
    });
}

- (void)handleAvatarTap { if (self.onAvatarTap) self.onAvatarTap(); }

- (void)handleCreatePlaylist {
    __weak typeof(self) weakSelf = self;
    [SCSongActionHelper presentCreatePlaylistAlertFromViewController:self completion:^(SCPlaylistModel * _Nullable created) {
        if (created) [weakSelf reloadLibrary];
    }];
}

- (void)handleChipTap:(UIButton *)sender {
    self.selectedChip = sender.tag;
    [self updateChipStyles];
    [self reloadLibrary];
}

- (void)updateChipStyles {
    for (UIButton *b in self.chipButtons) {
        BOOL sel = (b.tag == self.selectedChip);
        b.backgroundColor = sel ? [SCTheme brandGreenColor] : [SCTheme cardColor];
        [b setTitleColor:(sel ? [SCTheme pureBlackColor] : [SCTheme textPrimaryColor]) forState:UIControlStateNormal];
    }
}

#pragma mark - UITableView

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return (NSInteger)self.displayItems.count; }

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"LibCell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"LibCell"];
        cell.backgroundColor = [UIColor clearColor];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;

        UIImageView *iv = [[UIImageView alloc] init];
        iv.tag = 301;
        iv.contentMode = UIViewContentModeScaleAspectFill;
        iv.clipsToBounds = YES;
        iv.backgroundColor = [SCTheme cardColor];

        UILabel *t = [[UILabel alloc] init];
        t.tag = 302;
        t.font = [SCTheme bodyBoldFont];
        t.textColor = [SCTheme textPrimaryColor];

        UILabel *s = [[UILabel alloc] init];
        s.tag = 303;
        s.font = [SCTheme subheadlineFont];
        s.textColor = [SCTheme textSecondaryColor];

        [cell.contentView addSubview:iv];
        [cell.contentView addSubview:t];
        [cell.contentView addSubview:s];

        [iv mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(cell.contentView).offset(SCMarginHorizontal);
            make.centerY.equalTo(cell.contentView);
            make.size.mas_equalTo(CGSizeMake(56.0, 56.0));
        }];
        [t mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(iv.mas_right).offset(12.0);
            make.right.equalTo(cell.contentView).offset(-SCMarginHorizontal);
            make.bottom.equalTo(cell.contentView.mas_centerY).offset(-1.0);
        }];
        [s mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.right.equalTo(t);
            make.top.equalTo(cell.contentView.mas_centerY).offset(2.0);
        }];
    }

    SCLibraryItem *item = self.displayItems[indexPath.row];
    UIImageView *iv = [cell.contentView viewWithTag:301];
    UILabel *t = [cell.contentView viewWithTag:302];
    UILabel *s = [cell.contentView viewWithTag:303];

    t.text = item.title;
    s.text = item.subtitle;
    iv.layer.cornerRadius = item.isCircle ? 28.0 : SCCornerRadiusSmall;

    if ([item.kind isEqualToString:@"liked"]) {
        iv.backgroundColor = [SCTheme colorWithHex:0x5237D1 alpha:1.0];
        iv.contentMode = UIViewContentModeCenter;
        iv.image = [UIImage systemImageNamed:@"heart.fill"];
        iv.tintColor = [SCTheme textPrimaryColor];
    } else if ([item.kind isEqualToString:@"downloads"]) {
        iv.backgroundColor = [SCTheme colorWithHex:0x1E4D32 alpha:1.0];
        iv.contentMode = UIViewContentModeCenter;
        iv.image = [UIImage systemImageNamed:@"arrow.down.circle.fill"];
        iv.tintColor = [SCTheme brandGreenColor];
    } else {
        iv.backgroundColor = [SCTheme cardColor];
        iv.contentMode = UIViewContentModeScaleAspectFill;
        [iv sd_setImageWithURL:[SCURLHelper imageURLWithString:item.imageURL size:160]
              placeholderImage:[UIImage systemImageNamed:item.isCircle ? @"person.fill" : @"music.note.list"]];
        iv.tintColor = [SCTheme textMutedColor];
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    SCLibraryItem *item = self.displayItems[indexPath.row];
    if ([item.kind isEqualToString:@"liked"]) {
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
    } else if ([item.kind isEqualToString:@"favAlbum"]) {
        SCFavoriteRecord *rec = item.payload;
        SCAlbumModel *alb = [[SCAlbumModel alloc] init];
        alb.albumId = rec.targetId;
        alb.name = rec.title;
        alb.artistName = rec.subtitle;
        alb.coverURL = rec.coverURL;
        [self.navigationController pushViewController:[[SCAlbumDetailViewController alloc] initWithAlbum:alb] animated:YES];
    } else if ([item.kind isEqualToString:@"favArtist"]) {
        SCFavoriteRecord *rec = item.payload;
        SCArtistModel *ar = [[SCArtistModel alloc] init];
        ar.artistId = rec.targetId;
        ar.name = rec.title;
        ar.avatarURL = rec.coverURL;
        [self.navigationController pushViewController:[[SCArtistDetailViewController alloc] initWithArtist:ar] animated:YES];
    }
}

@end
