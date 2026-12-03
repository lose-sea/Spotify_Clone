//
//  SCMiniPlayerView.m
//  SpotifyClone
//

#import "SCMiniPlayerView.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCURLHelper.h"
#import "../../Utils/SCToast.h"
#import "../../Managers/SCMusicPlayerManager.h"
#import "../../Managers/SCLibraryManager.h"
#import <Masonry/Masonry.h>
#import <SDWebImage/SDWebImage.h>

@interface SCMiniPlayerView ()

@property (nonatomic, strong) UIImageView *coverView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *subtitleLabel;
@property (nonatomic, strong) UIButton *likeButton;
@property (nonatomic, strong) UIButton *playButton;
@property (nonatomic, strong) UIView *progressTrack;
@property (nonatomic, strong) UIView *progressFill;
@property (nonatomic, strong) MASConstraint *progressWidthConstraint;

@end

@implementation SCMiniPlayerView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [SCTheme colorWithHex:0x2B2422 alpha:0.98];
        self.layer.cornerRadius = SCCornerRadiusMedium;
        self.clipsToBounds = YES;
        [self setupSubviews];
        [self bindNotifications];
        [self syncWithPlayer];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)setupSubviews {
    _coverView = [[UIImageView alloc] init];
    _coverView.contentMode = UIViewContentModeScaleAspectFill;
    _coverView.layer.cornerRadius = SCCornerRadiusSmall;
    _coverView.clipsToBounds = YES;
    _coverView.backgroundColor = [SCTheme cardColor];

    _titleLabel = [[UILabel alloc] init];
    _titleLabel.font = [SCTheme subheadlineBoldFont];
    _titleLabel.textColor = [SCTheme textPrimaryColor];

    _subtitleLabel = [[UILabel alloc] init];
    _subtitleLabel.font = [SCTheme captionFont];
    _subtitleLabel.textColor = [SCTheme textSecondaryColor];

    _likeButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [_likeButton addTarget:self action:@selector(handleLikeTap) forControlEvents:UIControlEventTouchUpInside];

    _playButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _playButton.tintColor = [SCTheme textPrimaryColor];
    [_playButton addTarget:self action:@selector(handlePlayTap) forControlEvents:UIControlEventTouchUpInside];

    _progressTrack = [[UIView alloc] init];
    _progressTrack.backgroundColor = [[SCTheme textPrimaryColor] colorWithAlphaComponent:0.22];

    _progressFill = [[UIView alloc] init];
    _progressFill.backgroundColor = [SCTheme textPrimaryColor];

    [self addSubview:_coverView];
    [self addSubview:_titleLabel];
    [self addSubview:_subtitleLabel];
    [self addSubview:_likeButton];
    [self addSubview:_playButton];
    [self addSubview:_progressTrack];
    [_progressTrack addSubview:_progressFill];

    [_coverView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(self).offset(8.0);
        make.centerY.equalTo(self).offset(-1.0);
        make.size.mas_equalTo(CGSizeMake(42.0, 42.0));
    }];
    [_playButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(self).offset(-6.0);
        make.centerY.equalTo(self).offset(-1.0);
        make.size.mas_equalTo(CGSizeMake(40.0, 40.0));
    }];
    [_likeButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(_playButton.mas_left).offset(-2.0);
        make.centerY.equalTo(_playButton);
        make.size.mas_equalTo(CGSizeMake(36.0, 36.0));
    }];
    [_titleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(_coverView.mas_right).offset(10.0);
        make.right.equalTo(_likeButton.mas_left).offset(-6.0);
        make.bottom.equalTo(self.mas_centerY).offset(-1.0);
    }];
    [_subtitleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.right.equalTo(_titleLabel);
        make.top.equalTo(self.mas_centerY).offset(1.0);
    }];
    [_progressTrack mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(self).offset(8.0);
        make.right.equalTo(self).offset(-8.0);
        make.bottom.equalTo(self);
        make.height.mas_equalTo(2.0);
    }];
    [_progressFill mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.top.bottom.equalTo(_progressTrack);
        self.progressWidthConstraint = make.width.mas_equalTo(0.0);
    }];

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleExpandTap)];
    [self addGestureRecognizer:tap];
}

- (void)bindNotifications {
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(syncWithPlayer) name:SCPlayerTrackDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(syncWithPlayer) name:SCPlayerStateDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(syncWithPlayer) name:SCLibraryDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(handleProgressNotification:) name:SCPlayerProgressDidChangeNotification object:nil];
}

- (void)syncWithPlayer {
    SCMusicPlayerManager *pm = [SCMusicPlayerManager sharedManager];
    SCSongModel *song = pm.currentSong;
    self.hidden = (song == nil);
    if (!song) return;

    self.titleLabel.text = song.name;
    if (pm.isPlayingOfflineFile) {
        self.subtitleLabel.text = [NSString stringWithFormat:@"%@ · 离线音频", song.artistName];
        self.subtitleLabel.textColor = [SCTheme brandGreenColor];
    } else if (song.isTrial) {
        self.subtitleLabel.text = [NSString stringWithFormat:@"%@ · VIP 试听版", song.artistName];
        self.subtitleLabel.textColor = [SCTheme brandGreenColor];
    } else {
        self.subtitleLabel.text = song.artistName;
        self.subtitleLabel.textColor = [SCTheme textSecondaryColor];
    }

    NSURL *url = [SCURLHelper imageURLWithString:song.coverURL size:160];
    __weak typeof(self) weakSelf = self;
    [self.coverView sd_setImageWithURL:url
                      placeholderImage:[UIImage systemImageNamed:@"music.note"]
                             completed:^(UIImage * _Nullable image, NSError * _Nullable error, SDImageCacheType cacheType, NSURL * _Nullable imageURL) {
        UIColor *tint = [SCTheme dominantDarkTintFromImage:image fallback:[SCTheme colorWithHex:0x2B2422 alpha:0.98]];
        [UIView animateWithDuration:0.25 animations:^{
            weakSelf.backgroundColor = [tint colorWithAlphaComponent:0.97];
        }];
    }];

    BOOL liked = [[SCLibraryManager sharedManager] isSongLiked:song.songId];
    NSString *likeIcon = liked ? @"checkmark.circle.fill" : @"plus.circle";
    [self.likeButton setImage:[UIImage systemImageNamed:likeIcon] forState:UIControlStateNormal];
    self.likeButton.tintColor = liked ? [SCTheme brandGreenColor] : [SCTheme textSecondaryColor];

    NSString *playIcon = pm.isPlaying ? @"pause.fill" : @"play.fill";
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:19.0 weight:UIImageSymbolWeightBold];
    [self.playButton setImage:[UIImage systemImageNamed:playIcon withConfiguration:cfg] forState:UIControlStateNormal];
}

- (void)handleProgressNotification:(NSNotification *)note {
    double current = [note.userInfo[@"currentTime"] doubleValue];
    double duration = [note.userInfo[@"duration"] doubleValue];
    CGFloat ratio = (duration > 0) ? MAX(0.0, MIN(1.0, (CGFloat)(current / duration))) : 0.0;
    CGFloat trackWidth = CGRectGetWidth(self.progressTrack.bounds);
    self.progressWidthConstraint.mas_equalTo(trackWidth * ratio);
}

#pragma mark - Actions

- (void)handleLikeTap {
    SCSongModel *song = [SCMusicPlayerManager sharedManager].currentSong;
    if (!song) return;
    [[SCLibraryManager sharedManager] toggleLikeSong:song completion:^(BOOL isLiked) {
        [SCToast showMessage:isLiked ? @"已加入「我喜欢的歌曲」" : @"已取消喜欢"];
    }];
}

- (void)handlePlayTap {
    [[SCMusicPlayerManager sharedManager] togglePlayPause];
}

- (void)handleExpandTap {
    if (self.onExpandTap) self.onExpandTap();
}

@end
