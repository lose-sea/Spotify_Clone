//
//  SCMediaCardCell.m
//  SpotifyClone
//
//  【实现说明】：集中实现首页 CompositionalLayout 使用的 4 类通用复用组件。
//  【核心规范】：所有 Cell 与 ReusableView 的 Masonry 约束均严格只在 initWithFrame: 中创建一次；
//              依赖真实 bounds 尺寸的圆角计算统一延后至 layoutSubviews 中完成，禁止在复用方法内重复创建约束。
//

#import "SCMediaCardCell.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCURLHelper.h"
#import <Masonry/Masonry.h>
#import <SDWebImage/SDWebImage.h>

#pragma mark - SCQuickAccessCell

@interface SCQuickAccessCell ()
/// 左侧正方形封面图（高度贴满 contentView，宽度等于自身高度）
@property (nonatomic, strong) UIImageView *coverView;
/// 右侧两行标题文本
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

        // 【Masonry 纪律】：约束只在 initWithFrame: 创建一次，利用 width == mas_height 保持正方形比例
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

/// 刷新快速访问卡片文案与封面（Cell 复用时直接覆盖内容，无需重做约束）
- (void)configureWithTitle:(NSString *)title imageURL:(NSString *)imageURL {
    self.titleLabel.text = title ?: @"";
    NSURL *url = [SCURLHelper imageURLWithString:imageURL size:160];
    [self.coverView sd_setImageWithURL:url placeholderImage:[UIImage systemImageNamed:@"music.note"]];
    self.coverView.tintColor = [SCTheme textMutedColor];
}

@end

#pragma mark - SCMediaCardCell

@interface SCMediaCardCell ()
/// 顶部 1:1 封面/头像视图
@property (nonatomic, strong) UIImageView *coverView;
/// 主标题标签
@property (nonatomic, strong) UILabel *titleLabel;
/// 副标题标签（支持最多两行）
@property (nonatomic, strong) UILabel *subtitleLabel;
/// 标记当前复用实例是否处于正圆形艺人头像模式（用于 layoutSubviews 动态计算 cornerRadius）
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

        // 【Masonry 纪律】：约束只在 initWithFrame: 中创建一次，高度随宽度自适应保持 1:1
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
    // 【为什么在 layoutSubviews 计算圆形 cornerRadius】：
    // initWithFrame: 与 configureWith... 执行时，Auto Layout 尚未完成当次尺寸结算，coverView.bounds 可能仍为 .zero 或旧复用尺寸；
    // 只有在 super layoutSubviews 之后，coverView.bounds.size.width 才是当前屏幕与容器下的真实渲染宽度，此时取 width * 0.5 才能切出完美正圆。
    self.coverView.layer.cornerRadius = self.circleMode ? (CGRectGetWidth(self.coverView.bounds) * 0.5) : 6.0;
}

/// 配置卡片样式与媒体内容（在圆形与方形模式间复用时通过 setNeedsLayout 触发重算圆角）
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
    // 通知系统在下一渲染周期调用 layoutSubviews 更新 cornerRadius
    [self setNeedsLayout];
}

@end

#pragma mark - SCHomeSongRowCell

@interface SCHomeSongRowCell ()
/// 左侧 48pt 歌曲封面
@property (nonatomic, strong) UIImageView *coverView;
/// 歌名标签（当前播放时前缀带「♫」并变绿）
@property (nonatomic, strong) UILabel *titleLabel;
/// 歌手名标签
@property (nonatomic, strong) UILabel *artistLabel;
/// 右侧更多操作按钮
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

        // 【Masonry 纪律】：所有子视图约束均在 initWithFrame: 中一次性完成创建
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

/// 绑定单曲数据与当前在播高亮状态
- (void)configureWithSong:(SCSongModel *)song isCurrentPlaying:(BOOL)isCurrentPlaying {
    self.titleLabel.text = isCurrentPlaying ? [NSString stringWithFormat:@"♫ %@", song.name] : song.name;
    self.titleLabel.textColor = isCurrentPlaying ? [SCTheme brandGreenColor] : [SCTheme textPrimaryColor];
    self.artistLabel.text = song.artistName;
    NSURL *url = [SCURLHelper imageURLWithString:song.coverURL size:160];
    [self.coverView sd_setImageWithURL:url placeholderImage:[UIImage systemImageNamed:@"music.note"]];
    self.coverView.tintColor = [SCTheme textMutedColor];
}

/// 转发更多按钮点击事件至外部回调 Block
- (void)handleMore {
    if (self.onMoreTap) self.onMoreTap();
}

@end

#pragma mark - SCSectionHeaderView

@interface SCSectionHeaderView ()
/// 位于主标题上方的辅助小字副标题（如「为你推荐」）
@property (nonatomic, strong) UILabel *subtitleLabel;
/// 分区主标题
@property (nonatomic, strong) UILabel *titleLabel;
/// 右侧操作按钮（如「显示全部」）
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

        // 【Masonry 纪律】：一次性创建约束；标题右侧使用 lessThanOrEqualTo 防止长标题与右侧按钮文字重叠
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

/// 配置分区标题、副标题与右侧操作按钮显隐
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

/// 转发右侧操作按钮点击事件
- (void)handleAction {
    if (self.onActionTap) self.onActionTap();
}

@end
