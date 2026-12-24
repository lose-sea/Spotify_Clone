//
//  SCHomeViewController.m
//  SpotifyClone
//
//  严格参考 Spotify_product 视觉体系与交互的真实数据首页（MVC + Service + Manager 架构）：
//  - 架构职责：负责首页视图拼装、顶部胶囊筛选状态机、CompositionalLayout 分区排版与分页调度；
//    数据来源分为两条链路：
//    1) 在线推荐流：SCMusicService 拉取首页基础载荷（SCHomeFeedPayload）及按 Tab 隔离的分页扩展分区（SCHomeMoreSection）；
//    2) 本地关注聚合：SCLibraryManager 从 WCDB 读取当前用户已关注的艺人列表，再并发请求艺人热门单曲做交替去重合并。
//  - 顶部头像 + 联动胶囊栏（全部 / [音乐 → 弹簧展开 关注中] / 播客 / 有声书）
//  - 「全部」综合发现流：6 卡快捷网格 → 开始收听（3 行横向分页歌曲列）→ 猜你喜欢 → 推荐电台 → 你最爱的艺人 → 收录你喜爱歌曲的专辑
//  - 「音乐」音乐专属流：2 卡榜单快捷区 → 听点不一样的（新歌横滑卡）→ 新碟首发 → 热门音乐榜单 → 你喜欢的艺人 → 音乐精选歌单
//  - 「关注中」单列最新发布彩色大卡片：优先拉取 WCDB 已关注艺人的热门单曲，未关注时回退最新推荐新歌
//  - 关键工程要点：Masonry 单次约束纪律、CompositionalLayout 正交横滑（orthogonalScrollingBehavior）、
//    feedRequestToken 异步竞态防护、dispatch_group 并发聚合、NSNotificationCenter 解绑与 weak/strong 防循环引用。
//

#import "SCHomeViewController.h"
#import "../Detail/SCPlaylistDetailViewController.h"
#import "../Detail/SCAlbumDetailViewController.h"
#import "../Detail/SCArtistDetailViewController.h"
#import "../Detail/SCRadioDetailViewController.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCURLHelper.h"
#import "../../Utils/SCToast.h"
#import "../../Services/SCMusicService.h"
#import "../../Managers/SCUserManager.h"
#import "../../Managers/SCLibraryManager.h"
#import "../../Managers/SCMusicPlayerManager.h"
#import "../../Views/Common/SCMediaCardCell.h"
#import "../../Views/Common/SCSongTableViewCell.h"
#import "../../Views/Home/SCHomeCells.h"
#import <Masonry/Masonry.h>

/// 挂在 UICollectionViewCompositionalLayoutConfiguration 上的全局底部加载提示视图 ElementKind
static NSString *const SCHomeGlobalFooterKind = @"SCHomeGlobalFooter";

/// 首页底部全局加载状态补充视图（BoundarySupplementaryItem）
/// 用于在「全部 / 音乐」瀑布流末尾展示加载菊花、继续下滑提示或已全部加载文案
@interface SCHomeLoadMoreFooterView : UICollectionReusableView
/// 加载中指示器（brandGreenColor，停止时自动隐藏）
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
/// 底部状态说明文本
@property (nonatomic, strong) UILabel *statusLabel;
/// 根据当前分页状态更新显示与隐藏
- (void)configureLoading:(BOOL)loading hasMore:(BOOL)hasMore visible:(BOOL)visible;
@end

@implementation SCHomeLoadMoreFooterView

/// 初始化补充视图并在 initWithFrame: 中一次性创建 Masonry 约束（严禁在复用配置方法里重复 mas_makeConstraints）
- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        _spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
        _spinner.color = [SCTheme brandGreenColor];
        _spinner.hidesWhenStopped = YES;

        _statusLabel = [[UILabel alloc] init];
        _statusLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightMedium];
        _statusLabel.textColor = [SCTheme textSecondaryColor];

        UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[_spinner, _statusLabel]];
        stack.axis = UILayoutConstraintAxisHorizontal;
        stack.alignment = UIStackViewAlignmentCenter;
        stack.spacing = 8.0;
        [self addSubview:stack];
        [stack mas_makeConstraints:^(MASConstraintMaker *make) {
            make.center.equalTo(self);
            make.left.greaterThanOrEqualTo(self).offset(16.0);
            make.right.lessThanOrEqualTo(self).offset(-16.0);
        }];
    }
    return self;
}

/// 刷新底部加载视图状态（主线程调用）
/// @param loading 是否正在请求下一页分区
/// @param hasMore 服务端是否还有更多可加载内容
/// @param visible 是否展示本 Footer（「关注中」单列或无基础分区时隐藏）
- (void)configureLoading:(BOOL)loading hasMore:(BOOL)hasMore visible:(BOOL)visible {
    self.hidden = !visible;
    if (!visible) {
        [self.spinner stopAnimating];
        return;
    }
    if (loading) {
        [self.spinner startAnimating];
        self.statusLabel.text = @"正在为你发现更多内容...";
    } else if (hasMore) {
        [self.spinner stopAnimating];
        self.statusLabel.text = @"继续下滑，探索更多精选内容";
    } else {
        [self.spinner stopAnimating];
        self.statusLabel.text = @"— 已为你呈现全部精选内容 —";
    }
}

@end

/// 首页基础分区枚举（与 activeSections 中的 NSNumber 一一对应，决定排版样式与数据源分支）
typedef NS_ENUM(NSInteger, SCHomeSectionType) {
    SCHomeSectionTypeShortcutGrid = 0,     ///< 顶部 2 列快捷访问歌单/榜单网格（无 SectionHeader）
    SCHomeSectionTypeQuickListenRows,      ///< 「全部」专属：开始收听（3 行一列横向分页歌曲列表）
    SCHomeSectionTypeTodayPicks,           ///< 听点不一样的 / 今日推荐（横向连续滚动单曲封面卡片）
    SCHomeSectionTypeRadioPicks,           ///< 推荐电台（横向连续滚动三连头像彩色卡片）
    SCHomeSectionTypeFavoriteAlbums,       ///< 收录你喜爱歌曲的专辑 / 新碟首发（带 EP/专辑 角标）
    SCHomeSectionTypeMusicCharts,          ///< 「音乐」专属：热门音乐榜单（官方榜单横向卡片）
    SCHomeSectionTypeFavoriteArtists,      ///< 你最爱的艺人 / 你喜欢的艺人（横向连续滚动圆形头像）
    SCHomeSectionTypeCuratedPlaylists,     ///< 猜你喜欢 / 音乐精选歌单（横向连续滚动歌单卡片）
    SCHomeSectionTypeFollowingReleases     ///< 「关注中」专属：单列纵向发布的彩色大卡片
};

@interface SCHomeViewController () <UICollectionViewDataSource, UICollectionViewDelegate>

/// 顶部固定容器（承载头像按钮与横向胶囊滚动区）
@property (nonatomic, strong) UIView *topHeaderView;
/// 左上角用户头像按钮（显示首字母，点击触发 onAvatarTap 打开抽屉）
@property (nonatomic, strong) UIButton *avatarButton;
/// 顶部胶囊横向滚动容器（保证小屏下「全部/音乐/关注中/播客/有声书」可顺滑横滑）
@property (nonatomic, strong) UIScrollView *chipScrollView;
/// 盛放各顶级胶囊按钮及 musicGroupContainer 的水平栈视图
@property (nonatomic, strong) UIStackView *chipStackView;

/// 「全部」胶囊按钮（tag = 0）
@property (nonatomic, strong) UIButton *allChipButton;
/// 包裹「音乐」与「关注中」的外层圆角容器：通过 clipsToBounds + 内部 UIStackView 隐藏子项实现平滑弹簧展开/收起
@property (nonatomic, strong) UIView *musicGroupContainer;
/// 「音乐」胶囊按钮（tag = 1）
@property (nonatomic, strong) UIButton *musicChipButton;
/// 「关注中」二级胶囊按钮（tag = 2，仅在选中音乐或关注中时展开显示）
@property (nonatomic, strong) UIButton *followingChipButton;
/// 「播客」胶囊按钮（tag = 3，点击切换至真实播客推荐频道）
@property (nonatomic, strong) UIButton *podcastChipButton;
/// 「有声书」胶囊按钮（tag = 4，点击切换至真实有声书推荐频道）
@property (nonatomic, strong) UIButton *audiobookChipButton;

/// 当前激活的内容筛选下标：0=全部, 1=音乐, 2=关注中, 3=播客, 4=有声书
@property (nonatomic, assign) NSInteger selectedFilterIndex; // 0:全部 1:音乐 2:关注中 3:播客 4:有声书

/// 首页主列表（使用 UICollectionViewCompositionalLayout）
@property (nonatomic, strong) UICollectionView *collectionView;
/// 下拉刷新控件（绑定 fetchHomeData）
@property (nonatomic, strong) UIRefreshControl *refreshControl;
/// 首次全屏加载菊花（仅在尚无 feed 缓存时展示）
@property (nonatomic, strong) UIActivityIndicatorView *loadingView;
/// 网络错误/空状态遮罩层（覆盖在 collectionView 之上）
@property (nonatomic, strong) UIView *stateOverlayView;
/// 状态遮罩错误提示文案
@property (nonatomic, strong) UILabel *stateTitleLabel;
/// 错误态「重新加载」按钮
@property (nonatomic, strong) UIButton *retryButton;

/// 首页在线基础数据载荷（nullable：首次加载完成前或失败时为 nil）
@property (nonatomic, strong, nullable) SCHomeFeedPayload *feed;
/// 当前可见的基础分区列表（元素为 @(SCHomeSectionType)，使用 copy 防止外部可变数组误修改）
@property (nonatomic, copy) NSArray<NSNumber *> *activeSections;
/// 按 filterIndex（0/1）隔离缓存的已分页扩展分区，切换「全部/音乐」无需重新请求已拉取的页
@property (nonatomic, strong) NSMutableDictionary<NSNumber *, NSArray<SCHomeMoreSection *> *> *extraSectionsByFilter;
/// 各筛选维度下一次待请求的页码（默认从第 1 页开始）
@property (nonatomic, strong) NSMutableDictionary<NSNumber *, NSNumber *> *nextPageByFilter;
/// 各筛选维度是否还有下一页（默认 YES）
@property (nonatomic, strong) NSMutableDictionary<NSNumber *, NSNumber *> *hasMoreByFilter;
/// 正在进行分页加载的 filterIndex 集合，充当并发防重入锁
@property (nonatomic, strong) NSMutableSet<NSNumber *> *loadingMoreFilters;
/// 当前选中的筛选维度下实际展示在列表尾部的扩展分区数组
@property (nonatomic, copy) NSArray<SCHomeMoreSection *> *visibleExtraSections;
/// 递增请求令牌（Race Condition Guard）：每次全量刷新自增，丢弃过期网络回调防止旧数据覆盖新请求
@property (nonatomic, assign) NSUInteger feedRequestToken;
/// 播客(3) / 有声书(4) 频道独立状态与缓存
@property (nonatomic, strong) NSMutableDictionary<NSNumber *, NSArray<SCRadioModel *> *> *radioShortcutsByFilter;
@property (nonatomic, strong) NSMutableSet<NSNumber *> *radioLoadedFilters;
@property (nonatomic, strong) NSMutableSet<NSNumber *> *loadingRadioFilters;
@property (nonatomic, strong) NSMutableDictionary<NSNumber *, NSString *> *radioErrorByFilter;
@property (nonatomic, strong) NSMutableDictionary<NSNumber *, NSNumber *> *radioRequestTokens;
/// 上次分页加载失败的时间戳（CFAbsoluteTime），用于 scrollViewDidScroll 3 秒冷却防抖
@property (nonatomic, assign) CFAbsoluteTime lastLoadMoreErrorTime;
/// 全局底部加载视图弱引用（必须 weak：该视图本身由 collectionView 持有，strong 引用会构成循环引用）
@property (nonatomic, weak, nullable) SCHomeLoadMoreFooterView *footerView;

// 「关注中」优先展示 WCDB 已关注艺人的热门单曲，无关注时回退最新推荐新歌
/// 从 WCDB 查询到的当前用户已关注艺人记录列表
@property (nonatomic, copy) NSArray<SCFavoriteRecord *> *followedArtists;
/// 并发拉取并去重交替合并后的已关注艺人热门单曲列表
@property (nonatomic, copy) NSArray<SCSongModel *> *followedArtistSongs;
/// 推荐电台卡片循环取色的亮色色板
@property (nonatomic, copy) NSArray<UIColor *> *radioPalette;
/// 「关注中」发布大卡片背景兜底色板（图片加载前或无主色调时循环使用）
@property (nonatomic, copy) NSArray<UIColor *> *releaseCardPalette;

@end

@implementation SCHomeViewController

/// 控制器生命周期入口：初始化状态容器与调色板、搭建顶部栏/列表/状态遮罩、绑定通知并拉取首屏数据
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme backgroundColor];
    self.selectedFilterIndex = 0;
    self.activeSections = @[];
    self.extraSectionsByFilter = [NSMutableDictionary dictionary];
    self.nextPageByFilter = [NSMutableDictionary dictionary];
    self.hasMoreByFilter = [NSMutableDictionary dictionary];
    self.loadingMoreFilters = [NSMutableSet set];
    self.visibleExtraSections = @[];
    self.radioShortcutsByFilter = [NSMutableDictionary dictionary];
    self.radioLoadedFilters = [NSMutableSet set];
    self.loadingRadioFilters = [NSMutableSet set];
    self.radioErrorByFilter = [NSMutableDictionary dictionary];
    self.radioRequestTokens = [NSMutableDictionary dictionary];
    self.followedArtists = @[];
    self.followedArtistSongs = @[];

    self.radioPalette = @[
        [SCTheme colorWithHex:0xFFA276 alpha:1.0], // 暖橘
        [SCTheme colorWithHex:0xFF9EBC alpha:1.0], // 粉红
        [SCTheme colorWithHex:0x94E2AE alpha:1.0], // 薄荷绿
        [SCTheme colorWithHex:0xFACE72 alpha:1.0], // 暖黄
        [SCTheme colorWithHex:0xB2A8F6 alpha:1.0], // 浅紫
        [SCTheme colorWithHex:0x86D4EE alpha:1.0]  // 天蓝
    ];
    self.releaseCardPalette = @[
        [SCTheme colorWithHex:0x2A384A alpha:1.0],
        [SCTheme colorWithHex:0x442A34 alpha:1.0],
        [SCTheme colorWithHex:0x22463A alpha:1.0],
        [SCTheme colorWithHex:0x4A3624 alpha:1.0]
    ];

    [self setupTopHeaderBar];
    [self setupCollectionView];
    [self setupStateOverlay];
    [self bindNotifications];
    [self refreshAvatar];
    [self fetchHomeData];
}

/// 销毁时显式注销当前对象在 NSNotificationCenter 上的全部监听，防止释放后收到通知引发异常
- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

#pragma mark - 顶部联动胶囊栏（1:1 复刻 Spotify_product 音乐 → 弹出关注中）

/// 搭建顶部头像按钮与横向可滚动的二级联动胶囊筛选栏（所有 Masonry 约束仅在此创建一次）
- (void)setupTopHeaderBar {
    self.topHeaderView = [[UIView alloc] init];
    self.topHeaderView.backgroundColor = [SCTheme backgroundColor];
    [self.view addSubview:self.topHeaderView];

    self.avatarButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.avatarButton.layer.cornerRadius = SCHeaderAvatarSize * 0.5;
    self.avatarButton.clipsToBounds = YES;
    self.avatarButton.titleLabel.font = [SCTheme bodyBoldFont];
    [self.avatarButton setTitleColor:[SCTheme pureBlackColor] forState:UIControlStateNormal];
    [self.avatarButton addTarget:self action:@selector(handleAvatarTap) forControlEvents:UIControlEventTouchUpInside];
    [self.topHeaderView addSubview:self.avatarButton];

    self.chipScrollView = [[UIScrollView alloc] init];
    self.chipScrollView.showsHorizontalScrollIndicator = NO;
    self.chipScrollView.alwaysBounceHorizontal = YES;
    [self.topHeaderView addSubview:self.chipScrollView];

    self.chipStackView = [[UIStackView alloc] init];
    self.chipStackView.axis = UILayoutConstraintAxisHorizontal;
    self.chipStackView.spacing = 8.0;
    self.chipStackView.alignment = UIStackViewAlignmentCenter;
    [self.chipScrollView addSubview:self.chipStackView];

    self.allChipButton       = [self buildChipButtonWithTitle:@"全部" tag:0];
    self.musicChipButton     = [self buildChipButtonWithTitle:@"音乐" tag:1];
    self.followingChipButton = [self buildChipButtonWithTitle:@"关注中" tag:2];
    self.podcastChipButton   = [self buildChipButtonWithTitle:@"播客" tag:3];
    self.audiobookChipButton = [self buildChipButtonWithTitle:@"有声书" tag:4];

    // 将「音乐」与「关注中」放进同一圆角裁剪容器，借助 UIStackView 对 hidden 子视图的自动折叠特性实现二级胶囊展开动画
    self.musicGroupContainer = [[UIView alloc] init];
    self.musicGroupContainer.backgroundColor = [SCTheme cardColor];
    self.musicGroupContainer.layer.cornerRadius = SCChipHeight * 0.5;
    self.musicGroupContainer.clipsToBounds = YES;

    UIStackView *musicInnerStack = [[UIStackView alloc] initWithArrangedSubviews:@[self.musicChipButton, self.followingChipButton]];
    musicInnerStack.axis = UILayoutConstraintAxisHorizontal;
    musicInnerStack.spacing = 0.0;
    musicInnerStack.alignment = UIStackViewAlignmentCenter;
    [self.musicGroupContainer addSubview:musicInnerStack];
    [musicInnerStack mas_makeConstraints:^(MASConstraintMaker *make) {
        make.edges.equalTo(self.musicGroupContainer);
    }];

    [self.chipStackView addArrangedSubview:self.allChipButton];
    [self.chipStackView addArrangedSubview:self.musicGroupContainer];
    [self.chipStackView addArrangedSubview:self.podcastChipButton];
    [self.chipStackView addArrangedSubview:self.audiobookChipButton];

    [self.topHeaderView mas_makeConstraints:^(MASConstraintMaker *make) {
        // 严格贴合安全区顶部，避免刘海/灵动岛遮挡
        make.top.equalTo(self.view.mas_safeAreaLayoutGuideTop);
        make.left.right.equalTo(self.view);
        make.height.mas_equalTo(52.0);
    }];
    [self.avatarButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(self.topHeaderView).offset(SCMarginHorizontal);
        make.centerY.equalTo(self.topHeaderView);
        make.size.mas_equalTo(CGSizeMake(SCHeaderAvatarSize, SCHeaderAvatarSize));
    }];
    [self.chipScrollView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(self.avatarButton.mas_right).offset(10.0);
        make.right.top.bottom.equalTo(self.topHeaderView);
    }];
    [self.chipStackView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(self.chipScrollView);
        make.right.equalTo(self.chipScrollView).offset(-SCMarginHorizontal);
        make.top.bottom.equalTo(self.chipScrollView);
        // 锁定高度等于 scrollView，确保仅在水平方向计算 contentSize，禁止意外纵向滚动
        make.height.equalTo(self.chipScrollView);
    }];

    [self updateChipStylesAnimated:NO];
}

/// 工厂方法：创建统一样式的圆角胶囊按钮并绑定点击事件
/// @param title 胶囊标题
/// @param tag   用于区分点击目标的整型标识（0~4）
- (UIButton *)buildChipButtonWithTitle:(NSString *)title tag:(NSInteger)tag {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    btn.tag = tag;
    [btn setTitle:title forState:UIControlStateNormal];
    btn.titleLabel.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightMedium];
    btn.layer.cornerRadius = SCChipHeight * 0.5;
    btn.contentEdgeInsets = UIEdgeInsetsMake(0, 16.0, 0, 16.0);
    [btn addTarget:self action:@selector(handleChipTapped:) forControlEvents:UIControlEventTouchUpInside];
    [btn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.height.mas_equalTo(SCChipHeight);
    }];
    return btn;
}

/// 更新顶部胶囊高亮样式与「音乐 → 关注中」二级胶囊的展开/收起状态
/// @param animated 是否使用弹簧阻尼动画过渡（UIStackView 修改 hidden 后配合 layoutIfNeeded 自动驱动宽度插值）
- (void)updateChipStylesAnimated:(BOOL)animated {
    BOOL isAll       = (self.selectedFilterIndex == 0);
    BOOL isMusic     = (self.selectedFilterIndex == 1);
    BOOL isFollowing = (self.selectedFilterIndex == 2);
    BOOL isPodcast   = (self.selectedFilterIndex == 3);
    BOOL isAudiobook = (self.selectedFilterIndex == 4);
    // 只要选中「音乐」或「关注中」，外层容器就保持展开以露出「关注中」二级胶囊
    BOOL showFollowing = (isMusic || isFollowing);

    void (^applyChanges)(void) = ^{
        self.allChipButton.backgroundColor = isAll ? [SCTheme brandGreenColor] : [SCTheme cardColor];
        [self.allChipButton setTitleColor:(isAll ? [SCTheme pureBlackColor] : [SCTheme textPrimaryColor]) forState:UIControlStateNormal];

        self.followingChipButton.hidden = !showFollowing;
        self.followingChipButton.alpha = showFollowing ? 1.0 : 0.0;

        // 选中「关注中」时容器整体转为深绿底，与主绿「音乐」按钮形成双层绿胶囊层次感
        UIColor *activeSubGreen = [SCTheme colorWithHex:0x169C44 alpha:1.0];
        self.musicGroupContainer.backgroundColor = isFollowing ? activeSubGreen : [SCTheme cardColor];
        self.musicChipButton.backgroundColor = showFollowing ? [SCTheme brandGreenColor] : [UIColor clearColor];
        [self.musicChipButton setTitleColor:(showFollowing ? [SCTheme pureBlackColor] : [SCTheme textPrimaryColor]) forState:UIControlStateNormal];
        self.followingChipButton.backgroundColor = [UIColor clearColor];
        [self.followingChipButton setTitleColor:(isFollowing ? [SCTheme pureBlackColor] : [SCTheme textPrimaryColor]) forState:UIControlStateNormal];

        self.podcastChipButton.backgroundColor = isPodcast ? [SCTheme brandGreenColor] : [SCTheme cardColor];
        [self.podcastChipButton setTitleColor:(isPodcast ? [SCTheme pureBlackColor] : [SCTheme textPrimaryColor]) forState:UIControlStateNormal];
        self.audiobookChipButton.backgroundColor = isAudiobook ? [SCTheme brandGreenColor] : [SCTheme cardColor];
        [self.audiobookChipButton setTitleColor:(isAudiobook ? [SCTheme pureBlackColor] : [SCTheme textPrimaryColor]) forState:UIControlStateNormal];

        // 必须在动画闭包内强制刷新布局，Auto Layout 约束变化才会参与弹簧帧动画
        [self.topHeaderView layoutIfNeeded];
    };

    if (animated) {
        [UIView animateWithDuration:0.24
                              delay:0
             usingSpringWithDamping:0.9
              initialSpringVelocity:0.4
                            options:UIViewAnimationOptionCurveEaseInOut
                         animations:applyChanges
                         completion:nil];
    } else {
        applyChanges();
    }
}

#pragma mark - UICollectionView + CompositionalLayout

/// 创建首页主 UICollectionView，注册全部 Cell 与补充视图，并挂载下拉刷新与加载菊花
- (void)setupCollectionView {
    UICollectionViewCompositionalLayout *layout = [self buildCompositionalLayout];
    _collectionView = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:layout];
    _collectionView.backgroundColor = [SCTheme backgroundColor];
    _collectionView.dataSource = self;
    _collectionView.delegate = self;
    _collectionView.showsVerticalScrollIndicator = NO;
    // 底部预留 MiniPlayer 悬浮条高度与安全间距，防止最末分区卡片被播放器遮挡无法点按
    _collectionView.contentInset = UIEdgeInsetsMake(6.0, 0, SCMiniPlayerHeight + 34.0, 0);

    [_collectionView registerClass:[SCQuickAccessCell class] forCellWithReuseIdentifier:@"QuickCell"];
    [_collectionView registerClass:[SCHomeSongRowCell class] forCellWithReuseIdentifier:@"SongRowCell"];
    [_collectionView registerClass:[SCHomeTagMediaCardCell class] forCellWithReuseIdentifier:@"TagMediaCell"];
    [_collectionView registerClass:[SCHomeRadioCardCell class] forCellWithReuseIdentifier:@"RadioCell"];
    [_collectionView registerClass:[SCHomeArtistCircleCell class] forCellWithReuseIdentifier:@"ArtistCircleCell"];
    [_collectionView registerClass:[SCHomeReleaseCardCell class] forCellWithReuseIdentifier:@"ReleaseCardCell"];
    [_collectionView registerClass:[SCSectionHeaderView class]
        forSupplementaryViewOfKind:UICollectionElementKindSectionHeader
               withReuseIdentifier:@"Header"];
    [_collectionView registerClass:[SCHomeLoadMoreFooterView class]
        forSupplementaryViewOfKind:SCHomeGlobalFooterKind
               withReuseIdentifier:@"GlobalFooter"];

    _refreshControl = [[UIRefreshControl alloc] init];
    _refreshControl.tintColor = [SCTheme brandGreenColor];
    [_refreshControl addTarget:self action:@selector(handleRefresh) forControlEvents:UIControlEventValueChanged];
    _collectionView.refreshControl = _refreshControl;

    [self.view addSubview:_collectionView];
    [_collectionView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.topHeaderView.mas_bottom);
        make.left.right.bottom.equalTo(self.view);
    }];

    _loadingView = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleLarge];
    _loadingView.color = [SCTheme brandGreenColor];
    [self.view addSubview:_loadingView];
    [_loadingView mas_makeConstraints:^(MASConstraintMaker *make) { make.center.equalTo(_collectionView); }];
}

/// 搭建首屏加载失败或空态时的全区域重试遮罩层
- (void)setupStateOverlay {
    _stateOverlayView = [[UIView alloc] init];
    _stateOverlayView.backgroundColor = [SCTheme backgroundColor];
    _stateOverlayView.hidden = YES;
    [self.view addSubview:_stateOverlayView];
    [_stateOverlayView mas_makeConstraints:^(MASConstraintMaker *make) { make.edges.equalTo(_collectionView); }];

    _stateTitleLabel = [[UILabel alloc] init];
    _stateTitleLabel.font = [SCTheme bodyFont];
    _stateTitleLabel.textColor = [SCTheme textSecondaryColor];
    _stateTitleLabel.textAlignment = NSTextAlignmentCenter;
    _stateTitleLabel.numberOfLines = 0;

    _retryButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [_retryButton setTitle:@"重新加载" forState:UIControlStateNormal];
    [_retryButton setTitleColor:[SCTheme pureBlackColor] forState:UIControlStateNormal];
    _retryButton.titleLabel.font = [SCTheme subheadlineBoldFont];
    _retryButton.backgroundColor = [SCTheme textPrimaryColor];
    _retryButton.layer.cornerRadius = 20.0;
    [_retryButton addTarget:self action:@selector(handleRefresh) forControlEvents:UIControlEventTouchUpInside];

    [_stateOverlayView addSubview:_stateTitleLabel];
    [_stateOverlayView addSubview:_retryButton];

    [_stateTitleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.centerY.equalTo(_stateOverlayView).offset(-28.0);
        make.left.equalTo(_stateOverlayView).offset(32.0);
        make.right.equalTo(_stateOverlayView).offset(-32.0);
    }];
    [_retryButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_stateTitleLabel.mas_bottom).offset(20.0);
        make.centerX.equalTo(_stateOverlayView);
        make.size.mas_equalTo(CGSizeMake(128.0, 40.0));
    }];
}

/// 构建多风格混排的 UICollectionViewCompositionalLayout
/// @note sectionProvider 闭包会被 layout 长期持有，而 self -> collectionView -> layout 形成强引用链，
///       因此闭包内必须使用 __weak / __strong 模式打破循环引用
- (UICollectionViewCompositionalLayout *)buildCompositionalLayout {
    UICollectionViewCompositionalLayoutConfiguration *config = [[UICollectionViewCompositionalLayoutConfiguration alloc] init];
    NSCollectionLayoutSize *footerSize = [NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension fractionalWidthDimension:1.0]
                                                                        heightDimension:[NSCollectionLayoutDimension absoluteDimension:56.0]];
    NSCollectionLayoutBoundarySupplementaryItem *footer = [NSCollectionLayoutBoundarySupplementaryItem boundarySupplementaryItemWithLayoutSize:footerSize
                                                                                                                                  elementKind:SCHomeGlobalFooterKind
                                                                                                                                    alignment:NSRectAlignmentBottom];
    config.boundarySupplementaryItems = @[footer];

    __weak typeof(self) weakSelf = self;
    return [[UICollectionViewCompositionalLayout alloc] initWithSectionProvider:^NSCollectionLayoutSection * _Nullable(NSInteger sectionIndex, id<NSCollectionLayoutEnvironment> env) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || sectionIndex < 0) return nil;
        NSInteger baseCount = (NSInteger)strongSelf.activeSections.count;
        if (sectionIndex < baseCount) {
            SCHomeSectionType type = (SCHomeSectionType)[strongSelf.activeSections[sectionIndex] integerValue];
            switch (type) {
                case SCHomeSectionTypeShortcutGrid:
                    return [strongSelf shortcutGridSectionLayout];
                case SCHomeSectionTypeQuickListenRows:
                    return [strongSelf quickListenRowsSectionLayout];
                case SCHomeSectionTypeTodayPicks:
                case SCHomeSectionTypeRadioPicks:
                case SCHomeSectionTypeMusicCharts:
                case SCHomeSectionTypeCuratedPlaylists:
                    return [strongSelf horizontalCardSectionWithWidth:152.0 height:206.0];
                case SCHomeSectionTypeFavoriteAlbums:
                    return [strongSelf horizontalCardSectionWithWidth:152.0 height:222.0];
                case SCHomeSectionTypeFavoriteArtists:
                    return [strongSelf horizontalCardSectionWithWidth:146.0 height:186.0];
                case SCHomeSectionTypeFollowingReleases:
                    return [strongSelf releaseCardListSectionLayout];
            }
        }
        // 超出基础分区下标时，映射至分页加载得到的 visibleExtraSections
        NSInteger extraIndex = sectionIndex - baseCount;
        if (extraIndex >= (NSInteger)strongSelf.visibleExtraSections.count) return nil;
        SCHomeMoreSection *extra = strongSelf.visibleExtraSections[extraIndex];
        switch (extra.style) {
            case SCHomeMoreSectionStylePlaylist:
                return [strongSelf horizontalCardSectionWithWidth:152.0 height:206.0];
            case SCHomeMoreSectionStyleAlbum:
            case SCHomeMoreSectionStyleRadio:
                return [strongSelf horizontalCardSectionWithWidth:152.0 height:222.0];
            case SCHomeMoreSectionStyleArtist:
                return [strongSelf horizontalCardSectionWithWidth:146.0 height:186.0];
        }
    } configuration:config];
}

/// 构建顶部 2 列快捷歌单网格分区（每行 2 个等宽卡片，高度固定 56pt）
- (NSCollectionLayoutSection *)shortcutGridSectionLayout {
    NSCollectionLayoutSize *itemSize = [NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension fractionalWidthDimension:0.5]
                                                                      heightDimension:[NSCollectionLayoutDimension absoluteDimension:56.0]];
    NSCollectionLayoutItem *item = [NSCollectionLayoutItem itemWithLayoutSize:itemSize];
    NSCollectionLayoutSize *groupSize = [NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension fractionalWidthDimension:1.0]
                                                                       heightDimension:[NSCollectionLayoutDimension absoluteDimension:56.0]];
    NSCollectionLayoutGroup *group = [NSCollectionLayoutGroup horizontalGroupWithLayoutSize:groupSize subitem:item count:2];
    group.interItemSpacing = [NSCollectionLayoutSpacing fixedSpacing:8.0];

    NSCollectionLayoutSection *section = [NSCollectionLayoutSection sectionWithGroup:group];
    section.interGroupSpacing = 8.0;
    section.contentInsets = NSDirectionalEdgeInsetsMake(6.0, SCMarginHorizontal, 16.0, SCMarginHorizontal);
    return section;
}

/// 构建「全部」专属的 3 行一列横向分页歌曲列表（「开始收听」分区）
- (NSCollectionLayoutSection *)quickListenRowsSectionLayout {
    NSCollectionLayoutSize *itemSize = [NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension fractionalWidthDimension:1.0]
                                                                      heightDimension:[NSCollectionLayoutDimension absoluteDimension:60.0]];
    NSCollectionLayoutItem *item = [NSCollectionLayoutItem itemWithLayoutSize:itemSize];

    NSCollectionLayoutSize *groupSize = [NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension fractionalWidthDimension:0.88]
                                                                       heightDimension:[NSCollectionLayoutDimension absoluteDimension:192.0]];
    NSCollectionLayoutGroup *group = [NSCollectionLayoutGroup verticalGroupWithLayoutSize:groupSize subitem:item count:3];
    group.interItemSpacing = [NSCollectionLayoutSpacing fixedSpacing:6.0];

    NSCollectionLayoutSection *section = [NSCollectionLayoutSection sectionWithGroup:group];
    section.orthogonalScrollingBehavior = UICollectionLayoutSectionOrthogonalScrollingBehaviorGroupPaging;
    section.interGroupSpacing = 14.0;
    section.contentInsets = NSDirectionalEdgeInsetsMake(4.0, SCMarginHorizontal, 18.0, SCMarginHorizontal);
    section.boundarySupplementaryItems = @[[self buildHeaderItemWithHeight:54.0]];
    return section;
}

/// 构建支持正交连续横滑的卡片分区（如今日推荐、电台、专辑、艺人、精选歌单及分页扩展分区）
/// @note 通过 orthogonalScrollingBehavior = Continuous 原生实现纵向列表内嵌横向滑轨，无需手动嵌套 UIScrollView
- (NSCollectionLayoutSection *)horizontalCardSectionWithWidth:(CGFloat)width height:(CGFloat)height {
    NSCollectionLayoutSize *itemSize = [NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension absoluteDimension:width]
                                                                      heightDimension:[NSCollectionLayoutDimension absoluteDimension:height]];
    NSCollectionLayoutItem *item = [NSCollectionLayoutItem itemWithLayoutSize:itemSize];
    NSCollectionLayoutGroup *group = [NSCollectionLayoutGroup horizontalGroupWithLayoutSize:itemSize subitems:@[item]];
    NSCollectionLayoutSection *section = [NSCollectionLayoutSection sectionWithGroup:group];
    section.orthogonalScrollingBehavior = UICollectionLayoutSectionOrthogonalScrollingBehaviorContinuous;
    section.interGroupSpacing = 12.0;
    section.contentInsets = NSDirectionalEdgeInsetsMake(4.0, SCMarginHorizontal, 18.0, SCMarginHorizontal);
    section.boundarySupplementaryItems = @[[self buildHeaderItemWithHeight:42.0]];
    return section;
}

/// 构建「关注中」Tab 专属的单列纵向发布大卡片分区（卡片占满可用宽度，固定高 196pt）
- (NSCollectionLayoutSection *)releaseCardListSectionLayout {
    NSCollectionLayoutSize *itemSize = [NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension fractionalWidthDimension:1.0]
                                                                      heightDimension:[NSCollectionLayoutDimension absoluteDimension:196.0]];
    NSCollectionLayoutItem *item = [NSCollectionLayoutItem itemWithLayoutSize:itemSize];
    NSCollectionLayoutGroup *group = [NSCollectionLayoutGroup verticalGroupWithLayoutSize:itemSize subitems:@[item]];
    NSCollectionLayoutSection *section = [NSCollectionLayoutSection sectionWithGroup:group];
    section.interGroupSpacing = 14.0;
    section.contentInsets = NSDirectionalEdgeInsetsMake(6.0, SCMarginHorizontal, 24.0, SCMarginHorizontal);
    section.boundarySupplementaryItems = @[[self buildHeaderItemWithHeight:42.0]];
    return section;
}

/// 构造挂载于分区顶部的 SectionHeader 补充项
- (NSCollectionLayoutBoundarySupplementaryItem *)buildHeaderItemWithHeight:(CGFloat)h {
    NSCollectionLayoutSize *headerSize = [NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension fractionalWidthDimension:1.0]
                                                                        heightDimension:[NSCollectionLayoutDimension absoluteDimension:h]];
    return [NSCollectionLayoutBoundarySupplementaryItem boundarySupplementaryItemWithLayoutSize:headerSize
                                                                                    elementKind:UICollectionElementKindSectionHeader
                                                                                      alignment:NSRectAlignmentTop];
}

#pragma mark - 数据拉取与分区构建

/// 绑定跨模块广播通知：用户登录/切换刷新头像、切歌刷新高亮、曲库收藏变更同步已关注艺人流
- (void)bindNotifications {
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refreshAvatar) name:SCUserDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadVisibleCells) name:SCPlayerTrackDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(handleLibraryDidChange) name:SCLibraryDidChangeNotification object:nil];
}

/// 根据当前账号状态（游客 / 正式用户）刷新左上角头像首字母与背景色
- (void)refreshAvatar {
    SCUserModel *u = [SCUserManager sharedManager].currentUser;
    [self.avatarButton setTitle:(u ? [u avatarInitial] : @"G") forState:UIControlStateNormal];
    self.avatarButton.backgroundColor = u.isGuest ? [SCTheme colorWithHex:0xB46B48 alpha:1.0] : [SCTheme colorWithHex:0x509BF5 alpha:1.0];
}

/// 当前播放曲目变化时刷新列表可见单元格状态
- (void)reloadVisibleCells {
    [self.collectionView reloadData];
}

/// 曲库收藏/关注状态变更时重新拉取已关注艺人热门单曲；若正处于「关注中」Tab 则立即刷新列表
- (void)handleLibraryDidChange {
    [self loadFollowedArtistsAndSongs];
    if (self.selectedFilterIndex == 2) {
        [self.collectionView reloadData];
    }
}

/// 下拉刷新 / 错误重试：按当前选中的频道分发至音乐流或播客/有声书流
- (void)handleRefresh {
    if (self.selectedFilterIndex == 3 || self.selectedFilterIndex == 4) {
        [self fetchRadioChannelDataForFilter:self.selectedFilterIndex forceReload:YES];
    } else {
        [self fetchHomeData];
    }
}

/// 并发触发首页在线推荐流与本地关注艺人单曲聚合
/// @note 使用自增 feedRequestToken 防范异步竞态：快速多次下拉刷新时，旧请求回调因 token 不匹配会被直接丢弃
- (void)fetchHomeData {
    if (!self.feed) [self.loadingView startAnimating];
    self.stateOverlayView.hidden = YES;
    self.feedRequestToken += 1;
    NSUInteger token = self.feedRequestToken;

    __weak typeof(self) weakSelf = self;
    [SCMusicService fetchHomeFeedWithCompletion:^(SCHomeFeedPayload * _Nullable payload, NSError * _Nullable error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || strongSelf.feedRequestToken != token) return;
        [strongSelf.loadingView stopAnimating];
        [strongSelf.refreshControl endRefreshing];

        if (error || !payload) {
            if (strongSelf.selectedFilterIndex != 3 && strongSelf.selectedFilterIndex != 4) {
                strongSelf.stateTitleLabel.text = error.localizedDescription ?: @"无法加载首页推荐，请稍后重试";
                strongSelf.retryButton.hidden = NO;
                strongSelf.stateOverlayView.hidden = NO;
            }
            return;
        }
        // 全量刷新成功后仅清空音乐/全部 Tab（0/1）的分页缓存与错误冷却计时，保留播客/有声书缓存
        [strongSelf.extraSectionsByFilter removeObjectForKey:@0];
        [strongSelf.extraSectionsByFilter removeObjectForKey:@1];
        [strongSelf.nextPageByFilter removeObjectForKey:@0];
        [strongSelf.nextPageByFilter removeObjectForKey:@1];
        [strongSelf.hasMoreByFilter removeObjectForKey:@0];
        [strongSelf.hasMoreByFilter removeObjectForKey:@1];
        [strongSelf.loadingMoreFilters removeObject:@0];
        [strongSelf.loadingMoreFilters removeObject:@1];
        strongSelf.lastLoadMoreErrorTime = 0;
        strongSelf.feed = payload;
        if (strongSelf.selectedFilterIndex != 3 && strongSelf.selectedFilterIndex != 4) {
            [strongSelf rebuildSections];
        }
    }];
    [self loadFollowedArtistsAndSongs];
}

/// 按频道拉取「播客(3)」或「有声书(4)」首屏推荐数据，带缓存与请求令牌防竞态
- (void)fetchRadioChannelDataForFilter:(NSInteger)filterIndex forceReload:(BOOL)forceReload {
    if (filterIndex != 3 && filterIndex != 4) return;
    NSNumber *key = @(filterIndex);
    if (!forceReload && ([self.radioLoadedFilters containsObject:key] || [self.loadingRadioFilters containsObject:key])) {
        return;
    }

    BOOL isAudiobook = (filterIndex == 4);
    NSUInteger token = self.radioRequestTokens[key].unsignedIntegerValue + 1;
    self.radioRequestTokens[key] = @(token);
    [self.loadingRadioFilters addObject:key];
    [self.radioErrorByFilter removeObjectForKey:key];

    if (self.selectedFilterIndex == filterIndex) {
        self.stateOverlayView.hidden = YES;
        NSArray *existing = self.extraSectionsByFilter[key];
        if (existing.count == 0) {
            [self.loadingView startAnimating];
        }
    }

    __weak typeof(self) weakSelf = self;
    [SCMusicService fetchRadioFeedForAudiobook:isAudiobook
                                    completion:^(NSArray<SCRadioModel *> * _Nullable shortcutRadios,
                                                 NSArray<SCHomeMoreSection *> * _Nullable sections,
                                                 NSError * _Nullable error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || strongSelf.radioRequestTokens[key].unsignedIntegerValue != token) return;
        [strongSelf.loadingRadioFilters removeObject:key];
        if (strongSelf.selectedFilterIndex == filterIndex) {
            [strongSelf.loadingView stopAnimating];
            [strongSelf.refreshControl endRefreshing];
        }

        if (error || sections.count == 0) {
            NSString *msg = error.localizedDescription ?: (isAudiobook ? @"无法加载有声书推荐，请稍后重试" : @"无法加载播客推荐，请稍后重试");
            strongSelf.radioErrorByFilter[key] = msg;
            if (strongSelf.selectedFilterIndex == filterIndex) {
                [strongSelf rebuildSections];
            }
            return;
        }

        [strongSelf.radioLoadedFilters addObject:key];
        strongSelf.radioShortcutsByFilter[key] = shortcutRadios ?: @[];
        strongSelf.extraSectionsByFilter[key] = sections;
        strongSelf.nextPageByFilter[key] = @1;
        strongSelf.hasMoreByFilter[key] = @YES;
        [strongSelf.loadingMoreFilters removeObject:key];
        strongSelf.lastLoadMoreErrorTime = 0;

        if (strongSelf.selectedFilterIndex == filterIndex) {
            [strongSelf rebuildSections];
        }
    }];
}

/// 获取当前播客/有声书频道的顶部快捷入口列表（最多 6 项）
- (NSArray<SCRadioModel *> *)shortcutRadiosForCurrentFilter {
    if (self.selectedFilterIndex != 3 && self.selectedFilterIndex != 4) return @[];
    NSArray<SCRadioModel *> *list = self.radioShortcutsByFilter[@(self.selectedFilterIndex)] ?: @[];
    return list.count > 6 ? [list subarrayWithRange:NSMakeRange(0, 6)] : list;
}

/// 优先拉取 WCDB 已关注艺人的真实热门单曲（最多并发查 4 位艺人，交替聚合最新单曲）
/// @note 工程亮点：
///       1. 先异步查本地 WCDB 关注表；无关注记录时置空并在「关注中」Tab 下自动回退首页新歌；
///       2. 利用 dispatch_group_enter/leave 成对并发请求最多 4 位艺人的详情（每位取前 3 首热歌）；
///       3. 预分配定长 buckets 占位数组，各回调按各自下标 i 写入桶位，最后在主队列按 round-robin 轮询交替合并并按 songId 去重，
///          确保不同关注艺人的作品均匀穿插展示。
- (void)loadFollowedArtistsAndSongs {
    __weak typeof(self) weakSelf = self;
    [[SCLibraryManager sharedManager] fetchFavoritesByType:SCFavoriteTargetArtist completion:^(NSArray<SCFavoriteRecord *> *records) {
        weakSelf.followedArtists = records ?: @[];
        if (weakSelf.followedArtists.count == 0) {
            weakSelf.followedArtistSongs = @[];
            if (weakSelf.selectedFilterIndex == 2) [weakSelf rebuildSections];
            return;
        }

        NSInteger limitArtists = MIN((NSInteger)weakSelf.followedArtists.count, 4);
        dispatch_group_t group = dispatch_group_create();
        NSMutableArray<NSArray<SCSongModel *> *> *buckets = [NSMutableArray arrayWithCapacity:limitArtists];
        for (NSInteger i = 0; i < limitArtists; i++) [buckets addObject:@[]];

        for (NSInteger i = 0; i < limitArtists; i++) {
            SCFavoriteRecord *rec = weakSelf.followedArtists[i];
            dispatch_group_enter(group);
            [SCMusicService fetchArtistDetailWithId:rec.targetId completion:^(SCArtistModel * _Nullable artist,
                                                                              NSArray<SCSongModel *> * _Nullable hotSongs,
                                                                              NSArray<SCAlbumModel *> * _Nullable albums,
                                                                              NSString * _Nullable fullDesc,
                                                                              NSError * _Nullable error) {
                if (hotSongs.count > 0) {
                    NSInteger take = MIN((NSInteger)hotSongs.count, 3);
                    buckets[i] = [hotSongs subarrayWithRange:NSMakeRange(0, take)];
                }
                dispatch_group_leave(group);
            }];
        }

        dispatch_group_notify(group, dispatch_get_main_queue(), ^{
            NSMutableArray<SCSongModel *> *merged = [NSMutableArray array];
            NSMutableSet<NSString *> *seen = [NSMutableSet set];
            // 轮询交替聚合：第 0 轮取每位艺人的第 1 首，第 1 轮取第 2 首……并利用 seen 集合按 songId 去重
            for (NSInteger round = 0; round < 3; round++) {
                for (NSArray<SCSongModel *> *b in buckets) {
                    if (round < (NSInteger)b.count) {
                        SCSongModel *s = b[round];
                        if (s.songId.length > 0 && ![seen containsObject:s.songId]) {
                            [seen addObject:s.songId];
                            [merged addObject:s];
                        }
                    }
                }
            }
            weakSelf.followedArtistSongs = merged;
            if (weakSelf.selectedFilterIndex == 2) {
                [weakSelf rebuildSections];
            }
        });
    }];
}

/// 获取「关注中」Tab 实际展示的单曲列表：优先使用已关注艺人聚合单曲，空时回退至首页推荐新歌（最多 8 首）
- (NSArray<SCSongModel *> *)currentReleaseSongs {
    if (self.followedArtistSongs.count > 0) {
        return self.followedArtistSongs;
    }
    NSArray<SCSongModel *> *fallback = self.feed.listenSongs ?: @[];
    return fallback.count > 8 ? [fallback subarrayWithRange:NSMakeRange(0, 8)] : fallback;
}

/// 获取当前筛选维度下的顶部快捷歌单/榜单列表：
/// - 「音乐(1)」：优先取官方榜单 topLists 前 2 项（1 行 2 卡），贴合音乐 Tab 顶部清爽布局；
/// - 「全部(0)」：取推荐歌单 quickPlaylists 最多 6 项（2 列 × 3 行）。
- (NSArray<SCPlaylistModel *> *)shortcutPlaylistsForCurrentFilter {
    if (!self.feed) return @[];
    if (self.selectedFilterIndex == 1) {
        NSArray<SCPlaylistModel *> *source = (self.feed.topLists.count >= 2) ? self.feed.topLists : self.feed.quickPlaylists;
        return source.count > 2 ? [source subarrayWithRange:NSMakeRange(0, 2)] : (source ?: @[]);
    }
    NSArray<SCPlaylistModel *> *allQuick = self.feed.quickPlaylists ?: @[];
    return allQuick.count > 6 ? [allQuick subarrayWithRange:NSMakeRange(0, 6)] : allQuick;
}

/// 根据当前 selectedFilterIndex 与数据可用性重建 activeSections、切换可见分页扩展数据并刷新列表
- (void)rebuildSections {
    NSMutableArray<NSNumber *> *secs = [NSMutableArray array];
    BOOL isRadioChannel = (self.selectedFilterIndex == 3 || self.selectedFilterIndex == 4);
    if (isRadioChannel) {
        if ([self shortcutRadiosForCurrentFilter].count >= 2) {
            [secs addObject:@(SCHomeSectionTypeShortcutGrid)];
        }
        self.activeSections = secs;
        self.visibleExtraSections = self.extraSectionsByFilter[@(self.selectedFilterIndex)] ?: @[];
        NSNumber *key = @(self.selectedFilterIndex);
        NSString *errMsg = self.radioErrorByFilter[key];
        BOOL isLoading = [self.loadingRadioFilters containsObject:key];
        BOOL hasContent = (secs.count > 0 || self.visibleExtraSections.count > 0);
        if (isLoading && !hasContent) {
            [self.loadingView startAnimating];
            self.stateOverlayView.hidden = YES;
        } else {
            [self.loadingView stopAnimating];
            if (!hasContent && errMsg.length > 0) {
                self.stateTitleLabel.text = errMsg;
                self.retryButton.hidden = NO;
                self.stateOverlayView.hidden = NO;
            } else {
                self.stateOverlayView.hidden = YES;
            }
        }
        [self.collectionView.collectionViewLayout invalidateLayout];
        [self.collectionView reloadData];
        [self updateFooterState];
        return;
    }

    [self.loadingView stopAnimating];
    if (self.selectedFilterIndex == 2) {
        if ([self currentReleaseSongs].count > 0) {
            [secs addObject:@(SCHomeSectionTypeFollowingReleases)];
        }
    } else if (self.feed) {
        if (self.selectedFilterIndex == 1) {
            // 「音乐」Tab：2 卡榜单快捷区 → 听点不一样的 → 新碟首发 → 热门音乐榜单 → 你喜欢的艺人 → 音乐精选歌单
            if ([self shortcutPlaylistsForCurrentFilter].count >= 2) [secs addObject:@(SCHomeSectionTypeShortcutGrid)];
            if (self.feed.listenSongs.count > 0)                     [secs addObject:@(SCHomeSectionTypeTodayPicks)];
            if (self.feed.latestAlbums.count > 0)                    [secs addObject:@(SCHomeSectionTypeFavoriteAlbums)];
            if (self.feed.topLists.count > 0)                        [secs addObject:@(SCHomeSectionTypeMusicCharts)];
            if (self.feed.topArtists.count > 0)                      [secs addObject:@(SCHomeSectionTypeFavoriteArtists)];
            if (self.feed.recommendedPlaylists.count > 0)            [secs addObject:@(SCHomeSectionTypeCuratedPlaylists)];
        } else {
            // 「全部」Tab：6 卡快捷网格 → 开始收听(3行横滑) → 猜你喜欢 → 推荐电台 → 你最爱的艺人 → 收录你喜爱歌曲的专辑
            if ([self shortcutPlaylistsForCurrentFilter].count >= 2) [secs addObject:@(SCHomeSectionTypeShortcutGrid)];
            if (self.feed.listenSongs.count > 0)                     [secs addObject:@(SCHomeSectionTypeQuickListenRows)];
            if (self.feed.recommendedPlaylists.count > 0)            [secs addObject:@(SCHomeSectionTypeCuratedPlaylists)];
            if (self.feed.topArtists.count >= 3)                     [secs addObject:@(SCHomeSectionTypeRadioPicks)];
            if (self.feed.topArtists.count > 0)                      [secs addObject:@(SCHomeSectionTypeFavoriteArtists)];
            if (self.feed.latestAlbums.count > 0)                    [secs addObject:@(SCHomeSectionTypeFavoriteAlbums)];
        }
    }

    self.activeSections = secs;
    if (self.selectedFilterIndex == 2) {
        self.visibleExtraSections = @[];
    } else {
        self.visibleExtraSections = self.extraSectionsByFilter[@(self.selectedFilterIndex)] ?: @[];
    }
    self.stateOverlayView.hidden = (secs.count > 0 || self.feed != nil);
    [self.collectionView.collectionViewLayout invalidateLayout];
    [self.collectionView reloadData];
    [self updateFooterState];
}

/// 分页加载更多推荐分区（「全部 / 音乐 / 播客 / 有声书」各自独立维护页码、缓存与加载中锁）
/// @note 局部增量插入细节：使用 [UIView performWithoutAnimation:] 包裹 performBatchUpdates:insertSections:
///       避免整页闪烁或触发隐式动画；若切换 Tab 导致当前 section 数与预期不一致，则兜底调用 reloadData 防止越界崩溃
- (void)loadMoreSections {
    NSInteger filterIndex = self.selectedFilterIndex;
    if (filterIndex == 2 || (self.activeSections.count == 0 && self.visibleExtraSections.count == 0)) return;

    NSNumber *key = @(filterIndex);
    BOOL hasMore = self.hasMoreByFilter[key] ? self.hasMoreByFilter[key].boolValue : YES;
    if ([self.loadingMoreFilters containsObject:key] || !hasMore) return;

    NSInteger requestingPage = self.nextPageByFilter[key] ? self.nextPageByFilter[key].integerValue : 1;
    BOOL isRadioChannel = (filterIndex == 3 || filterIndex == 4);
    NSUInteger token = isRadioChannel ? self.radioRequestTokens[key].unsignedIntegerValue : self.feedRequestToken;
    [self.loadingMoreFilters addObject:key];
    [self updateFooterState];

    __weak typeof(self) weakSelf = self;
    [SCMusicService fetchHomeMoreSectionsForPage:requestingPage
                                     filterIndex:filterIndex
                                      completion:^(NSArray<SCHomeMoreSection *> * _Nullable newSections, BOOL moreAvailable, NSError * _Nullable error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        // 丢弃全量刷新前的过期分页结果
        if (!strongSelf) return;
        NSUInteger currentToken = isRadioChannel ? strongSelf.radioRequestTokens[key].unsignedIntegerValue : strongSelf.feedRequestToken;
        if (currentToken != token) return;
        [strongSelf.loadingMoreFilters removeObject:key];

        if (error) {
            strongSelf.lastLoadMoreErrorTime = CFAbsoluteTimeGetCurrent();
            if (strongSelf.selectedFilterIndex == filterIndex) {
                [strongSelf updateFooterState];
                [SCToast showMessage:error.localizedDescription ?: @"加载更多推荐失败"];
            }
            return;
        }

        strongSelf.lastLoadMoreErrorTime = 0;
        strongSelf.nextPageByFilter[key] = @(requestingPage + 1);
        strongSelf.hasMoreByFilter[key] = @(moreAvailable);

        if (newSections.count > 0) {
            NSMutableArray<SCHomeMoreSection *> *merged = [NSMutableArray arrayWithArray:strongSelf.extraSectionsByFilter[key] ?: @[]];
            [merged addObjectsFromArray:newSections];
            strongSelf.extraSectionsByFilter[key] = [merged copy];

            if (strongSelf.selectedFilterIndex == filterIndex) {
                NSInteger baseCount = (NSInteger)strongSelf.activeSections.count;
                NSInteger oldTotal = baseCount + (NSInteger)strongSelf.visibleExtraSections.count;
                strongSelf.visibleExtraSections = [merged copy];
                NSInteger newTotal = baseCount + (NSInteger)strongSelf.visibleExtraSections.count;

                if (strongSelf.collectionView.numberOfSections == oldTotal &&
                    newTotal == oldTotal + (NSInteger)newSections.count) {
                    NSIndexSet *added = [NSIndexSet indexSetWithIndexesInRange:NSMakeRange(oldTotal, newSections.count)];
                    [UIView performWithoutAnimation:^{
                        [strongSelf.collectionView performBatchUpdates:^{
                            [strongSelf.collectionView insertSections:added];
                        } completion:nil];
                    }];
                } else {
                    [strongSelf.collectionView reloadData];
                }
            }
        }

        if (strongSelf.selectedFilterIndex == filterIndex) {
            [strongSelf updateFooterState];
        }
    }];
}

/// 同步全局底部加载 Footer 的显示状态与文案
- (void)updateFooterState {
    if (self.selectedFilterIndex == 2 || (self.activeSections.count == 0 && self.visibleExtraSections.count == 0)) {
        [self.footerView configureLoading:NO hasMore:NO visible:NO];
        return;
    }
    NSNumber *key = @(self.selectedFilterIndex);
    BOOL hasMore = self.hasMoreByFilter[key] ? self.hasMoreByFilter[key].boolValue : YES;
    BOOL loading = [self.loadingMoreFilters containsObject:key];
    [self.footerView configureLoading:loading hasMore:hasMore visible:YES];
}

#pragma mark - 顶部交互事件

/// 点击左上角头像：通知外部宿主容器（如主 TabBar / 抽屉容器）打开左侧边栏
- (void)handleAvatarTap {
    if (self.onAvatarTap) self.onAvatarTap();
}

/// 供外部直接切换顶部筛选频道
- (void)selectFilterIndex:(NSInteger)index {
    if (index < 0 || index > 4) return;
    self.selectedFilterIndex = index;
    [self updateChipStylesAnimated:YES];
    if (index == 3 || index == 4) {
        [self fetchRadioChannelDataForFilter:index forceReload:NO];
    }
    [self rebuildSections];
    [self.collectionView setContentOffset:CGPointMake(0, -self.collectionView.contentInset.top) animated:YES];
}

/// 顶部筛选胶囊点击状态机：
/// - 播客(3) / 有声书(4)：切换至对应真实频道，再次点击回退「全部(0)」；
/// - 关注中(2) 再次点击：回退到「音乐(1)」；
/// - 音乐(1) 再次点击：回退到「全部(0)」并收起「关注中」二级胶囊；
/// - 全部(0) 再次点击：无操作。
- (void)handleChipTapped:(UIButton *)sender {
    NSInteger targetIndex = sender.tag;
    if (self.selectedFilterIndex == targetIndex) {
        if (targetIndex == 2) targetIndex = 1;
        else if (targetIndex == 1 || targetIndex == 3 || targetIndex == 4) targetIndex = 0;
        else return;
    }
    [self selectFilterIndex:targetIndex];
}

#pragma mark - UICollectionViewDataSource

/// 总分区数 = 基础固定分区数 + 当前筛选维度下已分页加载的扩展分区数
- (NSInteger)numberOfSectionsInCollectionView:(UICollectionView *)collectionView {
    return (NSInteger)(self.activeSections.count + self.visibleExtraSections.count);
}

/// 返回指定分区的卡片数量（快捷网格上限 6 个，电台上限 6 个，其余按实际数据返回）
- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section {
    NSInteger baseCount = (NSInteger)self.activeSections.count;
    if (section >= baseCount) {
        SCHomeMoreSection *extra = self.visibleExtraSections[section - baseCount];
        return (NSInteger)extra.items.count;
    }
    SCHomeSectionType type = (SCHomeSectionType)[self.activeSections[section] integerValue];
    switch (type) {
        case SCHomeSectionTypeShortcutGrid:
            return (self.selectedFilterIndex == 3 || self.selectedFilterIndex == 4)
                ? (NSInteger)[self shortcutRadiosForCurrentFilter].count
                : (NSInteger)[self shortcutPlaylistsForCurrentFilter].count;
        case SCHomeSectionTypeQuickListenRows:   return (NSInteger)self.feed.listenSongs.count;
        case SCHomeSectionTypeTodayPicks:        return (NSInteger)self.feed.listenSongs.count;
        case SCHomeSectionTypeRadioPicks:        return MIN((NSInteger)self.feed.topArtists.count, 6);
        case SCHomeSectionTypeFavoriteAlbums:    return (NSInteger)self.feed.latestAlbums.count;
        case SCHomeSectionTypeMusicCharts:       return (NSInteger)self.feed.topLists.count;
        case SCHomeSectionTypeFavoriteArtists:   return (NSInteger)self.feed.topArtists.count;
        case SCHomeSectionTypeCuratedPlaylists:  return (NSInteger)self.feed.recommendedPlaylists.count;
        case SCHomeSectionTypeFollowingReleases: return (NSInteger)[self currentReleaseSongs].count;
    }
}

/// 根据分区类型（扩展分页分区 vs 基础固定分区）出队并配置对应的复用 Cell
- (UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath {
    NSInteger baseCount = (NSInteger)self.activeSections.count;
    if (indexPath.section >= baseCount) {
        SCHomeMoreSection *extra = self.visibleExtraSections[indexPath.section - baseCount];
        switch (extra.style) {
            case SCHomeMoreSectionStylePlaylist: {
                SCHomeTagMediaCardCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"TagMediaCell" forIndexPath:indexPath];
                SCPlaylistModel *pl = extra.items[indexPath.item];
                NSString *sub = pl.trackCount > 0
                    ? [NSString stringWithFormat:@"歌单・%ld 首歌曲", (long)pl.trackCount]
                    : [NSString stringWithFormat:@"歌单・播放 %@", [SCURLHelper formatPlayCount:pl.playCount]];
                [cell configureWithTitle:pl.name subtitle:sub tagText:nil imageURL:pl.coverURL];
                return cell;
            }
            case SCHomeMoreSectionStyleAlbum: {
                SCHomeTagMediaCardCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"TagMediaCell" forIndexPath:indexPath];
                SCAlbumModel *al = extra.items[indexPath.item];
                NSString *tag = (al.songCount > 0 && al.songCount <= 5) ? @"EP" : @"专辑";
                [cell configureWithTitle:al.name subtitle:al.artistName tagText:tag imageURL:al.coverURL];
                return cell;
            }
            case SCHomeMoreSectionStyleArtist: {
                SCHomeArtistCircleCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"ArtistCircleCell" forIndexPath:indexPath];
                SCArtistModel *ar = extra.items[indexPath.item];
                [cell configureWithName:ar.name imageURL:ar.avatarURL];
                return cell;
            }
            case SCHomeMoreSectionStyleRadio: {
                SCHomeTagMediaCardCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"TagMediaCell" forIndexPath:indexPath];
                SCRadioModel *radio = extra.items[indexPath.item];
                NSString *tag = radio.category.length > 0
                    ? radio.category
                    : (self.selectedFilterIndex == 4 ? @"有声书" : @"播客");
                NSString *sub = radio.programCount > 0
                    ? [NSString stringWithFormat:@"%@・%ld 期", radio.creatorName, (long)radio.programCount]
                    : radio.creatorName;
                [cell configureWithTitle:radio.name subtitle:sub tagText:tag imageURL:radio.coverURL];
                return cell;
            }
        }
    }
    SCHomeSectionType type = (SCHomeSectionType)[self.activeSections[indexPath.section] integerValue];
    switch (type) {
        case SCHomeSectionTypeShortcutGrid: {
            SCQuickAccessCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"QuickCell" forIndexPath:indexPath];
            if (self.selectedFilterIndex == 3 || self.selectedFilterIndex == 4) {
                SCRadioModel *radio = [self shortcutRadiosForCurrentFilter][indexPath.item];
                [cell configureWithTitle:radio.name imageURL:radio.coverURL];
            } else {
                SCPlaylistModel *pl = [self shortcutPlaylistsForCurrentFilter][indexPath.item];
                [cell configureWithTitle:pl.name imageURL:pl.coverURL];
            }
            return cell;
        }
        case SCHomeSectionTypeQuickListenRows: {
            SCHomeSongRowCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"SongRowCell" forIndexPath:indexPath];
            SCSongModel *song = self.feed.listenSongs[indexPath.item];
            NSString *playingId = [SCMusicPlayerManager sharedManager].currentSong.songId;
            BOOL isCurrentPlaying = (playingId.length > 0 && [playingId isEqualToString:song.songId]);
            [cell configureWithSong:song isCurrentPlaying:isCurrentPlaying];
            __weak typeof(self) weakSelf = self;
            cell.onMoreTap = ^{
                [SCSongActionHelper presentActionsForSong:song fromViewController:weakSelf removablePlaylistId:nil onUpdated:nil];
            };
            return cell;
        }
        case SCHomeSectionTypeTodayPicks: {
            SCHomeTagMediaCardCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"TagMediaCell" forIndexPath:indexPath];
            SCSongModel *song = self.feed.listenSongs[indexPath.item];
            [cell configureWithTitle:song.name subtitle:song.artistName tagText:nil imageURL:song.coverURL];
            return cell;
        }
        case SCHomeSectionTypeRadioPicks: {
            SCHomeRadioCardCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"RadioCell" forIndexPath:indexPath];
            NSArray<SCArtistModel *> *artists = self.feed.topArtists;
            NSInteger count = (NSInteger)artists.count;
            // 取模轮转搭配中/左/右三位相似艺人的圆形头像，构造电台视觉卡面
            SCArtistModel *center = artists[indexPath.item % count];
            SCArtistModel *left = artists[(indexPath.item + 1) % count];
            SCArtistModel *right = artists[(indexPath.item + 2) % count];
            NSString *desc = [NSString stringWithFormat:@"%@、%@、%@ 等相似艺人", center.name, left.name, right.name];
            UIColor *color = self.radioPalette[indexPath.item % self.radioPalette.count];
            [cell configureWithArtistName:center.name
                              description:desc
                           centerImageURL:center.avatarURL
                             leftImageURL:left.avatarURL
                            rightImageURL:right.avatarURL
                                cardColor:color];
            return cell;
        }
        case SCHomeSectionTypeFavoriteAlbums: {
            SCHomeTagMediaCardCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"TagMediaCell" forIndexPath:indexPath];
            SCAlbumModel *al = self.feed.latestAlbums[indexPath.item];
            NSString *tag = (al.songCount > 0 && al.songCount <= 5) ? @"EP" : @"专辑";
            [cell configureWithTitle:al.name subtitle:al.artistName tagText:tag imageURL:al.coverURL];
            return cell;
        }
        case SCHomeSectionTypeMusicCharts: {
            SCHomeTagMediaCardCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"TagMediaCell" forIndexPath:indexPath];
            SCPlaylistModel *pl = self.feed.topLists[indexPath.item];
            NSString *sub = pl.trackCount > 0
                ? [NSString stringWithFormat:@"榜单・%ld 首歌曲", (long)pl.trackCount]
                : [NSString stringWithFormat:@"榜单・播放 %@", [SCURLHelper formatPlayCount:pl.playCount]];
            [cell configureWithTitle:pl.name subtitle:sub tagText:@"榜单" imageURL:pl.coverURL];
            return cell;
        }
        case SCHomeSectionTypeFavoriteArtists: {
            SCHomeArtistCircleCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"ArtistCircleCell" forIndexPath:indexPath];
            SCArtistModel *ar = self.feed.topArtists[indexPath.item];
            [cell configureWithName:ar.name imageURL:ar.avatarURL];
            return cell;
        }
        case SCHomeSectionTypeCuratedPlaylists: {
            SCHomeTagMediaCardCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"TagMediaCell" forIndexPath:indexPath];
            SCPlaylistModel *pl = self.feed.recommendedPlaylists[indexPath.item];
            NSString *sub = pl.trackCount > 0
                ? [NSString stringWithFormat:@"歌单・%ld 首歌曲", (long)pl.trackCount]
                : [NSString stringWithFormat:@"歌单・播放 %@", [SCURLHelper formatPlayCount:pl.playCount]];
            [cell configureWithTitle:pl.name subtitle:sub tagText:nil imageURL:pl.coverURL];
            return cell;
        }
        case SCHomeSectionTypeFollowingReleases: {
            SCHomeReleaseCardCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"ReleaseCardCell" forIndexPath:indexPath];
            NSArray<SCSongModel *> *list = [self currentReleaseSongs];
            SCSongModel *song = list[indexPath.item];
            UIColor *fallback = self.releaseCardPalette[indexPath.item % self.releaseCardPalette.count];
            BOOL isLiked = [[SCLibraryManager sharedManager] isSongLiked:song.songId];
            [cell configureWithSong:song fallbackColor:fallback isLiked:isLiked];

            // Cell 内部按钮回调必须使用 weakSelf 捕获控制器，避免 self -> collectionView -> cell -> block -> self 循环引用
            __weak typeof(self) weakSelf = self;
            cell.onPlayTap = ^{
                [[SCMusicPlayerManager sharedManager] playSongs:list startIndex:indexPath.item];
            };
            cell.onLikeTap = ^{
                [[SCLibraryManager sharedManager] toggleLikeSong:song completion:^(BOOL liked) {
                    [SCToast showMessage:(liked ? @"已添加到「我喜欢的歌曲」" : @"已取消喜欢")];
                    [weakSelf.collectionView reloadData];
                }];
            };
            cell.onMoreTap = ^{
                [SCSongActionHelper presentActionsForSong:song fromViewController:weakSelf removablePlaylistId:nil onUpdated:nil];
            };
            return cell;
        }
    }
}

/// 提供全局底部加载 Footer 或各分区的顶部标题 Header
- (UICollectionReusableView *)collectionView:(UICollectionView *)collectionView
           viewForSupplementaryElementOfKind:(NSString *)kind
                                 atIndexPath:(NSIndexPath *)indexPath {
    if ([kind isEqualToString:SCHomeGlobalFooterKind]) {
        SCHomeLoadMoreFooterView *footer = [collectionView dequeueReusableSupplementaryViewOfKind:kind
                                                                              withReuseIdentifier:@"GlobalFooter"
                                                                                     forIndexPath:indexPath];
        self.footerView = footer;
        [self updateFooterState];
        return footer;
    }
    SCSectionHeaderView *header = [collectionView dequeueReusableSupplementaryViewOfKind:kind withReuseIdentifier:@"Header" forIndexPath:indexPath];
    NSInteger baseCount = (NSInteger)self.activeSections.count;
    if (indexPath.section >= baseCount) {
        SCHomeMoreSection *extra = self.visibleExtraSections[indexPath.section - baseCount];
        [header configureWithTitle:extra.title subtitle:nil actionTitle:nil];
        return header;
    }
    SCHomeSectionType type = (SCHomeSectionType)[self.activeSections[indexPath.section] integerValue];
    BOOL isMusicMode = (self.selectedFilterIndex == 1);
    switch (type) {
        case SCHomeSectionTypeQuickListenRows:
            [header configureWithTitle:@"开始收听" subtitle:@"体验根据你的音乐品味打造的专属歌单" actionTitle:nil];
            break;
        case SCHomeSectionTypeTodayPicks:
            [header configureWithTitle:(isMusicMode ? @"听点不一样的" : @"今日推荐") subtitle:nil actionTitle:nil];
            break;
        case SCHomeSectionTypeRadioPicks:
            [header configureWithTitle:@"推荐电台" subtitle:nil actionTitle:nil];
            break;
        case SCHomeSectionTypeFavoriteAlbums:
            [header configureWithTitle:(isMusicMode ? @"新碟首发" : @"收录你喜爱歌曲的专辑") subtitle:nil actionTitle:nil];
            break;
        case SCHomeSectionTypeMusicCharts:
            [header configureWithTitle:@"热门音乐榜单" subtitle:nil actionTitle:nil];
            break;
        case SCHomeSectionTypeFavoriteArtists:
            [header configureWithTitle:(isMusicMode ? @"你喜欢的艺人" : @"你最爱的艺人") subtitle:nil actionTitle:nil];
            break;
        case SCHomeSectionTypeCuratedPlaylists:
            [header configureWithTitle:(isMusicMode ? @"音乐精选歌单" : @"猜你喜欢") subtitle:nil actionTitle:nil];
            break;
        case SCHomeSectionTypeFollowingReleases: {
            // 有已关注艺人单曲时显示「关注艺人的最新发布」，回退模式时提示「最新发行推荐」
            NSString *title = self.followedArtistSongs.count > 0 ? @"关注艺人的最新发布" : @"最新发行推荐";
            [header configureWithTitle:title subtitle:nil actionTitle:nil];
            break;
        }
        default:
            [header configureWithTitle:@"" subtitle:nil actionTitle:nil];
            break;
    }
    return header;
}

#pragma mark - UIScrollViewDelegate & UICollectionViewDelegate

/// 监听纵向滚动位置：距底部 280pt 以内时触发无限滚动分页加载（含防重入与失败 3 秒冷却保护）
- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    if (self.selectedFilterIndex == 2 || (self.activeSections.count == 0 && self.visibleExtraSections.count == 0)) {
        return;
    }
    NSNumber *key = @(self.selectedFilterIndex);
    BOOL hasMore = self.hasMoreByFilter[key] ? self.hasMoreByFilter[key].boolValue : YES;
    if ([self.loadingMoreFilters containsObject:key] || !hasMore) {
        return;
    }
    // 失败后冷却 3 秒再允许触发，防止弱网下滑动频繁弹报错 Toast
    if (self.lastLoadMoreErrorTime > 0 && (CFAbsoluteTimeGetCurrent() - self.lastLoadMoreErrorTime) < 3.0) {
        return;
    }
    CGFloat visibleHeight = CGRectGetHeight(scrollView.bounds);
    CGFloat contentHeight = scrollView.contentSize.height;
    if (visibleHeight <= 0 || contentHeight <= visibleHeight) {
        return;
    }
    if (scrollView.contentOffset.y + visibleHeight >= contentHeight - 280.0) {
        [self loadMoreSections];
    }
}

/// 处理首页各分区卡片点击：歌单/专辑/艺人推入对应详情页，推荐单曲与发布大卡片直接切歌播放
- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
    NSInteger baseCount = (NSInteger)self.activeSections.count;
    if (indexPath.section >= baseCount) {
        SCHomeMoreSection *extra = self.visibleExtraSections[indexPath.section - baseCount];
        switch (extra.style) {
            case SCHomeMoreSectionStylePlaylist: {
                SCPlaylistModel *pl = extra.items[indexPath.item];
                [self.navigationController pushViewController:[[SCPlaylistDetailViewController alloc] initWithPlaylist:pl] animated:YES];
                break;
            }
            case SCHomeMoreSectionStyleAlbum: {
                SCAlbumModel *al = extra.items[indexPath.item];
                [self.navigationController pushViewController:[[SCAlbumDetailViewController alloc] initWithAlbum:al] animated:YES];
                break;
            }
            case SCHomeMoreSectionStyleArtist: {
                SCArtistModel *ar = extra.items[indexPath.item];
                [self.navigationController pushViewController:[[SCArtistDetailViewController alloc] initWithArtist:ar] animated:YES];
                break;
            }
            case SCHomeMoreSectionStyleRadio: {
                SCRadioModel *radio = extra.items[indexPath.item];
                [self.navigationController pushViewController:[[SCRadioDetailViewController alloc] initWithRadio:radio] animated:YES];
                break;
            }
        }
        return;
    }
    SCHomeSectionType type = (SCHomeSectionType)[self.activeSections[indexPath.section] integerValue];
    switch (type) {
        case SCHomeSectionTypeShortcutGrid: {
            if (self.selectedFilterIndex == 3 || self.selectedFilterIndex == 4) {
                SCRadioModel *radio = [self shortcutRadiosForCurrentFilter][indexPath.item];
                [self.navigationController pushViewController:[[SCRadioDetailViewController alloc] initWithRadio:radio] animated:YES];
            } else {
                SCPlaylistModel *pl = [self shortcutPlaylistsForCurrentFilter][indexPath.item];
                [self.navigationController pushViewController:[[SCPlaylistDetailViewController alloc] initWithPlaylist:pl] animated:YES];
            }
            break;
        }
        case SCHomeSectionTypeQuickListenRows:
        case SCHomeSectionTypeTodayPicks: {
            [[SCMusicPlayerManager sharedManager] playSongs:self.feed.listenSongs startIndex:indexPath.item];
            break;
        }
        case SCHomeSectionTypeRadioPicks: {
            SCArtistModel *ar = self.feed.topArtists[indexPath.item % self.feed.topArtists.count];
            [self.navigationController pushViewController:[[SCArtistDetailViewController alloc] initWithArtist:ar] animated:YES];
            break;
        }
        case SCHomeSectionTypeFavoriteAlbums: {
            SCAlbumModel *al = self.feed.latestAlbums[indexPath.item];
            [self.navigationController pushViewController:[[SCAlbumDetailViewController alloc] initWithAlbum:al] animated:YES];
            break;
        }
        case SCHomeSectionTypeMusicCharts: {
            SCPlaylistModel *pl = self.feed.topLists[indexPath.item];
            [self.navigationController pushViewController:[[SCPlaylistDetailViewController alloc] initWithPlaylist:pl] animated:YES];
            break;
        }
        case SCHomeSectionTypeFavoriteArtists: {
            SCArtistModel *ar = self.feed.topArtists[indexPath.item];
            [self.navigationController pushViewController:[[SCArtistDetailViewController alloc] initWithArtist:ar] animated:YES];
            break;
        }
        case SCHomeSectionTypeCuratedPlaylists: {
            SCPlaylistModel *pl = self.feed.recommendedPlaylists[indexPath.item];
            [self.navigationController pushViewController:[[SCPlaylistDetailViewController alloc] initWithPlaylist:pl] animated:YES];
            break;
        }
        case SCHomeSectionTypeFollowingReleases: {
            NSArray<SCSongModel *> *list = [self currentReleaseSongs];
            [[SCMusicPlayerManager sharedManager] playSongs:list startIndex:indexPath.item];
            break;
        }
    }
}

@end
