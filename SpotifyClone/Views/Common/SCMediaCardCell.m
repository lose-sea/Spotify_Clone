//
//  SCMediaCardCell.m
//  SpotifyClone
//

#import "SCMediaCardCell.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCURLHelper.h"
#import <Masonry/Masonry.h>
#import <SDWebImage/SDWebImage.h>

#pragma mark - SCQuickAccessCell

@interface SCQuickAccessCell ()
@property (nonatomic, strong) UIImageView *coverView;
@property (nonatomic, strong) UILabel *titleLabel;
@end

@implementation SCQuickAccessCell

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.contentView.backgroundColor = [SCTheme cardColor];
        self.contentView.layer.cornerRadius = SCCornerRadiusSmall;
        self.contentView.clipsToBounds = YES;

        _coverView = [[UIImageView alloc] init];
        _coverView.contentMode = UIViewContentModeScaleAspectFill;
        _coverView.clipsToBounds = YES;
        _coverView.backgroundColor = [SCTheme cardHighlightColor];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.textColor = [SCTheme textPrimaryColor];
        _titleLabel.font = [SCTheme subheadlineBoldFont];
        _titleLabel.numberOfLines = 2;

        [self.contentView addSubview:_coverView];
        [self.contentView addSubview:_titleLabel];

        [_coverView mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.top.bottom.equalTo(self.contentView);
            make.width.equalTo(_coverView.mas_height);
        }];
        [_titleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(_coverView.mas_right).offset(10.0);
            make.right.equalTo(self.contentView).offset(-8.0);
            make.centerY.equalTo(self.contentView);
        }];
    }
    return self;
}

- (void)configureWithTitle:(NSString *)title imageURL:(NSString *)imageURL {
    self.titleLabel.text = title ?: @"";
    NSURL *url = [SCURLHelper imageURLWithString:imageURL size:160];
    [self.coverView sd_setImageWithURL:url placeholderImage:[UIImage systemImageNamed:@"music.note"]];
    self.coverView.tintColor = [SCTheme textMutedColor];
}

@end

#pragma mark - SCMediaCardCell

@interface SCMediaCardCell ()
@property (nonatomic, strong) UIImageView *coverView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *subtitleLabel;
@property (nonatomic, assign) BOOL circleMode;
@end

@implementation SCMediaCardCell

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        _coverView = [[UIImageView alloc] init];
        _coverView.contentMode = UIViewContentModeScaleAspectFill;
        _coverView.clipsToBounds = YES;
        _coverView.backgroundColor = [SCTheme cardColor];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.textColor = [SCTheme textPrimaryColor];
        _titleLabel.font = [SCTheme subheadlineBoldFont];
        _titleLabel.numberOfLines = 1;

        _subtitleLabel = [[UILabel alloc] init];
        _subtitleLabel.textColor = [SCTheme textSecondaryColor];
        _subtitleLabel.font = [SCTheme captionFont];
        _subtitleLabel.numberOfLines = 2;

        [self.contentView addSubview:_coverView];
        [self.contentView addSubview:_titleLabel];
        [self.contentView addSubview:_subtitleLabel];

        [_coverView mas_makeConstraints:^(MASConstraintMaker *make) {
            make.top.left.right.equalTo(self.contentView);
            make.height.equalTo(_coverView.mas_width);
        }];
        [_titleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.top.equalTo(_coverView.mas_bottom).offset(8.0);
            make.left.right.equalTo(self.contentView);
        }];
        [_subtitleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.top.equalTo(_titleLabel.mas_bottom).offset(3.0);
            make.left.right.equalTo(self.contentView);
        }];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.coverView.layer.cornerRadius = self.circleMode ? (CGRectGetWidth(self.coverView.bounds) * 0.5) : 6.0;
}

- (void)configureWithTitle:(NSString *)title subtitle:(NSString *)subtitle imageURL:(NSString *)imageURL isCircle:(BOOL)isCircle {
    self.circleMode = isCircle;
    self.titleLabel.text = title ?: @"";
    self.titleLabel.textAlignment = isCircle ? NSTextAlignmentCenter : NSTextAlignmentLeft;
    self.subtitleLabel.text = subtitle ?: @"";
    self.subtitleLabel.hidden = (subtitle.length == 0);
    self.subtitleLabel.textAlignment = isCircle ? NSTextAlignmentCenter : NSTextAlignmentLeft;

    NSURL *url = [SCURLHelper imageURLWithString:imageURL size:300];
    [self.coverView sd_setImageWithURL:url placeholderImage:[UIImage systemImageNamed:isCircle ? @"person.crop.circle" : @"music.note"]];
    self.coverView.tintColor = [SCTheme textMutedColor];
    [self setNeedsLayout];
}

@end

#pragma mark - SCHomeSongRowCell

@interface SCHomeSongRowCell ()
@property (nonatomic, strong) UIImageView *coverView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *artistLabel;
@property (nonatomic, strong) UIButton *moreButton;
@end

@implementation SCHomeSongRowCell

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        _coverView = [[UIImageView alloc] init];
        _coverView.contentMode = UIViewContentModeScaleAspectFill;
        _coverView.layer.cornerRadius = SCCornerRadiusSmall;
        _coverView.clipsToBounds = YES;
        _coverView.backgroundColor = [SCTheme cardColor];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.font = [SCTheme bodyBoldFont];
        _titleLabel.textColor = [SCTheme textPrimaryColor];

        _artistLabel = [[UILabel alloc] init];
        _artistLabel.font = [SCTheme subheadlineFont];
        _artistLabel.textColor = [SCTheme textSecondaryColor];

        _moreButton = [UIButton buttonWithType:UIButtonTypeSystem];
        [_moreButton setImage:[UIImage systemImageNamed:@"ellipsis"] forState:UIControlStateNormal];
        _moreButton.tintColor = [SCTheme textSecondaryColor];
        [_moreButton addTarget:self action:@selector(handleMore) forControlEvents:UIControlEventTouchUpInside];

        [self.contentView addSubview:_coverView];
        [self.contentView addSubview:_titleLabel];
        [self.contentView addSubview:_artistLabel];
        [self.contentView addSubview:_moreButton];

        [_coverView mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.centerY.equalTo(self.contentView);
            make.size.mas_equalTo(CGSizeMake(48.0, 48.0));
        }];
        [_moreButton mas_makeConstraints:^(MASConstraintMaker *make) {
            make.right.centerY.equalTo(self.contentView);
            make.size.mas_equalTo(CGSizeMake(36.0, 36.0));
        }];
        [_titleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(_coverView.mas_right).offset(12.0);
            make.right.equalTo(_moreButton.mas_left).offset(-6.0);
            make.bottom.equalTo(self.contentView.mas_centerY).offset(-1.0);
        }];
        [_artistLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.right.equalTo(_titleLabel);
            make.top.equalTo(self.contentView.mas_centerY).offset(2.0);
        }];
    }
    return self;
}

- (void)configureWithSong:(SCSongModel *)song isCurrentPlaying:(BOOL)isCurrentPlaying {
    self.titleLabel.text = isCurrentPlaying ? [NSString stringWithFormat:@"♫ %@", song.name] : song.name;
    self.titleLabel.textColor = isCurrentPlaying ? [SCTheme brandGreenColor] : [SCTheme textPrimaryColor];
    self.artistLabel.text = song.artistName;
    NSURL *url = [SCURLHelper imageURLWithString:song.coverURL size:160];
    [self.coverView sd_setImageWithURL:url placeholderImage:[UIImage systemImageNamed:@"music.note"]];
    self.coverView.tintColor = [SCTheme textMutedColor];
}

- (void)handleMore {
    if (self.onMoreTap) self.onMoreTap();
}

@end

#pragma mark - SCSectionHeaderView

@interface SCSectionHeaderView ()
@property (nonatomic, strong) UILabel *subtitleLabel;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UIButton *actionButton;
@end

@implementation SCSectionHeaderView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        _subtitleLabel = [[UILabel alloc] init];
        _subtitleLabel.font = [SCTheme captionFont];
        _subtitleLabel.textColor = [SCTheme textSecondaryColor];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.font = [SCTheme sectionTitleFont];
        _titleLabel.textColor = [SCTheme textPrimaryColor];

        _actionButton = [UIButton buttonWithType:UIButtonTypeSystem];
        _actionButton.titleLabel.font = [SCTheme subheadlineBoldFont];
        [_actionButton setTitleColor:[SCTheme textSecondaryColor] forState:UIControlStateNormal];
        [_actionButton addTarget:self action:@selector(handleAction) forControlEvents:UIControlEventTouchUpInside];

        [self addSubview:_subtitleLabel];
        [self addSubview:_titleLabel];
        [self addSubview:_actionButton];

        [_actionButton mas_makeConstraints:^(MASConstraintMaker *make) {
            make.right.bottom.equalTo(self);
            make.height.mas_equalTo(28.0);
        }];
        [_titleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.bottom.equalTo(self);
            make.right.lessThanOrEqualTo(_actionButton.mas_left).offset(-8.0);
        }];
        [_subtitleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.right.equalTo(_titleLabel);
            make.bottom.equalTo(_titleLabel.mas_top).offset(-2.0);
        }];
    }
    return self;
}

- (void)configureWithTitle:(NSString *)title subtitle:(NSString *)subtitle actionTitle:(NSString *)actionTitle {
    self.titleLabel.text = title ?: @"";
    self.subtitleLabel.text = subtitle ?: @"";
    self.subtitleLabel.hidden = (subtitle.length == 0);
    if (actionTitle.length > 0) {
        [self.actionButton setTitle:actionTitle forState:UIControlStateNormal];
        self.actionButton.hidden = NO;
    } else {
        self.actionButton.hidden = YES;
    }
}

- (void)handleAction {
    if (self.onActionTap) self.onActionTap();
}

@end
