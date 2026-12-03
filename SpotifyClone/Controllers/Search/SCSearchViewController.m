//
//  SCSearchViewController.m
//  SpotifyClone
//
//  严格对照用户实机截图（搜索浏览态 + 图 5 实时联想态 + 图 1 歌单结果态 + 图 2 艺人结果态）还原：
//  - 默认浏览态：头像 +「搜索」+ 相机按钮 + 纯白「想听什么？」条 + CompositionalLayout 三大区块
//  - 激活态顶栏：左侧「←」返回箭头 + 深灰全圆角输入框（保持默认输入法配置，100% 流畅中文输入）+ 右侧灰圆 ×
//  - 输入联想态（图 5）：上方 /search/suggest 联想词行（🔍 + 前缀灰/补全白 + ↖ 填入按钮）+
//    下方实时艺人圆图（带青绿认证勾）与歌单方图（带 ⊕ 收藏钮）
//  - 筛选结果态（图 1 & 图 2）：选中单分类时左侧出现圆形「✕」重置钮 + 亮绿胶囊选中 Chip；
//    艺人行带 56×56 圆图 + 认证勾 + 描边「关注 / 关注中」胶囊；
//    歌单/专辑行带 56×56 圆角封面 + 2 行标题 + 副标题 + 右侧「⊕ / ✓」实时收藏钮。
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
#import "../../Views/Common/SCMediaCardCell.h"
#import "../../Views/Common/SCSongTableViewCell.h"
#import <Masonry/Masonry.h>
#import <SDWebImage/SDWebImage.h>

#pragma mark - 浏览分类 24° 倾斜封面卡片 Cell

@interface SCSearchCategoryTileCell : UICollectionViewCell
- (void)configureWithTitle:(NSString *)title colorHex:(uint32_t)hex coverURL:(nullable NSString *)coverURL;
@end

@implementation SCSearchCategoryTileCell {
    UILabel *_titleLabel;
    UIImageView *_tiltedCoverView;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.contentView.layer.cornerRadius = 6.0;
        self.contentView.clipsToBounds = YES;

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.font = [SCTheme bodyBoldFont];
        _titleLabel.textColor = [SCTheme textPrimaryColor];
        _titleLabel.numberOfLines = 2;

        _tiltedCoverView = [[UIImageView alloc] init];
        _tiltedCoverView.contentMode = UIViewContentModeScaleAspectFill;
        _tiltedCoverView.layer.cornerRadius = 4.0;
        _tiltedCoverView.clipsToBounds = YES;
        _tiltedCoverView.backgroundColor = [[SCTheme pureBlackColor] colorWithAlphaComponent:0.22];
        _tiltedCoverView.transform = CGAffineTransformMakeRotation(24.0 * M_PI / 180.0);

        [self.contentView addSubview:_tiltedCoverView];
        [self.contentView addSubview:_titleLabel];

        [_titleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.top.equalTo(self.contentView).offset(12.0);
            make.left.equalTo(self.contentView).offset(12.0);
            make.right.equalTo(self.contentView).offset(-62.0);
        }];
        [_tiltedCoverView mas_makeConstraints:^(MASConstraintMaker *make) {
            make.right.equalTo(self.contentView).offset(14.0);
            make.bottom.equalTo(self.contentView).offset(10.0);
            make.size.mas_equalTo(CGSizeMake(68.0, 68.0));
        }];
    }
    return self;
}

- (void)configureWithTitle:(NSString *)title colorHex:(uint32_t)hex coverURL:(NSString *)coverURL {
    self.contentView.backgroundColor = [SCTheme colorWithHex:hex alpha:1.0];
    _titleLabel.text = title ?: @"";
    if (coverURL.length > 0) {
        [_tiltedCoverView sd_setImageWithURL:[SCURLHelper imageURLWithString:coverURL size:160]];
    } else {
        _tiltedCoverView.image = [UIImage systemImageNamed:@"music.note"];
        _tiltedCoverView.tintColor = [[SCTheme textPrimaryColor] colorWithAlphaComponent:0.5];
    }
}

@end

#pragma mark - 发现新内容竖屏 Hashtag 卡片 Cell

@interface SCSearchDiscoverCardCell : UICollectionViewCell
- (void)configureWithTagTitle:(NSString *)tagTitle coverURL:(nullable NSString *)coverURL;
@end

@implementation SCSearchDiscoverCardCell {
    UIImageView *_bgImageView;
    CAGradientLayer *_bottomGrad;
    UILabel *_tagLabel;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.contentView.layer.cornerRadius = SCCornerRadiusLarge;
        self.contentView.clipsToBounds = YES;
        self.contentView.backgroundColor = [SCTheme cardColor];

        _bgImageView = [[UIImageView alloc] init];
        _bgImageView.contentMode = UIViewContentModeScaleAspectFill;
        _bgImageView.clipsToBounds = YES;

        _bottomGrad = [CAGradientLayer layer];
        _bottomGrad.colors = @[(id)[UIColor clearColor].CGColor, (id)[[SCTheme pureBlackColor] colorWithAlphaComponent:0.82].CGColor];
        _bottomGrad.locations = @[@0.45, @1.0];
        [_bgImageView.layer addSublayer:_bottomGrad];

        _tagLabel = [[UILabel alloc] init];
        _tagLabel.font = [SCTheme subheadlineBoldFont];
        _tagLabel.textColor = [SCTheme textPrimaryColor];
        _tagLabel.numberOfLines = 2;

        [self.contentView addSubview:_bgImageView];
        [self.contentView addSubview:_tagLabel];

        [_bgImageView mas_makeConstraints:^(MASConstraintMaker *make) { make.edges.equalTo(self.contentView); }];
        [_tagLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(self.contentView).offset(10.0);
            make.right.equalTo(self.contentView).offset(-10.0);
            make.bottom.equalTo(self.contentView).offset(-12.0);
        }];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _bottomGrad.frame = _bgImageView.bounds;
}

- (void)configureWithTagTitle:(NSString *)tagTitle coverURL:(NSString *)coverURL {
    _tagLabel.text = tagTitle ?: @"";
    [_bgImageView sd_setImageWithURL:[SCURLHelper imageURLWithString:coverURL size:320]];
}

@end

#pragma mark - 富媒体搜索结果 Cell（1:1 还原图 1 歌单行 & 图 2 艺人关注行 & 图 5 联想实体行）

@interface SCSearchEntityCell : UITableViewCell
@property (nonatomic, copy, nullable) dispatch_block_t onRightActionTap;
- (void)configureArtist:(SCArtistModel *)artist isFollowed:(BOOL)isFollowed showFollowPill:(BOOL)showFollowPill;
- (void)configurePlaylist:(SCPlaylistModel *)playlist isFavorited:(BOOL)isFavorited;
- (void)configureAlbum:(SCAlbumModel *)album isFavorited:(BOOL)isFavorited;
@end

@implementation SCSearchEntityCell {
    UIImageView *_coverView;
    UILabel *_titleLabel;
    UIImageView *_verifiedBadge;
    UILabel *_subtitleLabel;
    UIButton *_plusButton;
    UIButton *_followPillButton;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.contentView.backgroundColor = [UIColor clearColor];
        self.selectionStyle = UITableViewCellSelectionStyleNone;

        _coverView = [[UIImageView alloc] init];
        _coverView.contentMode = UIViewContentModeScaleAspectFill;
        _coverView.clipsToBounds = YES;
        _coverView.backgroundColor = [SCTheme cardColor];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.font = [SCTheme bodyBoldFont];
        _titleLabel.textColor = [SCTheme textPrimaryColor];
        _titleLabel.numberOfLines = 2;

        _verifiedBadge = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"checkmark.seal.fill"]];
        _verifiedBadge.tintColor = [SCTheme colorWithHex:0x63E2B7 alpha:1.0];

        _subtitleLabel = [[UILabel alloc] init];
        _subtitleLabel.font = [SCTheme subheadlineFont];
        _subtitleLabel.textColor = [SCTheme textSecondaryColor];
        _subtitleLabel.numberOfLines = 1;

        _plusButton = [UIButton buttonWithType:UIButtonTypeSystem];
        [_plusButton addTarget:self action:@selector(handleRightTap) forControlEvents:UIControlEventTouchUpInside];

        _followPillButton = [UIButton buttonWithType:UIButtonTypeSystem];
        _followPillButton.titleLabel.font = [SCTheme subheadlineBoldFont];
        _followPillButton.layer.cornerRadius = 16.0;
        _followPillButton.layer.borderWidth = 1.0;
        [_followPillButton addTarget:self action:@selector(handleRightTap) forControlEvents:UIControlEventTouchUpInside];

        [self.contentView addSubview:_coverView];
        [self.contentView addSubview:_titleLabel];
        [self.contentView addSubview:_verifiedBadge];
        [self.contentView addSubview:_subtitleLabel];
        [self.contentView addSubview:_plusButton];
        [self.contentView addSubview:_followPillButton];

        [_coverView mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(self.contentView).offset(SCMarginHorizontal);
            make.centerY.equalTo(self.contentView);
            make.size.mas_equalTo(CGSizeMake(56.0, 56.0));
        }];
        [_followPillButton mas_makeConstraints:^(MASConstraintMaker *make) {
            make.right.equalTo(self.contentView).offset(-SCMarginHorizontal);
            make.centerY.equalTo(self.contentView);
            make.size.mas_equalTo(CGSizeMake(76.0, 32.0));
        }];
        [_plusButton mas_makeConstraints:^(MASConstraintMaker *make) {
            make.right.equalTo(self.contentView).offset(-12.0);
            make.centerY.equalTo(self.contentView);
            make.size.mas_equalTo(CGSizeMake(36.0, 36.0));
        }];
        [_titleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(_coverView.mas_right).offset(12.0);
            make.right.lessThanOrEqualTo(_followPillButton.mas_left).offset(-26.0);
            make.bottom.equalTo(self.contentView.mas_centerY).offset(2.0);
        }];
        [_verifiedBadge mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(_titleLabel.mas_right).offset(5.0);
            make.centerY.equalTo(_titleLabel);
            make.size.mas_equalTo(CGSizeMake(15.0, 15.0));
        }];
        [_subtitleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(_titleLabel);
            make.right.equalTo(_followPillButton.mas_left).offset(-8.0);
            make.top.equalTo(_titleLabel.mas_bottom).offset(3.0);
        }];
    }
    return self;
}

- (void)configureArtist:(SCArtistModel *)artist isFollowed:(BOOL)isFollowed showFollowPill:(BOOL)showFollowPill {
    _coverView.layer.cornerRadius = 28.0;
    [_coverView sd_setImageWithURL:[SCURLHelper imageURLWithString:artist.avatarURL size:160]
                  placeholderImage:[UIImage systemImageNamed:@"person.crop.circle.fill"]];
    _coverView.tintColor = [SCTheme textMutedColor];
    _titleLabel.numberOfLines = 1;
    _titleLabel.text = artist.name;
    _verifiedBadge.hidden = NO;
    _subtitleLabel.text = showFollowPill ? @"" : @"艺人";
    _subtitleLabel.hidden = showFollowPill;

    _plusButton.hidden = YES;
    _followPillButton.hidden = !showFollowPill;
    if (showFollowPill) {
        [_followPillButton setTitle:(isFollowed ? @"关注中" : @"关注") forState:UIControlStateNormal];
        [_followPillButton setTitleColor:[SCTheme textPrimaryColor] forState:UIControlStateNormal];
        _followPillButton.layer.borderColor = (isFollowed ? [SCTheme textPrimaryColor] : [SCTheme textMutedColor]).CGColor;
        _followPillButton.layer.borderWidth = isFollowed ? 1.2 : 0.8;
    }
}

- (void)configurePlaylist:(SCPlaylistModel *)playlist isFavorited:(BOOL)isFavorited {
    _coverView.layer.cornerRadius = SCCornerRadiusSmall;
    [_coverView sd_setImageWithURL:[SCURLHelper imageURLWithString:playlist.coverURL size:160]
                  placeholderImage:[UIImage systemImageNamed:@"music.note"]];
    _coverView.tintColor = [SCTheme textMutedColor];
    _titleLabel.numberOfLines = 2;
    _titleLabel.text = playlist.name;
    _verifiedBadge.hidden = YES;
    _subtitleLabel.hidden = NO;
    _subtitleLabel.text = playlist.creatorName.length > 0 ? [NSString stringWithFormat:@"歌单 · %@", playlist.creatorName] : @"歌单";

    _followPillButton.hidden = YES;
    _plusButton.hidden = NO;
    [_plusButton setImage:[UIImage systemImageNamed:(isFavorited ? @"checkmark.circle.fill" : @"plus.circle")] forState:UIControlStateNormal];
    _plusButton.tintColor = isFavorited ? [SCTheme brandGreenColor] : [SCTheme textSecondaryColor];
}

- (void)configureAlbum:(SCAlbumModel *)album isFavorited:(BOOL)isFavorited {
    _coverView.layer.cornerRadius = SCCornerRadiusSmall;
    [_coverView sd_setImageWithURL:[SCURLHelper imageURLWithString:album.coverURL size:160]
                  placeholderImage:[UIImage systemImageNamed:@"opticaldisc"]];
    _coverView.tintColor = [SCTheme textMutedColor];
    _titleLabel.numberOfLines = 2;
    _titleLabel.text = album.name;
    _verifiedBadge.hidden = YES;
    _subtitleLabel.hidden = NO;
    _subtitleLabel.text = [NSString stringWithFormat:@"专辑 · %@", album.artistName];

    _followPillButton.hidden = YES;
    _plusButton.hidden = NO;
    [_plusButton setImage:[UIImage systemImageNamed:(isFavorited ? @"checkmark.circle.fill" : @"plus.circle")] forState:UIControlStateNormal];
    _plusButton.tintColor = isFavorited ? [SCTheme brandGreenColor] : [SCTheme textSecondaryColor];
}

- (void)handleRightTap {
    if (self.onRightActionTap) self.onRightActionTap();
}

@end

#pragma mark - 实时搜索建议行（对照图 5：🔍 + 前缀灰/补全白 + ↖ 填入箭头）

@interface SCSearchSuggestCell : UITableViewCell
@property (nonatomic, copy, nullable) dispatch_block_t onFillTap;
- (void)configureWithSuggestion:(NSString *)suggestion prefix:(NSString *)prefix;
@end

@implementation SCSearchSuggestCell {
    UIImageView *_magView;
    UILabel *_wordLabel;
    UIButton *_arrowButton;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.selectionStyle = UITableViewCellSelectionStyleNone;

        _magView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"magnifyingglass"]];
        _magView.tintColor = [SCTheme textSecondaryColor];

        _wordLabel = [[UILabel alloc] init];
        _wordLabel.font = [SCTheme bodyFont];

        _arrowButton = [UIButton buttonWithType:UIButtonTypeSystem];
        [_arrowButton setImage:[UIImage systemImageNamed:@"arrow.up.left"] forState:UIControlStateNormal];
        _arrowButton.tintColor = [SCTheme textSecondaryColor];
        [_arrowButton addTarget:self action:@selector(handleFill) forControlEvents:UIControlEventTouchUpInside];

        [self.contentView addSubview:_magView];
        [self.contentView addSubview:_wordLabel];
        [self.contentView addSubview:_arrowButton];

        [_magView mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(self.contentView).offset(SCMarginHorizontal + 4.0);
            make.centerY.equalTo(self.contentView);
            make.size.mas_equalTo(CGSizeMake(18.0, 18.0));
        }];
        [_arrowButton mas_makeConstraints:^(MASConstraintMaker *make) {
            make.right.equalTo(self.contentView).offset(-12.0);
            make.centerY.equalTo(self.contentView);
            make.size.mas_equalTo(CGSizeMake(36.0, 36.0));
        }];
        [_wordLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(_magView.mas_right).offset(14.0);
            make.right.equalTo(_arrowButton.mas_left).offset(-8.0);
            make.centerY.equalTo(self.contentView);
        }];
    }
    return self;
}

- (void)configureWithSuggestion:(NSString *)suggestion prefix:(NSString *)prefix {
    NSMutableAttributedString *attr = [[NSMutableAttributedString alloc] initWithString:suggestion ?: @""
                                                                             attributes:@{
        NSForegroundColorAttributeName: [SCTheme textPrimaryColor],
        NSFontAttributeName: [SCTheme bodyBoldFont]
    }];
    if (prefix.length > 0 && [[suggestion lowercaseString] hasPrefix:[prefix lowercaseString]]) {
        [attr addAttributes:@{
            NSForegroundColorAttributeName: [SCTheme textSecondaryColor],
            NSFontAttributeName: [SCTheme bodyFont]
        } range:NSMakeRange(0, MIN(prefix.length, suggestion.length))];
    }
    _wordLabel.attributedText = attr;
}

- (void)handleFill {
    if (self.onFillTap) self.onFillTap();
}

@end

#pragma mark - SCSearchViewController

typedef NS_ENUM(NSInteger, SCSearchDisplayMode) {
    SCSearchDisplayModeHistory = 0,
    SCSearchDisplayModeSuggest,  // 图 5：输入中联想词 + 艺人/歌单混合预览
    SCSearchDisplayModeFiltered  // 图 1 & 图 2：单分类/综合结果列表
};

@interface SCSearchViewController () <UITextFieldDelegate, UICollectionViewDataSource, UICollectionViewDelegate, UITableViewDataSource, UITableViewDelegate>

@property (nonatomic, strong) SCSearchService *searchService;
@property (nonatomic, strong) UIButton *avatarButton;
@property (nonatomic, strong) UIView *browseContainerView;
@property (nonatomic, strong) UICollectionView *browseCollectionView;

// 激活态面板（严格对照图 1 / 图 2 / 图 5）
@property (nonatomic, strong) UIView *activeSearchOverlay;
@property (nonatomic, strong) UITextField *activeTextField;
@property (nonatomic, strong) UIButton *clearTextButton;
@property (nonatomic, strong) UIView *chipBarContainer;
@property (nonatomic, strong) MASConstraint *chipBarHeightConstraint;
@property (nonatomic, strong) UIStackView *chipStack;
@property (nonatomic, strong) UIButton *resetChipButton;
@property (nonatomic, strong) NSArray<UIButton *> *typeChipButtons;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIActivityIndicatorView *loadingView;
@property (nonatomic, strong) UILabel *stateLabel;

@property (nonatomic, copy) NSArray<NSDictionary *> *topTiles;
@property (nonatomic, copy) NSArray<NSDictionary *> *moreTiles;
@property (nonatomic, copy) NSArray<NSDictionary *> *discoverCards;
@property (nonatomic, copy) NSArray<NSString *> *coverPool;

@property (nonatomic, assign) SCSearchDisplayMode displayMode;
@property (nonatomic, copy) NSArray<NSString *> *searchHistory;
@property (nonatomic, copy) NSArray<NSString *> *suggestWords;
@property (nonatomic, copy) NSArray *suggestEntities; // 混合艺人 + 歌单实时预览

@property (nonatomic, strong) NSMutableArray *results;
@property (nonatomic, assign) NSInteger selectedTypeTag; // -1:未锁定单类（展示全部4个Chip） else SCSearchType
@property (nonatomic, assign) NSInteger currentOffset;
@property (nonatomic, assign) BOOL hasMore;
@property (nonatomic, assign) BOOL isLoadingPage;
@property (nonatomic, assign) NSUInteger searchToken;
@property (nonatomic, copy) NSString *activeKeyword;

@end

@implementation SCSearchViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme backgroundColor];
    self.searchService = [[SCSearchService alloc] init];
    self.selectedTypeTag = -1;
    self.displayMode = SCSearchDisplayModeHistory;
    self.results = [NSMutableArray array];
    self.searchHistory = @[];
    self.suggestWords = @[];
    self.suggestEntities = @[];
    self.coverPool = @[];

    self.topTiles = @[
        @{@"title": @"音乐",     @"query": @"华语流行", @"color": @(0xDC148C), @"supported": @YES},
        @{@"title": @"播客",     @"query": @"",         @"color": @(0x006450), @"supported": @NO},
        @{@"title": @"有声书",   @"query": @"",         @"color": @(0x1E3264), @"supported": @NO},
        @{@"title": @"现场活动", @"query": @"Live",     @"color": @(0x8D00FF), @"supported": @YES},
        @{@"title": @"为你打造", @"query": @"私人雷达", @"color": @(0x8D67AB), @"supported": @YES}
    ];
    self.discoverCards = @[
        @{@"tag": @"为你推荐",     @"query": @"华语金曲"},
        @{@"tag": @"#华语嘻哈",    @"query": @"说唱"},
        @{@"tag": @"#华语流行音乐",@"query": @"流行"},
        @{@"tag": @"#深夜治愈",    @"query": @"治愈"},
        @{@"tag": @"#摇滚现场",    @"query": @"摇滚"}
    ];
    self.moreTiles = @[
        @{@"title": @"新歌热播",   @"query": @"新歌",   @"color": @(0xD86008)},
        @{@"title": @"欢乐假日",   @"query": @"轻快",   @"color": @(0x9E0B3F)},
        @{@"title": @"排行榜",     @"query": @"热歌榜", @"color": @(0x4A336D)},
        @{@"title": @"华语经典",   @"query": @"怀旧",   @"color": @(0x148A08)},
        @{@"title": @"欧美流行",   @"query": @"欧美",   @"color": @(0x0D73EC)},
        @{@"title": @"民谣时光",   @"query": @"民谣",   @"color": @(0x477D95)},
        @{@"title": @"电子节拍",   @"query": @"电子",   @"color": @(0x503750)},
        @{@"title": @"日语动漫",   @"query": @"日语",   @"color": @(0xBA5D07)}
    ];

    [self setupBrowseUI];
    [self setupActiveSearchOverlay];
    [self refreshAvatar];
    [self loadBrowseCoverArt];
    [self loadHistory];

    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(refreshAvatar) name:SCUserDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(reloadTable) name:SCPlayerTrackDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(reloadTable) name:SCLibraryDidChangeNotification object:nil];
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

- (void)loadBrowseCoverArt {
    __weak typeof(self) weakSelf = self;
    [SCMusicService fetchHomeFeedWithCompletion:^(SCHomeFeedPayload * _Nullable payload, NSError * _Nullable error) {
        if (!payload) return;
        NSMutableArray<NSString *> *urls = [NSMutableArray array];
        for (SCPlaylistModel *p in payload.quickPlaylists) if (p.coverURL.length > 0) [urls addObject:p.coverURL];
        for (SCPlaylistModel *p in payload.recommendedPlaylists) if (p.coverURL.length > 0) [urls addObject:p.coverURL];
        for (SCSongModel *s in payload.listenSongs) if (s.coverURL.length > 0) [urls addObject:s.coverURL];
        for (SCAlbumModel *a in payload.latestAlbums) if (a.coverURL.length > 0) [urls addObject:a.coverURL];
        weakSelf.coverPool = urls;
        [weakSelf.browseCollectionView reloadData];
    }];
}

#pragma mark - Browse UI

- (void)setupBrowseUI {
    _browseContainerView = [[UIView alloc] init];
    _browseContainerView.backgroundColor = [SCTheme backgroundColor];
    [self.view addSubview:_browseContainerView];
    [_browseContainerView mas_makeConstraints:^(MASConstraintMaker *make) { make.edges.equalTo(self.view); }];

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

    UIButton *cameraBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    UIImageSymbolConfiguration *camCfg = [UIImageSymbolConfiguration configurationWithPointSize:20.0 weight:UIImageSymbolWeightRegular];
    [cameraBtn setImage:[UIImage systemImageNamed:@"camera" withConfiguration:camCfg] forState:UIControlStateNormal];
    cameraBtn.tintColor = [SCTheme textPrimaryColor];
    [cameraBtn addTarget:self action:@selector(handleCameraTap) forControlEvents:UIControlEventTouchUpInside];

    UIControl *fakeSearchBtn = [[UIControl alloc] init];
    fakeSearchBtn.backgroundColor = [SCTheme textPrimaryColor];
    fakeSearchBtn.layer.cornerRadius = 6.0;
    [fakeSearchBtn addTarget:self action:@selector(handleOpenActiveSearch) forControlEvents:UIControlEventTouchUpInside];

    UIImageView *magIv = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"magnifyingglass"]];
    magIv.tintColor = [SCTheme pureBlackColor];
    UILabel *placeholder = [[UILabel alloc] init];
    placeholder.text = @"想听什么？";
    placeholder.font = [SCTheme bodyBoldFont];
    placeholder.textColor = [SCTheme cardHighlightColor];
    [fakeSearchBtn addSubview:magIv];
    [fakeSearchBtn addSubview:placeholder];
    [magIv mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(fakeSearchBtn).offset(14.0);
        make.centerY.equalTo(fakeSearchBtn);
        make.size.mas_equalTo(CGSizeMake(20.0, 20.0));
    }];
    [placeholder mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(magIv.mas_right).offset(10.0);
        make.centerY.equalTo(fakeSearchBtn);
    }];

    [_browseContainerView addSubview:_avatarButton];
    [_browseContainerView addSubview:titleLabel];
    [_browseContainerView addSubview:cameraBtn];
    [_browseContainerView addSubview:fakeSearchBtn];

    [_avatarButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_browseContainerView.mas_safeAreaLayoutGuideTop).offset(10.0);
        make.left.equalTo(_browseContainerView).offset(SCMarginHorizontal);
        make.size.mas_equalTo(CGSizeMake(SCHeaderAvatarSize, SCHeaderAvatarSize));
    }];
    [titleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.centerY.equalTo(_avatarButton);
        make.left.equalTo(_avatarButton.mas_right).offset(12.0);
    }];
    [cameraBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.centerY.equalTo(_avatarButton);
        make.right.equalTo(_browseContainerView).offset(-SCMarginHorizontal);
        make.size.mas_equalTo(CGSizeMake(36.0, 36.0));
    }];
    [fakeSearchBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_avatarButton.mas_bottom).offset(14.0);
        make.left.equalTo(_browseContainerView).offset(SCMarginHorizontal);
        make.right.equalTo(_browseContainerView).offset(-SCMarginHorizontal);
        make.height.mas_equalTo(48.0);
    }];

    UICollectionViewCompositionalLayout *layout = [self buildBrowseLayout];
    _browseCollectionView = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:layout];
    _browseCollectionView.backgroundColor = [SCTheme backgroundColor];
    _browseCollectionView.dataSource = self;
    _browseCollectionView.delegate = self;
    _browseCollectionView.showsVerticalScrollIndicator = NO;
    _browseCollectionView.contentInset = UIEdgeInsetsMake(10.0, 0, SCMiniPlayerHeight + 34.0, 0);
    [_browseCollectionView registerClass:[SCSearchCategoryTileCell class] forCellWithReuseIdentifier:@"TileCell"];
    [_browseCollectionView registerClass:[SCSearchDiscoverCardCell class] forCellWithReuseIdentifier:@"DiscoverCell"];
    [_browseCollectionView registerClass:[SCSectionHeaderView class]
              forSupplementaryViewOfKind:UICollectionElementKindSectionHeader
                     withReuseIdentifier:@"Header"];
    [_browseContainerView addSubview:_browseCollectionView];

    [_browseCollectionView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(fakeSearchBtn.mas_bottom).offset(6.0);
        make.left.right.bottom.equalTo(_browseContainerView);
    }];
}

- (UICollectionViewCompositionalLayout *)buildBrowseLayout {
    return [[UICollectionViewCompositionalLayout alloc] initWithSectionProvider:^NSCollectionLayoutSection * _Nullable(NSInteger sectionIndex, id<NSCollectionLayoutEnvironment> env) {
        if (sectionIndex == 1) {
            NSCollectionLayoutSize *size = [NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension absoluteDimension:118.0]
                                                                          heightDimension:[NSCollectionLayoutDimension absoluteDimension:192.0]];
            NSCollectionLayoutItem *item = [NSCollectionLayoutItem itemWithLayoutSize:size];
            NSCollectionLayoutGroup *group = [NSCollectionLayoutGroup horizontalGroupWithLayoutSize:size subitems:@[item]];
            NSCollectionLayoutSection *sec = [NSCollectionLayoutSection sectionWithGroup:group];
            sec.orthogonalScrollingBehavior = UICollectionLayoutSectionOrthogonalScrollingBehaviorContinuous;
            sec.interGroupSpacing = 12.0;
            sec.contentInsets = NSDirectionalEdgeInsetsMake(10.0, SCMarginHorizontal, 24.0, SCMarginHorizontal);
            NSCollectionLayoutSize *hSize = [NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension fractionalWidthDimension:1.0]
                                                                           heightDimension:[NSCollectionLayoutDimension absoluteDimension:36.0]];
            sec.boundarySupplementaryItems = @[[NSCollectionLayoutBoundarySupplementaryItem boundarySupplementaryItemWithLayoutSize:hSize elementKind:UICollectionElementKindSectionHeader alignment:NSRectAlignmentTop]];
            return sec;
        }
        NSCollectionLayoutSize *itemSize = [NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension fractionalWidthDimension:0.5]
                                                                          heightDimension:[NSCollectionLayoutDimension absoluteDimension:88.0]];
        NSCollectionLayoutItem *item = [NSCollectionLayoutItem itemWithLayoutSize:itemSize];
        NSCollectionLayoutSize *groupSize = [NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension fractionalWidthDimension:1.0]
                                                                           heightDimension:[NSCollectionLayoutDimension absoluteDimension:88.0]];
        NSCollectionLayoutGroup *group = [NSCollectionLayoutGroup horizontalGroupWithLayoutSize:groupSize subitem:item count:2];
        group.interItemSpacing = [NSCollectionLayoutSpacing fixedSpacing:12.0];

        NSCollectionLayoutSection *sec = [NSCollectionLayoutSection sectionWithGroup:group];
        sec.interGroupSpacing = 12.0;
        sec.contentInsets = NSDirectionalEdgeInsetsMake(8.0, SCMarginHorizontal, 24.0, SCMarginHorizontal);
        if (sectionIndex == 2) {
            NSCollectionLayoutSize *hSize = [NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension fractionalWidthDimension:1.0]
                                                                           heightDimension:[NSCollectionLayoutDimension absoluteDimension:36.0]];
            sec.boundarySupplementaryItems = @[[NSCollectionLayoutBoundarySupplementaryItem boundarySupplementaryItemWithLayoutSize:hSize elementKind:UICollectionElementKindSectionHeader alignment:NSRectAlignmentTop]];
        }
        return sec;
    }];
}

#pragma mark - Active Search Overlay（1:1 对齐图 1、图 2、图 5）

- (void)setupActiveSearchOverlay {
    _activeSearchOverlay = [[UIView alloc] init];
    _activeSearchOverlay.backgroundColor = [SCTheme backgroundColor];
    _activeSearchOverlay.hidden = YES;
    [self.view addSubview:_activeSearchOverlay];
    [_activeSearchOverlay mas_makeConstraints:^(MASConstraintMaker *make) { make.edges.equalTo(self.view); }];

    // 1. 顶栏（左侧 ← 返回箭头 + 深灰圆角胶囊输入框 + 右侧灰圆 ×，完全对齐图 1/2/5）
    UIView *topBar = [[UIView alloc] init];
    topBar.backgroundColor = [SCTheme surfaceElevatedColor];
    [_activeSearchOverlay addSubview:topBar];
    [topBar mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.left.right.equalTo(_activeSearchOverlay);
        make.bottom.equalTo(_activeSearchOverlay.mas_safeAreaLayoutGuideTop).offset(56.0);
    }];

    UIButton *backBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    UIImageSymbolConfiguration *bCfg = [UIImageSymbolConfiguration configurationWithPointSize:19.0 weight:UIImageSymbolWeightMedium];
    [backBtn setImage:[UIImage systemImageNamed:@"arrow.left" withConfiguration:bCfg] forState:UIControlStateNormal];
    backBtn.tintColor = [SCTheme textPrimaryColor];
    [backBtn addTarget:self action:@selector(handleCloseActiveSearch) forControlEvents:UIControlEventTouchUpInside];

    _activeTextField = [[UITextField alloc] init];
    _activeTextField.delegate = self;
    _activeTextField.backgroundColor = [SCTheme cardHighlightColor];
    _activeTextField.textColor = [SCTheme textPrimaryColor];
    _activeTextField.tintColor = [SCTheme brandGreenColor];
    _activeTextField.font = [SCTheme bodyFont];
    _activeTextField.layer.cornerRadius = 19.0;
    _activeTextField.returnKeyType = UIReturnKeySearch;
    // 关键：保持默认 autocorrectionType 与 spellCheckingType，确保中文拼音输入法候选栏完全正常
    _activeTextField.autocorrectionType = UITextAutocorrectionTypeDefault;
    _activeTextField.spellCheckingType = UITextSpellCheckingTypeDefault;
    _activeTextField.attributedPlaceholder = [[NSAttributedString alloc] initWithString:@"想听什么？"
                                                                             attributes:@{NSForegroundColorAttributeName: [SCTheme textSecondaryColor]}];
    _activeTextField.leftView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 14.0, 1.0)];
    _activeTextField.leftViewMode = UITextFieldViewModeAlways;
    [_activeTextField addTarget:self action:@selector(handleTextEditingChanged) forControlEvents:UIControlEventEditingChanged];

    _clearTextButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _clearTextButton.frame = CGRectMake(0, 0, 36.0, 38.0);
    [_clearTextButton setImage:[UIImage systemImageNamed:@"xmark.circle.fill"] forState:UIControlStateNormal];
    _clearTextButton.tintColor = [SCTheme textSecondaryColor];
    _clearTextButton.hidden = YES;
    [_clearTextButton addTarget:self action:@selector(handleClearTextTap) forControlEvents:UIControlEventTouchUpInside];
    _activeTextField.rightView = _clearTextButton;
    _activeTextField.rightViewMode = UITextFieldViewModeAlways;

    [topBar addSubview:backBtn];
    [topBar addSubview:_activeTextField];

    [backBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(topBar).offset(8.0);
        make.bottom.equalTo(topBar).offset(-8.0);
        make.size.mas_equalTo(CGSizeMake(40.0, 40.0));
    }];
    [_activeTextField mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(backBtn.mas_right).offset(4.0);
        make.right.equalTo(topBar).offset(-14.0);
        make.centerY.equalTo(backBtn);
        make.height.mas_equalTo(38.0);
    }];

    // 2. 筛选 Chip 栏（严格对照图 1 & 图 2：单选时左出灰圆「✕」+ 绿胶囊，未锁定单类时展示 4 分类）
    _chipBarContainer = [[UIView alloc] init];
    _chipBarContainer.backgroundColor = [SCTheme backgroundColor];
    [_activeSearchOverlay addSubview:_chipBarContainer];
    [_chipBarContainer mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(topBar.mas_bottom);
        make.left.right.equalTo(_activeSearchOverlay);
        self.chipBarHeightConstraint = make.height.mas_equalTo(48.0);
    }];

    _chipStack = [[UIStackView alloc] init];
    _chipStack.axis = UILayoutConstraintAxisHorizontal;
    _chipStack.spacing = 8.0;
    _chipStack.alignment = UIStackViewAlignmentCenter;
    [_chipBarContainer addSubview:_chipStack];
    [_chipStack mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(_chipBarContainer).offset(SCMarginHorizontal);
        make.centerY.equalTo(_chipBarContainer);
    }];

    _resetChipButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [_resetChipButton setImage:[UIImage systemImageNamed:@"xmark"] forState:UIControlStateNormal];
    _resetChipButton.tintColor = [SCTheme textPrimaryColor];
    _resetChipButton.backgroundColor = [SCTheme cardColor];
    _resetChipButton.layer.cornerRadius = 16.0;
    _resetChipButton.hidden = YES;
    [_resetChipButton addTarget:self action:@selector(handleResetFilterChip) forControlEvents:UIControlEventTouchUpInside];
    [_resetChipButton mas_makeConstraints:^(MASConstraintMaker *make) { make.size.mas_equalTo(CGSizeMake(32.0, 32.0)); }];
    [_chipStack addArrangedSubview:_resetChipButton];

    NSArray<NSDictionary *> *types = @[
        @{@"title": @"歌曲", @"type": @(SCSearchTypeSong)},
        @{@"title": @"艺人", @"type": @(SCSearchTypeArtist)},
        @{@"title": @"歌单", @"type": @(SCSearchTypePlaylist)},
        @{@"title": @"专辑", @"type": @(SCSearchTypeAlbum)}
    ];
    NSMutableArray<UIButton *> *btns = [NSMutableArray array];
    for (NSDictionary *t in types) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.tag = [t[@"type"] integerValue];
        [b setTitle:t[@"title"] forState:UIControlStateNormal];
        b.titleLabel.font = [SCTheme subheadlineBoldFont];
        b.layer.cornerRadius = 16.0;
        b.contentEdgeInsets = UIEdgeInsetsMake(0, 16.0, 0, 16.0);
        [b addTarget:self action:@selector(handleTypeChipTap:) forControlEvents:UIControlEventTouchUpInside];
        [b mas_makeConstraints:^(MASConstraintMaker *make) { make.height.mas_equalTo(32.0); }];
        [_chipStack addArrangedSubview:b];
        [btns addObject:b];
    }
    self.typeChipButtons = btns;

    // 3. 结果/联想/历史列表
    _tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _tableView.backgroundColor = [SCTheme backgroundColor];
    _tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    _tableView.dataSource = self;
    _tableView.delegate = self;
    _tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    _tableView.contentInset = UIEdgeInsetsMake(4.0, 0, SCMiniPlayerHeight + 34.0, 0);
    [_tableView registerClass:[SCSongTableViewCell class] forCellReuseIdentifier:@"SongCell"];
    [_tableView registerClass:[SCSearchEntityCell class] forCellReuseIdentifier:@"EntityCell"];
    [_tableView registerClass:[SCSearchSuggestCell class] forCellReuseIdentifier:@"SuggestCell"];
    [_activeSearchOverlay addSubview:_tableView];

    [_tableView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_chipBarContainer.mas_bottom);
        make.left.right.bottom.equalTo(_activeSearchOverlay);
    }];

    _loadingView = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleLarge];
    _loadingView.color = [SCTheme brandGreenColor];
    [_activeSearchOverlay addSubview:_loadingView];
    [_loadingView mas_makeConstraints:^(MASConstraintMaker *make) { make.center.equalTo(_tableView); }];

    _stateLabel = [[UILabel alloc] init];
    _stateLabel.font = [SCTheme subheadlineFont];
    _stateLabel.textColor = [SCTheme textSecondaryColor];
    _stateLabel.textAlignment = NSTextAlignmentCenter;
    _stateLabel.numberOfLines = 0;
    _stateLabel.hidden = YES;
    [_activeSearchOverlay addSubview:_stateLabel];
    [_stateLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.center.equalTo(_tableView);
        make.left.equalTo(_activeSearchOverlay).offset(32.0);
        make.right.equalTo(_activeSearchOverlay).offset(-32.0);
    }];

    [self updateChipBarUI];
}

#pragma mark - Search Flows (历史 / 联想图 5 / 筛选结果图 1&2)

- (void)handleAvatarTap { if (self.onAvatarTap) self.onAvatarTap(); }
- (void)handleCameraTap { [SCToast showMessage:@"扫码识别暂未支持"]; }

- (void)handleOpenActiveSearch {
    self.activeSearchOverlay.hidden = NO;
    self.displayMode = SCSearchDisplayModeHistory;
    self.selectedTypeTag = -1;
    [self updateChipBarUI];
    [self loadHistory];
    [self.activeTextField becomeFirstResponder];
}

- (void)openActiveSearchWithQuery:(NSString *)query type:(SCSearchType)type {
    self.activeSearchOverlay.hidden = NO;
    self.activeTextField.text = query;
    self.clearTextButton.hidden = (query.length == 0);
    self.selectedTypeTag = type;
    [self updateChipBarUI];
    [self executeFilteredSearchForKeyword:query type:type reset:YES saveHistory:YES];
}

- (void)handleCloseActiveSearch {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(triggerLiveSuggest) object:nil];
    self.searchToken += 1;
    [self.activeTextField resignFirstResponder];
    self.activeTextField.text = @"";
    self.clearTextButton.hidden = YES;
    [self.searchService cancelCurrentSearch];
    [self.loadingView stopAnimating];
    self.displayMode = SCSearchDisplayModeHistory;
    self.selectedTypeTag = -1;
    self.activeSearchOverlay.hidden = YES;
}

- (void)handleClearTextTap {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(triggerLiveSuggest) object:nil];
    self.searchToken += 1;
    [self.searchService cancelCurrentSearch];
    [self.loadingView stopAnimating];
    self.activeTextField.text = @"";
    self.clearTextButton.hidden = YES;
    self.displayMode = SCSearchDisplayModeHistory;
    self.selectedTypeTag = -1;
    self.stateLabel.hidden = YES;
    [self updateChipBarUI];
    [self loadHistory];
    [self.tableView reloadData];
    [self.activeTextField becomeFirstResponder];
}

- (void)loadHistory {
    __weak typeof(self) weakSelf = self;
    [[SCLibraryManager sharedManager] fetchSearchHistoryWithCompletion:^(NSArray<NSString *> *keywords) {
        weakSelf.searchHistory = keywords;
        if (weakSelf.displayMode == SCSearchDisplayModeHistory) {
            [weakSelf.tableView reloadData];
        }
    }];
}

- (void)handleTextEditingChanged {
    self.clearTextButton.hidden = (self.activeTextField.text.length == 0);
    // 正在拼写中文拼音时直接返回，不干扰候选词栏
    if (self.activeTextField.markedTextRange != nil) return;

    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(triggerLiveSuggest) object:nil];
    NSString *trimmed = [self.activeTextField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) {
        self.searchToken += 1;
        [self.searchService cancelCurrentSearch];
        [self.loadingView stopAnimating];
        self.displayMode = SCSearchDisplayModeHistory;
        self.selectedTypeTag = -1;
        self.stateLabel.hidden = YES;
        [self updateChipBarUI];
        [self loadHistory];
        [self.tableView reloadData];
        return;
    }
    [self performSelector:@selector(triggerLiveSuggest) withObject:nil afterDelay:0.32];
}

/// 图 5 实时联想：并发请求 /search/suggest + 艺人前 3 + 歌单前 5
- (void)triggerLiveSuggest {
    if (self.activeTextField.markedTextRange != nil) return;
    NSString *kw = [self.activeTextField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (kw.length == 0) return;

    // 若用户已锁定某个分类 Chip（如歌单/艺人），直接按该分类刷新结果
    if (self.selectedTypeTag != -1) {
        [self executeFilteredSearchForKeyword:kw type:(SCSearchType)self.selectedTypeTag reset:YES saveHistory:NO];
        return;
    }

    self.searchToken += 1;
    NSUInteger myToken = self.searchToken;
    self.activeKeyword = kw;
    self.displayMode = SCSearchDisplayModeSuggest;
    self.stateLabel.hidden = YES;
    [self updateChipBarUI];

    dispatch_group_t group = dispatch_group_create();
    __block NSArray<NSString *> *words = @[];
    __block NSArray<SCArtistModel *> *artists = @[];
    __block NSArray<SCPlaylistModel *> *playlists = @[];

    dispatch_group_enter(group);
    [self.searchService fetchSuggestionsForKeyword:kw completion:^(NSArray<NSString *> * _Nullable suggestions, NSError * _Nullable error) {
        if (suggestions.count > 0) {
            words = suggestions.count > 5 ? [suggestions subarrayWithRange:NSMakeRange(0, 5)] : suggestions;
        }
        dispatch_group_leave(group);
    }];

    SCSearchService *artistSvc = [[SCSearchService alloc] init];
    dispatch_group_enter(group);
    [artistSvc searchWithKeyword:kw type:SCSearchTypeArtist limit:3 offset:0 completion:^(NSArray * _Nullable items, BOOL hasMore, NSError * _Nullable error) {
        artists = items ?: @[];
        dispatch_group_leave(group);
    }];

    SCSearchService *plSvc = [[SCSearchService alloc] init];
    dispatch_group_enter(group);
    [plSvc searchWithKeyword:kw type:SCSearchTypePlaylist limit:5 offset:0 completion:^(NSArray * _Nullable items, BOOL hasMore, NSError * _Nullable error) {
        playlists = items ?: @[];
        dispatch_group_leave(group);
    }];

    __weak typeof(self) weakSelf = self;
    dispatch_group_notify(group, dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || strongSelf.searchToken != myToken) return;
        strongSelf.suggestWords = words;
        NSMutableArray *combined = [NSMutableArray array];
        [combined addObjectsFromArray:artists];
        [combined addObjectsFromArray:playlists];
        strongSelf.suggestEntities = combined;
        [strongSelf.tableView reloadData];
    });
}

- (void)executeFilteredSearchForKeyword:(NSString *)keyword type:(SCSearchType)type reset:(BOOL)reset saveHistory:(BOOL)saveHistory {
    if (keyword.length == 0) return;
    if (saveHistory) {
        [[SCLibraryManager sharedManager] addSearchKeyword:keyword];
        [self loadHistory];
    }

    self.searchToken += 1;
    NSUInteger myToken = self.searchToken;
    self.activeKeyword = keyword;
    self.displayMode = SCSearchDisplayModeFiltered;
    self.isLoadingPage = YES;
    self.stateLabel.hidden = YES;
    [self updateChipBarUI];

    if (reset) {
        self.currentOffset = 0;
        self.hasMore = NO;
        [self.results removeAllObjects];
        [self.tableView reloadData];
        [self.loadingView startAnimating];
    }

    __weak typeof(self) weakSelf = self;
    [self.searchService searchWithKeyword:keyword type:type limit:20 offset:self.currentOffset completion:^(NSArray * _Nullable items, BOOL hasMore, NSError * _Nullable error) {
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

/// 严格还原图 1 & 图 2 的筛选 Chip 交互：选中单类时显示「[✕] [绿色单类]」，点 ✕ 展开 4 分类
- (void)handleTypeChipTap:(UIButton *)sender {
    [self.activeTextField resignFirstResponder];
    NSString *kw = [self.activeTextField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    self.selectedTypeTag = sender.tag;
    [self updateChipBarUI];
    if (kw.length > 0) {
        [self executeFilteredSearchForKeyword:kw type:(SCSearchType)sender.tag reset:YES saveHistory:YES];
    }
}

- (void)handleResetFilterChip {
    self.selectedTypeTag = -1;
    [self updateChipBarUI];
    NSString *kw = [self.activeTextField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (kw.length > 0) {
        [self executeFilteredSearchForKeyword:kw type:SCSearchTypeSong reset:YES saveHistory:NO];
    }
}

- (void)updateChipBarUI {
    BOOL showChips = (self.displayMode == SCSearchDisplayModeFiltered);
    self.chipBarContainer.hidden = !showChips;
    self.chipBarHeightConstraint.mas_equalTo(showChips ? 48.0 : 0.0);

    BOOL hasPinned = (self.selectedTypeTag != -1);
    self.resetChipButton.hidden = !hasPinned;
    for (UIButton *b in self.typeChipButtons) {
        BOOL isSelected = (b.tag == self.selectedTypeTag);
        b.hidden = (hasPinned && !isSelected);
        b.backgroundColor = isSelected ? [SCTheme brandGreenColor] : [SCTheme cardColor];
        [b setTitleColor:(isSelected ? [SCTheme pureBlackColor] : [SCTheme textPrimaryColor]) forState:UIControlStateNormal];
    }
}

#pragma mark - UITextFieldDelegate

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(triggerLiveSuggest) object:nil];
    [textField resignFirstResponder];
    NSString *kw = [textField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (kw.length > 0) {
        SCSearchType targetType = (self.selectedTypeTag != -1) ? (SCSearchType)self.selectedTypeTag : SCSearchTypeSong;
        [self executeFilteredSearchForKeyword:kw type:targetType reset:YES saveHistory:YES];
    }
    return YES;
}

#pragma mark - Browse CollectionView

- (NSInteger)numberOfSectionsInCollectionView:(UICollectionView *)collectionView { return 3; }

- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section {
    if (section == 0) return (NSInteger)self.topTiles.count;
    if (section == 1) return (NSInteger)self.discoverCards.count;
    return (NSInteger)self.moreTiles.count;
}

- (nullable NSString *)coverAtSeed:(NSInteger)seed {
    if (self.coverPool.count == 0) return nil;
    return self.coverPool[(NSUInteger)seed % self.coverPool.count];
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 1) {
        SCSearchDiscoverCardCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"DiscoverCell" forIndexPath:indexPath];
        NSDictionary *d = self.discoverCards[indexPath.item];
        [cell configureWithTagTitle:d[@"tag"] coverURL:[self coverAtSeed:indexPath.item + 5]];
        return cell;
    }
    SCSearchCategoryTileCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"TileCell" forIndexPath:indexPath];
    NSDictionary *d = (indexPath.section == 0) ? self.topTiles[indexPath.item] : self.moreTiles[indexPath.item];
    NSInteger seed = (indexPath.section == 0) ? indexPath.item : (indexPath.item + 10);
    [cell configureWithTitle:d[@"title"] colorHex:[d[@"color"] unsignedIntValue] coverURL:[self coverAtSeed:seed]];
    return cell;
}

- (UICollectionReusableView *)collectionView:(UICollectionView *)collectionView viewForSupplementaryElementOfKind:(NSString *)kind atIndexPath:(NSIndexPath *)indexPath {
    SCSectionHeaderView *header = [collectionView dequeueReusableSupplementaryViewOfKind:kind withReuseIdentifier:@"Header" forIndexPath:indexPath];
    if (indexPath.section == 1) {
        [header configureWithTitle:@"发现新内容" subtitle:nil actionTitle:nil];
    } else if (indexPath.section == 2) {
        [header configureWithTitle:@"为你推荐的更多内容" subtitle:nil actionTitle:nil];
    }
    return header;
}

- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) {
        NSDictionary *d = self.topTiles[indexPath.item];
        if (![d[@"supported"] boolValue]) {
            [SCToast showMessage:[NSString stringWithFormat:@"「%@」频道暂未支持", d[@"title"]]];
            return;
        }
        [self openActiveSearchWithQuery:d[@"query"] type:SCSearchTypePlaylist];
    } else if (indexPath.section == 1) {
        NSDictionary *d = self.discoverCards[indexPath.item];
        [self openActiveSearchWithQuery:d[@"query"] type:SCSearchTypeSong];
    } else {
        NSDictionary *d = self.moreTiles[indexPath.item];
        [self openActiveSearchWithQuery:d[@"query"] type:SCSearchTypePlaylist];
    }
}

#pragma mark - Active Search TableView (历史 / 图 5 联想 / 图 1&2 富媒体结果)

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    if (self.displayMode == SCSearchDisplayModeSuggest) return 2;
    return 1;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (self.displayMode == SCSearchDisplayModeHistory) return (NSInteger)self.searchHistory.count;
    if (self.displayMode == SCSearchDisplayModeSuggest) {
        return (section == 0) ? (NSInteger)self.suggestWords.count : (NSInteger)self.suggestEntities.count;
    }
    return (NSInteger)self.results.count + (self.hasMore ? 1 : 0);
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (self.displayMode == SCSearchDisplayModeHistory) return 50.0;
    if (self.displayMode == SCSearchDisplayModeSuggest) {
        return (indexPath.section == 0) ? 48.0 : 72.0;
    }
    return 72.0;
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    if (self.displayMode != SCSearchDisplayModeHistory || self.searchHistory.count == 0) return nil;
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
    return (self.displayMode == SCSearchDisplayModeHistory && self.searchHistory.count > 0) ? 38.0 : 0.0;
}

- (void)handleClearHistory {
    __weak typeof(self) weakSelf = self;
    [[SCLibraryManager sharedManager] clearSearchHistoryWithCompletion:^{ [weakSelf loadHistory]; }];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (self.displayMode == SCSearchDisplayModeHistory) {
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

    if (self.displayMode == SCSearchDisplayModeSuggest) {
        if (indexPath.section == 0) {
            SCSearchSuggestCell *cell = [tableView dequeueReusableCellWithIdentifier:@"SuggestCell" forIndexPath:indexPath];
            NSString *word = self.suggestWords[indexPath.row];
            [cell configureWithSuggestion:word prefix:self.activeKeyword];
            __weak typeof(self) weakSelf = self;
            cell.onFillTap = ^{
                weakSelf.activeTextField.text = word;
                weakSelf.clearTextButton.hidden = NO;
                [weakSelf.activeTextField resignFirstResponder];
                [weakSelf executeFilteredSearchForKeyword:word type:SCSearchTypeSong reset:YES saveHistory:YES];
            };
            return cell;
        }
        id entity = self.suggestEntities[indexPath.row];
        return [self configureEntityCellForTableView:tableView indexPath:indexPath item:entity showArtistFollowPill:NO];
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

    return [self configureEntityCellForTableView:tableView indexPath:indexPath item:item showArtistFollowPill:YES];
}

- (SCSearchEntityCell *)configureEntityCellForTableView:(UITableView *)tableView
                                              indexPath:(NSIndexPath *)indexPath
                                                   item:(id)item
                                   showArtistFollowPill:(BOOL)showArtistFollowPill {
    SCSearchEntityCell *cell = [tableView dequeueReusableCellWithIdentifier:@"EntityCell" forIndexPath:indexPath];
    __weak typeof(self) weakSelf = self;

    if ([item isKindOfClass:[SCArtistModel class]]) {
        SCArtistModel *ar = item;
        BOOL followed = [[SCLibraryManager sharedManager] isArtistFollowed:ar.artistId];
        [cell configureArtist:ar isFollowed:followed showFollowPill:showArtistFollowPill];
        cell.onRightActionTap = ^{
            [[SCLibraryManager sharedManager] toggleFollowArtist:ar completion:^(BOOL isFollowed) {
                [SCToast showMessage:isFollowed ? [NSString stringWithFormat:@"已关注 %@", ar.name] : @"已取消关注"];
                [weakSelf.tableView reloadData];
            }];
        };
    } else if ([item isKindOfClass:[SCPlaylistModel class]]) {
        SCPlaylistModel *pl = item;
        BOOL fav = [[SCLibraryManager sharedManager] isPlaylistFavorited:pl.playlistId];
        [cell configurePlaylist:pl isFavorited:fav];
        cell.onRightActionTap = ^{
            [[SCLibraryManager sharedManager] toggleFavoritePlaylist:pl completion:^(BOOL isFavorited) {
                [SCToast showMessage:isFavorited ? @"已收藏歌单至音乐库" : @"已取消收藏歌单"];
                [weakSelf.tableView reloadData];
            }];
        };
    } else if ([item isKindOfClass:[SCAlbumModel class]]) {
        SCAlbumModel *alb = item;
        BOOL fav = [[SCLibraryManager sharedManager] isAlbumFavorited:alb.albumId];
        [cell configureAlbum:alb isFavorited:fav];
        cell.onRightActionTap = ^{
            [[SCLibraryManager sharedManager] toggleFavoriteAlbum:alb completion:^(BOOL isFavorited) {
                [SCToast showMessage:isFavorited ? @"已收藏专辑至音乐库" : @"已取消收藏专辑"];
                [weakSelf.tableView reloadData];
            }];
        };
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [self.activeTextField resignFirstResponder];

    if (self.displayMode == SCSearchDisplayModeHistory) {
        NSString *kw = self.searchHistory[indexPath.row];
        self.activeTextField.text = kw;
        self.clearTextButton.hidden = NO;
        [self executeFilteredSearchForKeyword:kw type:SCSearchTypeSong reset:YES saveHistory:YES];
        return;
    }

    if (self.displayMode == SCSearchDisplayModeSuggest) {
        if (indexPath.section == 0) {
            NSString *kw = self.suggestWords[indexPath.row];
            self.activeTextField.text = kw;
            self.clearTextButton.hidden = NO;
            [self executeFilteredSearchForKeyword:kw type:SCSearchTypeSong reset:YES saveHistory:YES];
            return;
        }
        id entity = self.suggestEntities[indexPath.row];
        [[SCLibraryManager sharedManager] addSearchKeyword:self.activeKeyword];
        [self openDetailForEntity:entity];
        return;
    }

    if (indexPath.row >= (NSInteger)self.results.count) {
        if (!self.isLoadingPage && self.hasMore) {
            SCSearchType type = (self.selectedTypeTag != -1) ? (SCSearchType)self.selectedTypeTag : SCSearchTypeSong;
            [self executeFilteredSearchForKeyword:self.activeKeyword type:type reset:NO saveHistory:NO];
        }
        return;
    }

    id item = self.results[indexPath.row];
    if ([item isKindOfClass:[SCSongModel class]]) {
        [[SCLibraryManager sharedManager] addSearchKeyword:self.activeKeyword];
        [[SCMusicPlayerManager sharedManager] playSongs:self.results startIndex:indexPath.row];
    } else {
        [self openDetailForEntity:item];
    }
}

- (void)openDetailForEntity:(id)item {
    if ([item isKindOfClass:[SCAlbumModel class]]) {
        [self.navigationController pushViewController:[[SCAlbumDetailViewController alloc] initWithAlbum:item] animated:YES];
    } else if ([item isKindOfClass:[SCArtistModel class]]) {
        [self.navigationController pushViewController:[[SCArtistDetailViewController alloc] initWithArtist:item] animated:YES];
    } else if ([item isKindOfClass:[SCPlaylistModel class]]) {
        [self.navigationController pushViewController:[[SCPlaylistDetailViewController alloc] initWithPlaylist:item] animated:YES];
    }
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (self.displayMode == SCSearchDisplayModeHistory && editingStyle == UITableViewCellEditingStyleDelete) {
        NSString *kw = self.searchHistory[indexPath.row];
        __weak typeof(self) weakSelf = self;
        [[SCLibraryManager sharedManager] deleteSearchKeyword:kw completion:^{ [weakSelf loadHistory]; }];
    }
}

@end
