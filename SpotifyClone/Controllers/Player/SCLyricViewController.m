//
//  SCLyricViewController.m
//  SpotifyClone
//
//  架构层级：MVC - Controller 层（全屏歌词滚动视图控制器）。
//  核心职责：
//  1. 展示当前曲目的 LRC 歌词列表（含双语翻译行），并以纯白高亮当前演唱行、不同透明度区分已播/未播歌词。
//  2. 监听播放进度通知，仅当高亮行索引发生变化时刷新列表并平滑居中滚动（UITableViewScrollPositionMiddle）。
//  3. 实现用户手动拖拽防抖（isUserDraggingLyrics）：用户滑动翻看歌词时暂缓自动滚回，松手 3 秒后恢复自动跟随。
//  4. 支持点击任意歌词行（didSelectRowAtIndexPath:）立即取消防抖锁并调用 seekToTime: 精准跳转播放进度。
//

#import "SCLyricViewController.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCURLHelper.h"
#import "../../Managers/SCMusicPlayerManager.h"
#import <Masonry/Masonry.h>

@interface SCLyricViewController () <UITableViewDataSource, UITableViewDelegate>

/// 顶部导航栏居中歌名标签。
@property (nonatomic, strong) UILabel *songTitleLabel;
/// 顶部导航栏歌手副标题标签。
@property (nonatomic, strong) UILabel *artistLabel;
/// 歌词滚动列表，开启 UITableViewAutomaticDimension 自适应多行原文+译文高度。
@property (nonatomic, strong) UITableView *tableView;
/// 纯音乐或暂无 LRC 歌词时居中的空态提示标签。
@property (nonatomic, strong) UILabel *emptyLabel;
/// 底部播放进度滑块。
@property (nonatomic, strong) UISlider *slider;
/// 左侧当前播放时间标签。
@property (nonatomic, strong) UILabel *elapsedLabel;
/// 右侧曲目总时长标签。
@property (nonatomic, strong) UILabel *totalLabel;
/// 底部圆形播放/暂停按钮。
@property (nonatomic, strong) UIButton *playButton;

/// 当前高亮的歌词行索引，初始值为哨兵值 NSNotFound（表示尚未匹配到任何行）。
@property (nonatomic, assign) NSInteger activeLineIndex;
/// 手动拖拽防抖标志：用户主动滑动歌词列表期间置 YES，松手延迟 3 秒后复原，避免自动滚动把用户拉回当前行。
@property (nonatomic, assign) BOOL isUserDraggingLyrics;
/// 记录拖动开始时的歌曲；切歌后松手不向新曲提交旧进度。
@property (nonatomic, strong, nullable) SCSongModel *dragSong;

@end

@implementation SCLyricViewController

#pragma mark - Lifecycle

/// 深色歌词背景强制使用浅色状态栏。
- (UIStatusBarStyle)preferredStatusBarStyle {
    return UIStatusBarStyleLightContent;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme colorWithHex:0x4B2B23 alpha:1.0];
    // 使用 NSNotFound 作为未激活哨兵值，确保第 0 行也能在首次匹配时正确触发高亮刷新。
    self.activeLineIndex = NSNotFound;
    [self setupUI];
    [self bindNotifications];
    [self syncAll];
    [self syncSlider];
}

/// 销毁前注销全部通知观察者，防止回调到已释放的控制器实例。
- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

#pragma mark - UI Setup

/// 搭建顶部返回栏、自适应高度歌词列表、空态标签与底部播控进度条（Masonry 约束只创建一次）。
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
    // 歌词可能包含原文与中文译文折行，启用自动行高并设置合理的预估高度提升滚动性能。
    _tableView.estimatedRowHeight = 56.0;
    _tableView.rowHeight = UITableViewAutomaticDimension;
    // 上下增加内边距，保证首行和末行都能顺畅滚动到屏幕中央位置。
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
    [_slider addTarget:self action:@selector(handleSliderChanged) forControlEvents:UIControlEventValueChanged];
    [_slider addTarget:self action:@selector(handleSliderUp) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside];
    [_slider addTarget:self action:@selector(handleSliderCancel) forControlEvents:UIControlEventTouchCancel];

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
        // 右侧留出与左侧按钮对称的 56pt 边距，使歌名与歌手在视觉上严格水平居中。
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

#pragma mark - Notifications & Sync

/// 订阅切歌、播放状态、歌词异步加载完成与进度通知。
- (void)bindNotifications {
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(syncAll) name:SCPlayerTrackDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(syncAll) name:SCPlayerStateDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(syncAll) name:SCPlayerLyricDidUpdateNotification object:nil];
    [nc addObserver:self selector:@selector(handleProgress:) name:SCPlayerProgressDidChangeNotification object:nil];
}

/// 同步曲目标题、播放按钮图标、歌词空态、整表数据与当前高亮行（主线程执行）。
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

/// 响应进度通知：非拖拽态同步进度条，更新已播/总时长文本并驱动歌词高亮行切换。
- (void)handleProgress:(NSNotification *)note {
    if (self.dragSong || self.slider.isTracking) return;
    [self syncSlider];
}

- (void)syncSlider {
    SCMusicPlayerManager *pm = SCMusicPlayerManager.sharedManager;
    float maximum = (float)MAX(0, pm.duration);
    if (self.slider.maximumValue != maximum) self.slider.maximumValue = maximum;
    [self.slider setValue:pm.currentTime animated:NO];
    self.elapsedLabel.text = [SCURLHelper formatSeconds:pm.currentTime];
    self.totalLabel.text = [SCURLHelper formatSeconds:pm.duration];
    [self updateActiveLineForTime:pm.currentTime];
}

/// 根据时间戳匹配 LRC 行索引：仅在行号真正改变时才 reloadData 避免高频重绘；若用户未手动拖拽则平滑滚动居中。
- (void)updateActiveLineForTime:(NSTimeInterval)time {
    SCLyricModel *lyric = [SCMusicPlayerManager sharedManager].currentLyric;
    if (lyric.lines.count == 0) return;
    NSInteger idx = [lyric lineIndexForTime:time];
    // 防抖：同一句歌词内的周期进度回调直接返回，避免无意义的列表刷新与滚动动画打断。
    if (idx == self.activeLineIndex) return;

    self.activeLineIndex = idx;
    [self.tableView reloadData];
    if (!self.isUserDraggingLyrics && idx != NSNotFound && idx < (NSInteger)lyric.lines.count) {
        NSIndexPath *ip = [NSIndexPath indexPathForRow:idx inSection:0];
        [self.tableView scrollToRowAtIndexPath:ip atScrollPosition:UITableViewScrollPositionMiddle animated:YES];
    }
}

#pragma mark - Actions

/// 关闭全屏歌词页返回完整播放器。
- (void)handleClose { [self dismissViewControllerAnimated:YES completion:nil]; }
/// 切换播放/暂停。
- (void)handlePlayPause { [[SCMusicPlayerManager sharedManager] togglePlayPause]; }
/// 按下进度条时加锁，避免进度通知覆盖滑块。
- (void)handleSliderDown { self.dragSong = SCMusicPlayerManager.sharedManager.currentSong; }
/// 拖动中只显示目标时间，松手后才实际跳转。
- (void)handleSliderChanged { self.elapsedLabel.text = [SCURLHelper formatSeconds:self.slider.value]; }
- (void)handleSliderUp {
    SCMusicPlayerManager *pm = SCMusicPlayerManager.sharedManager;
    if (!self.dragSong || self.dragSong != pm.currentSong) {
        [self handleSliderCancel];
        return;
    }
    self.dragSong = nil;
    [pm seekToTime:self.slider.value];
}

- (void)handleSliderCancel {
    self.dragSong = nil;
    [self syncSlider];
}

#pragma mark - UIScrollViewDelegate (用户手动翻看歌词时暂缓自动回弹)

/// 手指开始拖动歌词列表时立即加锁，暂停自动居中滚动。
- (void)scrollViewWillBeginDragging:(UIScrollView *)scrollView {
    self.isUserDraggingLyrics = YES;
}

/// 停止拖动后延迟 3 秒再释放防抖锁，给用户留出阅读上下文歌词的时间窗口；使用 __weak 避免关闭页面后 dispatch_after 强持有 self。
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

/// 渲染单句歌词：支持原文与译文换行拼装，并按“当前高亮（100% 白）/ 已播（55% 白）/ 未播（35% 白）”三级透明度区分。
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

/// 点击任意一句歌词时解除拖拽锁并立即 seekToTime: 跳转到该句歌词起始时间戳。
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    NSArray<SCLyricLine *> *lines = [SCMusicPlayerManager sharedManager].currentLyric.lines;
    if (indexPath.row < (NSInteger)lines.count) {
        // 主动点击某句歌词意味着用户希望立刻跟随该句播放，故立即清除手动翻看锁。
        self.isUserDraggingLyrics = NO;
        [[SCMusicPlayerManager sharedManager] seekToTime:lines[indexPath.row].timestamp];
    }
}

@end
