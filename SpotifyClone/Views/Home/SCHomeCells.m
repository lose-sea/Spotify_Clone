//
//  SCHomeCells.m
//  SpotifyClone
//
//  【实现说明】：实现首页 4 类特色 CompositionalLayout 卡片 Cell。
//  【工程纪律】：所有 Masonry 约束均在 initWithFrame: 中一次性创建；圆形头像根据 layoutSubviews 时的真实宽度动态计算圆角；异步图片回调使用 __weak 打破潜在循环引用。
//

#import "SCHomeCells.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCURLHelper.h"
#import <Masonry/Masonry.h>
#import <SDWebImage/SDWebImage.h>

#pragma mark - 1. SCHomeTagMediaCardCell（今日推荐 / 收录专辑 / 为你精选歌单）

@implementation SCHomeTagMediaCardCell {
    /// 顶部 1:1 封面图
    UIImageView *_coverView;
    /// 类型标签（如「专辑」「单曲」）
    UILabel *_tagLabel;
    /// 卡片主标题
    UILabel *_titleLabel;
    /// 卡片副标题
    UILabel *_subtitleLabel;
    /// 纵向文本栈（当 _tagLabel 或 _subtitleLabel hidden=YES 时，UIStackView 会自动折叠对应行间距）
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

        // 【Masonry 纪律】：约束只在 initWithFrame: 创建一次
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

/// 绑定标签媒体卡片展示数据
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
    /// 彩色正方形卡片容器
    UIView *_cardContainer;
    /// 左上角黑色 Spotify 标志小图标
    UIImageView *_miniLogoView;
    /// 右上角「电台」角标文字
    UILabel *_radioCornerLabel;
    /// 左侧小圆形头像（48pt 固定尺寸，故圆角为固定 24pt）
    UIImageView *_leftSmallImageView;
    /// 右侧小圆形头像（48pt 固定尺寸，故圆角为固定 24pt）
    UIImageView *_rightSmallImageView;
    /// 中央大圆形主艺人头像（76pt 固定尺寸，故圆角为固定 38pt；后添加到父视图以叠放在左右头像之上）
    UIImageView *_centerAvatarImageView;
    /// 左下角叠加加粗艺人名
    UILabel *_artistOverlayLabel;
    /// 卡片下方灰色两行描述文案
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

        // 先添加左右两枚 48pt 小圆头像，再添加中央 76pt 大圆头像，利用视图层叠顺序形成“居中压边”三连头像效果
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

        // 【Masonry 纪律】：卡片内所有约束仅在 initWithFrame: 中建立一次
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
        // 左右小头像分别向中央头像内缩 12pt，制造交叠层次感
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

/// 绑定电台卡片背景色、艺人名与三枚联动头像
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
    /// 自适应宽度的 1:1 艺人头像视图
    UIImageView *_avatarView;
    /// 居中艺人名称标签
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

        // 【Masonry 纪律】：约束只在 initWithFrame: 中创建一次，由 CompositionalLayout 决定宽度，height == width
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
    // 【为什么在此动态计算 cornerRadius】：
    // _avatarView 尺寸由 Auto Layout 根据外部 Cell 宽度动态推导，在 initWithFrame: 阶段 bounds 尚未确定；
    // 在 super layoutSubviews 完成布局后再取 bounds.size.width * 0.5，可确保任意屏幕尺寸下都呈现正圆。
    _avatarView.layer.cornerRadius = CGRectGetWidth(_avatarView.bounds) * 0.5;
}

/// 绑定艺人名称与肖像图片
- (void)configureWithName:(NSString *)name imageURL:(nullable NSString *)imageURL {
    _nameLabel.text = name ?: @"";
    [_avatarView sd_setImageWithURL:[SCURLHelper imageURLWithString:imageURL size:300]
                   placeholderImage:[UIImage systemImageNamed:@"person.circle.fill"]];
    _avatarView.tintColor = [SCTheme textMutedColor];
}

@end

#pragma mark - 4. SCHomeReleaseCardCell（「关注中」最新发布大卡片）

@implementation SCHomeReleaseCardCell {
    /// 左上角 84pt 专辑/单曲封面
    UIImageView *_coverView;
    /// 艺人标题
    UILabel *_artistLabel;
    /// 发行元信息（「单曲・专辑名」）
    UILabel *_releaseMetaLabel;
    /// 右上角竖向「···」更多操作按钮
    UIButton *_moreButton;
    /// 曲目信息行
    UILabel *_trackInfoLabel;
    /// 左下角胶囊形「试听单曲」按钮
    UIButton *_previewPillButton;
    /// 右下角收藏按钮（已喜欢绿色勾选 / 未喜欢加号）
    UIButton *_likeButton;
    /// 右下角白色圆形播放按钮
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
        // 将水平省略号旋转 90°（M_PI_2）呈现 Spotify 竖排「···」视觉样式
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

        // 【Masonry 纪律】：全部子视图约束均在 initWithFrame: 中一次性创建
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

/// 绑定新歌发布大卡片内容并异步提取封面暗色调更新卡片背景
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
    // 使用 __weak 打破 Cell -> _coverView -> SDWebImage 异步回调 -> Cell 的潜在强引用链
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
