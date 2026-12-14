//
//  SCArtistDetailViewController.m
//  SpotifyClone
//
//  艺人详情页：
//  - 顶部大图渐变 + 艺人名 + 紧贴艺人名下方的 3 行精简简介（点击可展开完整简介）+ 关注/播放操作行
//  - Section 0：热门歌曲（带序号与封面）
//  - Section 1：专辑与单曲（带 56×56 真实封面、发行年份与曲目数）
//

#import "SCArtistDetailViewController.h"
#import "SCAlbumDetailViewController.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCURLHelper.h"
#import "../../Utils/SCToast.h"
#import "../../Services/SCMusicService.h"
#import "../../Managers/SCLibraryManager.h"
#import "../../Managers/SCMusicPlayerManager.h"
#import "../../Managers/SCDownloadManager.h"
#import "../../Views/Common/SCSongTableViewCell.h"
#import <Masonry/Masonry.h>
#import <SDWebImage/SDWebImage.h>

#pragma mark - 专辑与单曲行 Cell（带 56×56 真实封面 + 发行年份/类型）

@interface SCArtistAlbumCell : UITableViewCell
- (void)configureWithAlbum:(SCAlbumModel *)album;
@end

@implementation SCArtistAlbumCell {
    UIImageView *_coverView;
    UILabel *_titleLabel;
    UILabel *_metaLabel;
    UIImageView *_arrowView;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.selectionStyle = UITableViewCellSelectionStyleNone;

        _coverView = [[UIImageView alloc] init];
        _coverView.contentMode = UIViewContentModeScaleAspectFill;
        _coverView.backgroundColor = [SCTheme cardColor];
        _coverView.layer.cornerRadius = SCCornerRadiusSmall;
        _coverView.clipsToBounds = YES;

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.font = [SCTheme bodyBoldFont];
        _titleLabel.textColor = [SCTheme textPrimaryColor];

        _metaLabel = [[UILabel alloc] init];
        _metaLabel.font = [SCTheme subheadlineFont];
        _metaLabel.textColor = [SCTheme textSecondaryColor];

        UIImageSymbolConfiguration *chevCfg = [UIImageSymbolConfiguration configurationWithPointSize:13.0 weight:UIImageSymbolWeightSemibold];
        _arrowView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right" withConfiguration:chevCfg]];
        _arrowView.tintColor = [SCTheme textMutedColor];

        [self.contentView addSubview:_coverView];
        [self.contentView addSubview:_titleLabel];
        [self.contentView addSubview:_metaLabel];
        [self.contentView addSubview:_arrowView];

        [_coverView mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(self.contentView).offset(SCMarginHorizontal);
            make.centerY.equalTo(self.contentView);
            make.size.mas_equalTo(CGSizeMake(56.0, 56.0));
        }];
        [_arrowView mas_makeConstraints:^(MASConstraintMaker *make) {
            make.right.equalTo(self.contentView).offset(-SCMarginHorizontal);
            make.centerY.equalTo(self.contentView);
        }];
        [_titleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(_coverView.mas_right).offset(12.0);
            make.right.equalTo(_arrowView.mas_left).offset(-10.0);
            make.bottom.equalTo(self.contentView.mas_centerY).offset(-1.0);
        }];
        [_metaLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.right.equalTo(_titleLabel);
            make.top.equalTo(self.contentView.mas_centerY).offset(3.0);
        }];
    }
    return self;
}

- (void)configureWithAlbum:(SCAlbumModel *)album {
    _titleLabel.text = album.name ?: @"";
    NSURL *url = [SCURLHelper imageURLWithString:album.coverURL size:200];
    [_coverView sd_setImageWithURL:url placeholderImage:[UIImage systemImageNamed:@"opticaldisc"]];
    _coverView.tintColor = [SCTheme textMutedColor];

    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    if (album.publishTime > 0) {
        NSDate *date = [NSDate dateWithTimeIntervalSince1970:(album.publishTime / 1000.0)];
        NSCalendar *cal = [NSCalendar currentCalendar];
        NSInteger year = [cal component:NSCalendarUnitYear fromDate:date];
        if (year >= 1950 && year <= 2100) {
            [parts addObject:[NSString stringWithFormat:@"%ld", (long)year]];
        }
    }
    NSString *kind = (album.songCount > 0 && album.songCount <= 3) ? @"单曲" : ((album.songCount > 3 && album.songCount <= 6) ? @"EP" : @"专辑");
    [parts addObject:kind];
    if (album.songCount > 0) {
        [parts addObject:[NSString stringWithFormat:@"%ld 首", (long)album.songCount]];
    }
    _metaLabel.text = [parts componentsJoinedByString:@" · "];
}

@end

#pragma mark - SCArtistDetailViewController

@interface SCArtistDetailViewController () <UITableViewDataSource, UITableViewDelegate>

@property (nonatomic, strong) SCArtistModel *artist;
@property (nonatomic, copy) NSArray<SCSongModel *> *hotSongs;
@property (nonatomic, copy) NSArray<SCAlbumModel *> *albums;
@property (nonatomic, copy) NSString *bioText;

@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIView *headerContainer;
@property (nonatomic, strong) UIImageView *heroView;
@property (nonatomic, strong) UILabel *nameLabel;
@property (nonatomic, strong) UILabel *bioLabel;
@property (nonatomic, strong) UIButton *followButton;

@end

@implementation SCArtistDetailViewController

- (instancetype)initWithArtist:(SCArtistModel *)artist {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _artist = artist;
        _hotSongs = @[];
        _albums = @[];
        _bioText = @"";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme backgroundColor];
    [self setupUI];
    [self loadArtist];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadRows) name:SCPlayerTrackDidChangeNotification object:nil];
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }
- (void)reloadRows { [self.tableView reloadData]; }

- (void)setupUI {
    // 使用 Grouped 样式避免分区头吸顶时与左上角返回按钮重叠
    _tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStyleGrouped];
    _tableView.backgroundColor = [SCTheme backgroundColor];
    _tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    _tableView.dataSource = self;
    _tableView.delegate = self;
    _tableView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    _tableView.contentInset = UIEdgeInsetsMake(0, 0, SCMiniPlayerHeight + 34.0, 0);
    [_tableView registerClass:[SCSongTableViewCell class] forCellReuseIdentifier:@"SongCell"];
    [_tableView registerClass:[SCArtistAlbumCell class] forCellReuseIdentifier:@"AlbumCell"];
    _tableView.tableHeaderView = [self buildHeader];
    [self.view addSubview:_tableView];
    [_tableView mas_makeConstraints:^(MASConstraintMaker *make) { make.edges.equalTo(self.view); }];

    UIButton *backBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    backBtn.backgroundColor = [[SCTheme pureBlackColor] colorWithAlphaComponent:0.5];
    backBtn.layer.cornerRadius = 18.0;
    backBtn.tintColor = [SCTheme textPrimaryColor];
    [backBtn setImage:[UIImage systemImageNamed:@"chevron.left"] forState:UIControlStateNormal];
    [backBtn addTarget:self action:@selector(handleBack) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:backBtn];
    [backBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.view.mas_safeAreaLayoutGuideTop).offset(8.0);
        make.left.equalTo(self.view.mas_safeAreaLayoutGuideLeft).offset(16.0);
        make.size.mas_equalTo(CGSizeMake(36.0, 36.0));
    }];
}

- (UIView *)buildHeader {
    CGFloat w = CGRectGetWidth(UIScreen.mainScreen.bounds);
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, 396.0)];
    header.backgroundColor = [SCTheme backgroundColor];
    self.headerContainer = header;

    _heroView = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, w, 260.0)];
    _heroView.contentMode = UIViewContentModeScaleAspectFill;
    _heroView.clipsToBounds = YES;
    _heroView.backgroundColor = [SCTheme cardColor];
    CAGradientLayer *grad = [CAGradientLayer layer];
    grad.frame = _heroView.bounds;
    grad.colors = @[(id)[UIColor clearColor].CGColor, (id)[SCTheme backgroundColor].CGColor];
    grad.locations = @[@0.4, @1.0];
    [_heroView.layer addSublayer:grad];

    _nameLabel = [[UILabel alloc] init];
    _nameLabel.font = [UIFont systemFontOfSize:34.0 weight:UIFontWeightHeavy];
    _nameLabel.textColor = [SCTheme textPrimaryColor];

    // 紧贴艺人名称下方、关注/播放按钮上方的 3 行精简简介（点击可看全文）
    _bioLabel = [[UILabel alloc] init];
    _bioLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightRegular];
    _bioLabel.textColor = [SCTheme textSecondaryColor];
    _bioLabel.numberOfLines = 3;
    _bioLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    _bioLabel.userInteractionEnabled = YES;
    UITapGestureRecognizer *bioTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleShowFullBio)];
    [_bioLabel addGestureRecognizer:bioTap];

    _followButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _followButton.titleLabel.font = [SCTheme subheadlineBoldFont];
    _followButton.layer.cornerRadius = 16.0;
    _followButton.layer.borderWidth = 1.0;
    [_followButton addTarget:self action:@selector(handleFollow) forControlEvents:UIControlEventTouchUpInside];

    UIButton *playBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    playBtn.backgroundColor = [SCTheme brandGreenColor];
    playBtn.layer.cornerRadius = 25.0;
    [playBtn setImage:[UIImage systemImageNamed:@"play.fill"] forState:UIControlStateNormal];
    playBtn.tintColor = [SCTheme pureBlackColor];
    [playBtn addTarget:self action:@selector(handlePlayHot) forControlEvents:UIControlEventTouchUpInside];

    [header addSubview:_heroView];
    [header addSubview:_nameLabel];
    [header addSubview:_bioLabel];
    [header addSubview:_followButton];
    [header addSubview:playBtn];

    [_nameLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(header).offset(SCMarginHorizontal);
        make.right.equalTo(header).offset(-SCMarginHorizontal);
        make.bottom.equalTo(_heroView).offset(-8.0);
    }];
    [_bioLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_heroView.mas_bottom).offset(4.0);
        make.left.equalTo(header).offset(SCMarginHorizontal);
        make.right.equalTo(header).offset(-76.0);
    }];
    [_followButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(header).offset(SCMarginHorizontal);
        make.top.equalTo(_bioLabel.mas_bottom).offset(14.0);
        make.height.mas_equalTo(32.0);
        make.width.mas_equalTo(88.0);
    }];
    [playBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(header).offset(-SCMarginHorizontal);
        make.centerY.equalTo(_followButton);
        make.size.mas_equalTo(CGSizeMake(50.0, 50.0));
    }];

    [self refreshHeader];
    return header;
}

- (void)refreshHeader {
    self.nameLabel.text = self.artist.name;
    [self.heroView sd_setImageWithURL:[SCURLHelper imageURLWithString:self.artist.avatarURL size:640]];

    NSString *cleanBio = [self.bioText stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    cleanBio = [cleanBio stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
    self.bioLabel.text = cleanBio.length > 0 ? cleanBio : @"";

    BOOL followed = [[SCLibraryManager sharedManager] isArtistFollowed:self.artist.artistId];
    [self.followButton setTitle:(followed ? @"已关注" : @"关注") forState:UIControlStateNormal];
    [self.followButton setTitleColor:(followed ? [SCTheme brandGreenColor] : [SCTheme textPrimaryColor]) forState:UIControlStateNormal];
    self.followButton.layer.borderColor = (followed ? [SCTheme brandGreenColor] : [SCTheme textMutedColor]).CGColor;

    // 根据简介实际 0~3 行高度平滑调整 header 高度
    CGFloat w = CGRectGetWidth(self.headerContainer.bounds) > 0 ? CGRectGetWidth(self.headerContainer.bounds) : CGRectGetWidth(UIScreen.mainScreen.bounds);
    CGFloat bioWidth = MAX(120.0, w - SCMarginHorizontal - 76.0);
    CGFloat bioH = 0.0;
    if (cleanBio.length > 0) {
        CGRect rect = [cleanBio boundingRectWithSize:CGSizeMake(bioWidth, 54.0)
                                             options:NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingUsesFontLeading
                                          attributes:@{NSFontAttributeName: self.bioLabel.font}
                                             context:nil];
        bioH = ceil(MIN(rect.size.height, 54.0));
    }
    CGFloat targetH = 260.0 + 4.0 + bioH + 14.0 + 50.0 + 14.0;
    if (fabs(CGRectGetHeight(self.headerContainer.frame) - targetH) > 1.0) {
        CGRect f = self.headerContainer.frame;
        f.size.height = targetH;
        self.headerContainer.frame = f;
        self.tableView.tableHeaderView = self.headerContainer;
    }
}

- (void)loadArtist {
    __weak typeof(self) weakSelf = self;
    [SCMusicService fetchArtistDetailWithId:self.artist.artistId completion:^(SCArtistModel * _Nullable artist, NSArray<SCSongModel *> * _Nullable hotSongs, NSArray<SCAlbumModel *> * _Nullable albums, NSString * _Nullable fullDesc, NSError * _Nullable error) {
        if (error && hotSongs.count == 0) {
            [SCToast showMessage:error.localizedDescription];
            return;
        }
        if (artist) weakSelf.artist = artist;
        weakSelf.hotSongs = hotSongs.count > 10 ? [hotSongs subarrayWithRange:NSMakeRange(0, 10)] : (hotSongs ?: @[]);
        weakSelf.albums = albums ?: @[];
        weakSelf.bioText = fullDesc ?: @"";
        [weakSelf refreshHeader];
        [weakSelf.tableView reloadData];
    }];
}

- (void)handleBack { [self.navigationController popViewControllerAnimated:YES]; }
- (void)handlePlayHot { if (self.hotSongs.count > 0) [[SCMusicPlayerManager sharedManager] playSongs:self.hotSongs startIndex:0]; }

- (void)handleFollow {
    __weak typeof(self) weakSelf = self;
    [[SCLibraryManager sharedManager] toggleFollowArtist:self.artist completion:^(BOOL isFollowed) {
        [weakSelf refreshHeader];
        [SCToast showMessage:isFollowed ? @"已关注该艺人" : @"已取消关注"];
    }];
}

- (void)handleShowFullBio {
    if (self.bioText.length == 0) return;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"关于 %@", self.artist.name ?: @"艺人"]
                                                                   message:self.bioText
                                                            preferredStyle:UIAlertControllerStyleAlert];
    alert.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    [alert addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

#pragma mark - UITableView

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 2; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return (NSInteger)self.hotSongs.count;
    return (NSInteger)self.albums.count;
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    UIView *v = [[UIView alloc] init];
    v.backgroundColor = [SCTheme backgroundColor];
    UILabel *l = [[UILabel alloc] init];
    l.font = [SCTheme sectionTitleFont];
    l.textColor = [SCTheme textPrimaryColor];
    l.text = (section == 0) ? @"热门歌曲" : @"专辑与单曲";
    [v addSubview:l];
    [l mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(v).offset(SCMarginHorizontal);
        make.centerY.equalTo(v);
    }];
    return v;
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    if (section == 0 && self.hotSongs.count == 0) return 0.01;
    if (section == 1 && self.albums.count == 0) return 0.01;
    return 44.0;
}

- (CGFloat)tableView:(UITableView *)tableView heightForFooterInSection:(NSInteger)section {
    return (section == 0) ? 14.0 : 0.01;
}

- (UIView *)tableView:(UITableView *)tableView viewForFooterInSection:(NSInteger)section {
    return [[UIView alloc] init];
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return (indexPath.section == 1) ? 70.0 : 64.0;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) {
        SCSongTableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"SongCell" forIndexPath:indexPath];
        SCSongModel *song = self.hotSongs[indexPath.row];
        NSString *playingId = [SCMusicPlayerManager sharedManager].currentSong.songId;
        BOOL isOffline = ([[SCDownloadManager sharedManager] localAudioURLForSongId:song.songId] != nil);
        [cell configureWithSong:song index:(indexPath.row + 1) isCurrentPlaying:[playingId isEqualToString:song.songId] isOffline:isOffline];
        __weak typeof(self) weakSelf = self;
        cell.onMoreTap = ^{
            [SCSongActionHelper presentActionsForSong:song fromViewController:weakSelf removablePlaylistId:nil onUpdated:nil];
        };
        return cell;
    }
    SCArtistAlbumCell *cell = [tableView dequeueReusableCellWithIdentifier:@"AlbumCell" forIndexPath:indexPath];
    [cell configureWithAlbum:self.albums[indexPath.row]];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 0) {
        [[SCMusicPlayerManager sharedManager] playSongs:self.hotSongs startIndex:indexPath.row];
    } else if (indexPath.section == 1) {
        SCAlbumDetailViewController *vc = [[SCAlbumDetailViewController alloc] initWithAlbum:self.albums[indexPath.row]];
        [self.navigationController pushViewController:vc animated:YES];
    }
}

@end
