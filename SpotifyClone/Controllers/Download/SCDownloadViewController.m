//
//  SCDownloadViewController.m
//  SpotifyClone
//
//  架构层级：MVC - Controller 层（下载管理与离线播放控制器）。
//  核心职责：
//  1. 异步从 SCDownloadManager（底层由 WCDB 持久化并按 userId 隔离）加载当前用户的下载任务与已完成离线曲目。
//  2. 监听 SCDownloadDidUpdateNotification、SCLibraryDidChangeNotification 与 SCPlayerTrackDidChangeNotification 广播，实时同步下载状态、收藏爱心与在播高亮。
//  3. 响应单元格点击状态机：已完成 -> 与普通歌曲列表一致展示封面、艺人及爱心收藏按钮，点击按已完成列表连续播放；下载中 -> 暂停；暂停/失败 -> 继续或重试。
//  4. 支持左滑删除离线记录及对应沙盒音频文件，释放本地存储空间。
//

#import "SCDownloadViewController.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCURLHelper.h"
#import "../../Utils/SCToast.h"
#import "../../Managers/SCDownloadManager.h"
#import "../../Managers/SCMusicPlayerManager.h"
#import "../../Managers/SCLibraryManager.h"
#import <Masonry/Masonry.h>
#import <SDWebImage/SDWebImage.h>

static NSString * const kSCDownloadSongCellID = @"SCDownloadSongCell";

#pragma mark - SCDownloadSongCell

/// 下载内容页专用歌曲行：视觉与普通歌曲列表保持一致（48pt 封面、歌名、艺人、右侧爱心收藏按钮）。
@interface SCDownloadSongCell : UITableViewCell
/// 左侧 48pt 正方形歌曲封面。
@property (nonatomic, strong) UIImageView *coverView;
/// 歌名标签（当前在播时带「♫」前缀并高亮品牌绿）。
@property (nonatomic, strong) UILabel *titleLabel;
/// 副标题标签（已完成仅显示艺人；未完成保留简洁下载状态）。
@property (nonatomic, strong) UILabel *subtitleLabel;
/// 右侧喜欢/取消喜欢爱心按钮。
@property (nonatomic, strong) UIButton *likeButton;
/// 点击爱心按钮时触发的回调（copy 修饰保证堆区持有）。
@property (nonatomic, copy, nullable) dispatch_block_t onLikeTap;

- (void)configureWithDownload:(SCDownloadModel *)model
             isCurrentPlaying:(BOOL)isCurrentPlaying
                      isLiked:(BOOL)isLiked;
@end

@implementation SCDownloadSongCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.contentView.backgroundColor = [UIColor clearColor];
        UIView *selBg = [[UIView alloc] init];
        selBg.backgroundColor = [SCTheme cardColor];
        self.selectedBackgroundView = selBg;

        _coverView = [[UIImageView alloc] init];
        _coverView.contentMode = UIViewContentModeScaleAspectFill;
        _coverView.layer.cornerRadius = SCCornerRadiusSmall;
        _coverView.clipsToBounds = YES;
        _coverView.backgroundColor = [SCTheme cardColor];
        _coverView.tintColor = [SCTheme textMutedColor];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.font = [SCTheme bodyBoldFont];
        _titleLabel.textColor = [SCTheme textPrimaryColor];

        _subtitleLabel = [[UILabel alloc] init];
        _subtitleLabel.font = [SCTheme subheadlineFont];
        _subtitleLabel.textColor = [SCTheme textSecondaryColor];

        _likeButton = [UIButton buttonWithType:UIButtonTypeSystem];
        [_likeButton addTarget:self action:@selector(handleLikeTapped) forControlEvents:UIControlEventTouchUpInside];

        [self.contentView addSubview:_coverView];
        [self.contentView addSubview:_titleLabel];
        [self.contentView addSubview:_subtitleLabel];
        [self.contentView addSubview:_likeButton];

        // 【Masonry 纪律】：全部约束仅在此创建一次，复用阶段不再重复添加。
        [_coverView mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(self.contentView).offset(SCMarginHorizontal);
            make.centerY.equalTo(self.contentView);
            make.size.mas_equalTo(CGSizeMake(48.0, 48.0));
        }];
        [_likeButton mas_makeConstraints:^(MASConstraintMaker *make) {
            make.right.equalTo(self.contentView).offset(-8.0);
            make.centerY.equalTo(self.contentView);
            make.size.mas_equalTo(CGSizeMake(44.0, 44.0));
        }];
        [_titleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(_coverView.mas_right).offset(12.0);
            make.right.equalTo(_likeButton.mas_left).offset(-6.0);
            make.bottom.equalTo(self.contentView.mas_centerY).offset(-1.0);
        }];
        [_subtitleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.right.equalTo(_titleLabel);
            make.top.equalTo(self.contentView.mas_centerY).offset(2.0);
        }];
    }
    return self;
}

- (void)configureWithDownload:(SCDownloadModel *)model
             isCurrentPlaying:(BOOL)isCurrentPlaying
                      isLiked:(BOOL)isLiked {
    NSString *songName = model.songName ?: @"";
    self.titleLabel.text = isCurrentPlaying ? [NSString stringWithFormat:@"♫ %@", songName] : songName;
    self.titleLabel.textColor = isCurrentPlaying ? [SCTheme brandGreenColor] : [SCTheme textPrimaryColor];

    NSString *artist = model.artistName ?: @"";
    UIColor *subtitleColor = [SCTheme textSecondaryColor];
    NSString *statusSuffix = nil;
    if (model.status == SCDownloadStatusDownloading) {
        statusSuffix = [NSString stringWithFormat:@"下载中 %.0f%%", model.progress * 100.0];
        subtitleColor = [SCTheme brandGreenColor];
    } else if (model.status == SCDownloadStatusPaused) {
        statusSuffix = [NSString stringWithFormat:@"已暂停 %.0f%%", model.progress * 100.0];
    } else if (model.status == SCDownloadStatusPending) {
        statusSuffix = @"等待下载";
    } else if (model.status == SCDownloadStatusFailed) {
        statusSuffix = @"下载失败（点击重试）";
        subtitleColor = [SCTheme errorColor];
    }

    if (statusSuffix.length > 0) {
        self.subtitleLabel.text = (artist.length > 0)
            ? [NSString stringWithFormat:@"%@ · %@", artist, statusSuffix]
            : statusSuffix;
    } else {
        // 已完成下载：与普通歌曲一样仅显示艺人，不附带离线说明文案。
        self.subtitleLabel.text = artist;
    }
    self.subtitleLabel.textColor = subtitleColor;

    NSURL *coverURL = [SCURLHelper imageURLWithString:model.coverURL size:160];
    [self.coverView sd_setImageWithURL:coverURL placeholderImage:[UIImage systemImageNamed:@"music.note"]];

    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:18.0 weight:UIImageSymbolWeightMedium];
    NSString *heartName = isLiked ? @"heart.fill" : @"heart";
    [self.likeButton setImage:[UIImage systemImageNamed:heartName withConfiguration:cfg] forState:UIControlStateNormal];
    self.likeButton.tintColor = isLiked ? [SCTheme brandGreenColor] : [SCTheme textSecondaryColor];
}

- (void)handleLikeTapped {
    if (self.onLikeTap) self.onLikeTap();
}

@end

#pragma mark - SCDownloadViewController

@interface SCDownloadViewController () <UITableViewDataSource, UITableViewDelegate>
/// 离线下载记录列表。
@property (nonatomic, strong) UITableView *tableView;
/// 无下载记录时居中显示的引导空态提示标签。
@property (nonatomic, strong) UILabel *emptyLabel;
/// 当前用户的下载记录数据源，使用 copy 修饰防止外部传入可变数组导致状态意外篡改。
@property (nonatomic, copy) NSArray<SCDownloadModel *> *items;
@end

@implementation SCDownloadViewController

#pragma mark - Lifecycle

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme backgroundColor];
    self.items = @[];
    [self setupUI];
    [self loadDownloads];
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    // 监听下载进度、状态变化及删除通知，驱动列表数据自动同步刷新。
    [nc addObserver:self selector:@selector(loadDownloads) name:SCDownloadDidUpdateNotification object:nil];
    // 监听收藏与切歌通知，保持爱心图标与在播高亮状态同步。
    [nc addObserver:self selector:@selector(handleStateDidChange) name:SCLibraryDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(handleStateDidChange) name:SCPlayerTrackDidChangeNotification object:nil];
}

/// 控制器释放前注销通知监听，防止野指针崩溃。
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }

#pragma mark - UI Setup

/// 构建顶部返回导航、下载列表（底部预留 MiniPlayer 高度内边距）与空态提示，Masonry 约束仅创建一次。
- (void)setupUI {
    UIButton *backBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [backBtn setImage:[UIImage systemImageNamed:@"chevron.left"] forState:UIControlStateNormal];
    backBtn.tintColor = [SCTheme textPrimaryColor];
    [backBtn addTarget:self action:@selector(handleBack) forControlEvents:UIControlEventTouchUpInside];

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.text = @"下载内容";
    titleLabel.font = [SCTheme pageTitleFont];
    titleLabel.textColor = [SCTheme textPrimaryColor];

    _tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _tableView.backgroundColor = [UIColor clearColor];
    _tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    _tableView.rowHeight = 64.0;
    _tableView.dataSource = self;
    _tableView.delegate = self;
    [_tableView registerClass:[SCDownloadSongCell class] forCellReuseIdentifier:kSCDownloadSongCellID];
    // 底部额外留出 SCMiniPlayerHeight + 24pt 内边距，避免列表最末行被全局迷你播放条遮挡。
    _tableView.contentInset = UIEdgeInsetsMake(0, 0, SCMiniPlayerHeight + 24.0, 0);

    _emptyLabel = [[UILabel alloc] init];
    _emptyLabel.text = @"暂无离线下载歌曲\n在歌曲更多菜单或播放器中点击下载即可离线畅听";
    _emptyLabel.font = [SCTheme subheadlineFont];
    _emptyLabel.textColor = [SCTheme textSecondaryColor];
    _emptyLabel.textAlignment = NSTextAlignmentCenter;
    _emptyLabel.numberOfLines = 2;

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
        make.left.equalTo(self.view).offset(32.0);
        make.right.equalTo(self.view).offset(-32.0);
    }];
}

#pragma mark - Data & Actions

/// 异步从 WCDB 查询当前用户的全部下载记录并在主线程更新 UI；使用 __weak 打破异步回调循环引用。
- (void)loadDownloads {
    __weak typeof(self) weakSelf = self;
    [[SCDownloadManager sharedManager] fetchCurrentUserDownloadsWithCompletion:^(NSArray<SCDownloadModel *> *items) {
        weakSelf.items = items;
        weakSelf.emptyLabel.hidden = (items.count > 0);
        [weakSelf.tableView reloadData];
    }];
}

/// 喜欢状态或当前播放曲目变更时仅刷新可见状态，无需重复查库。
- (void)handleStateDidChange {
    [self.tableView reloadData];
}

/// 将下载记录转换为播放器与收藏系统通用的 SCSongModel。
- (SCSongModel *)songModelFromDownload:(SCDownloadModel *)m {
    SCSongModel *song = [[SCSongModel alloc] init];
    song.songId = m.songId;
    song.name = m.songName;
    song.artistName = m.artistName;
    song.coverURL = m.coverURL;
    return song;
}

/// 返回上一级页面。
- (void)handleBack { [self.navigationController popViewControllerAnimated:YES]; }

#pragma mark - UITableViewDataSource & Delegate

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return (NSInteger)self.items.count; }

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    SCDownloadSongCell *cell = [tableView dequeueReusableCellWithIdentifier:kSCDownloadSongCellID forIndexPath:indexPath];
    SCDownloadModel *m = self.items[indexPath.row];
    NSString *currentSongId = [SCMusicPlayerManager sharedManager].currentSong.songId;
    BOOL isCurrentPlaying = (currentSongId.length > 0 && [currentSongId isEqualToString:m.songId]);
    BOOL isLiked = [[SCLibraryManager sharedManager] isSongLiked:m.songId];
    [cell configureWithDownload:m isCurrentPlaying:isCurrentPlaying isLiked:isLiked];

    SCSongModel *song = [self songModelFromDownload:m];
    cell.onLikeTap = ^{
        [[SCLibraryManager sharedManager] toggleLikeSong:song completion:^(BOOL liked) {
            [SCToast showMessage:liked ? @"已加入「我喜欢的歌曲」" : @"已取消喜欢"];
        }];
    };
    return cell;
}

/// 点击单元格按下载状态分流：已完成则按已完成队列连续离线播放；下载中则暂停；其余状态则恢复或重试下载。
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    SCDownloadModel *m = self.items[indexPath.row];
    if (m.status == SCDownloadStatusCompleted) {
        NSMutableArray<SCSongModel *> *completedSongs = [NSMutableArray array];
        NSInteger targetIndex = 0;
        for (SCDownloadModel *item in self.items) {
            if (item.status == SCDownloadStatusCompleted) {
                if ([item.songId isEqualToString:m.songId]) {
                    targetIndex = (NSInteger)completedSongs.count;
                }
                [completedSongs addObject:[self songModelFromDownload:item]];
            }
        }
        [[SCMusicPlayerManager sharedManager] playSongs:completedSongs startIndex:targetIndex];
    } else if (m.status == SCDownloadStatusDownloading) {
        [[SCDownloadManager sharedManager] pauseDownloadForSongId:m.songId];
    } else {
        [[SCDownloadManager sharedManager] resumeDownloadForSongId:m.songId];
    }
}

/// 左滑删除离线记录与本地缓存文件（删除成功后 SCDownloadManager 会广播 SCDownloadDidUpdateNotification 刷新列表）。
- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle == UITableViewCellEditingStyleDelete) {
        SCDownloadModel *m = self.items[indexPath.row];
        [[SCDownloadManager sharedManager] deleteDownloadForSongId:m.songId completion:^{
            [SCToast showMessage:@"已删除离线记录"];
        }];
    }
}

@end
