//
//  SCDownloadViewController.m
//  SpotifyClone
//
//  架构层级：MVC - Controller 层（下载管理与离线播放控制器）。
//  核心职责：
//  1. 异步从 SCDownloadManager（底层由 WCDB 持久化并按 userId 隔离）加载当前用户的下载任务与已完成离线曲目。
//  2. 监听 SCDownloadDidUpdateNotification 广播，实时刷新进度百分比、状态色值及文件大小。
//  3. 响应单元格点击状态机：已完成 -> 构造 SCSongModel 直接走本地沙盒文件秒播；下载中 -> 暂停；暂停/失败 -> 继续或重试。
//  4. 支持左滑删除离线记录及对应沙盒音频文件，释放本地存储空间。
//

#import "SCDownloadViewController.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCToast.h"
#import "../../Managers/SCDownloadManager.h"
#import "../../Managers/SCMusicPlayerManager.h"
#import <Masonry/Masonry.h>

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
    // 监听下载进度、状态变化及删除通知，驱动列表数据自动同步刷新。
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(loadDownloads) name:SCDownloadDidUpdateNotification object:nil];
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
    _tableView.rowHeight = 72.0;
    _tableView.dataSource = self;
    _tableView.delegate = self;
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

/// 返回上一级页面。
- (void)handleBack { [self.navigationController popViewControllerAnimated:YES]; }

#pragma mark - UITableViewDataSource & Delegate

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return (NSInteger)self.items.count; }

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"DLCell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"DLCell"];
        cell.backgroundColor = [UIColor clearColor];
        cell.textLabel.textColor = [SCTheme textPrimaryColor];
        cell.textLabel.font = [SCTheme bodyBoldFont];
        cell.detailTextLabel.font = [SCTheme captionFont];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    }
    SCDownloadModel *m = self.items[indexPath.row];
    cell.textLabel.text = m.songName;

    // 根据 SCDownloadStatus 四种状态（下载中/已暂停/已完成/失败）映射差异化的文案与主题状态色。
    NSString *statusText = @"等待中";
    UIColor *statusColor = [SCTheme textSecondaryColor];
    if (m.status == SCDownloadStatusDownloading) {
        statusText = [NSString stringWithFormat:@"下载中 %.0f%%（点击暂停）", m.progress * 100.0];
        statusColor = [SCTheme brandGreenColor];
    } else if (m.status == SCDownloadStatusPaused) {
        statusText = [NSString stringWithFormat:@"已暂停 %.0f%%（点击继续）", m.progress * 100.0];
    } else if (m.status == SCDownloadStatusCompleted) {
        double mb = m.fileSize / (1024.0 * 1024.0);
        statusText = [NSString stringWithFormat:@"↓ 已下载 %.1f MB · 点击离线播放", mb];
        statusColor = [SCTheme brandGreenColor];
    } else if (m.status == SCDownloadStatusFailed) {
        statusText = @"下载失败（点击重试）";
        statusColor = [SCTheme errorColor];
    }
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ · %@", m.artistName, statusText];
    cell.detailTextLabel.textColor = statusColor;
    return cell;
}

/// 点击单元格按下载状态分流：已完成则触发本地离线播放；下载中则暂停；其余状态则恢复或重试下载。
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    SCDownloadModel *m = self.items[indexPath.row];
    if (m.status == SCDownloadStatusCompleted) {
        // 将离线记录还原为 SCSongModel 交由播放器播放；SCMusicPlayerManager 会优先命中本地沙盒音频 URL，无需联网。
        SCSongModel *song = [[SCSongModel alloc] init];
        song.songId = m.songId;
        song.name = m.songName;
        song.artistName = m.artistName;
        song.coverURL = m.coverURL;
        [[SCMusicPlayerManager sharedManager] playSong:song];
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
