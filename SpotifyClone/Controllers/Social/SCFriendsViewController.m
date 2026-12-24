//
//  SCFriendsViewController.m
//  SpotifyClone
//

#import "SCFriendsViewController.h"
#import "SCChatViewController.h"
#import "../../Managers/SCSocialManager.h"
#import "../../Managers/SCMusicPlayerManager.h"
#import "../../Services/SCSocialAPIClient.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCToast.h"
#import <Masonry/Masonry.h>

@interface SCFriendRowCell : UITableViewCell
@property (nonatomic, copy, nullable) dispatch_block_t onFollowTap;
@property (nonatomic, copy, nullable) dispatch_block_t onChatTap;
@property (nonatomic, copy, nullable) dispatch_block_t onPlayTap;
- (void)configureWithUser:(SCSocialUser *)user;
@end

@implementation SCFriendRowCell {
    UIView *_avatarView;
    UILabel *_avatarLabel;
    UIView *_onlineDot;
    UILabel *_nameLabel;
    UILabel *_subLabel;
    UIButton *_playBtn;
    UIButton *_chatBtn;
    UIButton *_followBtn;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.selectionStyle = UITableViewCellSelectionStyleNone;

        _avatarView = [UIView new];
        _avatarView.backgroundColor = [SCTheme cardColor];
        _avatarView.layer.cornerRadius = 23.0;
        [self.contentView addSubview:_avatarView];

        _avatarLabel = [UILabel new];
        _avatarLabel.font = [SCTheme sectionTitleFont];
        _avatarLabel.textColor = [SCTheme pureBlackColor];
        _avatarLabel.textAlignment = NSTextAlignmentCenter;
        [_avatarView addSubview:_avatarLabel];

        _onlineDot = [UIView new];
        _onlineDot.backgroundColor = [SCTheme brandGreenColor];
        _onlineDot.layer.cornerRadius = 6.0;
        _onlineDot.layer.borderWidth = 2.0;
        _onlineDot.layer.borderColor = [SCTheme backgroundColor].CGColor;
        [self.contentView addSubview:_onlineDot];

        _nameLabel = [UILabel new];
        _nameLabel.font = [SCTheme bodyBoldFont];
        _nameLabel.textColor = [SCTheme textPrimaryColor];
        [self.contentView addSubview:_nameLabel];

        _subLabel = [UILabel new];
        _subLabel.font = [SCTheme subheadlineFont];
        _subLabel.textColor = [SCTheme textSecondaryColor];
        _subLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.contentView addSubview:_subLabel];

        _playBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        [_playBtn setImage:[UIImage systemImageNamed:@"play.circle.fill"] forState:UIControlStateNormal];
        _playBtn.tintColor = [SCTheme brandGreenColor];
        [_playBtn addTarget:self action:@selector(handlePlay) forControlEvents:UIControlEventTouchUpInside];
        [self.contentView addSubview:_playBtn];

        _chatBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        [_chatBtn setImage:[UIImage systemImageNamed:@"bubble.left.fill"] forState:UIControlStateNormal];
        _chatBtn.tintColor = [SCTheme textSecondaryColor];
        [_chatBtn addTarget:self action:@selector(handleChat) forControlEvents:UIControlEventTouchUpInside];
        [self.contentView addSubview:_chatBtn];

        _followBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        _followBtn.titleLabel.font = [SCTheme captionFont];
        _followBtn.layer.cornerRadius = 14.0;
        _followBtn.contentEdgeInsets = UIEdgeInsetsMake(0, 12.0, 0, 12.0);
        [_followBtn addTarget:self action:@selector(handleFollow) forControlEvents:UIControlEventTouchUpInside];
        [self.contentView addSubview:_followBtn];

        [_avatarView mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(self.contentView).offset(SCMarginHorizontal);
            make.centerY.equalTo(self.contentView);
            make.size.mas_equalTo(CGSizeMake(46.0, 46.0));
        }];
        [_avatarLabel mas_makeConstraints:^(MASConstraintMaker *make) { make.edges.equalTo(_avatarView); }];
        [_onlineDot mas_makeConstraints:^(MASConstraintMaker *make) {
            make.right.bottom.equalTo(_avatarView);
            make.size.mas_equalTo(CGSizeMake(12.0, 12.0));
        }];
        [_followBtn mas_makeConstraints:^(MASConstraintMaker *make) {
            make.right.equalTo(self.contentView).offset(-SCMarginHorizontal);
            make.centerY.equalTo(self.contentView);
            make.height.mas_equalTo(28.0);
        }];
        [_chatBtn mas_makeConstraints:^(MASConstraintMaker *make) {
            make.right.equalTo(_followBtn.mas_left).offset(-4.0);
            make.centerY.equalTo(self.contentView);
            make.size.mas_equalTo(CGSizeMake(34.0, 34.0));
        }];
        [_playBtn mas_makeConstraints:^(MASConstraintMaker *make) {
            make.right.equalTo(_chatBtn.mas_left).offset(-2.0);
            make.centerY.equalTo(self.contentView);
            make.size.mas_equalTo(CGSizeMake(32.0, 32.0));
        }];
        [_nameLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(_avatarView.mas_right).offset(12.0);
            make.right.lessThanOrEqualTo(_playBtn.mas_left).offset(-6.0);
            make.bottom.equalTo(self.contentView.mas_centerY).offset(-1.0);
        }];
        [_subLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(_nameLabel);
            make.right.equalTo(_playBtn.mas_left).offset(-6.0);
            make.top.equalTo(self.contentView.mas_centerY).offset(2.0);
        }];
    }
    return self;
}

- (void)configureWithUser:(SCSocialUser *)user {
    _avatarLabel.text = [user avatarInitial];
    uint32_t palette[] = {0x1ED760, 0x509BF5, 0xFFA276, 0xB2A8F6, 0xFF9EBC};
    _avatarView.backgroundColor = [SCTheme colorWithHex:palette[user.userId % 5] alpha:1.0];
    _onlineDot.hidden = !user.isOnline;

    NSString *title = user.nickname.length > 0 ? user.nickname : user.username;
    if (user.status.emoji.length > 0) {
        title = [NSString stringWithFormat:@"%@ %@", title, user.status.emoji];
    }
    _nameLabel.text = title;

    if (user.nowPlaying.track.name.length > 0) {
        NSString *prefix = user.nowPlaying.isPlaying ? @"♪ 正在听 " : @"上次听过 ";
        _subLabel.text = [NSString stringWithFormat:@"%@%@ · %@", prefix, user.nowPlaying.track.name, user.nowPlaying.track.artistName];
        _subLabel.textColor = user.nowPlaying.isPlaying ? [SCTheme brandGreenColor] : [SCTheme textSecondaryColor];
        _playBtn.hidden = NO;
    } else if (user.status.text.length > 0) {
        _subLabel.text = user.status.text;
        _subLabel.textColor = [SCTheme textSecondaryColor];
        _playBtn.hidden = YES;
    } else {
        _subLabel.text = [NSString stringWithFormat:@"@%@", user.username];
        _subLabel.textColor = [SCTheme textSecondaryColor];
        _playBtn.hidden = YES;
    }

    if (user.isFriend) {
        [_followBtn setTitle:@"好友" forState:UIControlStateNormal];
        _followBtn.backgroundColor = [[SCTheme brandGreenColor] colorWithAlphaComponent:0.18];
        [_followBtn setTitleColor:[SCTheme brandGreenColor] forState:UIControlStateNormal];
    } else if (user.isFollowing) {
        [_followBtn setTitle:@"已关注" forState:UIControlStateNormal];
        _followBtn.backgroundColor = [SCTheme cardColor];
        [_followBtn setTitleColor:[SCTheme textSecondaryColor] forState:UIControlStateNormal];
    } else {
        [_followBtn setTitle:(user.isFollowedBy ? @"回关" : @"+ 关注") forState:UIControlStateNormal];
        _followBtn.backgroundColor = [SCTheme brandGreenColor];
        [_followBtn setTitleColor:[SCTheme pureBlackColor] forState:UIControlStateNormal];
    }
}

- (void)handleFollow { if (self.onFollowTap) self.onFollowTap(); }
- (void)handleChat { if (self.onChatTap) self.onChatTap(); }
- (void)handlePlay { if (self.onPlayTap) self.onPlayTap(); }

@end

@interface SCFriendsViewController () <UITableViewDataSource, UITableViewDelegate, UISearchBarDelegate>
@property (nonatomic, strong) UISegmentedControl *segmented;
@property (nonatomic, strong) UISearchBar *searchBar;
@property (nonatomic, strong) MASConstraint *searchHeightConstraint;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UILabel *emptyLabel;
@property (nonatomic, copy) NSArray<SCSocialUser *> *searchResults;
@property (nonatomic, strong, nullable) NSTimer *searchDebounce;
@end

@implementation SCFriendsViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme backgroundColor];
    self.searchResults = @[];
    [self setupUI];
    self.segmented.selectedSegmentIndex = MIN(MAX(self.initialSegmentIndex, 0), 3);
    [self updateSearchVisibility];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadList) name:SCSocialStateDidUpdateNotification object:nil];
    [[SCSocialManager sharedManager] refreshFriendsAndActivityWithCompletion:nil];
    if (self.segmented.selectedSegmentIndex == 3) {
        [self executeSearch:@""];
    }
}

- (void)dealloc {
    [self.searchDebounce invalidate];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)setupUI {
    UIButton *backBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [backBtn setImage:[UIImage systemImageNamed:@"chevron.left"] forState:UIControlStateNormal];
    backBtn.tintColor = [SCTheme textPrimaryColor];
    [backBtn addTarget:self action:@selector(goBack) forControlEvents:UIControlEventTouchUpInside];

    UILabel *title = [UILabel new];
    title.text = @"好友与动态";
    title.font = [SCTheme pageTitleFont];
    title.textColor = [SCTheme textPrimaryColor];

    UIButton *statusBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [statusBtn setTitle:@"状态" forState:UIControlStateNormal];
    statusBtn.titleLabel.font = [SCTheme subheadlineBoldFont];
    [statusBtn setTitleColor:[SCTheme brandGreenColor] forState:UIControlStateNormal];
    [statusBtn addTarget:self action:@selector(openStatusEditor) forControlEvents:UIControlEventTouchUpInside];

    _segmented = [[UISegmentedControl alloc] initWithItems:@[@"好友", @"关注中", @"粉丝", @"找朋友"]];
    _segmented.backgroundColor = [SCTheme cardColor];
    _segmented.selectedSegmentTintColor = [SCTheme brandGreenColor];
    [_segmented setTitleTextAttributes:@{NSForegroundColorAttributeName: [SCTheme textSecondaryColor], NSFontAttributeName: [SCTheme subheadlineBoldFont]} forState:UIControlStateNormal];
    [_segmented setTitleTextAttributes:@{NSForegroundColorAttributeName: [SCTheme pureBlackColor], NSFontAttributeName: [SCTheme subheadlineBoldFont]} forState:UIControlStateSelected];
    [_segmented addTarget:self action:@selector(segmentChanged) forControlEvents:UIControlEventValueChanged];

    _searchBar = [UISearchBar new];
    _searchBar.searchBarStyle = UISearchBarStyleMinimal;
    _searchBar.placeholder = @"搜索用户名或昵称（如 alice / bob）";
    _searchBar.barStyle = UIBarStyleBlack;
    _searchBar.tintColor = [SCTheme brandGreenColor];
    _searchBar.delegate = self;
    _searchBar.searchTextField.textColor = [SCTheme textPrimaryColor];

    _tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _tableView.backgroundColor = [UIColor clearColor];
    _tableView.separatorColor = [SCTheme separatorColor];
    _tableView.rowHeight = 72.0;
    _tableView.dataSource = self;
    _tableView.delegate = self;
    _tableView.contentInset = UIEdgeInsetsMake(0, 0, SCMiniPlayerHeight + 24.0, 0);
    [_tableView registerClass:[SCFriendRowCell class] forCellReuseIdentifier:@"FriendCell"];

    _emptyLabel = [UILabel new];
    _emptyLabel.font = [SCTheme bodyFont];
    _emptyLabel.textColor = [SCTheme textSecondaryColor];
    _emptyLabel.textAlignment = NSTextAlignmentCenter;
    _emptyLabel.numberOfLines = 0;

    [self.view addSubview:backBtn];
    [self.view addSubview:title];
    [self.view addSubview:statusBtn];
    [self.view addSubview:_segmented];
    [self.view addSubview:_searchBar];
    [self.view addSubview:_tableView];
    [self.view addSubview:_emptyLabel];

    [backBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.view.mas_safeAreaLayoutGuideTop).offset(8.0);
        make.left.equalTo(self.view.mas_safeAreaLayoutGuideLeft).offset(8.0);
        make.size.mas_equalTo(CGSizeMake(40.0, 40.0));
    }];
    [title mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(backBtn.mas_right).offset(4.0);
        make.centerY.equalTo(backBtn);
    }];
    [statusBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(self.view.mas_safeAreaLayoutGuideRight).offset(-SCMarginHorizontal);
        make.centerY.equalTo(backBtn);
        make.height.mas_equalTo(36.0);
    }];
    [_segmented mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(backBtn.mas_bottom).offset(12.0);
        make.left.right.equalTo(self.view).inset(SCMarginHorizontal);
        make.height.mas_equalTo(34.0);
    }];
    [_searchBar mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_segmented.mas_bottom).offset(8.0);
        make.left.right.equalTo(self.view).inset(8.0);
        self.searchHeightConstraint = make.height.mas_equalTo(0);
    }];
    [_tableView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_searchBar.mas_bottom).offset(4.0);
        make.left.right.bottom.equalTo(self.view);
    }];
    [_emptyLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.center.equalTo(_tableView);
        make.left.right.equalTo(self.view).inset(32.0);
    }];
}

- (void)updateSearchVisibility {
    BOOL isSearch = (self.segmented.selectedSegmentIndex == 3);
    self.searchBar.hidden = !isSearch;
    self.searchHeightConstraint.mas_equalTo(isSearch ? 48.0 : 0.0);
    [self.view layoutIfNeeded];
    [self reloadList];
}

- (void)segmentChanged {
    [self.view endEditing:YES];
    [self updateSearchVisibility];
    if (self.segmented.selectedSegmentIndex == 3 && self.searchResults.count == 0) {
        [self executeSearch:self.searchBar.text ?: @""];
    }
}

- (NSArray<SCSocialUser *> *)currentUsers {
    SCSocialManager *sm = [SCSocialManager sharedManager];
    switch (self.segmented.selectedSegmentIndex) {
        case 0: return sm.friends;
        case 1: return sm.following;
        case 2: return sm.followers;
        default: return self.searchResults;
    }
}

- (void)reloadList {
    NSArray *list = [self currentUsers];
    self.emptyLabel.hidden = (list.count > 0);
    if (list.count == 0) {
        NSArray *tips = @[
            @"还没有互关好友，去「找朋友」关注一位吧",
            @"你还没有关注任何人",
            @"还没有粉丝",
            @"没有找到匹配的用户"
        ];
        self.emptyLabel.text = tips[self.segmented.selectedSegmentIndex];
    }
    [self.tableView reloadData];
}

- (void)executeSearch:(NSString *)query {
    __weak typeof(self) weakSelf = self;
    [[SCSocialAPIClient sharedClient] searchUsersWithQuery:query ?: @"" completion:^(NSArray<SCSocialUser *> *users, NSError *error) {
        if (error) {
            [SCToast showMessage:error.localizedDescription ?: @"搜索用户失败"];
            return;
        }
        weakSelf.searchResults = users ?: @[];
        if (weakSelf.segmented.selectedSegmentIndex == 3) {
            [weakSelf reloadList];
        }
    }];
}

#pragma mark - UISearchBarDelegate

- (void)searchBar:(UISearchBar *)searchBar textDidChange:(NSString *)searchText {
    [self.searchDebounce invalidate];
    __weak typeof(self) weakSelf = self;
    self.searchDebounce = [NSTimer scheduledTimerWithTimeInterval:0.3 repeats:NO block:^(__unused NSTimer *t) {
        [weakSelf executeSearch:searchText];
    }];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar {
    [searchBar resignFirstResponder];
    [self executeSearch:searchBar.text ?: @""];
}

#pragma mark - UITableViewDataSource

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)[self currentUsers].count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    SCFriendRowCell *cell = [tableView dequeueReusableCellWithIdentifier:@"FriendCell" forIndexPath:indexPath];
    SCSocialUser *user = [self currentUsers][indexPath.row];
    [cell configureWithUser:user];

    __weak typeof(self) weakSelf = self;
    cell.onFollowTap = ^{
        if (user.isFollowing) {
            [[SCSocialAPIClient sharedClient] unfollowUserId:user.userId completion:^(BOOL ok, NSError *err) {
                if (ok) {
                    [SCToast showMessage:@"已取消关注"];
                    [[SCSocialManager sharedManager] refreshFriendsAndActivityWithCompletion:^{
                        if (weakSelf.segmented.selectedSegmentIndex == 3) {
                            [weakSelf executeSearch:weakSelf.searchBar.text ?: @""];
                        }
                    }];
                } else if (err) {
                    [SCToast showMessage:err.localizedDescription];
                }
            }];
        } else {
            [[SCSocialAPIClient sharedClient] followUserId:user.userId completion:^(__unused BOOL f, __unused BOOL isFriend, NSString *msg, NSError *err) {
                if (err) {
                    [SCToast showMessage:err.localizedDescription];
                    return;
                }
                [SCToast showMessage:msg ?: @"已关注"];
                [[SCSocialManager sharedManager] refreshFriendsAndActivityWithCompletion:^{
                    if (weakSelf.segmented.selectedSegmentIndex == 3) {
                        [weakSelf executeSearch:weakSelf.searchBar.text ?: @""];
                    }
                }];
            }];
        }
    };
    cell.onChatTap = ^{
        SCChatViewController *chatVC = [[SCChatViewController alloc] initWithPeer:user conversationId:0];
        [weakSelf.navigationController pushViewController:chatVC animated:YES];
    };
    cell.onPlayTap = ^{
        SCSocialTrack *tr = user.nowPlaying.track;
        if (tr) {
            [[SCMusicPlayerManager sharedManager] playSong:[tr toSongModel]];
            [SCToast showMessage:[NSString stringWithFormat:@"正在播放《%@》", tr.name]];
        }
    };
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    SCSocialUser *user = [self currentUsers][indexPath.row];
    SCChatViewController *chatVC = [[SCChatViewController alloc] initWithPeer:user conversationId:0];
    [self.navigationController pushViewController:chatVC animated:YES];
}

#pragma mark - Actions

- (void)goBack { [self.navigationController popViewControllerAnimated:YES]; }

- (void)openStatusEditor {
    [SCFriendsViewController presentStatusEditorFromViewController:self];
}

+ (void)presentStatusEditorFromViewController:(UIViewController *)vc {
    SCSocialManager *sm = [SCSocialManager sharedManager];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"我的状态与隐私"
                                                                   message:(sm.incognitoListening ? @"当前已开启隐身收听（好友看不到你的正在听）" : @"正在听歌曲会实时分享给互关好友")
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    sheet.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;

    NSArray *presets = @[
        @[@"🎧", @"沉浸听歌中"],
        @[@"☕", @"咖啡馆写代码"],
        @[@"🌙", @"深夜放空中"],
        @[@"🏃", @"运动燃脂中"]
    ];
    for (NSArray *p in presets) {
        NSString *title = [NSString stringWithFormat:@"%@ %@", p[0], p[1]];
        [sheet addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            [sm updateStatusEmoji:p[0] text:p[1] isBusy:NO completion:^(BOOL ok, NSString *err) {
                [SCToast showMessage:ok ? [NSString stringWithFormat:@"状态已更新：%@", title] : (err ?: @"更新失败")];
            }];
        }]];
    }

    NSString *incogTitle = sm.incognitoListening ? @"关闭隐身收听（恢复分享）" : @"开启隐身收听";
    [sheet addAction:[UIAlertAction actionWithTitle:incogTitle style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        [sm setIncognitoListening:!sm.incognitoListening];
        [SCToast showMessage:sm.incognitoListening ? @"已开启隐身收听" : @"已关闭隐身收听"];
    }]];

    [sheet addAction:[UIAlertAction actionWithTitle:@"清除当前状态" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *a) {
        [sm clearStatusWithCompletion:^(BOOL ok) {
            [SCToast showMessage:ok ? @"已清除状态" : @"清除失败"];
        }];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [vc presentViewController:sheet animated:YES completion:nil];
}

@end
