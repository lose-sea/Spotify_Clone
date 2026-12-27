//
//  SCListenRoomViewController.m
//  SpotifyClone
//

#import "SCListenRoomViewController.h"
#import "../../Managers/SCSocialManager.h"
#import "../../Managers/SCMusicPlayerManager.h"
#import "../../Services/SCSearchService.h"
#import "../../Services/SCRealtimeClient.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCURLHelper.h"
#import "../../Utils/SCToast.h"
#import <Masonry/Masonry.h>
#import <SDWebImage/SDWebImage.h>

#pragma mark - 内置搜歌点歌弹窗（用于立即切歌或加入共享队列）

@interface SCRoomSongPickerViewController : UIViewController <UITableViewDataSource, UITableViewDelegate, UISearchBarDelegate>
@property (nonatomic, copy, nullable) void (^onPickSong)(SCSongModel *song, BOOL playNow);
@end

@implementation SCRoomSongPickerViewController {
    UISearchBar *_searchBar;
    UITableView *_tableView;
    SCSearchService *_searchService;
    NSArray<SCSongModel *> *_songs;
    NSTimer *_debounce;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme surfaceColor];
    _searchService = [[SCSearchService alloc] init];
    _songs = @[];

    UILabel *title = [UILabel new];
    title.text = @"搜索点歌";
    title.font = [SCTheme sectionTitleFont];
    title.textColor = [SCTheme textPrimaryColor];

    UIButton *closeBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [closeBtn setTitle:@"关闭" forState:UIControlStateNormal];
    [closeBtn setTitleColor:[SCTheme textSecondaryColor] forState:UIControlStateNormal];
    [closeBtn addTarget:self action:@selector(dismissSelf) forControlEvents:UIControlEventTouchUpInside];

    _searchBar = [UISearchBar new];
    _searchBar.searchBarStyle = UISearchBarStyleMinimal;
    _searchBar.placeholder = @"搜索歌名或歌手（如 周杰伦 / 晴天）";
    _searchBar.barStyle = UIBarStyleBlack;
    _searchBar.tintColor = [SCTheme brandGreenColor];
    _searchBar.delegate = self;
    _searchBar.searchTextField.textColor = [SCTheme textPrimaryColor];

    _tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _tableView.backgroundColor = [UIColor clearColor];
    _tableView.separatorColor = [SCTheme separatorColor];
    _tableView.rowHeight = 60.0;
    _tableView.dataSource = self;
    _tableView.delegate = self;

    [self.view addSubview:title];
    [self.view addSubview:closeBtn];
    [self.view addSubview:_searchBar];
    [self.view addSubview:_tableView];

    [title mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.view).offset(18.0);
        make.left.equalTo(self.view).offset(SCMarginHorizontal);
    }];
    [closeBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.centerY.equalTo(title);
        make.right.equalTo(self.view).offset(-SCMarginHorizontal);
    }];
    [_searchBar mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(title.mas_bottom).offset(8.0);
        make.left.right.equalTo(self.view).inset(8.0);
    }];
    [_tableView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_searchBar.mas_bottom);
        make.left.right.bottom.equalTo(self.view);
    }];

    [self runSearch:@"周杰伦"];
}

- (void)dealloc { [_debounce invalidate]; [_searchService cancelCurrentSearch]; }
- (void)dismissSelf { [self dismissViewControllerAnimated:YES completion:nil]; }

- (void)runSearch:(NSString *)keyword {
    NSString *kw = [keyword stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (kw.length == 0) return;
    __weak typeof(self) weakSelf = self;
    [_searchService searchWithKeyword:kw type:SCSearchTypeSong limit:20 offset:0 completion:^(NSArray *items, __unused BOOL hasMore, __unused NSError *err) {
        if (!weakSelf) return;
        __strong typeof(weakSelf) s = weakSelf;
        s->_songs = items ?: @[];
        [s->_tableView reloadData];
    }];
}

- (void)searchBar:(UISearchBar *)searchBar textDidChange:(NSString *)searchText {
    [_debounce invalidate];
    __weak typeof(self) weakSelf = self;
    _debounce = [NSTimer scheduledTimerWithTimeInterval:0.35 repeats:NO block:^(__unused NSTimer *t) {
        [weakSelf runSearch:searchText];
    }];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar {
    [searchBar resignFirstResponder];
    [self runSearch:searchBar.text ?: @""];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return (NSInteger)_songs.count; }

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"PickCell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"PickCell"];
        cell.backgroundColor = [UIColor clearColor];
        cell.textLabel.textColor = [SCTheme textPrimaryColor];
        cell.textLabel.font = [SCTheme bodyBoldFont];
        cell.detailTextLabel.textColor = [SCTheme textSecondaryColor];
        cell.detailTextLabel.font = [SCTheme captionFont];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    }
    SCSongModel *song = _songs[indexPath.row];
    cell.textLabel.text = song.name;
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ · %@", song.artistName, song.albumName];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    SCSongModel *song = _songs[indexPath.row];
    BOOL canControl = [SCSocialManager sharedManager].canControlActiveRoom;
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:song.name message:song.artistName preferredStyle:UIAlertControllerStyleActionSheet];
    sheet.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    __weak typeof(self) weakSelf = self;
    [sheet addAction:[UIAlertAction actionWithTitle:@"加入共享队列" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        if (weakSelf.onPickSong) weakSelf.onPickSong(song, NO);
        [weakSelf dismissViewControllerAnimated:YES completion:nil];
    }]];
    if (canControl) {
        [sheet addAction:[UIAlertAction actionWithTitle:@"立即切到这首" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            if (weakSelf.onPickSong) weakSelf.onPickSong(song, YES);
            [weakSelf dismissViewControllerAnimated:YES completion:nil];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:sheet animated:YES completion:nil];
}

@end

#pragma mark - 一起听大厅

@interface SCRoomsLobbyViewController () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIRefreshControl *refreshControl;
@property (nonatomic, strong) UILabel *emptyLabel;
@end

@implementation SCRoomsLobbyViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme backgroundColor];
    [self setupUI];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadData) name:SCSocialStateDidUpdateNotification object:nil];
    [self fetchRooms];
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }

- (void)setupUI {
    UIButton *backBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [backBtn setImage:[UIImage systemImageNamed:@"chevron.left"] forState:UIControlStateNormal];
    backBtn.tintColor = [SCTheme textPrimaryColor];
    [backBtn addTarget:self action:@selector(goBack) forControlEvents:UIControlEventTouchUpInside];

    UILabel *title = [UILabel new];
    title.text = @"一起听大厅";
    title.font = [SCTheme pageTitleFont];
    title.textColor = [SCTheme textPrimaryColor];

    UIButton *codeBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [codeBtn setTitle:@"邀请码" forState:UIControlStateNormal];
    codeBtn.titleLabel.font = [SCTheme subheadlineBoldFont];
    [codeBtn setTitleColor:[SCTheme textPrimaryColor] forState:UIControlStateNormal];
    codeBtn.backgroundColor = [SCTheme cardColor];
    codeBtn.layer.cornerRadius = 15.0;
    codeBtn.contentEdgeInsets = UIEdgeInsetsMake(0, 12.0, 0, 12.0);
    [codeBtn addTarget:self action:@selector(promptJoinByCode) forControlEvents:UIControlEventTouchUpInside];

    UIButton *createBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [createBtn setTitle:@"+ 创建" forState:UIControlStateNormal];
    createBtn.titleLabel.font = [SCTheme subheadlineBoldFont];
    [createBtn setTitleColor:[SCTheme pureBlackColor] forState:UIControlStateNormal];
    createBtn.backgroundColor = [SCTheme brandGreenColor];
    createBtn.layer.cornerRadius = 15.0;
    createBtn.contentEdgeInsets = UIEdgeInsetsMake(0, 12.0, 0, 12.0);
    [createBtn addTarget:self action:@selector(promptCreateRoom) forControlEvents:UIControlEventTouchUpInside];

    _tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _tableView.backgroundColor = [UIColor clearColor];
    _tableView.separatorColor = [SCTheme separatorColor];
    _tableView.rowHeight = 84.0;
    _tableView.dataSource = self;
    _tableView.delegate = self;
    _tableView.contentInset = UIEdgeInsetsMake(6.0, 0, SCMiniPlayerHeight + 24.0, 0);

    _refreshControl = [UIRefreshControl new];
    _refreshControl.tintColor = [SCTheme brandGreenColor];
    [_refreshControl addTarget:self action:@selector(fetchRooms) forControlEvents:UIControlEventValueChanged];
    _tableView.refreshControl = _refreshControl;

    _emptyLabel = [UILabel new];
    _emptyLabel.text = @"暂无活跃房间，点右上角「+ 创建」开启你的音乐客厅";
    _emptyLabel.font = [SCTheme bodyFont];
    _emptyLabel.textColor = [SCTheme textSecondaryColor];
    _emptyLabel.textAlignment = NSTextAlignmentCenter;
    _emptyLabel.numberOfLines = 0;

    [self.view addSubview:backBtn];
    [self.view addSubview:title];
    [self.view addSubview:codeBtn];
    [self.view addSubview:createBtn];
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
    [createBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(self.view.mas_safeAreaLayoutGuideRight).offset(-SCMarginHorizontal);
        make.centerY.equalTo(backBtn);
        make.height.mas_equalTo(30.0);
    }];
    [codeBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(createBtn.mas_left).offset(-8.0);
        make.centerY.equalTo(backBtn);
        make.height.mas_equalTo(30.0);
    }];
    [_tableView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(backBtn.mas_bottom).offset(12.0);
        make.left.right.bottom.equalTo(self.view);
    }];
    [_emptyLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.center.equalTo(_tableView);
        make.left.right.equalTo(self.view).inset(32.0);
    }];
    [self reloadData];
}

- (void)fetchRooms {
    __weak typeof(self) weakSelf = self;
    [[SCSocialManager sharedManager] refreshRoomsWithCompletion:^{
        [weakSelf.refreshControl endRefreshing];
        [weakSelf reloadData];
    }];
}

- (void)reloadData {
    NSArray *list = [SCSocialManager sharedManager].rooms;
    self.emptyLabel.hidden = (list.count > 0);
    [self.tableView reloadData];
}

- (void)goBack { [self.navigationController popViewControllerAnimated:YES]; }

- (void)promptCreateRoom {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"创建一起听房间" message:@"默认全员可点歌和控播，房主可在房内切换权限" preferredStyle:UIAlertControllerStyleAlert];
    alert.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"例如：周末晚风音乐房";
        tf.textColor = [SCTheme textPrimaryColor];
    }];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"创建并进入" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        NSString *name = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (name.length == 0) name = @"我的音乐客厅";
        SCSongModel *curSong = [SCMusicPlayerManager sharedManager].currentSong;
        [[SCSocialManager sharedManager] createAndJoinRoomNamed:name privacy:@"public" controlMode:@"everyone" initialTrack:curSong completion:^(SCSocialRoom *room, NSError *err) {
            if (err || !room) { [SCToast showMessage:err.localizedDescription ?: @"创建房间失败"]; return; }
            [SCListenRoomViewController showJoinedRoomWithId:room.roomId from:weakSelf];
        }];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)promptJoinByCode {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"输入邀请码进房" message:@"例如预置房间邀请码：SPOT26" preferredStyle:UIAlertControllerStyleAlert];
    alert.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"6 位邀请码";
        tf.autocapitalizationType = UITextAutocapitalizationTypeAllCharacters;
        tf.textColor = [SCTheme textPrimaryColor];
    }];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"加入" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        NSString *code = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (code.length == 0) return;
        [[SCSocialManager sharedManager] joinRoomWithId:0 inviteCode:code completion:^(SCSocialRoom *room, NSError *err) {
            if (err || !room) { [SCToast showMessage:err.localizedDescription ?: @"未找到该邀请码房间"]; return; }
            [SCListenRoomViewController showJoinedRoomWithId:room.roomId from:weakSelf];
        }];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)[SCSocialManager sharedManager].rooms.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"RoomCell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"RoomCell"];
        cell.backgroundColor = [UIColor clearColor];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.textLabel.font = [SCTheme bodyBoldFont];
        cell.textLabel.textColor = [SCTheme textPrimaryColor];
        cell.detailTextLabel.font = [SCTheme captionFont];
        cell.detailTextLabel.textColor = [SCTheme textSecondaryColor];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }
    SCSocialRoom *r = [SCSocialManager sharedManager].rooms[indexPath.row];
    cell.textLabel.text = [NSString stringWithFormat:@"%@  ·  %ld人", r.name, (long)r.memberCount];
    NSString *trackDesc = r.currentTrack.name.length > 0 ? [NSString stringWithFormat:@"正在播《%@》", r.currentTrack.name] : @"等待点歌";
    cell.detailTextLabel.text = [NSString stringWithFormat:@"房主 %@ · 邀请码 %@ · %@", r.hostName, r.inviteCode, trackDesc];
    cell.imageView.image = [UIImage systemImageNamed:@"headphones.circle.fill"];
    cell.imageView.tintColor = [SCTheme brandGreenColor];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    SCSocialRoom *r = [SCSocialManager sharedManager].rooms[indexPath.row];
    __weak typeof(self) weakSelf = self;
    [[SCSocialManager sharedManager] joinRoomWithId:r.roomId inviteCode:nil completion:^(SCSocialRoom *room, NSError *err) {
        if (err || !room) { [SCToast showMessage:err.localizedDescription ?: @"加入失败"]; return; }
        [SCListenRoomViewController showJoinedRoomWithId:room.roomId from:weakSelf];
    }];
}

@end

#pragma mark - 一起听房间页

@interface SCListenRoomViewController () <UITableViewDataSource, UITextFieldDelegate>
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UIButton *codeButton;
@property (nonatomic, strong) UIButton *permButton;
@property (nonatomic, strong) UIStackView *membersStack;
@property (nonatomic, strong) UIImageView *coverView;
@property (nonatomic, strong) UILabel *songTitleLabel;
@property (nonatomic, strong) UILabel *songArtistLabel;
@property (nonatomic, strong) UILabel *syncBadgeLabel;
@property (nonatomic, strong) UISlider *progressSlider;
@property (nonatomic, strong) UILabel *elapsedLabel;
@property (nonatomic, strong) UILabel *totalLabel;
@property (nonatomic, strong) UIButton *playPauseBtn;
@property (nonatomic, strong) UIButton *nextBtn;
@property (nonatomic, strong) UISegmentedControl *bottomSeg;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIView *chatInputBar;
@property (nonatomic, strong) UITextField *chatField;
@property (nonatomic, strong) MASConstraint *chatInputHeight;
@property (nonatomic, strong) MASConstraint *chatInputBottomConstraint;
@property (nonatomic, strong) NSTimer *uiTimer;
@property (nonatomic, assign) BOOL isDraggingSlider;
/// 绑定本页所属房间，防止旧页面退出时误退新房。
@property (nonatomic, assign) int64_t roomId;
@property (nonatomic, assign) BOOL didExitRoom;
@end

@implementation SCListenRoomViewController

+ (void)showJoinedRoomWithId:(int64_t)roomId from:(nullable UIViewController *)source {
    SCSocialManager *social = [SCSocialManager sharedManager];
    if (roomId <= 0 || social.activeRoom.roomId != roomId) return;
    UINavigationController *nav = source.navigationController;
    // 重复点击同一房间时，第二个成功回调不能把已展示的房间退出。
    if ([nav.topViewController isKindOfClass:self] && ((SCListenRoomViewController *)nav.topViewController).roomId == roomId) return;
    if (!source.viewIfLoaded.window || nav.topViewController != source || source.isMovingFromParentViewController ||
        (nav.tabBarController && nav.tabBarController.selectedViewController != nav) ||
        UIApplication.sharedApplication.applicationState == UIApplicationStateBackground) {
        [social leaveActiveRoomWithCompletion:nil];
        return;
    }
    SCListenRoomViewController *vc = [SCListenRoomViewController new];
    vc.roomId = roomId;
    [nav pushViewController:vc animated:YES];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    // 完成转场才退房：取消侧滑不会走到这里。点歌和邀请弹窗仍属于房间。
    UIViewController *modal = self.presentedViewController;
    BOOL isRoomSheet = [modal isKindOfClass:SCRoomSongPickerViewController.class] ||
                       [modal isKindOfClass:UIAlertController.class];
    if (isRoomSheet && self.navigationController.topViewController == self &&
        (!self.tabBarController || self.tabBarController.selectedViewController == self.navigationController)) return;
    [self exitRoom];
}

- (void)handleBackground:(NSNotification *)note {
    [self exitRoom];
}

- (void)exitRoom {
    if (self.didExitRoom) return;
    self.didExitRoom = YES;
    [self.uiTimer invalidate];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    SCSocialManager *social = [SCSocialManager sharedManager];
    if (self.roomId > 0 && social.activeRoom.roomId == self.roomId) {
        [social leaveActiveRoomWithCompletion:nil];
    }

    // 切换 Tab 或进入后台不会自动 pop。转场结束后只移除本页，保留大厅或私聊的导航历史。
    UINavigationController *nav = self.navigationController;
    if (![nav.viewControllers containsObject:self]) return;
    if (self.presentedViewController) [self dismissViewControllerAnimated:NO completion:nil];
    dispatch_async(dispatch_get_main_queue(), ^{
        NSMutableArray *stack = [nav.viewControllers mutableCopy];
        if (stack.count < 2 || ![stack containsObject:self]) return;
        [stack removeObjectIdenticalTo:self];
        [nav setViewControllers:stack animated:NO];
    });
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme backgroundColor];
    [self setupUI];

    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    if (!self.roomId) self.roomId = [SCSocialManager sharedManager].activeRoom.roomId;
    [nc addObserver:self selector:@selector(handleBackground:) name:UIApplicationDidEnterBackgroundNotification object:nil];
    [nc addObserver:self selector:@selector(refreshRoomUI) name:SCSocialRoomDidUpdateNotification object:nil];
    [nc addObserver:self selector:@selector(refreshChatUI) name:SCSocialRoomChatDidReceiveNotification object:nil];
    [nc addObserver:self selector:@selector(handleKeyboard:) name:UIKeyboardWillChangeFrameNotification object:nil];
    [nc addObserver:self selector:@selector(refreshRoomUI) name:SCPlayerTrackDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(refreshRoomUI) name:SCPlayerStateDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(updateProgressUI) name:SCPlayerProgressDidChangeNotification object:nil];

    __weak typeof(self) weakSelf = self;
    self.uiTimer = [NSTimer scheduledTimerWithTimeInterval:0.5 repeats:YES block:^(__unused NSTimer *t) {
        [weakSelf updateProgressUI];
    }];
    [self refreshRoomUI];
}

- (void)dealloc {
    [self.uiTimer invalidate];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)setupUI {
    UIButton *backBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [backBtn setImage:[UIImage systemImageNamed:@"chevron.left"] forState:UIControlStateNormal];
    backBtn.tintColor = [SCTheme textPrimaryColor];
    [backBtn addTarget:self action:@selector(goBack) forControlEvents:UIControlEventTouchUpInside];

    _titleLabel = [UILabel new];
    _titleLabel.font = [SCTheme sectionTitleFont];
    _titleLabel.textColor = [SCTheme textPrimaryColor];

    UIButton *inviteBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [inviteBtn setImage:[UIImage systemImageNamed:@"person.badge.plus"] forState:UIControlStateNormal];
    inviteBtn.tintColor = [SCTheme brandGreenColor];
    [inviteBtn addTarget:self action:@selector(inviteFriendTapped) forControlEvents:UIControlEventTouchUpInside];

    UIButton *leaveBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [leaveBtn setTitle:@"离开" forState:UIControlStateNormal];
    leaveBtn.titleLabel.font = [SCTheme subheadlineBoldFont];
    [leaveBtn setTitleColor:[SCTheme errorColor] forState:UIControlStateNormal];
    [leaveBtn addTarget:self action:@selector(goBack) forControlEvents:UIControlEventTouchUpInside];

    _codeButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _codeButton.backgroundColor = [SCTheme cardColor];
    _codeButton.layer.cornerRadius = 11.0;
    _codeButton.titleLabel.font = [SCTheme captionFont];
    [_codeButton setTitleColor:[SCTheme brandGreenColor] forState:UIControlStateNormal];
    _codeButton.contentEdgeInsets = UIEdgeInsetsMake(0, 10.0, 0, 10.0);
    [_codeButton addTarget:self action:@selector(copyInviteCode) forControlEvents:UIControlEventTouchUpInside];

    _permButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _permButton.backgroundColor = [SCTheme cardColor];
    _permButton.layer.cornerRadius = 11.0;
    _permButton.titleLabel.font = [SCTheme captionFont];
    [_permButton setTitleColor:[SCTheme textSecondaryColor] forState:UIControlStateNormal];
    _permButton.contentEdgeInsets = UIEdgeInsetsMake(0, 10.0, 0, 10.0);
    [_permButton addTarget:self action:@selector(toggleControlMode) forControlEvents:UIControlEventTouchUpInside];

    UIScrollView *memberScroll = [UIScrollView new];
    memberScroll.showsHorizontalScrollIndicator = NO;
    _membersStack = [UIStackView new];
    _membersStack.axis = UILayoutConstraintAxisHorizontal;
    _membersStack.spacing = 10.0;
    [memberScroll addSubview:_membersStack];

    // 同步播放主卡片
    UIView *playerCard = [UIView new];
    playerCard.backgroundColor = [SCTheme surfaceElevatedColor];
    playerCard.layer.cornerRadius = 16.0;

    _coverView = [UIImageView new];
    _coverView.backgroundColor = [SCTheme cardColor];
    _coverView.layer.cornerRadius = 10.0;
    _coverView.clipsToBounds = YES;
    _coverView.contentMode = UIViewContentModeScaleAspectFill;

    _songTitleLabel = [UILabel new];
    _songTitleLabel.font = [SCTheme bodyBoldFont];
    _songTitleLabel.textColor = [SCTheme textPrimaryColor];
    _songTitleLabel.numberOfLines = 1;
    _songTitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;

    _songArtistLabel = [UILabel new];
    _songArtistLabel.font = [SCTheme subheadlineFont];
    _songArtistLabel.textColor = [SCTheme textSecondaryColor];
    _songArtistLabel.lineBreakMode = NSLineBreakByTruncatingTail;

    _syncBadgeLabel = [UILabel new];
    _syncBadgeLabel.font = [SCTheme captionFont];
    _syncBadgeLabel.textColor = [SCTheme brandGreenColor];

    UIButton *pickBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [pickBtn setTitle:@"点歌" forState:UIControlStateNormal];
    pickBtn.titleLabel.font = [SCTheme subheadlineBoldFont];
    [pickBtn setTitleColor:[SCTheme pureBlackColor] forState:UIControlStateNormal];
    pickBtn.backgroundColor = [SCTheme brandGreenColor];
    pickBtn.layer.cornerRadius = 15.0;
    [pickBtn addTarget:self action:@selector(openSongPicker) forControlEvents:UIControlEventTouchUpInside];

    _progressSlider = [UISlider new];
    _progressSlider.minimumTrackTintColor = [SCTheme brandGreenColor];
    _progressSlider.maximumTrackTintColor = [SCTheme cardColor];
    [_progressSlider addTarget:self action:@selector(sliderTouchDown) forControlEvents:UIControlEventTouchDown];
    [_progressSlider addTarget:self action:@selector(sliderTouchUp) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];

    _elapsedLabel = [UILabel new];
    _elapsedLabel.font = [SCTheme captionFont];
    _elapsedLabel.textColor = [SCTheme textSecondaryColor];
    _elapsedLabel.text = @"0:00";

    _totalLabel = [UILabel new];
    _totalLabel.font = [SCTheme captionFont];
    _totalLabel.textColor = [SCTheme textSecondaryColor];
    _totalLabel.text = @"0:00";

    _playPauseBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    _playPauseBtn.backgroundColor = [SCTheme textPrimaryColor];
    _playPauseBtn.tintColor = [SCTheme pureBlackColor];
    _playPauseBtn.layer.cornerRadius = 22.0;
    [_playPauseBtn setImage:[UIImage systemImageNamed:@"play.fill"] forState:UIControlStateNormal];
    [_playPauseBtn addTarget:self action:@selector(playPauseTapped) forControlEvents:UIControlEventTouchUpInside];

    _nextBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    _nextBtn.tintColor = [SCTheme textPrimaryColor];
    [_nextBtn setImage:[UIImage systemImageNamed:@"forward.end.fill"] forState:UIControlStateNormal];
    [_nextBtn addTarget:self action:@selector(nextTapped) forControlEvents:UIControlEventTouchUpInside];

    [playerCard addSubview:_coverView];
    [playerCard addSubview:_songTitleLabel];
    [playerCard addSubview:_songArtistLabel];
    [playerCard addSubview:_syncBadgeLabel];
    [playerCard addSubview:pickBtn];
    [playerCard addSubview:_progressSlider];
    [playerCard addSubview:_elapsedLabel];
    [playerCard addSubview:_totalLabel];
    [playerCard addSubview:_playPauseBtn];
    [playerCard addSubview:_nextBtn];

    _bottomSeg = [[UISegmentedControl alloc] initWithItems:@[@"共享队列", @"房内聊天"]];
    _bottomSeg.backgroundColor = [SCTheme cardColor];
    _bottomSeg.selectedSegmentTintColor = [SCTheme brandGreenColor];
    [_bottomSeg setTitleTextAttributes:@{NSForegroundColorAttributeName: [SCTheme textSecondaryColor], NSFontAttributeName: [SCTheme subheadlineBoldFont]} forState:UIControlStateNormal];
    [_bottomSeg setTitleTextAttributes:@{NSForegroundColorAttributeName: [SCTheme pureBlackColor], NSFontAttributeName: [SCTheme subheadlineBoldFont]} forState:UIControlStateSelected];
    _bottomSeg.selectedSegmentIndex = 0;
    [_bottomSeg addTarget:self action:@selector(bottomTabChanged) forControlEvents:UIControlEventValueChanged];

    _tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _tableView.backgroundColor = [UIColor clearColor];
    _tableView.separatorColor = [SCTheme separatorColor];
    _tableView.dataSource = self;
    _tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeInteractive;
    _tableView.estimatedRowHeight = 56.0;
    _tableView.rowHeight = UITableViewAutomaticDimension;

    _chatInputBar = [UIView new];
    _chatInputBar.backgroundColor = [SCTheme surfaceElevatedColor];
    _chatInputBar.clipsToBounds = YES;

    _chatField = [UITextField new];
    _chatField.backgroundColor = [SCTheme cardColor];
    _chatField.textColor = [SCTheme textPrimaryColor];
    _chatField.font = [SCTheme bodyFont];
    _chatField.layer.cornerRadius = 17.0;
    _chatField.leftView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 12.0, 34.0)];
    _chatField.leftViewMode = UITextFieldViewModeAlways;
    _chatField.returnKeyType = UIReturnKeySend;
    _chatField.delegate = self;
    _chatField.attributedPlaceholder = [[NSAttributedString alloc] initWithString:@"发一条房内弹幕..." attributes:@{NSForegroundColorAttributeName: [SCTheme textMutedColor]}];

    UIButton *sendBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [sendBtn setTitle:@"发送" forState:UIControlStateNormal];
    sendBtn.titleLabel.font = [SCTheme subheadlineBoldFont];
    [sendBtn setTitleColor:[SCTheme pureBlackColor] forState:UIControlStateNormal];
    sendBtn.backgroundColor = [SCTheme brandGreenColor];
    sendBtn.layer.cornerRadius = 16.0;
    [sendBtn addTarget:self action:@selector(sendRoomChat) forControlEvents:UIControlEventTouchUpInside];

    [_chatInputBar addSubview:_chatField];
    [_chatInputBar addSubview:sendBtn];

    [self.view addSubview:backBtn];
    [self.view addSubview:_titleLabel];
    [self.view addSubview:inviteBtn];
    [self.view addSubview:leaveBtn];
    [self.view addSubview:_codeButton];
    [self.view addSubview:_permButton];
    [self.view addSubview:memberScroll];
    [self.view addSubview:playerCard];
    [self.view addSubview:_bottomSeg];
    [self.view addSubview:_tableView];
    [self.view addSubview:_chatInputBar];

    [backBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.view.mas_safeAreaLayoutGuideTop).offset(6.0);
        make.left.equalTo(self.view.mas_safeAreaLayoutGuideLeft).offset(8.0);
        make.size.mas_equalTo(CGSizeMake(40.0, 40.0));
    }];
    [_titleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(backBtn.mas_right).offset(2.0);
        make.centerY.equalTo(backBtn);
        make.right.lessThanOrEqualTo(inviteBtn.mas_left).offset(-6.0);
    }];
    [leaveBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(self.view.mas_safeAreaLayoutGuideRight).offset(-SCMarginHorizontal);
        make.centerY.equalTo(backBtn);
    }];
    [inviteBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(leaveBtn.mas_left).offset(-10.0);
        make.centerY.equalTo(backBtn);
        make.size.mas_equalTo(CGSizeMake(34.0, 34.0));
    }];
    [_codeButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(backBtn.mas_bottom).offset(4.0);
        make.left.equalTo(self.view).offset(SCMarginHorizontal);
        make.height.mas_equalTo(22.0);
    }];
    [_permButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(_codeButton.mas_right).offset(8.0);
        make.centerY.equalTo(_codeButton);
        make.height.mas_equalTo(22.0);
    }];
    [memberScroll mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_codeButton.mas_bottom).offset(10.0);
        make.left.right.equalTo(self.view).inset(SCMarginHorizontal);
        make.height.mas_equalTo(44.0);
    }];
    [_membersStack mas_makeConstraints:^(MASConstraintMaker *make) {
        make.edges.equalTo(memberScroll);
        make.height.equalTo(memberScroll);
    }];
    [playerCard mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(memberScroll.mas_bottom).offset(10.0);
        make.left.right.equalTo(self.view).inset(SCMarginHorizontal);
    }];
    [_coverView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.left.equalTo(playerCard).offset(14.0);
        make.size.mas_equalTo(CGSizeMake(64.0, 64.0));
    }];
    [pickBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(playerCard).offset(-14.0);
        make.top.equalTo(_coverView);
        // 文本变化只能压缩文字列，不让 Auto Layout 把点歌按钮挤掉。
        make.size.mas_equalTo(CGSizeMake(52.0, 30.0));
    }];
    [_songTitleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(_coverView.mas_right).offset(SCCardSpacing);
        make.right.equalTo(pickBtn.mas_left).offset(-8.0);
        make.top.equalTo(_coverView).offset(2.0);
    }];
    [_songArtistLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.right.equalTo(_songTitleLabel);
        make.top.equalTo(_songTitleLabel.mas_bottom).offset(4.0);
    }];
    [_syncBadgeLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(_songTitleLabel);
        make.right.lessThanOrEqualTo(playerCard).offset(-14.0);
        make.top.equalTo(_songArtistLabel.mas_bottom).offset(4.0);
    }];
    [_progressSlider mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_coverView.mas_bottom).offset(12.0);
        make.left.right.equalTo(playerCard).inset(14.0);
    }];
    [_elapsedLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_progressSlider.mas_bottom).offset(2.0);
        make.left.equalTo(_progressSlider);
    }];
    [_totalLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_elapsedLabel);
        make.right.equalTo(_progressSlider);
    }];
    [_playPauseBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_elapsedLabel.mas_bottom).offset(6.0);
        make.centerX.equalTo(playerCard);
        make.size.mas_equalTo(CGSizeMake(44.0, 44.0));
        make.bottom.equalTo(playerCard).offset(-14.0);
    }];
    [_nextBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(_playPauseBtn.mas_right).offset(24.0);
        make.centerY.equalTo(_playPauseBtn);
        make.size.mas_equalTo(CGSizeMake(36.0, 36.0));
    }];
    [_bottomSeg mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(playerCard.mas_bottom).offset(14.0);
        make.left.right.equalTo(self.view).inset(SCMarginHorizontal);
        make.height.mas_equalTo(32.0);
    }];
    [_chatInputBar mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.right.equalTo(self.view);
        self.chatInputBottomConstraint = make.bottom.equalTo(self.view.mas_safeAreaLayoutGuideBottom);
        self.chatInputHeight = make.height.mas_equalTo(0);
    }];
    [sendBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(_chatInputBar).offset(-12.0);
        make.centerY.equalTo(_chatInputBar);
        make.size.mas_equalTo(CGSizeMake(56.0, 32.0));
    }];
    [_chatField mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(_chatInputBar).offset(12.0);
        make.right.equalTo(sendBtn.mas_left).offset(-8.0);
        make.centerY.equalTo(_chatInputBar);
        make.height.mas_equalTo(34.0);
    }];
    [_tableView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_bottomSeg.mas_bottom).offset(8.0);
        make.left.right.equalTo(self.view);
        make.bottom.equalTo(_chatInputBar.mas_top);
    }];
}

- (void)refreshRoomUI {
    SCSocialRoom *room = [SCSocialManager sharedManager].activeRoom;
    if (!room || room.roomId != self.roomId) {
        [self exitRoom];
        return;
    }
    self.titleLabel.text = room.name;
    [self.codeButton setTitle:[NSString stringWithFormat:@"邀请码 %@ · 复制", room.inviteCode] forState:UIControlStateNormal];
    BOOL isEveryone = [room.controlMode isEqualToString:@"everyone"];
    [self.permButton setTitle:(isEveryone ? @"全员可控" : @"仅房主可控") forState:UIControlStateNormal];

    for (UIView *sub in self.membersStack.arrangedSubviews) {
        [self.membersStack removeArrangedSubview:sub];
        [sub removeFromSuperview];
    }
    uint32_t palette[] = {0x1ED760, 0x509BF5, 0xFFA276, 0xB2A8F6, 0xFF9EBC};
    for (SCSocialRoomMember *m in room.members) {
        UIView *chip = [UIView new];
        chip.backgroundColor = [SCTheme cardColor];
        chip.layer.cornerRadius = 17.0;

        UILabel *av = [UILabel new];
        av.text = [m avatarInitial];
        av.font = [UIFont systemFontOfSize:11.0 weight:UIFontWeightBold];
        av.textColor = [SCTheme pureBlackColor];
        av.textAlignment = NSTextAlignmentCenter;
        av.backgroundColor = [SCTheme colorWithHex:palette[m.userId % 5] alpha:1.0];
        av.layer.cornerRadius = 12.0;
        av.clipsToBounds = YES;

        UIView *dot = [UIView new];
        dot.backgroundColor = m.isOnline ? [SCTheme brandGreenColor] : [SCTheme textMutedColor];
        dot.layer.cornerRadius = 4.5;
        dot.layer.borderWidth = 1.5;
        dot.layer.borderColor = [SCTheme cardColor].CGColor;

        UILabel *lbl = [UILabel new];
        lbl.text = m.isHost ? [NSString stringWithFormat:@"👑 %@", m.nickname] : m.nickname;
        lbl.font = [SCTheme captionFont];
        lbl.textColor = [SCTheme textPrimaryColor];

        [chip addSubview:av];
        [chip addSubview:dot];
        [chip addSubview:lbl];
        [av mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(chip).offset(5.0);
            make.centerY.equalTo(chip);
            make.size.mas_equalTo(CGSizeMake(24.0, 24.0));
        }];
        [dot mas_makeConstraints:^(MASConstraintMaker *make) {
            make.right.bottom.equalTo(av);
            make.size.mas_equalTo(CGSizeMake(9.0, 9.0));
        }];
        [lbl mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(av.mas_right).offset(6.0);
            make.right.equalTo(chip).offset(-10.0);
            make.centerY.equalTo(chip);
        }];
        [chip mas_makeConstraints:^(MASConstraintMaker *make) { make.height.mas_equalTo(34.0); }];
        [self.membersStack addArrangedSubview:chip];
    }

    SCSocialTrack *tr = room.currentTrack;
    self.songTitleLabel.text = tr.name.length > 0 ? tr.name : @"等待点歌";
    self.songArtistLabel.text = tr.artistName.length > 0 ? tr.artistName : @"点击右上角「点歌」开始一起听";
    [self.coverView sd_setImageWithURL:[SCURLHelper imageURLWithString:tr.coverURL size:200]
                      placeholderImage:[UIImage systemImageNamed:@"music.note"]];

    BOOL canCtrl = [SCSocialManager sharedManager].canControlActiveRoom;
    self.playPauseBtn.enabled = canCtrl;
    self.nextBtn.enabled = canCtrl;
    self.progressSlider.userInteractionEnabled = canCtrl;
    self.playPauseBtn.alpha = canCtrl ? 1.0 : 0.45;
    self.nextBtn.alpha = canCtrl ? 1.0 : 0.45;
    [self.playPauseBtn setImage:[UIImage systemImageNamed:(room.isPlaying ? @"pause.fill" : @"play.fill")] forState:UIControlStateNormal];

    BOOL wsOK = [SCRealtimeClient sharedClient].isConnected;
    double offset = [SCRealtimeClient sharedClient].clockOffsetMs;
    NSString *baseBadge = wsOK ? [NSString stringWithFormat:@"● 实时同步中（偏移 %.0fms）", offset] : @"○ 重连中...";
    SCMusicPlayerManager *player = [SCMusicPlayerManager sharedManager];
    if (tr.songId.length > 0 && [player.currentSong.songId isEqualToString:tr.songId] && player.currentSong.isTrial) {
        NSTimeInterval trialSec = player.currentSong.trialEndSeconds > 0 ? player.currentSong.trialEndSeconds : 30.0;
        self.syncBadgeLabel.text = [NSString stringWithFormat:@"%@ · VIP 试听版（%.0f秒）", baseBadge, trialSec];
    } else {
        self.syncBadgeLabel.text = baseBadge;
    }
    self.syncBadgeLabel.textColor = wsOK ? [SCTheme brandGreenColor] : [SCTheme textMutedColor];

    [self updateProgressUI];
    [self.tableView reloadData];
}

- (void)refreshChatUI {
    if (self.bottomSeg.selectedSegmentIndex == 1) {
        [self.tableView reloadData];
        NSInteger count = (NSInteger)[SCSocialManager sharedManager].activeRoomMessages.count;
        if (count > 0) {
            [self.tableView scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:count - 1 inSection:0]
                                  atScrollPosition:UITableViewScrollPositionBottom animated:YES];
        }
    }
}

- (void)updateProgressUI {
    SCSocialRoom *room = [SCSocialManager sharedManager].activeRoom;
    if (!room || self.isDraggingSlider) return;
    NSTimeInterval dur = [[SCSocialManager sharedManager] effectiveActiveRoomDurationSeconds];
    NSTimeInterval cur = [[SCSocialManager sharedManager] expectedActiveRoomPositionSeconds];
    if (dur > 0) {
        cur = MIN(cur, dur);
        self.progressSlider.maximumValue = (float)dur;
        self.progressSlider.value = (float)cur;
    } else {
        self.progressSlider.maximumValue = 1.0;
        self.progressSlider.value = 0;
    }
    self.elapsedLabel.text = [self formatTime:cur];
    self.totalLabel.text = [self formatTime:dur];
}

- (void)handleKeyboard:(NSNotification *)note {
    CGRect endFrame = [note.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    CGRect converted = [self.view convertRect:endFrame fromView:nil];
    CGFloat overlap = MAX(0, CGRectGetHeight(self.view.bounds) - CGRectGetMinY(converted) - self.view.safeAreaInsets.bottom);
    self.chatInputBottomConstraint.mas_equalTo(-overlap);
    [UIView animateWithDuration:0.25 animations:^{ [self.view layoutIfNeeded]; }];
}

- (NSString *)formatTime:(NSTimeInterval)sec {
    NSInteger s = MAX(0, (NSInteger)sec);
    return [NSString stringWithFormat:@"%ld:%02ld", (long)(s / 60), (long)(s % 60)];
}

#pragma mark - Actions

- (void)goBack { [self.navigationController popViewControllerAnimated:YES]; }

- (void)copyInviteCode {
    NSString *code = [SCSocialManager sharedManager].activeRoom.inviteCode;
    if (code.length > 0) {
        [UIPasteboard generalPasteboard].string = code;
        [SCToast showMessage:[NSString stringWithFormat:@"已复制邀请码：%@", code]];
    }
}

- (void)toggleControlMode {
    if (![SCSocialManager sharedManager].isActiveRoomHost) {
        [SCToast showMessage:@"只有房主可以切换控制权限"];
        return;
    }
    NSString *cur = [SCSocialManager sharedManager].activeRoom.controlMode;
    NSString *next = [cur isEqualToString:@"everyone"] ? @"host_only" : @"everyone";
    [[SCSocialManager sharedManager] roomUpdateControlMode:next completion:^(NSError *err) {
        if (err) [SCToast showMessage:err.localizedDescription];
        else [SCToast showMessage:[next isEqualToString:@"everyone"] ? @"已切换为全员可控" : @"已切换为仅房主可控"];
    }];
}

- (void)inviteFriendTapped {
    NSArray<SCSocialUser *> *friends = [SCSocialManager sharedManager].friends;
    if (friends.count == 0) {
        [SCToast showMessage:@"暂无好友可邀请"];
        return;
    }
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"邀请好友一起听" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    sheet.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    for (SCSocialUser *u in friends) {
        [sheet addAction:[UIAlertAction actionWithTitle:(u.nickname.length > 0 ? u.nickname : u.username) style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            [[SCSocialManager sharedManager] inviteFriendId:u.userId toActiveRoomWithCompletion:^(BOOL ok, NSString *err) {
                [SCToast showMessage:ok ? [NSString stringWithFormat:@"已邀请 %@", u.nickname] : (err ?: @"邀请失败")];
            }];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)openSongPicker {
    SCRoomSongPickerViewController *picker = [SCRoomSongPickerViewController new];
    picker.modalPresentationStyle = UIModalPresentationPageSheet;
    __weak typeof(self) weakSelf = self;
    picker.onPickSong = ^(SCSongModel *song, BOOL playNow) {
        if (!weakSelf || weakSelf.didExitRoom || weakSelf.roomId != [SCSocialManager sharedManager].activeRoom.roomId) return;
        if (playNow) {
            [[SCSocialManager sharedManager] roomSwitchToSong:song completion:^(NSError *err) {
                if (err) [SCToast showMessage:err.localizedDescription];
                else [SCToast showMessage:[NSString stringWithFormat:@"已切到《%@》", song.name]];
            }];
        } else {
            [[SCSocialManager sharedManager] roomAddSongToQueue:song completion:^(NSError *err) {
                if (err) [SCToast showMessage:err.localizedDescription];
                else [SCToast showMessage:[NSString stringWithFormat:@"已加入队列《%@》", song.name]];
            }];
        }
    };
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)sliderTouchDown { self.isDraggingSlider = YES; }
- (void)sliderTouchUp {
    self.isDraggingSlider = NO;
    [[SCSocialManager sharedManager] roomSeekToSeconds:self.progressSlider.value completion:^(NSError *err) {
        if (err) [SCToast showMessage:err.localizedDescription];
    }];
}

- (void)playPauseTapped {
    [[SCSocialManager sharedManager] roomTogglePlayPauseWithCompletion:^(NSError *err) {
        if (err) [SCToast showMessage:err.localizedDescription];
    }];
}

- (void)nextTapped {
    [[SCSocialManager sharedManager] roomNextTrackWithCompletion:^(NSError *err) {
        if (err) [SCToast showMessage:err.localizedDescription];
    }];
}

- (void)bottomTabChanged {
    BOOL isChat = (self.bottomSeg.selectedSegmentIndex == 1);
    self.chatInputHeight.mas_equalTo(isChat ? 50.0 : 0.0);
    [self.view layoutIfNeeded];
    [self.tableView reloadData];
    if (isChat) [self refreshChatUI];
}

- (void)sendRoomChat {
    NSString *text = [self.chatField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (text.length == 0) return;
    self.chatField.text = @"";
    [[SCSocialManager sharedManager] roomSendChatText:text completion:^(NSError *err) {
        if (err) [SCToast showMessage:err.localizedDescription];
    }];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [self sendRoomChat];
    return YES;
}

#pragma mark - UITableViewDataSource

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (self.bottomSeg.selectedSegmentIndex == 0) {
        return (NSInteger)[SCSocialManager sharedManager].activeRoom.queue.count;
    }
    return (NSInteger)[SCSocialManager sharedManager].activeRoomMessages.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"RoomSubCell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"RoomSubCell"];
        cell.backgroundColor = [UIColor clearColor];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    }
    if (self.bottomSeg.selectedSegmentIndex == 0) {
        SCSocialRoomQueueItem *q = [SCSocialManager sharedManager].activeRoom.queue[indexPath.row];
        cell.textLabel.text = q.track.name;
        cell.textLabel.font = [SCTheme bodyBoldFont];
        cell.textLabel.textColor = [SCTheme textPrimaryColor];
        cell.textLabel.numberOfLines = 1;
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ · %@ 点歌", q.track.artistName, q.addedByName];
        cell.detailTextLabel.font = [SCTheme captionFont];
        cell.detailTextLabel.textColor = [SCTheme textSecondaryColor];
    } else {
        SCSocialMessage *msg = [SCSocialManager sharedManager].activeRoomMessages[indexPath.row];
        cell.textLabel.text = [NSString stringWithFormat:@"%@：%@", msg.senderName, msg.body];
        cell.textLabel.font = [SCTheme subheadlineFont];
        cell.textLabel.textColor = [SCTheme textPrimaryColor];
        cell.textLabel.numberOfLines = 0;
        cell.detailTextLabel.text = @"";
    }
    return cell;
}

@end
