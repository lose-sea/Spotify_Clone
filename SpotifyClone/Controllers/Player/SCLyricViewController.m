//
//  SCLyricViewController.m
//  SpotifyClone
//

#import "SCLyricViewController.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCURLHelper.h"
#import "../../Managers/SCMusicPlayerManager.h"
#import <Masonry/Masonry.h>

@interface SCLyricViewController () <UITableViewDataSource, UITableViewDelegate>

@property (nonatomic, strong) UILabel *songTitleLabel;
@property (nonatomic, strong) UILabel *artistLabel;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UILabel *emptyLabel;
@property (nonatomic, strong) UISlider *slider;
@property (nonatomic, strong) UILabel *elapsedLabel;
@property (nonatomic, strong) UILabel *totalLabel;
@property (nonatomic, strong) UIButton *playButton;

@property (nonatomic, assign) NSInteger activeLineIndex;
@property (nonatomic, assign) BOOL isUserDraggingLyrics;
@property (nonatomic, assign) BOOL isSliderDragging;

@end

@implementation SCLyricViewController

- (UIStatusBarStyle)preferredStatusBarStyle {
    return UIStatusBarStyleLightContent;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme colorWithHex:0x4B2B23 alpha:1.0];
    self.activeLineIndex = NSNotFound;
    [self setupUI];
    [self bindNotifications];
    [self syncAll];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)setupUI {
    UIButton *closeBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [closeBtn setImage:[UIImage systemImageNamed:@"chevron.down"] forState:UIControlStateNormal];
    closeBtn.tintColor = [SCTheme textPrimaryColor];
    [closeBtn addTarget:self action:@selector(handleClose) forControlEvents:UIControlEventTouchUpInside];

    _songTitleLabel = [[UILabel alloc] init];
    _songTitleLabel.font = [SCTheme bodyBoldFont];
    _songTitleLabel.textColor = [SCTheme textPrimaryColor];
    _songTitleLabel.textAlignment = NSTextAlignmentCenter;

    _artistLabel = [[UILabel alloc] init];
    _artistLabel.font = [SCTheme captionFont];
    _artistLabel.textColor = [[SCTheme textPrimaryColor] colorWithAlphaComponent:0.75];
    _artistLabel.textAlignment = NSTextAlignmentCenter;

    _tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _tableView.backgroundColor = [UIColor clearColor];
    _tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    _tableView.showsVerticalScrollIndicator = NO;
    _tableView.dataSource = self;
    _tableView.delegate = self;
    _tableView.estimatedRowHeight = 56.0;
    _tableView.rowHeight = UITableViewAutomaticDimension;
    _tableView.contentInset = UIEdgeInsetsMake(48.0, 0, 120.0, 0);
    [_tableView registerClass:[UITableViewCell class] forCellReuseIdentifier:@"LyricCell"];

    _emptyLabel = [[UILabel alloc] init];
    _emptyLabel.text = @"纯音乐或暂无滚动歌词";
    _emptyLabel.font = [SCTheme sectionTitleFont];
    _emptyLabel.textColor = [[SCTheme textPrimaryColor] colorWithAlphaComponent:0.7];
    _emptyLabel.textAlignment = NSTextAlignmentCenter;
    _emptyLabel.hidden = YES;

    _slider = [[UISlider alloc] init];
    _slider.minimumTrackTintColor = [SCTheme textPrimaryColor];
    _slider.maximumTrackTintColor = [[SCTheme textPrimaryColor] colorWithAlphaComponent:0.25];
    _slider.thumbTintColor = [SCTheme textPrimaryColor];
    [_slider addTarget:self action:@selector(handleSliderDown) forControlEvents:UIControlEventTouchDown];
    [_slider addTarget:self action:@selector(handleSliderUp) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];

    _elapsedLabel = [[UILabel alloc] init];
    _elapsedLabel.font = [SCTheme captionFont];
    _elapsedLabel.textColor = [[SCTheme textPrimaryColor] colorWithAlphaComponent:0.75];

    _totalLabel = [[UILabel alloc] init];
    _totalLabel.font = [SCTheme captionFont];
    _totalLabel.textColor = [[SCTheme textPrimaryColor] colorWithAlphaComponent:0.75];
    _totalLabel.textAlignment = NSTextAlignmentRight;

    _playButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _playButton.backgroundColor = [SCTheme textPrimaryColor];
    _playButton.tintColor = [SCTheme pureBlackColor];
    _playButton.layer.cornerRadius = 30.0;
    [_playButton addTarget:self action:@selector(handlePlayPause) forControlEvents:UIControlEventTouchUpInside];

    [self.view addSubview:closeBtn];
    [self.view addSubview:_songTitleLabel];
    [self.view addSubview:_artistLabel];
    [self.view addSubview:_tableView];
    [self.view addSubview:_emptyLabel];
    [self.view addSubview:_slider];
    [self.view addSubview:_elapsedLabel];
    [self.view addSubview:_totalLabel];
    [self.view addSubview:_playButton];

    [closeBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.view.mas_safeAreaLayoutGuideTop).offset(8.0);
        make.left.equalTo(self.view.mas_safeAreaLayoutGuideLeft).offset(12.0);
        make.size.mas_equalTo(CGSizeMake(40.0, 40.0));
    }];
    [_songTitleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(closeBtn).offset(2.0);
        make.left.equalTo(closeBtn.mas_right).offset(8.0);
        make.right.equalTo(self.view.mas_safeAreaLayoutGuideRight).offset(-56.0);
    }];
    [_artistLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_songTitleLabel.mas_bottom).offset(2.0);
        make.left.right.equalTo(_songTitleLabel);
    }];
    [_playButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.centerX.equalTo(self.view);
        make.bottom.equalTo(self.view.mas_safeAreaLayoutGuideBottom).offset(-18.0);
        make.size.mas_equalTo(CGSizeMake(60.0, 60.0));
    }];
    [_elapsedLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(self.view).offset(22.0);
        make.bottom.equalTo(_playButton.mas_top).offset(-14.0);
    }];
    [_totalLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(self.view).offset(-22.0);
        make.centerY.equalTo(_elapsedLabel);
    }];
    [_slider mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(self.view).offset(22.0);
        make.right.equalTo(self.view).offset(-22.0);
        make.bottom.equalTo(_elapsedLabel.mas_top).offset(-6.0);
    }];
    [_tableView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(closeBtn.mas_bottom).offset(12.0);
        make.left.right.equalTo(self.view);
        make.bottom.equalTo(_slider.mas_top).offset(-12.0);
    }];
    [_emptyLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.center.equalTo(_tableView);
    }];
}

- (void)bindNotifications {
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(syncAll) name:SCPlayerTrackDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(syncAll) name:SCPlayerStateDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(syncAll) name:SCPlayerLyricDidUpdateNotification object:nil];
    [nc addObserver:self selector:@selector(handleProgress:) name:SCPlayerProgressDidChangeNotification object:nil];
}

- (void)syncAll {
    SCMusicPlayerManager *pm = [SCMusicPlayerManager sharedManager];
    self.songTitleLabel.text = pm.currentSong.name ?: @"暂无歌曲";
    self.artistLabel.text = pm.currentSong.artistName ?: @"";

    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:24.0 weight:UIImageSymbolWeightBold];
    [self.playButton setImage:[UIImage systemImageNamed:(pm.isPlaying ? @"pause.fill" : @"play.fill") withConfiguration:cfg] forState:UIControlStateNormal];

    self.emptyLabel.hidden = (pm.currentLyric.lines.count > 0);
    [self.tableView reloadData];
    [self updateActiveLineForTime:pm.currentTime];
}

- (void)handleProgress:(NSNotification *)note {
    double current = [note.userInfo[@"currentTime"] doubleValue];
    double duration = [note.userInfo[@"duration"] doubleValue];
    if (!self.isSliderDragging && duration > 0) {
        self.slider.maximumValue = (float)duration;
        self.slider.value = (float)current;
    }
    self.elapsedLabel.text = [SCURLHelper formatSeconds:current];
    self.totalLabel.text = [SCURLHelper formatSeconds:duration];
    [self updateActiveLineForTime:current];
}

- (void)updateActiveLineForTime:(NSTimeInterval)time {
    SCLyricModel *lyric = [SCMusicPlayerManager sharedManager].currentLyric;
    if (lyric.lines.count == 0) return;
    NSInteger idx = [lyric lineIndexForTime:time];
    if (idx == self.activeLineIndex) return;

    self.activeLineIndex = idx;
    [self.tableView reloadData];
    if (!self.isUserDraggingLyrics && idx != NSNotFound && idx < (NSInteger)lyric.lines.count) {
        NSIndexPath *ip = [NSIndexPath indexPathForRow:idx inSection:0];
        [self.tableView scrollToRowAtIndexPath:ip atScrollPosition:UITableViewScrollPositionMiddle animated:YES];
    }
}

#pragma mark - Actions

- (void)handleClose { [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)handlePlayPause { [[SCMusicPlayerManager sharedManager] togglePlayPause]; }
- (void)handleSliderDown { self.isSliderDragging = YES; }
- (void)handleSliderUp {
    self.isSliderDragging = NO;
    [[SCMusicPlayerManager sharedManager] seekToTime:self.slider.value];
}

#pragma mark - UIScrollViewDelegate (用户手动翻看歌词时暂缓自动回弹)

- (void)scrollViewWillBeginDragging:(UIScrollView *)scrollView {
    self.isUserDraggingLyrics = YES;
}

- (void)scrollViewDidEndDragging:(UIScrollView *)scrollView willDecelerate:(BOOL)decelerate {
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        weakSelf.isUserDraggingLyrics = NO;
    });
}

#pragma mark - UITableView

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)[SCMusicPlayerManager sharedManager].currentLyric.lines.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"LyricCell" forIndexPath:indexPath];
    cell.backgroundColor = [UIColor clearColor];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;

    SCLyricLine *line = [SCMusicPlayerManager sharedManager].currentLyric.lines[indexPath.row];
    BOOL isActive = (indexPath.row == self.activeLineIndex);
    BOOL isPassed = (self.activeLineIndex != NSNotFound && indexPath.row < self.activeLineIndex);

    cell.textLabel.numberOfLines = 0;
    cell.textLabel.font = [SCTheme lyricActiveFont];
    cell.textLabel.text = line.translatedText.length > 0 ? [NSString stringWithFormat:@"%@\n%@", line.text, line.translatedText] : line.text;
    if (isActive) {
        cell.textLabel.textColor = [SCTheme textPrimaryColor];
    } else if (isPassed) {
        cell.textLabel.textColor = [[SCTheme textPrimaryColor] colorWithAlphaComponent:0.55];
    } else {
        cell.textLabel.textColor = [[SCTheme textPrimaryColor] colorWithAlphaComponent:0.35];
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    NSArray<SCLyricLine *> *lines = [SCMusicPlayerManager sharedManager].currentLyric.lines;
    if (indexPath.row < (NSInteger)lines.count) {
        self.isUserDraggingLyrics = NO;
        [[SCMusicPlayerManager sharedManager] seekToTime:lines[indexPath.row].timestamp];
    }
}

@end
