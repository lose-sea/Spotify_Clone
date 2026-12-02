//
//  SCCreateSheetView.m
//  SpotifyClone
//

#import "SCCreateSheetView.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCToast.h"
#import <Masonry/Masonry.h>

@interface SCCreateSheetView ()
@property (nonatomic, strong) UIView *dimView;
@property (nonatomic, strong) UIView *cardView;
@end

@implementation SCCreateSheetView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        _dimView = [[UIView alloc] init];
        _dimView.backgroundColor = [SCTheme overlayColor];
        _dimView.alpha = 0.0;
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dismiss)];
        [_dimView addGestureRecognizer:tap];
        [self addSubview:_dimView];

        _cardView = [[UIView alloc] init];
        _cardView.backgroundColor = [SCTheme surfaceElevatedColor];
        _cardView.layer.cornerRadius = SCCornerRadiusLarge;
        _cardView.alpha = 0.0;
        [self addSubview:_cardView];

        [_dimView mas_makeConstraints:^(MASConstraintMaker *make) {
            make.edges.equalTo(self);
        }];

        UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[
            [self buildOptionRowWithIcon:@"music.note" title:@"歌单" subtitle:@"创建包含歌曲或单集的歌单" action:@selector(handleCreatePlaylist)],
            [self buildOptionRowWithIcon:@"person.2.fill" title:@"共建歌单" subtitle:@"与好友一起创建歌单（暂未支持）" action:@selector(handleUnsupported)],
            [self buildOptionRowWithIcon:@"circles.hexagonpath" title:@"共享合辑" subtitle:@"将好友的音乐喜好合并为一个歌单（暂未支持）" action:@selector(handleUnsupported)]
        ]];
        stack.axis = UILayoutConstraintAxisVertical;
        stack.spacing = 6.0;
        [_cardView addSubview:stack];

        [stack mas_makeConstraints:^(MASConstraintMaker *make) {
            make.edges.equalTo(_cardView).insets(UIEdgeInsetsMake(12.0, 12.0, 12.0, 12.0));
        }];
    }
    return self;
}

- (UIView *)buildOptionRowWithIcon:(NSString *)iconName title:(NSString *)title subtitle:(NSString *)subtitle action:(SEL)action {
    UIControl *row = [[UIControl alloc] init];
    [row addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];

    UIView *iconCircle = [[UIView alloc] init];
    iconCircle.backgroundColor = [SCTheme cardHighlightColor];
    iconCircle.layer.cornerRadius = 24.0;
    iconCircle.userInteractionEnabled = NO;

    UIImageView *iconView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:iconName]];
    iconView.tintColor = [SCTheme textPrimaryColor];
    iconView.contentMode = UIViewContentModeScaleAspectFit;
    [iconCircle addSubview:iconView];

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.text = title;
    titleLabel.font = [SCTheme bodyBoldFont];
    titleLabel.textColor = [SCTheme textPrimaryColor];

    UILabel *subLabel = [[UILabel alloc] init];
    subLabel.text = subtitle;
    subLabel.font = [SCTheme subheadlineFont];
    subLabel.textColor = [SCTheme textSecondaryColor];

    [row addSubview:iconCircle];
    [row addSubview:titleLabel];
    [row addSubview:subLabel];

    [row mas_makeConstraints:^(MASConstraintMaker *make) {
        make.height.mas_equalTo(64.0);
    }];
    [iconCircle mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(row).offset(6.0);
        make.centerY.equalTo(row);
        make.size.mas_equalTo(CGSizeMake(48.0, 48.0));
    }];
    [iconView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.center.equalTo(iconCircle);
        make.size.mas_equalTo(CGSizeMake(22.0, 22.0));
    }];
    [titleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(iconCircle.mas_right).offset(14.0);
        make.right.equalTo(row).offset(-8.0);
        make.bottom.equalTo(row.mas_centerY).offset(-1.0);
    }];
    [subLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.right.equalTo(titleLabel);
        make.top.equalTo(row.mas_centerY).offset(2.0);
    }];
    return row;
}

- (void)showInView:(UIView *)parentView aboveBottomOffset:(CGFloat)bottomOffset {
    [parentView addSubview:self];
    [self mas_makeConstraints:^(MASConstraintMaker *make) {
        make.edges.equalTo(parentView);
    }];
    [self.cardView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(self).offset(12.0);
        make.right.equalTo(self).offset(-12.0);
        make.bottom.equalTo(self.mas_safeAreaLayoutGuideBottom).offset(-(bottomOffset + 12.0));
    }];
    [parentView layoutIfNeeded];

    self.cardView.transform = CGAffineTransformMakeTranslation(0, 24.0);
    [UIView animateWithDuration:0.22 animations:^{
        self.dimView.alpha = 1.0;
        self.cardView.alpha = 1.0;
        self.cardView.transform = CGAffineTransformIdentity;
    }];
}

- (void)dismiss {
    [UIView animateWithDuration:0.18 animations:^{
        self.dimView.alpha = 0.0;
        self.cardView.alpha = 0.0;
        self.cardView.transform = CGAffineTransformMakeTranslation(0, 16.0);
    } completion:^(BOOL finished) {
        [self removeFromSuperview];
        if (self.onDismiss) self.onDismiss();
    }];
}

- (void)handleCreatePlaylist {
    dispatch_block_t callback = self.onCreatePlaylistTap;
    [self dismiss];
    if (callback) callback();
}

- (void)handleUnsupported {
    [self dismiss];
    [SCToast showMessage:@"该社交歌单功能暂未支持，请选择「歌单」新建"];
}

@end
