//
//  SCPlayQueueViewController.m
//  SpotifyClone
//

#import "SCPlayQueueViewController.h"
#import "../../Utils/SCTheme.h"
#import "../../Managers/SCMusicPlayerManager.h"
#import "../../Managers/SCDownloadManager.h"
#import "../../Views/Common/SCSongTableViewCell.h"
#import <Masonry/Masonry.h>

@interface SCPlayQueueViewController () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UITableView *tableView;
@end

@implementation SCPlayQueueViewController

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

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reload) name:SCPlayerTrackDidChangeNotification object:nil];
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }
- (void)reload { [self.tableView reloadData]; }
- (void)handleClose { [self dismissViewControllerAnimated:YES completion:nil]; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)[SCMusicPlayerManager sharedManager].queueManager.queue.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    SCSongTableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"SongCell" forIndexPath:indexPath];
    SCPlayerQueueManager *qm = [SCMusicPlayerManager sharedManager].queueManager;
    SCSongModel *song = qm.queue[indexPath.row];
    BOOL isOffline = ([[SCDownloadManager sharedManager] localAudioURLForSongId:song.songId] != nil);
    [cell configureWithSong:song index:0 isCurrentPlaying:(indexPath.row == qm.currentIndex) isOffline:isOffline];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [[SCMusicPlayerManager sharedManager] selectQueueIndex:indexPath.row];
    [self.tableView reloadData];
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle == UITableViewCellEditingStyleDelete) {
        [[SCMusicPlayerManager sharedManager].queueManager removeSongAtIndex:indexPath.row];
        [tableView reloadData];
    }
}

@end
