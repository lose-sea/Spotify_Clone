//
//  SCHomeCells.m
//  SpotifyClone
//

#import "SCHomeCells.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCURLHelper.h"
#import <Masonry/Masonry.h>
#import <SDWebImage/SDWebImage.h>

#pragma mark - 1. SCHomeTagMediaCardCell（今日推荐 / 收录专辑 / 为你精选歌单）

@implementation SCHomeTagMediaCardCell {
    UIImageView *_coverView;
    UILabel *_tagLabel;
    UILabel *_titleLabel;
    UILabel *_subtitleLabel;
    UIStackView *_textStack;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        _coverView = [[UIImageView alloc] init];
        _coverView.contentMode = UIViewContentModeScaleAspectFill;
        _coverView.backgroundColor = [SCTheme cardColor];
        _coverView.layer.cornerRadius = 6.0;
        _coverView.clipsToBounds = YES;
        [self.contentView addSubview:_coverView];

        _tagLabel = [[UILabel alloc] init];
        _tagLabel.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightRegular];
        _tagLabel.textColor = [SCTheme textSecondaryColor];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightSemibold];
        _titleLabel.textColor = [SCTheme textPrimaryColor];
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;

        _subtitleLabel = [[UILabel alloc] init];
        _subtitleLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightRegular];
        _subtitleLabel.textColor = [SCTheme textSecondaryColor];
        _subtitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;

        _textStack = [[UIStackView alloc] initWithArrangedSubviews:@[_tagLabel, _titleLabel, _subtitleLabel]];
        _textStack.axis = UILayoutConstraintAxisVertical;
        _textStack.spacing = 2.0;
        [self.contentView addSubview:_textStack];

        [_coverView mas_makeConstraints:^(MASConstraintMaker *make) {
            make.top.left.right.equalTo(self.contentView);
            make.height.equalTo(_coverView.mas_width);
        }];
        [_textStack mas_makeConstraints:^(MASConstraintMaker *make) {
            make.top.equalTo(_coverView.mas_bottom).offset(8.0);
            make.left.right.equalTo(self.contentView);
        }];
    }
    return self;
}

- (void)configureWithTitle:(NSString *)title
                  subtitle:(nullable NSString *)subtitle
                   tagText:(nullable NSString *)tagText
                  imageURL:(nullable NSString *)imageURL {
    _tagLabel.hidden = (tagText.length == 0);
    _tagLabel.text = tagText;
    _titleLabel.text = title ?: @"";
    _subtitleLabel.text = subtitle ?: @"";
    _subtitleLabel.hidden = (subtitle.length == 0);

    NSURL *url = [SCURLHelper imageURLWithString:imageURL size:300];
    [_coverView sd_setImageWithURL:url placeholderImage:[UIImage systemImageNamed:@"music.note"]];
    _coverView.tintColor = [SCTheme textMutedColor];
}

@end

#pragma mark - 2. SCHomeRadioCardCell（Spotify 标志性彩色推荐电台卡）

@implementation SCHomeRadioCardCell {
    UIView *_cardContainer;
    UIImageView *_miniLogoView;
    UILabel *_radioCornerLabel;
    UIImageView *_leftSmallImageView;
    UIImageView *_rightSmallImageView;
    UIImageView *_centerAvatarImageView;
    UILabel *_artistOverlayLabel;
    UILabel *_descLabel;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        _cardContainer = [[UIView alloc] init];
        _cardContainer.layer.cornerRadius = 6.0;
        _cardContainer.clipsToBounds = YES;
        [self.contentView addSubview:_cardContainer];

        UIImage *mark = [[UIImage imageNamed:@"SpotifyMark"] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        _miniLogoView = [[UIImageView alloc] initWithImage:mark ?: [UIImage systemImageNamed:@"waveform.circle.fill"]];
        _miniLogoView.tintColor = [SCTheme pureBlackColor];
        [_cardContainer addSubview:_miniLogoView];

        _radioCornerLabel = [[UILabel alloc] init];
        _radioCornerLabel.text = @"电台";
        _radioCornerLabel.font = [UIFont systemFontOfSize:11.0 weight:UIFontWeightBold];
        _radioCornerLabel.textColor = [SCTheme pureBlackColor];
        [_cardContainer addSubview:_radioCornerLabel];

        _leftSmallImageView = [[UIImageView alloc] init];
        _leftSmallImageView.backgroundColor = [[SCTheme pureBlackColor] colorWithAlphaComponent:0.2];
        _leftSmallImageView.contentMode = UIViewContentModeScaleAspectFill;
        _leftSmallImageView.layer.cornerRadius = 24.0;
        _leftSmallImageView.clipsToBounds = YES;
        [_cardContainer addSubview:_leftSmallImageView];

        _rightSmallImageView = [[UIImageView alloc] init];
        _rightSmallImageView.backgroundColor = [[SCTheme pureBlackColor] colorWithAlphaComponent:0.2];
        _rightSmallImageView.contentMode = UIViewContentModeScaleAspectFill;
        _rightSmallImageView.layer.cornerRadius = 24.0;
        _rightSmallImageView.clipsToBounds = YES;
        [_cardContainer addSubview:_rightSmallImageView];

        _centerAvatarImageView = [[UIImageView alloc] init];
        _centerAvatarImageView.backgroundColor = [[SCTheme pureBlackColor] colorWithAlphaComponent:0.85];
        _centerAvatarImageView.contentMode = UIViewContentModeScaleAspectFill;
        _centerAvatarImageView.layer.cornerRadius = 38.0;
        _centerAvatarImageView.clipsToBounds = YES;
        [_cardContainer addSubview:_centerAvatarImageView];

        _artistOverlayLabel = [[UILabel alloc] init];
        _artistOverlayLabel.font = [UIFont systemFontOfSize:19.0 weight:UIFontWeightHeavy];
        _artistOverlayLabel.textColor = [SCTheme pureBlackColor];
        [_cardContainer addSubview:_artistOverlayLabel];

        _descLabel = [[UILabel alloc] init];
        _descLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightRegular];
        _descLabel.textColor = [SCTheme textSecondaryColor];
        _descLabel.numberOfLines = 2;
        [self.contentView addSubview:_descLabel];

        [_cardContainer mas_makeConstraints:^(MASConstraintMaker *make) {
            make.top.left.right.equalTo(self.contentView);
            make.height.equalTo(_cardContainer.mas_width);
        }];
        [_miniLogoView mas_makeConstraints:^(MASConstraintMaker *make) {
            make.top.left.equalTo(_cardContainer).offset(8.0);
            make.size.mas_equalTo(CGSizeMake(15.0, 15.0));
        }];
        [_radioCornerLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.top.equalTo(_cardContainer).offset(8.0);
            make.right.equalTo(_cardContainer).offset(-8.0);
        }];
        [_centerAvatarImageView mas_makeConstraints:^(MASConstraintMaker *make) {
            make.centerX.equalTo(_cardContainer);
            make.centerY.equalTo(_cardContainer).offset(-6.0);
            make.size.mas_equalTo(CGSizeMake(76.0, 76.0));
        }];
        [_leftSmallImageView mas_makeConstraints:^(MASConstraintMaker *make) {
            make.centerY.equalTo(_centerAvatarImageView);
            make.right.equalTo(_centerAvatarImageView.mas_left).offset(12.0);
            make.size.mas_equalTo(CGSizeMake(48.0, 48.0));
        }];
        [_rightSmallImageView mas_makeConstraints:^(MASConstraintMaker *make) {
            make.centerY.equalTo(_centerAvatarImageView);
            make.left.equalTo(_centerAvatarImageView.mas_right).offset(-12.0);
            make.size.mas_equalTo(CGSizeMake(48.0, 48.0));
        }];
        [_artistOverlayLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(_cardContainer).offset(10.0);
            make.right.equalTo(_cardContainer).offset(-10.0);
            make.bottom.equalTo(_cardContainer).offset(-8.0);
        }];
        [_descLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.top.equalTo(_cardContainer.mas_bottom).offset(8.0);
            make.left.right.equalTo(self.contentView);
        }];
    }
    return self;
}

- (void)configureWithArtistName:(NSString *)artistName
                    description:(NSString *)desc
                 centerImageURL:(nullable NSString *)centerURL
                   leftImageURL:(nullable NSString *)leftURL
                  rightImageURL:(nullable NSString *)rightURL
                      cardColor:(UIColor *)cardColor {
    _cardContainer.backgroundColor = cardColor;
    _artistOverlayLabel.text = artistName ?: @"";
    _descLabel.text = desc ?: @"";

    [_centerAvatarImageView sd_setImageWithURL:[SCURLHelper imageURLWithString:centerURL size:240]
                              placeholderImage:[UIImage systemImageNamed:@"person.fill"]];
    [_leftSmallImageView sd_setImageWithURL:[SCURLHelper imageURLWithString:(leftURL.length > 0 ? leftURL : centerURL) size:200]
                           placeholderImage:[UIImage systemImageNamed:@"person.fill"]];
    [_rightSmallImageView sd_setImageWithURL:[SCURLHelper imageURLWithString:(rightURL.length > 0 ? rightURL : centerURL) size:200]
                            placeholderImage:[UIImage systemImageNamed:@"person.fill"]];
}

@end

#pragma mark - 3. SCHomeArtistCircleCell（你最爱的艺人正圆头像）

@implementation SCHomeArtistCircleCell {
    UIImageView *_avatarView;
    UILabel *_nameLabel;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        _avatarView = [[UIImageView alloc] init];
        _avatarView.contentMode = UIViewContentModeScaleAspectFill;
        _avatarView.backgroundColor = [SCTheme cardColor];
        _avatarView.clipsToBounds = YES;
        [self.contentView addSubview:_avatarView];

        _nameLabel = [[UILabel alloc] init];
        _nameLabel.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightSemibold];
        _nameLabel.textColor = [SCTheme textPrimaryColor];
        _nameLabel.textAlignment = NSTextAlignmentCenter;
        [self.contentView addSubview:_nameLabel];

        [_avatarView mas_makeConstraints:^(MASConstraintMaker *make) {
            make.top.left.right.equalTo(self.contentView);
            make.height.equalTo(_avatarView.mas_width);
        }];
        [_nameLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.top.equalTo(_avatarView.mas_bottom).offset(10.0);
            make.left.right.equalTo(self.contentView);
        }];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _avatarView.layer.cornerRadius = CGRectGetWidth(_avatarView.bounds) * 0.5;
}

- (void)configureWithName:(NSString *)name imageURL:(nullable NSString *)imageURL {
    _nameLabel.text = name ?: @"";
    [_avatarView sd_setImageWithURL:[SCURLHelper imageURLWithString:imageURL size:300]
                   placeholderImage:[UIImage systemImageNamed:@"person.circle.fill"]];
    _avatarView.tintColor = [SCTheme textMutedColor];
}

@end

#pragma mark - 4. SCHomeReleaseCardCell（「关注中」最新发布大卡片）

@implementation SCHomeReleaseCardCell {
    UIImageView *_coverView;
    UILabel *_artistLabel;
    UILabel *_releaseMetaLabel;
    UIButton *_moreButton;
    UILabel *_trackInfoLabel;
    UIButton *_previewPillButton;
    UIButton *_likeButton;
    UIButton *_playButton;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.contentView.layer.cornerRadius = 12.0;
        self.contentView.clipsToBounds = YES;

        _coverView = [[UIImageView alloc] init];
        _coverView.contentMode = UIViewContentModeScaleAspectFill;
        _coverView.backgroundColor = [SCTheme cardColor];
        _coverView.layer.cornerRadius = 6.0;
        _coverView.clipsToBounds = YES;
        [self.contentView addSubview:_coverView];

        _artistLabel = [[UILabel alloc] init];
        _artistLabel.font = [UIFont systemFontOfSize:16.0 weight:UIFontWeightBold];
        _artistLabel.textColor = [SCTheme textPrimaryColor];
        [self.contentView addSubview:_artistLabel];

        _releaseMetaLabel = [[UILabel alloc] init];
        _releaseMetaLabel.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightRegular];
        _releaseMetaLabel.textColor = [[SCTheme textPrimaryColor] colorWithAlphaComponent:0.75];
        [self.contentView addSubview:_releaseMetaLabel];

        _moreButton = [UIButton buttonWithType:UIButtonTypeSystem];
        [_moreButton setImage:[UIImage systemImageNamed:@"ellipsis"] forState:UIControlStateNormal];
        _moreButton.tintColor = [[SCTheme textPrimaryColor] colorWithAlphaComponent:0.85];
        _moreButton.transform = CGAffineTransformMakeRotation(M_PI_2);
        [_moreButton addTarget:self action:@selector(handleMoreTapped) forControlEvents:UIControlEventTouchUpInside];
        [self.contentView addSubview:_moreButton];

        _trackInfoLabel = [[UILabel alloc] init];
        _trackInfoLabel.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightMedium];
        _trackInfoLabel.textColor = [[SCTheme textPrimaryColor] colorWithAlphaComponent:0.92];
        [self.contentView addSubview:_trackInfoLabel];

        _previewPillButton = [UIButton buttonWithType:UIButtonTypeSystem];
        _previewPillButton.backgroundColor = [[SCTheme pureBlackColor] colorWithAlphaComponent:0.32];
        _previewPillButton.layer.cornerRadius = 17.0;
        [_previewPillButton setImage:[UIImage systemImageNamed:@"speaker.wave.2"] forState:UIControlStateNormal];
        [_previewPillButton setTitle:@"  试听单曲" forState:UIControlStateNormal];
        [_previewPillButton setTitleColor:[[SCTheme textPrimaryColor] colorWithAlphaComponent:0.9] forState:UIControlStateNormal];
        _previewPillButton.tintColor = [[SCTheme textPrimaryColor] colorWithAlphaComponent:0.9];
        _previewPillButton.titleLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightMedium];
        _previewPillButton.contentEdgeInsets = UIEdgeInsetsMake(0, 14.0, 0, 14.0);
        [_previewPillButton addTarget:self action:@selector(handlePlayTapped) forControlEvents:UIControlEventTouchUpInside];
        [self.contentView addSubview:_previewPillButton];

        UIImageSymbolConfiguration *likeCfg = [UIImageSymbolConfiguration configurationWithPointSize:21.0 weight:UIImageSymbolWeightRegular];
        _likeButton = [UIButton buttonWithType:UIButtonTypeSystem];
        [_likeButton setImage:[UIImage systemImageNamed:@"plus.circle" withConfiguration:likeCfg] forState:UIControlStateNormal];
        _likeButton.tintColor = [SCTheme textPrimaryColor];
        [_likeButton addTarget:self action:@selector(handleLikeTapped) forControlEvents:UIControlEventTouchUpInside];
        [self.contentView addSubview:_likeButton];

        UIImageSymbolConfiguration *playCfg = [UIImageSymbolConfiguration configurationWithPointSize:15.0 weight:UIImageSymbolWeightBold];
        _playButton = [UIButton buttonWithType:UIButtonTypeSystem];
        _playButton.backgroundColor = [SCTheme textPrimaryColor];
        _playButton.layer.cornerRadius = 18.0;
        [_playButton setImage:[UIImage systemImageNamed:@"play.fill" withConfiguration:playCfg] forState:UIControlStateNormal];
        _playButton.tintColor = [SCTheme pureBlackColor];
        [_playButton addTarget:self action:@selector(handlePlayTapped) forControlEvents:UIControlEventTouchUpInside];
        [self.contentView addSubview:_playButton];

        [_coverView mas_makeConstraints:^(MASConstraintMaker *make) {
            make.top.left.equalTo(self.contentView).offset(16.0);
            make.size.mas_equalTo(CGSizeMake(84.0, 84.0));
        }];
        [_moreButton mas_makeConstraints:^(MASConstraintMaker *make) {
            make.top.equalTo(_coverView);
            make.right.equalTo(self.contentView).offset(-12.0);
            make.size.mas_equalTo(CGSizeMake(32.0, 32.0));
        }];
        [_artistLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.top.equalTo(_coverView).offset(4.0);
            make.left.equalTo(_coverView.mas_right).offset(14.0);
            make.right.equalTo(_moreButton.mas_left).offset(-8.0);
        }];
        [_releaseMetaLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.top.equalTo(_artistLabel.mas_bottom).offset(4.0);
            make.left.right.equalTo(_artistLabel);
        }];
        [_trackInfoLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.top.equalTo(_coverView.mas_bottom).offset(14.0);
            make.left.equalTo(_coverView);
            make.right.equalTo(self.contentView).offset(-16.0);
        }];
        [_previewPillButton mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(_coverView);
            make.bottom.equalTo(self.contentView).offset(-16.0);
            make.height.mas_equalTo(34.0);
        }];
        [_playButton mas_makeConstraints:^(MASConstraintMaker *make) {
            make.right.equalTo(self.contentView).offset(-16.0);
            make.centerY.equalTo(_previewPillButton);
            make.size.mas_equalTo(CGSizeMake(36.0, 36.0));
        }];
        [_likeButton mas_makeConstraints:^(MASConstraintMaker *make) {
            make.right.equalTo(_playButton.mas_left).offset(-14.0);
            make.centerY.equalTo(_previewPillButton);
            make.size.mas_equalTo(CGSizeMake(34.0, 34.0));
        }];
    }
    return self;
}

- (void)configureWithSong:(SCSongModel *)song
            fallbackColor:(UIColor *)fallbackColor
                  isLiked:(BOOL)isLiked {
    self.contentView.backgroundColor = fallbackColor;
    _artistLabel.text = song.artistName.length > 0 ? song.artistName : @"未知艺人";
    _releaseMetaLabel.text = [NSString stringWithFormat:@"单曲・%@", song.albumName.length > 0 ? song.albumName : @"最新发行"];
    _trackInfoLabel.text = [NSString stringWithFormat:@"1首歌曲・%@", song.name ?: @""];

    UIImageSymbolConfiguration *likeCfg = [UIImageSymbolConfiguration configurationWithPointSize:21.0 weight:UIImageSymbolWeightRegular];
    NSString *icon = isLiked ? @"checkmark.circle.fill" : @"plus.circle";
    [_likeButton setImage:[UIImage systemImageNamed:icon withConfiguration:likeCfg] forState:UIControlStateNormal];
    _likeButton.tintColor = isLiked ? [SCTheme brandGreenColor] : [SCTheme textPrimaryColor];

    NSURL *url = [SCURLHelper imageURLWithString:song.coverURL size:240];
    __weak typeof(self) weakSelf = self;
    [_coverView sd_setImageWithURL:url
                  placeholderImage:[UIImage systemImageNamed:@"music.note"]
                         completed:^(UIImage * _Nullable image, NSError * _Nullable error, SDImageCacheType cacheType, NSURL * _Nullable imageURL) {
        if (!image) return;
        UIColor *tint = [SCTheme dominantDarkTintFromImage:image fallback:fallbackColor];
        weakSelf.contentView.backgroundColor = tint;
    }];
    _coverView.tintColor = [SCTheme textMutedColor];
}

- (void)handlePlayTapped { if (self.onPlayTap) self.onPlayTap(); }
- (void)handleLikeTapped { if (self.onLikeTap) self.onLikeTap(); }
- (void)handleMoreTapped { if (self.onMoreTap) self.onMoreTap(); }

@end
