//
//  SCSearchViewController.m
//  SpotifyClone
//

#import "SCSearchViewController.h"
#import "../Detail/SCPlaylistDetailViewController.h"
#import "../Detail/SCAlbumDetailViewController.h"
#import "../Detail/SCArtistDetailViewController.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCURLHelper.h"
#import "../../Utils/SCToast.h"
#import "../../Services/SCSearchService.h"
#import "../../Services/SCMusicService.h"
#import "../../Managers/SCUserManager.h"
#import "../../Managers/SCLibraryManager.h"
#import "../../Managers/SCMusicPlayerManager.h"
#import "../../Managers/SCDownloadManager.h"
#import "../../Views/Common/SCSongTableViewCell.h"
#import <Masonry/Masonry.h>
#import <SDWebImage/SDWebImage.h>

@interface SCSearchViewController () <UITextFieldDelegate, UICollectionViewDataSource, UICollectionViewDelegate, UITableViewDataSource, UITableViewDelegate>

@property (nonatomic, strong) SCSearchService *searchService;
@property (nonatomic, strong) UIButton *avatarButton;
@property (nonatomic, strong) UITextField *searchField;
@property (nonatomic, strong) UIImageView *searchIconView;
@property (nonatomic, strong) UIButton *clearFieldButton;
@property (nonatomic, strong) UIButton *cancelButton;
@property (nonatomic, strong) MASConstraint *searchFieldRightConstraint;

@property (nonatomic, strong) UICollectionView *browseCollectionView;
@property (nonatomic, strong) UIView *searchPanelView;
@property (nonatomic, strong) NSArray<UIButton *> *typeChipButtons;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIActivityIndicatorView *loadingView;
@property (nonatomic, strong) UILabel *stateLabel;

@property (nonatomic, copy) NSArray<NSDictionary *> *browseCategories;
@property (nonatomic, copy) NSArray<NSString *> *searchHistory;
@property (nonatomic, strong) NSMutableArray *results;
@property (nonatomic, assign) SCSearchType currentType;
@property (nonatomic, assign) NSInteger currentOffset;
@property (nonatomic, assign) BOOL hasMore;
@property (nonatomic, assign) BOOL isSearchActive;
@property (nonatomic, assign) BOOL isShowingResults;
@property (nonatomic, assign) BOOL isLoadingPage;
@property (nonatomic, assign) NSUInteger searchToken;
@property (nonatomic, copy) NSString *activeKeyword;

@end

@implementation SCSearchViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme backgroundColor];
    self.searchService = [[SCSearchService alloc] init];
    self.currentType = SCSearchTypeSong;
    self.results = [NSMutableArray array];
    self.searchHistory = @[];
    self.browseCategories = @[
        @{@"title": @"华语", @"color": @(0xE13300)},
        @{@"title": @"流行", @"color": @(0x1E3264)},
        @{@"title": @"说唱", @"color": @(0xBA5D07)},
        @{@"title": @"摇滚", @"color": @(0x8D67AB)},
        @{@"title": @"民谣", @"color": @(0x148A08)},
        @{@"title": @"电子", @"color": @(0x0D73EC)},
        @{@"title": @"轻音乐", @"color": @(0x503750)},
        @{@"title": @"欧美", @"color": @(0xAF2896)},
        @{@"title": @"日语", @"color": @(0x006450)},
        @{@"title": @"怀旧", @"color": @(0x777777)},
        @{@"title": @"夜晚", @"color": @(0x2D46B9)},
        @{@"title": @"治愈", @"color": @(0x477D95)}
    ];

    [self setupHeaderAndSearchBar];
    [self setupBrowseGrid];
    [self setupSearchPanel];
    [self applySearchBarAppearanceForActive:NO];
    [self refreshAvatar];
    [self loadHistory];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refreshAvatar) name:SCUserDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadTable) name:SCPlayerTrackDidChangeNotification object:nil];
}

- (void)dealloc {
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)reloadTable { [self.tableView reloadData]; }

- (void)refreshAvatar {
    SCUserModel *u = [SCUserManager sharedManager].currentUser;
    [self.avatarButton setTitle:(u ? [u avatarInitial] : @"G") forState:UIControlStateNormal];
    self.avatarButton.backgroundColor = u.isGuest ? [SCTheme colorWithHex:0xB46B48 alpha:1.0] : [SCTheme colorWithHex:0x509BF5 alpha:1.0];
}

#pragma mark - UI Setup

- (void)setupHeaderAndSearchBar {
    _avatarButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _avatarButton.layer.cornerRadius = SCHeaderAvatarSize * 0.5;
    _avatarButton.clipsToBounds = YES;
    _avatarButton.titleLabel.font = [SCTheme bodyBoldFont];
    [_avatarButton setTitleColor:[SCTheme pureBlackColor] forState:UIControlStateNormal];
    [_avatarButton addTarget:self action:@selector(handleAvatarTap) forControlEvents:UIControlEventTouchUpInside];

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.text = @"搜索";
    titleLabel.font = [SCTheme pageTitleFont];
    titleLabel.textColor = [SCTheme textPrimaryColor];

    _searchField = [[UITextField alloc] init];
    _searchField.delegate = self;
    _searchField.tintColor = [SCTheme brandGreenColor];
    _searchField.font = [SCTheme bodyBoldFont];
    _searchField.layer.cornerRadius = 8.0;
    _searchField.returnKeyType = UIReturnKeySearch;
    _searchField.enablesReturnKeyAutomatically = YES;
    // 关闭自动纠错/拼写检查/首字母大写，避免搜索歌手名或拼音被系统误改
    _searchField.autocorrectionType = UITextAutocorrectionTypeNo;
    _searchField.spellCheckingType = UITextSpellCheckingTypeNo;
    _searchField.autocapitalizationType = UITextAutocapitalizationTypeNone;
    _searchField.clearButtonMode = UITextFieldViewModeNever;
    [_searchField addTarget:self action:@selector(handleTextChanged) forControlEvents:UIControlEventEditingChanged];

    UIView *leftBox = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 38.0, 44.0)];
    _searchIconView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"magnifyingglass"]];
    _searchIconView.frame = CGRectMake(12.0, 12.0, 20.0, 20.0);
    [leftBox addSubview:_searchIconView];
    _searchField.leftView = leftBox;
    _searchField.leftViewMode = UITextFieldViewModeAlways;

    // 自定义清除按钮（深浅两种输入框态都清晰可见，且清空时不收起键盘）
    _clearFieldButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _clearFieldButton.frame = CGRectMake(0, 0, 38.0, 44.0);
    [_clearFieldButton setImage:[UIImage systemImageNamed:@"xmark.circle.fill"] forState:UIControlStateNormal];
    _clearFieldButton.tintColor = [SCTheme textSecondaryColor];
    _clearFieldButton.hidden = YES;
    [_clearFieldButton addTarget:self action:@selector(handleClearFieldTap) forControlEvents:UIControlEventTouchUpInside];
    _searchField.rightView = _clearFieldButton;
    _searchField.rightViewMode = UITextFieldViewModeAlways;

    _cancelButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [_cancelButton setTitle:@"取消" forState:UIControlStateNormal];
    [_cancelButton setTitleColor:[SCTheme textPrimaryColor] forState:UIControlStateNormal];
    _cancelButton.titleLabel.font = [SCTheme subheadlineBoldFont];
    _cancelButton.hidden = YES;
    [_cancelButton addTarget:self action:@selector(handleCancelSearch) forControlEvents:UIControlEventTouchUpInside];

    [self.view addSubview:_avatarButton];
    [self.view addSubview:titleLabel];
    [self.view addSubview:_searchField];
    [self.view addSubview:_cancelButton];

    [_avatarButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.view.mas_safeAreaLayoutGuideTop).offset(10.0);
        make.left.equalTo(self.view).offset(SCMarginHorizontal);
        make.size.mas_equalTo(CGSizeMake(SCHeaderAvatarSize, SCHeaderAvatarSize));
    }];
    [titleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.centerY.equalTo(_avatarButton);
        make.left.equalTo(_avatarButton.mas_right).offset(12.0);
    }];
    [_cancelButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(self.view).offset(-SCMarginHorizontal);
        make.centerY.equalTo(_searchField);
        make.width.mas_equalTo(44.0);
    }];
    [_searchField mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_avatarButton.mas_bottom).offset(14.0);
        make.left.equalTo(self.view).offset(SCMarginHorizontal);
        self.searchFieldRightConstraint = make.right.equalTo(self.view).offset(-SCMarginHorizontal);
        make.height.mas_equalTo(46.0);
    }];
}

/// 对照实机截图：未激活为白底搜索条（411af25c...jpg），激活输入态为深灰底白字（88c89029...jpg）
- (void)applySearchBarAppearanceForActive:(BOOL)active {
    if (active) {
        self.searchField.backgroundColor = [SCTheme cardColor];
        self.searchField.textColor = [SCTheme textPrimaryColor];
        self.searchIconView.tintColor = [SCTheme textSecondaryColor];
        self.searchField.attributedPlaceholder = [[NSAttributedString alloc] initWithString:@"想听什么？"
                                                                                 attributes:@{NSForegroundColorAttributeName: [SCTheme textSecondaryColor]}];
    } else {
        self.searchField.backgroundColor = [SCTheme textPrimaryColor];
        self.searchField.textColor = [SCTheme pureBlackColor];
        self.searchIconView.tintColor = [SCTheme pureBlackColor];
        self.searchField.attributedPlaceholder = [[NSAttributedString alloc] initWithString:@"想听什么？"
                                                                                 attributes:@{NSForegroundColorAttributeName: [SCTheme cardHighlightColor]}];
    }
    self.clearFieldButton.hidden = !(active && self.searchField.text.length > 0);
}

- (void)setupBrowseGrid {
    UICollectionViewFlowLayout *flow = [[UICollectionViewFlowLayout alloc] init];
    CGFloat cardW = floor((CGRectGetWidth(UIScreen.mainScreen.bounds) - SCMarginHorizontal * 2 - 12.0) * 0.5);
    flow.itemSize = CGSizeMake(cardW, 92.0);
    flow.minimumLineSpacing = 12.0;
    flow.minimumInteritemSpacing = 12.0;
    flow.sectionInset = UIEdgeInsetsMake(16.0, SCMarginHorizontal, SCMiniPlayerHeight + 30.0, SCMarginHorizontal);

    _browseCollectionView = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:flow];
    _browseCollectionView.backgroundColor = [SCTheme backgroundColor];
    _browseCollectionView.dataSource = self;
    _browseCollectionView.delegate = self;
    [_browseCollectionView registerClass:[UICollectionViewCell class] forCellWithReuseIdentifier:@"CatCell"];
    [self.view addSubview:_browseCollectionView];

    [_browseCollectionView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_searchField.mas_bottom).offset(8.0);
        make.left.right.bottom.equalTo(self.view);
    }];
}

- (void)setupSearchPanel {
    _searchPanelView = [[UIView alloc] init];
    _searchPanelView.backgroundColor = [SCTheme backgroundColor];
    _searchPanelView.hidden = YES;
    [self.view addSubview:_searchPanelView];
    [_searchPanelView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_searchField.mas_bottom).offset(8.0);
        make.left.right.bottom.equalTo(self.view);
    }];

    // 类型筛选 Chip（歌曲 / 专辑 / 艺人 / 歌单）
    UIStackView *chipStack = [[UIStackView alloc] init];
    chipStack.axis = UILayoutConstraintAxisHorizontal;
    chipStack.spacing = 8.0;
    NSArray<NSDictionary *> *types = @[
        @{@"title": @"歌曲", @"type": @(SCSearchTypeSong)},
        @{@"title": @"专辑", @"type": @(SCSearchTypeAlbum)},
        @{@"title": @"艺人", @"type": @(SCSearchTypeArtist)},
        @{@"title": @"歌单", @"type": @(SCSearchTypePlaylist)}
    ];
    NSMutableArray<UIButton *> *btns = [NSMutableArray array];
    for (NSDictionary *t in types) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.tag = [t[@"type"] integerValue];
        [b setTitle:t[@"title"] forState:UIControlStateNormal];
        b.titleLabel.font = [SCTheme subheadlineBoldFont];
        b.layer.cornerRadius = 15.0;
        b.contentEdgeInsets = UIEdgeInsetsMake(0, 14.0, 0, 14.0);
        [b addTarget:self action:@selector(handleTypeChipTap:) forControlEvents:UIControlEventTouchUpInside];
        [b mas_makeConstraints:^(MASConstraintMaker *make) { make.height.mas_equalTo(30.0); }];
        [chipStack addArrangedSubview:b];
        [btns addObject:b];
    }
    self.typeChipButtons = btns;
    [_searchPanelView addSubview:chipStack];
    [chipStack mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_searchPanelView).offset(4.0);
        make.left.equalTo(_searchPanelView).offset(SCMarginHorizontal);
    }];
    [self updateTypeChipStyles];

    _tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _tableView.backgroundColor = [SCTheme backgroundColor];
    _tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    _tableView.dataSource = self;
    _tableView.delegate = self;
    _tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    _tableView.contentInset = UIEdgeInsetsMake(4.0, 0, SCMiniPlayerHeight + 32.0, 0);
    [_tableView registerClass:[SCSongTableViewCell class] forCellReuseIdentifier:@"SongCell"];
    [_searchPanelView addSubview:_tableView];

    [_tableView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(chipStack.mas_bottom).offset(8.0);
        make.left.right.bottom.equalTo(_searchPanelView);
    }];

    _loadingView = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleLarge];
    _loadingView.color = [SCTheme brandGreenColor];
    [_searchPanelView addSubview:_loadingView];
    [_loadingView mas_makeConstraints:^(MASConstraintMaker *make) { make.center.equalTo(_tableView); }];

    _stateLabel = [[UILabel alloc] init];
    _stateLabel.font = [SCTheme subheadlineFont];
    _stateLabel.textColor = [SCTheme textSecondaryColor];
    _stateLabel.textAlignment = NSTextAlignmentCenter;
    _stateLabel.numberOfLines = 0;
    _stateLabel.hidden = YES;
    [_searchPanelView addSubview:_stateLabel];
    [_stateLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.center.equalTo(_tableView);
        make.left.equalTo(_searchPanelView).offset(32.0);
        make.right.equalTo(_searchPanelView).offset(-32.0);
    }];
}

#pragma mark - Search Logic (中文拼音输入保护 + 350ms 防抖 + 任务令牌去重)

- (void)loadHistory {
    __weak typeof(self) weakSelf = self;
    [[SCLibraryManager sharedManager] fetchSearchHistoryWithCompletion:^(NSArray<NSString *> *keywords) {
        weakSelf.searchHistory = keywords;
        if (!weakSelf.isShowingResults) {
            [weakSelf.tableView reloadData];
        }
    }];
}

- (void)handleTextChanged {
    self.clearFieldButton.hidden = !(self.isSearchActive && self.searchField.text.length > 0);

    // 关键修复：中文/日文输入法正在拼写候选词（markedTextRange 非空）时绝不触发防抖搜索，
    // 防止拼音过程频繁刷新干扰候选词栏或发无效拼音请求
    if (self.searchField.markedTextRange != nil) {
        return;
    }

    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(triggerDebouncedSearch) object:nil];
    NSString *text = [self.searchField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (text.length == 0) {
        self.searchToken += 1;
        [self.searchService cancelCurrentSearch];
        [self.loadingView stopAnimating];
        self.isShowingResults = NO;
        self.stateLabel.hidden = YES;
        [self loadHistory];
        [self.tableView reloadData];
        return;
    }
    [self performSelector:@selector(triggerDebouncedSearch) withObject:nil afterDelay:0.35];
}

- (void)triggerDebouncedSearch {
    if (self.searchField.markedTextRange != nil) {
        return;
    }
    NSString *kw = [self.searchField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (kw.length == 0) return;
    [self executeSearchForKeyword:kw reset:YES saveHistory:NO];
}

- (void)executeSearchForKeyword:(NSString *)keyword reset:(BOOL)reset saveHistory:(BOOL)saveHistory {
    if (keyword.length == 0) return;
    if (saveHistory) {
        [[SCLibraryManager sharedManager] addSearchKeyword:keyword];
        [self loadHistory];
    }

    self.searchToken += 1;
    NSUInteger myToken = self.searchToken;

    self.activeKeyword = keyword;
    self.isShowingResults = YES;
    self.isLoadingPage = YES;
    self.stateLabel.hidden = YES;

    if (reset) {
        self.currentOffset = 0;
        self.hasMore = NO;
        [self.results removeAllObjects];
        [self.tableView reloadData];
        [self.loadingView startAnimating];
    }

    __weak typeof(self) weakSelf = self;
    [self.searchService searchWithKeyword:keyword type:self.currentType limit:20 offset:self.currentOffset completion:^(NSArray * _Nullable items, BOOL hasMore, NSError * _Nullable error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || strongSelf.searchToken != myToken) return;

        strongSelf.isLoadingPage = NO;
        [strongSelf.loadingView stopAnimating];

        if (error) {
            strongSelf.stateLabel.text = [NSString stringWithFormat:@"搜索失败：%@", error.localizedDescription];
            strongSelf.stateLabel.hidden = (strongSelf.results.count > 0);
            [SCToast showMessage:error.localizedDescription];
            return;
        }
        [strongSelf.results addObjectsFromArray:items ?: @[]];
        strongSelf.currentOffset = (NSInteger)strongSelf.results.count;
        strongSelf.hasMore = hasMore;
        strongSelf.stateLabel.text = [NSString stringWithFormat:@"未找到与「%@」相关的内容", keyword];
        strongSelf.stateLabel.hidden = (strongSelf.results.count > 0);
        [strongSelf.tableView reloadData];
    }];
}

- (void)enterSearchMode {
    if (self.isSearchActive) return;
    self.isSearchActive = YES;
    self.searchPanelView.hidden = NO;
    self.browseCollectionView.hidden = YES;
    self.cancelButton.hidden = NO;
    [self applySearchBarAppearanceForActive:YES];

    self.searchFieldRightConstraint.mas_equalTo(-68.0);
    [UIView animateWithDuration:0.2 animations:^{
        [self.view layoutIfNeeded];
    }];
    [self loadHistory];
}

- (void)handleClearFieldTap {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(triggerDebouncedSearch) object:nil];
    self.searchToken += 1;
    [self.searchService cancelCurrentSearch];
    [self.loadingView stopAnimating];
    self.searchField.text = @"";
    self.clearFieldButton.hidden = YES;
    self.isShowingResults = NO;
    self.stateLabel.hidden = YES;
    [self loadHistory];
    [self.tableView reloadData];
}

- (void)handleCancelSearch {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(triggerDebouncedSearch) object:nil];
    self.searchToken += 1;
    [self.view endEditing:YES];
    [self.searchService cancelCurrentSearch];
    [self.loadingView stopAnimating];

    self.isSearchActive = NO;
    self.searchField.text = @"";
    self.isShowingResults = NO;
    self.searchPanelView.hidden = YES;
    self.browseCollectionView.hidden = NO;
    self.cancelButton.hidden = YES;
    [self applySearchBarAppearanceForActive:NO];

    self.searchFieldRightConstraint.mas_equalTo(-SCMarginHorizontal);
    [UIView animateWithDuration:0.2 animations:^{
        [self.view layoutIfNeeded];
    }];
}

- (void)handleTypeChipTap:(UIButton *)sender {
    self.currentType = (SCSearchType)sender.tag;
    [self updateTypeChipStyles];
    if (self.isShowingResults && self.activeKeyword.length > 0) {
        [self executeSearchForKeyword:self.activeKeyword reset:YES saveHistory:NO];
    }
}

- (void)updateTypeChipStyles {
    for (UIButton *b in self.typeChipButtons) {
        BOOL sel = (b.tag == self.currentType);
        b.backgroundColor = sel ? [SCTheme brandGreenColor] : [SCTheme cardColor];
        [b setTitleColor:(sel ? [SCTheme pureBlackColor] : [SCTheme textPrimaryColor]) forState:UIControlStateNormal];
    }
}

- (void)handleAvatarTap { if (self.onAvatarTap) self.onAvatarTap(); }

#pragma mark - UITextFieldDelegate

- (void)textFieldDidBeginEditing:(UITextField *)textField {
    [self enterSearchMode];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(triggerDebouncedSearch) object:nil];
    [textField resignFirstResponder];
    NSString *kw = [textField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (kw.length > 0) {
        [self executeSearchForKeyword:kw reset:YES saveHistory:YES];
    }
    return YES;
}

#pragma mark - Browse Grid (UICollectionView)

- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section {
    return (NSInteger)self.browseCategories.count;
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath {
    UICollectionViewCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"CatCell" forIndexPath:indexPath];
    NSDictionary *cat = self.browseCategories[indexPath.item];
    cell.contentView.backgroundColor = [SCTheme colorWithHex:[cat[@"color"] unsignedIntValue] alpha:1.0];
    cell.contentView.layer.cornerRadius = SCCornerRadiusMedium;
    cell.contentView.clipsToBounds = YES;

    UILabel *label = [cell.contentView viewWithTag:501];
    if (!label) {
        label = [[UILabel alloc] init];
        label.tag = 501;
        label.font = [SCTheme sectionTitleFont];
        label.textColor = [SCTheme textPrimaryColor];
        [cell.contentView addSubview:label];
        [label mas_makeConstraints:^(MASConstraintMaker *make) {
            make.top.equalTo(cell.contentView).offset(14.0);
            make.left.equalTo(cell.contentView).offset(14.0);
        }];
    }
    label.text = cat[@"title"];
    return cell;
}

- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
    NSString *catName = self.browseCategories[indexPath.item][@"title"];
    [self enterSearchMode];
    self.searchField.text = catName;
    self.clearFieldButton.hidden = NO;
    self.currentType = SCSearchTypePlaylist;
    [self updateTypeChipStyles];
    [self executeSearchForKeyword:catName reset:YES saveHistory:YES];
}

#pragma mark - Search History & Results (UITableView)

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (!self.isShowingResults) return (NSInteger)self.searchHistory.count;
    return (NSInteger)self.results.count + (self.hasMore ? 1 : 0);
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (!self.isShowingResults) return 50.0;
    return 64.0;
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    if (self.isShowingResults || self.searchHistory.count == 0) return nil;
    UIView *v = [[UIView alloc] init];
    v.backgroundColor = [SCTheme backgroundColor];
    UILabel *l = [[UILabel alloc] init];
    l.text = @"最近搜索";
    l.font = [SCTheme bodyBoldFont];
    l.textColor = [SCTheme textPrimaryColor];

    UIButton *clearBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [clearBtn setTitle:@"清空" forState:UIControlStateNormal];
    [clearBtn setTitleColor:[SCTheme textSecondaryColor] forState:UIControlStateNormal];
    clearBtn.titleLabel.font = [SCTheme subheadlineFont];
    [clearBtn addTarget:self action:@selector(handleClearHistory) forControlEvents:UIControlEventTouchUpInside];

    [v addSubview:l];
    [v addSubview:clearBtn];
    [l mas_makeConstraints:^(MASConstraintMaker *make) { make.left.equalTo(v).offset(SCMarginHorizontal); make.centerY.equalTo(v); }];
    [clearBtn mas_makeConstraints:^(MASConstraintMaker *make) { make.right.equalTo(v).offset(-SCMarginHorizontal); make.centerY.equalTo(v); }];
    return v;
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    return (!self.isShowingResults && self.searchHistory.count > 0) ? 38.0 : 0.0;
}

- (void)handleClearHistory {
    __weak typeof(self) weakSelf = self;
    [[SCLibraryManager sharedManager] clearSearchHistoryWithCompletion:^{
        [weakSelf loadHistory];
    }];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (!self.isShowingResults) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"HistCell"];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"HistCell"];
            cell.backgroundColor = [UIColor clearColor];
            cell.textLabel.textColor = [SCTheme textPrimaryColor];
            cell.textLabel.font = [SCTheme bodyFont];
            cell.imageView.image = [UIImage systemImageNamed:@"clock"];
            cell.imageView.tintColor = [SCTheme textSecondaryColor];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
        }
        cell.textLabel.text = self.searchHistory[indexPath.row];
        return cell;
    }

    if (indexPath.row >= (NSInteger)self.results.count) {
        UITableViewCell *loadMore = [tableView dequeueReusableCellWithIdentifier:@"MoreCell"] ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"MoreCell"];
        loadMore.backgroundColor = [UIColor clearColor];
        loadMore.textLabel.text = self.isLoadingPage ? @"正在加载更多..." : @"点击加载更多";
        loadMore.textLabel.textColor = [SCTheme brandGreenColor];
        loadMore.textLabel.textAlignment = NSTextAlignmentCenter;
        return loadMore;
    }

    id item = self.results[indexPath.row];
    if ([item isKindOfClass:[SCSongModel class]]) {
        SCSongTableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"SongCell" forIndexPath:indexPath];
        SCSongModel *song = (SCSongModel *)item;
        BOOL playing = [[SCMusicPlayerManager sharedManager].currentSong.songId isEqualToString:song.songId];
        BOOL offline = ([[SCDownloadManager sharedManager] localAudioURLForSongId:song.songId] != nil);
        [cell configureWithSong:song index:0 isCurrentPlaying:playing isOffline:offline];
        __weak typeof(self) weakSelf = self;
        cell.onMoreTap = ^{ [SCSongActionHelper presentActionsForSong:song fromViewController:weakSelf removablePlaylistId:nil onUpdated:nil]; };
        return cell;
    }

    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"GenericCell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"GenericCell"];
        cell.backgroundColor = [UIColor clearColor];
        cell.textLabel.textColor = [SCTheme textPrimaryColor];
        cell.textLabel.font = [SCTheme bodyBoldFont];
        cell.detailTextLabel.textColor = [SCTheme textSecondaryColor];
        cell.detailTextLabel.font = [SCTheme subheadlineFont];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }
    if ([item isKindOfClass:[SCAlbumModel class]]) {
        SCAlbumModel *alb = item;
        cell.textLabel.text = alb.name;
        cell.detailTextLabel.text = [NSString stringWithFormat:@"专辑 · %@", alb.artistName];
    } else if ([item isKindOfClass:[SCArtistModel class]]) {
        SCArtistModel *ar = item;
        cell.textLabel.text = ar.name;
        cell.detailTextLabel.text = [NSString stringWithFormat:@"艺人 · %ld 首歌曲", (long)ar.musicCount];
    } else if ([item isKindOfClass:[SCPlaylistModel class]]) {
        SCPlaylistModel *pl = item;
        cell.textLabel.text = pl.name;
        cell.detailTextLabel.text = [NSString stringWithFormat:@"歌单 · %@ · %ld 首", pl.creatorName, (long)pl.trackCount];
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [self.view endEditing:YES];

    if (!self.isShowingResults) {
        NSString *kw = self.searchHistory[indexPath.row];
        self.searchField.text = kw;
        self.clearFieldButton.hidden = NO;
        [self executeSearchForKeyword:kw reset:YES saveHistory:YES];
        return;
    }

    if (indexPath.row >= (NSInteger)self.results.count) {
        if (!self.isLoadingPage && self.hasMore) {
            [self executeSearchForKeyword:self.activeKeyword reset:NO saveHistory:NO];
        }
        return;
    }

    id item = self.results[indexPath.row];
    if ([item isKindOfClass:[SCSongModel class]]) {
        [[SCLibraryManager sharedManager] addSearchKeyword:self.activeKeyword];
        [[SCMusicPlayerManager sharedManager] playSongs:self.results startIndex:indexPath.row];
    } else if ([item isKindOfClass:[SCAlbumModel class]]) {
        [self.navigationController pushViewController:[[SCAlbumDetailViewController alloc] initWithAlbum:item] animated:YES];
    } else if ([item isKindOfClass:[SCArtistModel class]]) {
        [self.navigationController pushViewController:[[SCArtistDetailViewController alloc] initWithArtist:item] animated:YES];
    } else if ([item isKindOfClass:[SCPlaylistModel class]]) {
        [self.navigationController pushViewController:[[SCPlaylistDetailViewController alloc] initWithPlaylist:item] animated:YES];
    }
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (!self.isShowingResults && editingStyle == UITableViewCellEditingStyleDelete) {
        NSString *kw = self.searchHistory[indexPath.row];
        __weak typeof(self) weakSelf = self;
        [[SCLibraryManager sharedManager] deleteSearchKeyword:kw completion:^{ [weakSelf loadHistory]; }];
    }
}

@end
