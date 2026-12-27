//
//  SCPlaylistDetailViewController.m
//  SpotifyClone
//
//  歌单详情页实现（统一承接在线歌单 / 本地 WCDB 自建歌单 / 我喜欢的歌曲）：
//  - 双模板头部切换：
//    1) 用户自建歌单严格对照用户截图 1（我的歌单 1）：左侧 116×116 铅笔/封面方块 + 右侧标题与「更改」胶囊 +
//       「+ 头像 用户名」+ 地球/分享图标 + 居中白底「+ 加入此歌单」主按钮 + 下方「推荐的歌曲」（右侧 ⊕ 一键加入）
//    2) 在线歌单 & 我喜欢的歌曲保留居中 196×196 大封面渐变头 + 封面主色动态取色渐变 + 绿色大播放键
//  - 右上角更多菜单（仅自建歌单）：基于 iOS 15+ UISheetPresentationController 弹出 11 项半屏/全屏管理菜单
//

#import "SCPlaylistDetailViewController.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCURLHelper.h"
#import "../../Utils/SCToast.h"
#import "../../Services/SCMusicService.h"
#import "../../Managers/SCUserManager.h"
#import "../../Managers/SCLibraryManager.h"
#import "../../Managers/SCMusicPlayerManager.h"
#import "../../Managers/SCDownloadManager.h"
#import "../../Views/Common/SCSongTableViewCell.h"
#import <Masonry/Masonry.h>
#import <SDWebImage/SDWebImage.h>

#pragma mark - 私有扩展

@interface SCPlaylistDetailViewController () <UITableViewDataSource, UITableViewDelegate>

/// 当前展示的歌单模型（通过 isUserCreated 区分自建与在线歌单）
@property (nonatomic, strong) SCPlaylistModel *playlist;
/// 是否为「我喜欢的歌曲」系统虚拟歌单模式
@property (nonatomic, assign) BOOL isLikedSongsMode;
/// 自建歌单的本地公开/私密状态标记（用于管理菜单展示与切换提示）
@property (nonatomic, assign) BOOL isPrivatePlaylist;
/// 歌单内已包含的曲目列表
@property (nonatomic, copy) NSArray<SCSongModel *> *songs;
/// 自建歌单底部的「推荐的歌曲」列表（来自首页真实推荐流）
@property (nonatomic, copy) NSArray<SCSongModel *> *recommendedSongs;

/// 顶部固定导航栏（避开状态栏与灵动岛安全区，防止封面与列表文字被遮挡）
@property (nonatomic, strong) UIView *topNavBar;
/// 顶部导航栏居中歌单标题
@property (nonatomic, strong) UILabel *navTitleLabel;
/// 主列表（承载双模板 Header 与曲目/推荐分区）
@property (nonatomic, strong) UITableView *tableView;
/// 在线歌单请求时的居中加载指示器
@property (nonatomic, strong) UIActivityIndicatorView *loadingView;
/// 空歌单或网络报错提示文本
@property (nonatomic, strong) UILabel *emptyLabel;
/// 空态时引导用户返回主页发现歌单的白底胶囊按钮
@property (nonatomic, strong) UIButton *goHomeButton;
/// 标准头部（在线歌单/我喜欢的歌曲）的背景渐变层，用于异步取色后动态替换顶部主色
@property (nonatomic, strong) CAGradientLayer *standardHeaderGradient;
/// 歌单封面视图（自建歌单为空时展示铅笔占位图标）
@property (nonatomic, strong) UIImageView *headerCoverView;
/// 歌单标题标签
@property (nonatomic, strong) UILabel *headerTitleLabel;
/// 标准头部的简介单独限两行，不挤占创建者和曲目数。
@property (nonatomic, strong) UILabel *headerDescriptionLabel;
/// 元信息标签（自建模式为创建者昵称；在线模式为创建者 + 曲目数）
@property (nonatomic, strong) UILabel *headerMetaLabel;
/// 标准头部左下角的歌单收藏切换按钮（我喜欢的歌曲模式下隐藏）
@property (nonatomic, strong) UIButton *favButton;

@end

@implementation SCPlaylistDetailViewController

- (instancetype)initWithPlaylist:(SCPlaylistModel *)playlist {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _playlist = playlist;
        _songs = @[];
        _recommendedSongs = @[];
    }
    return self;
}

/// 构造「我喜欢的歌曲」系统歌单哨兵模型，使用固定 "__liked_songs__" ID 区分于在线歌单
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
    [self setupTopBar];
    [self setupTableView];
    [self bindNotifications];
    [self loadData];
    // 仅用户自建歌单下方加载「推荐的歌曲」，方便快速向新歌单添歌
    if (self.playlist.isUserCreated) {
        [self loadRecommendedSongs];
    }
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

#pragma mark - UI 构建（顶栏 & 双模板头部）

/// 构建安全区顶部固定导航栏（左返回 + 中间标题 + 自建歌单右侧「···」管理按钮）
- (void)setupTopBar {
    self.topNavBar = [[UIView alloc] init];
    self.topNavBar.backgroundColor = [SCTheme backgroundColor];
    [self.view addSubview:self.topNavBar];

    UIButton *backBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    backBtn.tintColor = [SCTheme textPrimaryColor];
    UIImageSymbolConfiguration *backCfg = [UIImageSymbolConfiguration configurationWithPointSize:17.0 weight:UIImageSymbolWeightSemibold];
    [backBtn setImage:[UIImage systemImageNamed:@"chevron.left" withConfiguration:backCfg] forState:UIControlStateNormal];
    [backBtn addTarget:self action:@selector(handleBack) forControlEvents:UIControlEventTouchUpInside];
    [self.topNavBar addSubview:backBtn];

    self.navTitleLabel = [[UILabel alloc] init];
    self.navTitleLabel.font = [SCTheme bodyBoldFont];
    self.navTitleLabel.textColor = [SCTheme textPrimaryColor];
    self.navTitleLabel.textAlignment = NSTextAlignmentCenter;
    self.navTitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    self.navTitleLabel.text = self.playlist.name.length > 0 ? self.playlist.name : @"歌单";
    [self.topNavBar addSubview:self.navTitleLabel];

    UIView *separator = [[UIView alloc] init];
    separator.backgroundColor = [SCTheme separatorColor];
    [self.topNavBar addSubview:separator];

    [self.topNavBar mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.left.right.equalTo(self.view);
        make.bottom.equalTo(self.view.mas_safeAreaLayoutGuideTop).offset(48.0);
    }];
    [backBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(self.topNavBar.mas_safeAreaLayoutGuideLeft).offset(12.0);
        make.top.equalTo(self.view.mas_safeAreaLayoutGuideTop).offset(6.0);
        make.size.mas_equalTo(CGSizeMake(36.0, 36.0));
    }];
    [self.navTitleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.centerY.equalTo(backBtn);
        make.centerX.equalTo(self.topNavBar);
        make.left.greaterThanOrEqualTo(self.topNavBar).offset(56.0);
        make.right.lessThanOrEqualTo(self.topNavBar).offset(-56.0);
    }];
    [separator mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.right.bottom.equalTo(self.topNavBar);
        make.height.mas_equalTo(0.5);
    }];

    if (self.playlist.isUserCreated) {
        UIButton *moreBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        moreBtn.tintColor = [SCTheme textPrimaryColor];
        [moreBtn setImage:[UIImage systemImageNamed:@"ellipsis"] forState:UIControlStateNormal];
        [moreBtn addTarget:self action:@selector(handlePlaylistManage) forControlEvents:UIControlEventTouchUpInside];
        [self.topNavBar addSubview:moreBtn];

        [moreBtn mas_makeConstraints:^(MASConstraintMaker *make) {
            make.centerY.equalTo(backBtn);
            make.right.equalTo(self.topNavBar.mas_safeAreaLayoutGuideRight).offset(-12.0);
            make.size.mas_equalTo(CGSizeMake(36.0, 36.0));
        }];
    }
}

/// 初始化 UITableView，根据 isUserCreated 切换双模板 tableHeaderView，并初始化加载/空态控件
- (void)setupTableView {
    _tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _tableView.backgroundColor = [SCTheme backgroundColor];
    _tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    _tableView.dataSource = self;
    _tableView.delegate = self;
    _tableView.rowHeight = 64.0;
    _tableView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    // 底部预留 MiniPlayer 悬浮栏空间
    _tableView.contentInset = UIEdgeInsetsMake(0, 0, SCMiniPlayerHeight + 30.0, 0);
    [_tableView registerClass:[SCSongTableViewCell class] forCellReuseIdentifier:@"SongCell"];
    // 双模板核心切换点：自建歌单走左图右文管理头，在线/我喜欢的歌曲走居中大封面渐变头
    _tableView.tableHeaderView = self.playlist.isUserCreated ? [self buildUserPlaylistHeader] : [self buildStandardHeaderView];
    [self.view addSubview:_tableView];

    [_tableView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.topNavBar.mas_bottom);
        make.left.right.bottom.equalTo(self.view);
    }];
    [self.view bringSubviewToFront:self.topNavBar];

    _loadingView = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleLarge];
    _loadingView.color = [SCTheme brandGreenColor];
    [self.view addSubview:_loadingView];
    [_loadingView mas_makeConstraints:^(MASConstraintMaker *make) { make.center.equalTo(self.view); }];

    _emptyLabel = [[UILabel alloc] init];
    _emptyLabel.text = @"此歌单为空。请前往“主页”查找专属于你的歌单。";
    _emptyLabel.textColor = [SCTheme textSecondaryColor];
    _emptyLabel.font = [SCTheme subheadlineFont];
    _emptyLabel.textAlignment = NSTextAlignmentCenter;
    _emptyLabel.numberOfLines = 2;
    _emptyLabel.hidden = YES;
    [self.view addSubview:_emptyLabel];
    [_emptyLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.centerX.equalTo(self.view);
        make.centerY.equalTo(self.view).offset(130.0);
        make.left.equalTo(self.view).offset(32.0);
        make.right.equalTo(self.view).offset(-32.0);
    }];

    _goHomeButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [_goHomeButton setTitle:@"前往主页" forState:UIControlStateNormal];
    [_goHomeButton setTitleColor:[SCTheme pureBlackColor] forState:UIControlStateNormal];
    _goHomeButton.titleLabel.font = [SCTheme bodyBoldFont];
    _goHomeButton.backgroundColor = [SCTheme textPrimaryColor];
    _goHomeButton.layer.cornerRadius = 24.0;
    _goHomeButton.hidden = YES;
    [_goHomeButton addTarget:self action:@selector(handleGoHome) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_goHomeButton];
    [_goHomeButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_emptyLabel.mas_bottom).offset(20.0);
        make.centerX.equalTo(self.view);
        make.size.mas_equalTo(CGSizeMake(144.0, 48.0));
    }];
}

/// 严格对照截图 1（我的歌单 1）的自建歌单头部
- (UIView *)buildUserPlaylistHeader {
    CGFloat width = CGRectGetWidth(UIScreen.mainScreen.bounds);
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, 292.0)];
    header.backgroundColor = [SCTheme backgroundColor];

    CAGradientLayer *grad = [CAGradientLayer layer];
    grad.frame = header.bounds;
    grad.colors = @[(id)[SCTheme colorWithHex:0x3A3A3A alpha:0.95].CGColor, (id)[SCTheme backgroundColor].CGColor];
    grad.locations = @[@0.0, @0.80];
    [header.layer addSublayer:grad];

    _headerCoverView = [[UIImageView alloc] init];
    _headerCoverView.backgroundColor = [SCTheme cardColor];
    _headerCoverView.layer.cornerRadius = SCCornerRadiusSmall;
    _headerCoverView.clipsToBounds = YES;
    _headerCoverView.userInteractionEnabled = YES;
    UITapGestureRecognizer *editTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleRenameDirect)];
    [_headerCoverView addGestureRecognizer:editTap];

    _headerTitleLabel = [[UILabel alloc] init];
    _headerTitleLabel.font = [SCTheme pageTitleFont];
    _headerTitleLabel.textColor = [SCTheme textPrimaryColor];
    _headerTitleLabel.numberOfLines = 2;

    UIButton *changeBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [changeBtn setTitle:@"更改" forState:UIControlStateNormal];
    [changeBtn setTitleColor:[SCTheme textPrimaryColor] forState:UIControlStateNormal];
    changeBtn.titleLabel.font = [SCTheme captionFont];
    changeBtn.backgroundColor = [SCTheme cardHighlightColor];
    changeBtn.layer.cornerRadius = 14.0;
    changeBtn.contentEdgeInsets = UIEdgeInsetsMake(0, 12.0, 0, 12.0);
    [changeBtn addTarget:self action:@selector(handleRenameDirect) forControlEvents:UIControlEventTouchUpInside];

    // 「+ 头像 用户名」创作者行
    UIView *creatorRow = [[UIView alloc] init];
    UIView *addCollab = [[UIView alloc] init];
    addCollab.backgroundColor = [SCTheme cardHighlightColor];
    addCollab.layer.cornerRadius = 11.0;
    UIImageView *plusMini = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"plus"]];
    plusMini.tintColor = [SCTheme textPrimaryColor];
    [addCollab addSubview:plusMini];
    [plusMini mas_makeConstraints:^(MASConstraintMaker *make) { make.center.equalTo(addCollab); make.size.mas_equalTo(CGSizeMake(11.0, 11.0)); }];

    SCUserModel *u = [SCUserManager sharedManager].currentUser;
    UILabel *miniAvatar = [[UILabel alloc] init];
    miniAvatar.text = u ? [u avatarInitial] : @"G";
    miniAvatar.backgroundColor = u.isGuest ? [SCTheme colorWithHex:0xB46B48 alpha:1.0] : [SCTheme colorWithHex:0x509BF5 alpha:1.0];
    miniAvatar.textColor = [SCTheme pureBlackColor];
    miniAvatar.font = [UIFont systemFontOfSize:11.0 weight:UIFontWeightBold];
    miniAvatar.textAlignment = NSTextAlignmentCenter;
    miniAvatar.layer.cornerRadius = 11.0;
    miniAvatar.clipsToBounds = YES;

    _headerMetaLabel = [[UILabel alloc] init];
    _headerMetaLabel.font = [SCTheme subheadlineBoldFont];
    _headerMetaLabel.textColor = [SCTheme textPrimaryColor];

    [creatorRow addSubview:addCollab];
    [creatorRow addSubview:miniAvatar];
    [creatorRow addSubview:_headerMetaLabel];
    [addCollab mas_makeConstraints:^(MASConstraintMaker *make) { make.left.centerY.equalTo(creatorRow); make.size.mas_equalTo(CGSizeMake(22.0, 22.0)); }];
    [miniAvatar mas_makeConstraints:^(MASConstraintMaker *make) { make.left.equalTo(addCollab.mas_right).offset(-4.0); make.centerY.equalTo(creatorRow); make.size.mas_equalTo(CGSizeMake(22.0, 22.0)); }];
    [_headerMetaLabel mas_makeConstraints:^(MASConstraintMaker *make) { make.left.equalTo(miniAvatar.mas_right).offset(8.0); make.right.centerY.equalTo(creatorRow); }];

    // 地球与分享图标
    UIImageView *globeIv = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"globe"]];
    globeIv.tintColor = [SCTheme textSecondaryColor];

    UIButton *shareBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [shareBtn setImage:[UIImage systemImageNamed:@"square.and.arrow.up"] forState:UIControlStateNormal];
    shareBtn.tintColor = [SCTheme textSecondaryColor];
    [shareBtn addTarget:self action:@selector(handleSharePlaylist) forControlEvents:UIControlEventTouchUpInside];

    // 居中白底胶囊主按钮「+ 加入此歌单」
    UIButton *addTrackBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    UIImageSymbolConfiguration *pCfg = [UIImageSymbolConfiguration configurationWithPointSize:16.0 weight:UIImageSymbolWeightBold];
    [addTrackBtn setImage:[UIImage systemImageNamed:@"plus" withConfiguration:pCfg] forState:UIControlStateNormal];
    [addTrackBtn setTitle:@"  加入此歌单" forState:UIControlStateNormal];
    addTrackBtn.tintColor = [SCTheme pureBlackColor];
    [addTrackBtn setTitleColor:[SCTheme pureBlackColor] forState:UIControlStateNormal];
    addTrackBtn.titleLabel.font = [SCTheme bodyBoldFont];
    addTrackBtn.backgroundColor = [SCTheme textPrimaryColor];
    addTrackBtn.layer.cornerRadius = 24.0;
    [addTrackBtn addTarget:self action:@selector(handleJumpToAddSongs) forControlEvents:UIControlEventTouchUpInside];

    // 如果歌单有歌曲时右侧也提供绿色播放大圆按钮
    UIButton *playAllBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    playAllBtn.backgroundColor = [SCTheme brandGreenColor];
    playAllBtn.layer.cornerRadius = 24.0;
    [playAllBtn setImage:[UIImage systemImageNamed:@"play.fill"] forState:UIControlStateNormal];
    playAllBtn.tintColor = [SCTheme pureBlackColor];
    [playAllBtn addTarget:self action:@selector(handlePlayAll) forControlEvents:UIControlEventTouchUpInside];

    [header addSubview:_headerCoverView];
    [header addSubview:_headerTitleLabel];
    [header addSubview:changeBtn];
    [header addSubview:creatorRow];
    [header addSubview:globeIv];
    [header addSubview:shareBtn];
    [header addSubview:addTrackBtn];
    [header addSubview:playAllBtn];

    [_headerCoverView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(header).offset(20.0);
        make.left.equalTo(header).offset(SCMarginHorizontal);
        make.size.mas_equalTo(CGSizeMake(116.0, 116.0));
    }];
    [changeBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(header).offset(-SCMarginHorizontal);
        make.top.equalTo(_headerCoverView).offset(12.0);
        make.height.mas_equalTo(28.0);
    }];
    [_headerTitleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(_headerCoverView.mas_right).offset(14.0);
        make.right.lessThanOrEqualTo(changeBtn.mas_left).offset(-8.0);
        make.centerY.equalTo(changeBtn);
    }];
    [creatorRow mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(_headerTitleLabel);
        make.right.equalTo(header).offset(-SCMarginHorizontal);
        make.top.equalTo(_headerTitleLabel.mas_bottom).offset(12.0);
        make.height.mas_equalTo(26.0);
    }];
    [globeIv mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(header).offset(SCMarginHorizontal);
        make.top.equalTo(_headerCoverView.mas_bottom).offset(14.0);
        make.size.mas_equalTo(CGSizeMake(18.0, 18.0));
    }];
    [shareBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(globeIv);
        make.top.equalTo(globeIv.mas_bottom).offset(14.0);
        make.size.mas_equalTo(CGSizeMake(24.0, 24.0));
    }];
    [playAllBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(header).offset(-SCMarginHorizontal);
        make.centerY.equalTo(shareBtn);
        make.size.mas_equalTo(CGSizeMake(48.0, 48.0));
    }];
    [addTrackBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.centerX.equalTo(header);
        make.bottom.equalTo(header).offset(-12.0);
        make.size.mas_equalTo(CGSizeMake(184.0, 48.0));
    }];

    [self updateHeaderUI];
    return header;
}

/// 模板 B：在线歌单 &「我喜欢的歌曲」标准居中大封面渐变头部
- (UIView *)buildStandardHeaderView {
    UIView *header = [[UIView alloc] init];
    header.backgroundColor = [SCTheme backgroundColor];

    // 渐变层：我喜欢的歌曲固定使用标志性深紫渐变；在线歌单先用默认酒红兜底，图片下载后动态取主色替换
    CAGradientLayer *grad = [CAGradientLayer layer];
    UIColor *topTint = self.isLikedSongsMode ? [SCTheme colorWithHex:0x3F2B96 alpha:1.0] : [SCTheme colorWithHex:0x4A2338 alpha:1.0];
    grad.colors = @[(id)topTint.CGColor, (id)[SCTheme backgroundColor].CGColor];
    grad.locations = @[@0.0, @0.85];
    [header.layer addSublayer:grad];
    self.standardHeaderGradient = grad;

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

    _headerDescriptionLabel = [[UILabel alloc] init];
    _headerDescriptionLabel.font = [SCTheme subheadlineFont];
    _headerDescriptionLabel.textColor = [SCTheme textSecondaryColor];
    _headerDescriptionLabel.numberOfLines = 2;

    _headerMetaLabel = [[UILabel alloc] init];
    _headerMetaLabel.font = [SCTheme subheadlineFont];
    _headerMetaLabel.textColor = [SCTheme textSecondaryColor];

    UIStackView *info = [[UIStackView alloc] initWithArrangedSubviews:@[_headerTitleLabel, _headerDescriptionLabel, _headerMetaLabel]];
    info.axis = UILayoutConstraintAxisVertical;
    info.spacing = SCCardSpacing * 0.5;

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
    _favButton.hidden = self.isLikedSongsMode;

    [header addSubview:_headerCoverView];
    [header addSubview:info];
    [header addSubview:playAllBtn];
    [header addSubview:shuffleBtn];
    [header addSubview:_favButton];

    [_headerCoverView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(header).offset(20.0);
        make.centerX.equalTo(header);
        make.size.mas_equalTo(CGSizeMake(196.0, 196.0));
    }];
    [info mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_headerCoverView.mas_bottom).offset(18.0);
        make.left.right.equalTo(header).inset(SCMarginHorizontal);
    }];
    // 播放键确定整行的位置，其余按钮与它垂直居中；文字换行时整行一起下移。
    [playAllBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(info.mas_bottom).offset(SCCardSpacing);
        make.right.equalTo(header).offset(-SCMarginHorizontal);
        make.bottom.equalTo(header).offset(-SCCardSpacing);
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
    [self fitStandardHeader:header toWidth:CGRectGetWidth(self.view.bounds)];
    return header;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (self.standardHeaderGradient) {
        [self fitStandardHeader:self.tableView.tableHeaderView toWidth:CGRectGetWidth(self.tableView.bounds)];
    }
}

/// UITableView 按 tableHeaderView 的 frame 排列首行。由约束测出高度，尺寸变化时才重新挂载。
- (void)fitStandardHeader:(UIView *)header toWidth:(CGFloat)width {
    if (!header || width <= 0) return;
    CGSize size = [header systemLayoutSizeFittingSize:CGSizeMake(width, UILayoutFittingCompressedSize.height)
                       withHorizontalFittingPriority:UILayoutPriorityRequired
                             verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
    size.height = ceil(size.height);
    CGRect frame = header.frame;
    if (!CGSizeEqualToSize(frame.size, size)) {
        frame.size = size;
        header.frame = frame;
        if (self.tableView.tableHeaderView == header) self.tableView.tableHeaderView = header;
    }
    self.standardHeaderGradient.frame = header.bounds;
}

/// 根据当前模式（自建 / 我喜欢的 / 在线）刷新头部封面、元信息、渐变主色及收藏图标
- (void)updateHeaderUI {
    self.headerTitleLabel.text = self.playlist.name;
    self.navTitleLabel.text = self.playlist.name.length > 0 ? self.playlist.name : @"歌单";
    if (self.playlist.isUserCreated) {
        self.headerMetaLabel.text = self.playlist.creatorName ?: ([SCUserManager sharedManager].currentUser.nickname ?: @"我");
        if (self.playlist.coverURL.length > 0) {
            self.headerCoverView.contentMode = UIViewContentModeScaleAspectFill;
            [self.headerCoverView sd_setImageWithURL:[SCURLHelper imageURLWithString:self.playlist.coverURL size:300]];
        } else {
            // 新建空歌单尚未添加歌曲时展示铅笔编辑占位图
            self.headerCoverView.contentMode = UIViewContentModeCenter;
            UIImageSymbolConfiguration *penCfg = [UIImageSymbolConfiguration configurationWithPointSize:34.0 weight:UIImageSymbolWeightLight];
            self.headerCoverView.image = [UIImage systemImageNamed:@"pencil" withConfiguration:penCfg];
            self.headerCoverView.tintColor = [SCTheme textSecondaryColor];
        }
        return;
    }

    NSString *countStr = [NSString stringWithFormat:@"%@ · %ld 首歌曲",
                          self.playlist.creatorName ?: @"SpotifyClone",
                          (long)(self.songs.count > 0 ? self.songs.count : self.playlist.trackCount)];
    NSString *description = [self.playlist.desc stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    self.headerDescriptionLabel.text = description;
    self.headerDescriptionLabel.hidden = (description.length == 0);
    self.headerMetaLabel.text = countStr;
    [self.view setNeedsLayout]; // 详情异步返回后，标题和简介的行数可能变化。

    if (!self.isLikedSongsMode) {
        NSURL *url = [SCURLHelper imageURLWithString:self.playlist.coverURL size:480];
        __weak typeof(self) weakSelf = self;
        [self.headerCoverView sd_setImageWithURL:url
                                placeholderImage:[UIImage systemImageNamed:@"music.note.list"]
                                       completed:^(UIImage * _Nullable image, NSError * _Nullable error, SDImageCacheType cacheType, NSURL * _Nullable imageURL) {
            // 图片解码完成后从封面提取深色主色调，动态平滑刷新顶部 CAGradientLayer
            UIColor *dominant = [SCTheme dominantDarkTintFromImage:image fallback:[SCTheme colorWithHex:0x4A2338 alpha:1.0]];
            weakSelf.standardHeaderGradient.colors = @[(id)dominant.CGColor, (id)[SCTheme backgroundColor].CGColor];
        }];
        self.headerCoverView.tintColor = [SCTheme textMutedColor];
    }

    BOOL fav = [[SCLibraryManager sharedManager] isPlaylistFavorited:self.playlist.playlistId];
    [self.favButton setImage:[UIImage systemImageNamed:(fav ? @"checkmark.circle.fill" : @"plus.circle")] forState:UIControlStateNormal];
    self.favButton.tintColor = fav ? [SCTheme brandGreenColor] : [SCTheme textSecondaryColor];
}

#pragma mark - 通知监听与数据加载

/// 绑定播放器切歌与资料库变更通知，保持页面状态实时同步
- (void)bindNotifications {
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadVisibleState) name:SCPlayerTrackDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(handleLibraryUpdate) name:SCLibraryDidChangeNotification object:nil];
}

- (void)reloadVisibleState { [self.tableView reloadData]; }

/// 资料库（点赞、歌单增删曲目、歌单收藏/重命名）变化时刷新头部，并在本地模式下重载曲目
- (void)handleLibraryUpdate {
    [self updateHeaderUI];
    if (self.isLikedSongsMode || self.playlist.isUserCreated) {
        [self loadData];
    }
}

/// 按歌单类型分三路加载数据：1) 我喜欢的歌曲（WCDB） 2) 自建歌单（WCDB） 3) 在线歌单（网络 API）
- (void)loadData {
    __weak typeof(self) weakSelf = self;
    if (self.isLikedSongsMode) {
        [[SCLibraryManager sharedManager] fetchLikedSongsWithCompletion:^(NSArray<SCSongModel *> *songs) {
            weakSelf.songs = songs;
            BOOL isEmpty = (songs.count == 0);
            weakSelf.emptyLabel.hidden = !isEmpty;
            weakSelf.goHomeButton.hidden = !isEmpty;
            [weakSelf updateHeaderUI];
            [weakSelf.tableView reloadData];
        }];
        return;
    }
    if (self.playlist.isUserCreated) {
        [[SCLibraryManager sharedManager] fetchSongsInPlaylistId:self.playlist.playlistId completion:^(NSArray<SCSongModel *> *songs) {
            weakSelf.songs = songs;
            // 若歌单已有曲目，自动取首曲封面作为歌单封面展示
            if (songs.firstObject.coverURL.length > 0) {
                weakSelf.playlist.coverURL = songs.firstObject.coverURL;
            }
            weakSelf.emptyLabel.hidden = YES; // 自建歌单空态直接展示下方「推荐的歌曲」
            weakSelf.goHomeButton.hidden = YES;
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
            weakSelf.goHomeButton.hidden = NO;
            return;
        }
        if (detail) weakSelf.playlist = detail;
        weakSelf.songs = songs ?: @[];
        BOOL isEmpty = (weakSelf.songs.count == 0);
        weakSelf.emptyLabel.text = @"此歌单为空。请前往“主页”查找专属于你的歌单。";
        weakSelf.emptyLabel.hidden = !isEmpty;
        weakSelf.goHomeButton.hidden = !isEmpty;
        [weakSelf updateHeaderUI];
        [weakSelf.tableView reloadData];
    }];
}

/// 自建歌单下方拉取网易云真实推荐歌曲，支持点击右侧 ⊕ 一键加入歌单
- (void)loadRecommendedSongs {
    __weak typeof(self) weakSelf = self;
    [SCMusicService fetchHomeFeedWithCompletion:^(SCHomeFeedPayload * _Nullable payload, NSError * _Nullable error) {
        if (payload.listenSongs.count > 0) {
            weakSelf.recommendedSongs = payload.listenSongs;
            [weakSelf.tableView reloadData];
        }
    }];
}

#pragma mark - Actions

- (void)handleBack { [self.navigationController popViewControllerAnimated:YES]; }

/// 空歌单时跳回主 Tab 第 0 项（主页）
- (void)handleGoHome {
    [self.navigationController popToRootViewControllerAnimated:NO];
    self.tabBarController.selectedIndex = 0;
}

/// 顺序播放歌单全部曲目
- (void)handlePlayAll {
    if (self.songs.count == 0) {
        [SCToast showMessage:@"歌单暂无歌曲，点击下方推荐曲目右侧 + 即可添加"];
        return;
    }
    [[SCMusicPlayerManager sharedManager] playSongs:self.songs startIndex:0];
}

/// 只安排接下来播放的曲目，不重新加载正在播放、缓冲或暂停的歌曲。
- (void)handleShufflePlay {
    if (self.songs.count == 0) return;
    SCMusicPlayerManager *player = [SCMusicPlayerManager sharedManager];
    SCSongModel *current = player.state == SCPlaybackStateError ? nil : player.currentSong;
    [player.queueManager prepareShuffleWithSongs:self.songs keepingCurrentSong:current];
    if (!current) [player playNext];
    [SCToast showMessage:current ? @"从下一首开始随机播放" : @"已开启随机播放"];
}

/// 切换在线歌单收藏状态（写入 WCDB 并触发 SCLibraryDidChangeNotification）
- (void)handleToggleFavorite {
    [[SCLibraryManager sharedManager] toggleFavoritePlaylist:self.playlist completion:^(BOOL isFavorited) {
        [SCToast showMessage:isFavorited ? @"已收藏歌单至音乐库" : @"已取消收藏歌单"];
    }];
}

/// 点击「+ 加入此歌单」主按钮，切换至搜索 Tab 引导用户搜歌并添加
- (void)handleJumpToAddSongs {
    self.tabBarController.selectedIndex = 1;
    [SCToast showMessage:@"搜索歌曲后点右侧 ⋮ 选择「添加到自建歌单」"];
}

/// 调起系统原生分享面板（UIActivityViewController）分享歌单名称
- (void)handleSharePlaylist {
    NSString *text = [NSString stringWithFormat:@"推荐我的 SpotifyClone 歌单：《%@》", self.playlist.name];
    UIActivityViewController *vc = [[UIActivityViewController alloc] initWithActivityItems:@[text] applicationActivities:nil];
    [self presentViewController:vc animated:YES completion:nil];
}

/// 弹出深色输入框弹窗修改自建歌单名称并持久化到 WCDB
- (void)handleRenameDirect {
    UIAlertController *rename = [UIAlertController alertControllerWithTitle:@"更改歌单名称" message:nil preferredStyle:UIAlertControllerStyleAlert];
    rename.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    __weak typeof(self) weakSelf = self;
    [rename addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.text = weakSelf.playlist.name; }];
    [rename addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [rename addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        NSString *newName = [rename.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (newName.length > 0) {
            [[SCLibraryManager sharedManager] renamePlaylist:weakSelf.playlist toName:newName completion:^(BOOL ok) {
                [weakSelf updateHeaderUI];
                [SCToast showMessage:@"歌单名称已更新"];
            }];
        }
    }]];
    [self presentViewController:rename animated:YES completion:nil];
}

/// 弹出自建歌单 11 项管理菜单（基于 iOS 15+ UISheetPresentationController 实现半屏/全屏两档拖拽吸附）
- (void)handlePlaylistManage {
    UIViewController *sheetVC = [[UIViewController alloc] init];
    sheetVC.view.backgroundColor = [SCTheme surfaceElevatedColor];

    // 1. 头部：48x48 封面 + 歌单名 + 所有者 · 公开/私密歌单（严格对齐用户截图 1 & 3）
    UIView *headerBox = [[UIView alloc] init];
    [sheetVC.view addSubview:headerBox];

    UIImageView *thumbIv = [[UIImageView alloc] init];
    thumbIv.backgroundColor = [SCTheme cardHighlightColor];
    thumbIv.layer.cornerRadius = 4.0;
    thumbIv.clipsToBounds = YES;
    if (self.playlist.coverURL.length > 0) {
        thumbIv.contentMode = UIViewContentModeScaleAspectFill;
        [thumbIv sd_setImageWithURL:[SCURLHelper imageURLWithString:self.playlist.coverURL size:160]];
    } else {
        thumbIv.contentMode = UIViewContentModeCenter;
        UIImageSymbolConfiguration *imgCfg = [UIImageSymbolConfiguration configurationWithPointSize:20.0 weight:UIImageSymbolWeightLight];
        thumbIv.image = [UIImage systemImageNamed:@"photo" withConfiguration:imgCfg];
        thumbIv.tintColor = [SCTheme textSecondaryColor];
    }

    UILabel *nameLabel = [[UILabel alloc] init];
    nameLabel.text = self.playlist.name;
    nameLabel.font = [SCTheme bodyBoldFont];
    nameLabel.textColor = [SCTheme textPrimaryColor];

    NSString *owner = self.playlist.creatorName.length > 0
        ? self.playlist.creatorName
        : ([SCUserManager sharedManager].currentUser.nickname ?: @"我");
    UILabel *ownerLabel = [[UILabel alloc] init];
    ownerLabel.text = [NSString stringWithFormat:@"所有者：%@ · %@", owner, self.isPrivatePlaylist ? @"私密歌单" : @"公开歌单"];
    ownerLabel.font = [SCTheme subheadlineFont];
    ownerLabel.textColor = [SCTheme textSecondaryColor];

    UIView *sep = [[UIView alloc] init];
    sep.backgroundColor = [SCTheme separatorColor];

    [headerBox addSubview:thumbIv];
    [headerBox addSubview:nameLabel];
    [headerBox addSubview:ownerLabel];
    [headerBox addSubview:sep];

    [headerBox mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(sheetVC.view).offset(22.0);
        make.left.right.equalTo(sheetVC.view);
        make.height.mas_equalTo(72.0);
    }];
    [thumbIv mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(headerBox).offset(SCMarginHorizontal);
        make.centerY.equalTo(headerBox);
        make.size.mas_equalTo(CGSizeMake(48.0, 48.0));
    }];
    [nameLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(thumbIv.mas_right).offset(12.0);
        make.right.equalTo(headerBox).offset(-SCMarginHorizontal);
        make.bottom.equalTo(thumbIv.mas_centerY).offset(-1.0);
    }];
    [ownerLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.right.equalTo(nameLabel);
        make.top.equalTo(thumbIv.mas_centerY).offset(2.0);
    }];
    [sep mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.right.bottom.equalTo(headerBox);
        make.height.mas_equalTo(0.5);
    }];

    // 2. 可滚动菜单列表（1:1 复刻截图 1 & 3 全部 11 项菜单）
    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.showsVerticalScrollIndicator = NO;
    [sheetVC.view addSubview:scroll];
    [scroll mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(headerBox.mas_bottom);
        make.left.right.bottom.equalTo(sheetVC.view);
    }];

    UIStackView *stack = [[UIStackView alloc] init];
    stack.axis = UILayoutConstraintAxisVertical;
    [scroll addSubview:stack];
    [stack mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(scroll).offset(6.0);
        make.left.right.equalTo(scroll);
        make.width.equalTo(scroll);
        make.bottom.equalTo(scroll).offset(-28.0);
    }];

    NSArray<NSDictionary *> *menuItems = @[
        @{@"id": @"share",      @"icon": @"square.and.arrow.up",         @"title": @"分享"},
        @{@"id": @"rename",     @"icon": @"pencil",                      @"title": @"名称和详情"},
        @{@"id": @"cover",      @"icon": @"photo.badge.plus",            @"title": @"创建封面图片"},
        @{@"id": @"delete",     @"icon": @"trash",                       @"title": @"删除歌单"},
        @{@"id": @"collab",     @"icon": @"person.badge.plus",           @"title": @"邀请共同创建者"},
        @{@"id": @"jam",        @"icon": @"dot.radiowaves.left.and.right",@"title": @"创建 Jam"},
        @{@"id": @"folder",     @"icon": @"folder",                      @"title": @"移动至文件夹"},
        @{@"id": @"profile",    @"icon": @"person.crop.circle",          @"title": @"从个人资料中删除"},
        @{@"id": @"privacy",    @"icon": self.isPrivatePlaylist ? @"lock.open" : @"lock", @"title": self.isPrivatePlaylist ? @"设为公开" : @"设为私人"},
        @{@"id": @"taste",      @"icon": @"xmark.circle",                @"title": @"从偏好概览中移除此歌单"},
        @{@"id": @"code",       @"icon": @"waveform",                    @"title": @"显示 Spotify 音乐码"}
    ];

    UIImageSymbolConfiguration *symCfg = [UIImageSymbolConfiguration configurationWithPointSize:19.0 weight:UIImageSymbolWeightRegular];
    for (NSDictionary *item in menuItems) {
        UIButton *rowBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        // 借用 accessibilityIdentifier / accessibilityLabel 传递动作 ID 与展示名称，省去额外子类或关联对象
        rowBtn.accessibilityIdentifier = item[@"id"];
        rowBtn.accessibilityLabel = item[@"title"];
        rowBtn.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
        rowBtn.tintColor = [SCTheme textSecondaryColor];
        [rowBtn setImage:[UIImage systemImageNamed:item[@"icon"] withConfiguration:symCfg] forState:UIControlStateNormal];
        [rowBtn setTitle:[NSString stringWithFormat:@"    %@", item[@"title"]] forState:UIControlStateNormal];
        [rowBtn setTitleColor:[SCTheme textPrimaryColor] forState:UIControlStateNormal];
        rowBtn.titleLabel.font = [SCTheme bodyFont];
        rowBtn.contentEdgeInsets = UIEdgeInsetsMake(0, SCMarginHorizontal + 2.0, 0, SCMarginHorizontal);
        [rowBtn addTarget:self action:@selector(handleManageSheetRowTap:) forControlEvents:UIControlEventTouchUpInside];
        [rowBtn mas_makeConstraints:^(MASConstraintMaker *make) {
            make.height.mas_equalTo(52.0);
        }];
        [stack addArrangedSubview:rowBtn];
    }

    sheetVC.modalPresentationStyle = UIModalPresentationPageSheet;
    if (@available(iOS 15.0, *)) {
        // 配置原生抽屉式半屏/全屏交互：默认支持中档与大档拖拽、顶部抓手指示条及 18pt 圆角
        UISheetPresentationController *sheet = sheetVC.sheetPresentationController;
        sheet.detents = @[UISheetPresentationControllerDetent.mediumDetent, UISheetPresentationControllerDetent.largeDetent];
        sheet.prefersGrabberVisible = YES;
        sheet.preferredCornerRadius = 18.0;
    }
    [self presentViewController:sheetVC animated:YES completion:nil];
}

/// 响应管理半屏菜单行点击：先 dismiss 当前 sheetVC，在完成回调中再弹出后续 Alert/Share（避免同时 present 两个模态视图冲突）
- (void)handleManageSheetRowTap:(UIButton *)sender {
    NSString *actionId = sender.accessibilityIdentifier ?: @"";
    NSString *title = sender.accessibilityLabel ?: @"该功能";
    __weak typeof(self) weakSelf = self;
    [self dismissViewControllerAnimated:YES completion:^{
        if ([actionId isEqualToString:@"share"]) {
            [weakSelf handleSharePlaylist];
        } else if ([actionId isEqualToString:@"rename"]) {
            [weakSelf handleRenameDirect];
        } else if ([actionId isEqualToString:@"delete"]) {
            UIAlertController *confirm = [UIAlertController alertControllerWithTitle:@"删除歌单"
                                                                             message:[NSString stringWithFormat:@"确定要删除「%@」吗？此操作不可撤销。", weakSelf.playlist.name]
                                                                      preferredStyle:UIAlertControllerStyleAlert];
            confirm.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
            [confirm addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
            [confirm addAction:[UIAlertAction actionWithTitle:@"删除" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *a) {
                [[SCLibraryManager sharedManager] deletePlaylistWithId:weakSelf.playlist.playlistId completion:^(BOOL ok) {
                    [SCToast showMessage:@"已删除歌单"];
                    [weakSelf.navigationController popViewControllerAnimated:YES];
                }];
            }]];
            [weakSelf presentViewController:confirm animated:YES completion:nil];
        } else if ([actionId isEqualToString:@"privacy"]) {
            weakSelf.isPrivatePlaylist = !weakSelf.isPrivatePlaylist;
            [SCToast showMessage:(weakSelf.isPrivatePlaylist ? @"已将歌单设为私密" : @"已将歌单设为公开")];
        } else {
            UIAlertController *info = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"「%@」暂未支持", title]
                                                                          message:@"当前本地演示版本未开放此功能。"
                                                                   preferredStyle:UIAlertControllerStyleAlert];
            info.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
            [info addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleDefault handler:nil]];
            [weakSelf presentViewController:info animated:YES completion:nil];
        }
    }];
}

#pragma mark - UITableView (Section 0: 歌单曲目，Section 1: 自建歌单专属「推荐的歌曲」)

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return (self.playlist.isUserCreated && self.recommendedSongs.count > 0) ? 2 : 1;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return (NSInteger)self.songs.count;
    return (NSInteger)self.recommendedSongs.count;
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    if (section == 0) return nil;
    UIView *v = [[UIView alloc] init];
    v.backgroundColor = [SCTheme backgroundColor];
    UILabel *l = [[UILabel alloc] init];
    l.text = @"推荐的歌曲";
    l.font = [SCTheme sectionTitleFont];
    l.textColor = [SCTheme textPrimaryColor];
    [v addSubview:l];
    [l mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(v).offset(SCMarginHorizontal);
        make.centerY.equalTo(v);
    }];
    return v;
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    return (section == 1) ? 46.0 : 0.0;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) {
        SCSongTableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"SongCell" forIndexPath:indexPath];
        SCSongModel *song = self.songs[indexPath.row];
        NSString *playingId = [SCMusicPlayerManager sharedManager].currentSong.songId;
        BOOL isOffline = ([[SCDownloadManager sharedManager] localAudioURLForSongId:song.songId] != nil);
        [cell configureWithSong:song index:0 isCurrentPlaying:[playingId isEqualToString:song.songId] isOffline:isOffline];

        __weak typeof(self) weakSelf = self;
        cell.onMoreTap = ^{
            // 自建歌单传入 removablePlaylistId，使歌曲操作弹窗中额外显示「从此歌单移除」选项
            [SCSongActionHelper presentActionsForSong:song
                                   fromViewController:weakSelf
                                  removablePlaylistId:(weakSelf.playlist.isUserCreated ? weakSelf.playlist.playlistId : nil)
                                            onUpdated:^{ [weakSelf loadData]; }];
        };
        return cell;
    }

    // 推荐歌曲行（右侧圆圈 ⊕ 一键加入当前自建歌单，1:1 对齐截图 1）
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"RecCell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"RecCell"];
        cell.backgroundColor = [UIColor clearColor];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;

        UIImageView *iv = [[UIImageView alloc] init];
        iv.tag = 601;
        iv.contentMode = UIViewContentModeScaleAspectFill;
        iv.layer.cornerRadius = SCCornerRadiusSmall;
        iv.clipsToBounds = YES;
        iv.backgroundColor = [SCTheme cardColor];

        UILabel *t = [[UILabel alloc] init];
        t.tag = 602;
        t.font = [SCTheme bodyBoldFont];
        t.textColor = [SCTheme textPrimaryColor];

        UILabel *s = [[UILabel alloc] init];
        s.tag = 603;
        s.font = [SCTheme subheadlineFont];
        s.textColor = [SCTheme textSecondaryColor];

        UIButton *addBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        addBtn.tag = 604;
        [addBtn setImage:[UIImage systemImageNamed:@"plus.circle"] forState:UIControlStateNormal];
        addBtn.tintColor = [SCTheme textSecondaryColor];
        [addBtn addTarget:self action:@selector(handleQuickAddRecommended:) forControlEvents:UIControlEventTouchUpInside];

        [cell.contentView addSubview:iv];
        [cell.contentView addSubview:t];
        [cell.contentView addSubview:s];
        [cell.contentView addSubview:addBtn];

        // 仅在 Cell 首次创建时建立 Masonry 约束，复用时只更新子视图内容
        [iv mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(cell.contentView).offset(SCMarginHorizontal);
            make.centerY.equalTo(cell.contentView);
            make.size.mas_equalTo(CGSizeMake(48.0, 48.0));
        }];
        [addBtn mas_makeConstraints:^(MASConstraintMaker *make) {
            make.right.equalTo(cell.contentView).offset(-12.0);
            make.centerY.equalTo(cell.contentView);
            make.size.mas_equalTo(CGSizeMake(36.0, 36.0));
        }];
        [t mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(iv.mas_right).offset(12.0);
            make.right.equalTo(addBtn.mas_left).offset(-8.0);
            make.bottom.equalTo(cell.contentView.mas_centerY).offset(-1.0);
        }];
        [s mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.right.equalTo(t);
            make.top.equalTo(cell.contentView.mas_centerY).offset(2.0);
        }];
    }

    SCSongModel *song = self.recommendedSongs[indexPath.row];
    UIImageView *iv = [cell.contentView viewWithTag:601];
    UILabel *t = [cell.contentView viewWithTag:602];
    UILabel *s = [cell.contentView viewWithTag:603];
    UIButton *addBtn = [cell.contentView viewWithTag:604];

    t.text = song.name;
    s.text = song.artistName;
    // 将行号索引暂存于按钮 accessibilityValue，避免因 Cell 复用产生错误引用
    addBtn.accessibilityValue = [NSString stringWithFormat:@"%ld", (long)indexPath.row];
    [iv sd_setImageWithURL:[SCURLHelper imageURLWithString:song.coverURL size:160] placeholderImage:[UIImage systemImageNamed:@"music.note"]];
    return cell;
}

/// 一键将推荐曲目写入 WCDB 自建歌单关联表，并刷新当前歌单曲目列表与封面
- (void)handleQuickAddRecommended:(UIButton *)sender {
    NSInteger row = sender.accessibilityValue.integerValue;
    if (row < 0 || row >= (NSInteger)self.recommendedSongs.count) return;
    SCSongModel *song = self.recommendedSongs[row];
    __weak typeof(self) weakSelf = self;
    [[SCLibraryManager sharedManager] addSong:song toPlaylistId:self.playlist.playlistId completion:^(BOOL ok) {
        [SCToast showMessage:[NSString stringWithFormat:@"已将《%@》加入歌单", song.name]];
        [weakSelf loadData];
    }];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 0) {
        [[SCMusicPlayerManager sharedManager] playSongs:self.songs startIndex:indexPath.row];
    } else {
        [[SCMusicPlayerManager sharedManager] playSongs:self.recommendedSongs startIndex:indexPath.row];
    }
}

@end
