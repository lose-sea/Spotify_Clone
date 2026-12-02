//
//  SCDownloadViewController.m
//  SpotifyClone
//

#import "SCDownloadViewController.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCToast.h"
#import "../../Managers/SCDownloadManager.h"
#import "../../Managers/SCMusicPlayerManager.h"
#import <Masonry/Masonry.h>

@interface SCDownloadViewController () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UILabel *emptyLabel;
@property (nonatomic, copy) NSArray<SCDownloadModel *> *items;
@end

@implementation SCDownloadViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme backgroundColor];
    self.items = @[];
    [self setupUI];
    [self loadDownloads];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(loadDownloads) name:SCDownloadDidUpdateNotification object:nil];
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }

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

- (void)loadDownloads {
    __weak typeof(self) weakSelf = self;
    [[SCDownloadManager sharedManager] fetchCurrentUserDownloadsWithCompletion:^(NSArray<SCDownloadModel *> *items) {
        weakSelf.items = items;
        weakSelf.emptyLabel.hidden = (items.count > 0);
        [weakSelf.tableView reloadData];
    }];
}

- (void)handleBack { [self.navigationController popViewControllerAnimated:YES]; }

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

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    SCDownloadModel *m = self.items[indexPath.row];
    if (m.status == SCDownloadStatusCompleted) {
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

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle == UITableViewCellEditingStyleDelete) {
        SCDownloadModel *m = self.items[indexPath.row];
        [[SCDownloadManager sharedManager] deleteDownloadForSongId:m.songId completion:^{
            [SCToast showMessage:@"已删除离线记录"];
        }];
    }
}

@end
