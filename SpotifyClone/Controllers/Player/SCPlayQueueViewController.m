//
//  SCPlayQueueViewController.m
//  SpotifyClone
//
//  架构层级：MVC - Controller 层（播放队列视图控制器）。
//  核心职责：
//  1. 直接以 SCPlayerQueueManager 的队列数组为数据源展示当前待播曲目，高亮正在播放的歌曲与离线标志。
//  2. 监听 SCPlayerTrackDidChangeNotification 切歌广播，保证列表高亮实时跟随播放进度切换。
//  3. 支持点击队列行立即切歌（selectQueueIndex:），以及系统原生左滑手势删除队列中的指定歌曲（removeSongAtIndex:）。
//

#import "SCPlayQueueViewController.h"
#import "../../Utils/SCTheme.h"
#import "../../Managers/SCMusicPlayerManager.h"
#import "../../Managers/SCDownloadManager.h"
#import "../../Views/Common/SCSongTableViewCell.h"
#import <Masonry/Masonry.h>

@interface SCPlayQueueViewController () <UITableViewDataSource, UITableViewDelegate>
/// 播放队列展示列表，复用公共歌曲单元格 SCSongTableViewCell。
@property (nonatomic, strong) UITableView *tableView;
@end

@implementation SCPlayQueueViewController

#pragma mark - Lifecycle

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme surfaceColor];

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.text = @"播放队列";
    titleLabel.font = [SCTheme sectionTitleFont];
    titleLabel.textColor = [SCTheme textPrimaryColor];

    UIButton *closeBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [closeBtn setTitle:@"关闭" forState:UIControlStateNormal];
    [closeBtn setTitleColor:[SCTheme textSecondaryColor] forState:UIControlStateNormal];
    [closeBtn addTarget:self action:@selector(handleClose) forControlEvents:UIControlEventTouchUpInside];

    _tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _tableView.backgroundColor = [UIColor clearColor];
    _tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    _tableView.rowHeight = 64.0;
    _tableView.dataSource = self;
    _tableView.delegate = self;
    [_tableView registerClass:[SCSongTableViewCell class] forCellReuseIdentifier:@"SongCell"];

    [self.view addSubview:titleLabel];
    [self.view addSubview:closeBtn];
    [self.view addSubview:_tableView];

    // Masonry 约束仅在初始化时建立一次，顶部使用 safeAreaLayoutGuide 兼容全屏或 Sheet 形态展示。
    [titleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.view.mas_safeAreaLayoutGuideTop).offset(16.0);
        make.left.equalTo(self.view).offset(SCMarginHorizontal);
    }];
    [closeBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.centerY.equalTo(titleLabel);
        make.right.equalTo(self.view).offset(-SCMarginHorizontal);
    }];
    [_tableView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(titleLabel.mas_bottom).offset(12.0);
        make.left.right.bottom.equalTo(self.view);
    }];

    // 监听切歌通知，后台自动切下一曲时队列高亮行同步刷新。
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reload) name:SCPlayerTrackDidChangeNotification object:nil];
}

/// 控制器销毁前注销通知监听，防止野指针崩溃。
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }

#pragma mark - Actions

/// 刷新播放队列列表（主线程执行）。
- (void)reload { [self.tableView reloadData]; }
/// 关闭模态队列弹窗。
- (void)handleClose { [self dismissViewControllerAnimated:YES completion:nil]; }

#pragma mark - UITableViewDataSource & Delegate

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)[SCMusicPlayerManager sharedManager].queueManager.queue.count;
}

/// 绑定单首队列歌曲，标示是否为当前正在播放曲目（绿色标题）以及是否已有本地离线音频缓存。
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    SCSongTableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"SongCell" forIndexPath:indexPath];
    SCPlayerQueueManager *qm = [SCMusicPlayerManager sharedManager].queueManager;
    SCSongModel *song = qm.queue[indexPath.row];
    BOOL isOffline = ([[SCDownloadManager sharedManager] localAudioURLForSongId:song.songId] != nil);
    // index 传 0 表示不显示左侧数字序号。
    [cell configureWithSong:song index:0 isCurrentPlaying:(indexPath.row == qm.currentIndex) isOffline:isOffline];
    return cell;
}

/// 点击队列中的歌曲立即切换到该索引播放并刷新当前高亮状态。
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [[SCMusicPlayerManager sharedManager] selectQueueIndex:indexPath.row];
    [self.tableView reloadData];
}

/// 支持系统原生左滑删除队列条目（由 SCPlayerQueueManager 内部安全处理 currentIndex 偏移）。
- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle == UITableViewCellEditingStyleDelete) {
        [[SCMusicPlayerManager sharedManager].queueManager removeSongAtIndex:indexPath.row];
        [tableView reloadData];
    }
}

@end
