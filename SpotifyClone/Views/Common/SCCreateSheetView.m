//
//  SCCreateSheetView.m
//  SpotifyClone
//

#import "SCCreateSheetView.h"
#import "../../Utils/SCTheme.h"
#import <Masonry/Masonry.h>

@interface SCCreateSheetView ()
@property (nonatomic, strong) UIView *dimView;
@property (nonatomic, strong) UIView *cardView;
@property (nonatomic, assign) BOOL isDismissing;
@end

@implementation SCCreateSheetView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor clearColor];

        _dimView = [[UIView alloc] init];
        _dimView.backgroundColor = [[SCTheme pureBlackColor] colorWithAlphaComponent:0.68];
        _dimView.alpha = 0.0;
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dismiss)];
        [_dimView addGestureRecognizer:tap];
        [self addSubview:_dimView];

        _cardView = [[UIView alloc] init];
        _cardView.backgroundColor = [SCTheme colorWithHex:0x1E1E1E alpha:1.0];
        _cardView.layer.cornerRadius = 18.0;
        _cardView.clipsToBounds = YES;
        _cardView.alpha = 0.0;
        [self addSubview:_cardView];

        [_dimView mas_makeConstraints:^(MASConstraintMaker *make) {
            make.edges.equalTo(self);
        }];

        // 严格对齐实机截图的 4 个选项（歌单 / 共建歌单 / 共享合辑 / Jam）
        UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[
            [self buildOptionRowWithIconType:@"playlist" title:@"歌单"     subtitle:@"创建包含歌曲或单集的歌单"     action:@selector(handleCreatePlaylist)],
            [self buildOptionRowWithIconType:@"collab"   title:@"共建歌单" subtitle:@"与好友一起创建歌单"           action:@selector(handleUnsupportedTap:)],
            [self buildOptionRowWithIconType:@"blend"    title:@"共享合辑" subtitle:@"将好友的音乐喜好合并为一个歌单" action:@selector(handleUnsupportedTap:)],
            [self buildOptionRowWithIconType:@"jam"      title:@"Jam"      subtitle:@"随时随地一起畅听"             action:@selector(handleUnsupportedTap:)]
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

- (UIView *)buildOptionRowWithIconType:(NSString *)iconType
                                 title:(NSString *)title
                              subtitle:(NSString *)subtitle
                                action:(SEL)action {
    UIControl *row = [[UIControl alloc] init];
    row.accessibilityLabel = title;
    [row addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];

    UIView *iconCircle = [[UIView alloc] init];
    iconCircle.backgroundColor = [SCTheme colorWithHex:0x333333 alpha:1.0];
    iconCircle.layer.cornerRadius = 25.0;
    iconCircle.userInteractionEnabled = NO;

    if ([iconType isEqualToString:@"blend"]) {
        // 1:1 复刻截图「共享合辑」双交叠圆点图标
        UIView *leftDot = [[UIView alloc] init];
        leftDot.backgroundColor = [[SCTheme textPrimaryColor] colorWithAlphaComponent:0.88];
        leftDot.layer.cornerRadius = 7.5;
        UIView *rightDot = [[UIView alloc] init];
        rightDot.backgroundColor = [[SCTheme textSecondaryColor] colorWithAlphaComponent:0.85];
        rightDot.layer.cornerRadius = 7.5;
        [iconCircle addSubview:rightDot];
        [iconCircle addSubview:leftDot];
        [leftDot mas_makeConstraints:^(MASConstraintMaker *make) {
            make.centerX.equalTo(iconCircle).offset(-4.0);
            make.centerY.equalTo(iconCircle).offset(3.0);
            make.size.mas_equalTo(CGSizeMake(15.0, 15.0));
        }];
        [rightDot mas_makeConstraints:^(MASConstraintMaker *make) {
            make.centerX.equalTo(iconCircle).offset(4.0);
            make.centerY.equalTo(iconCircle).offset(-3.0);
            make.size.mas_equalTo(CGSizeMake(15.0, 15.0));
        }];
    } else {
        NSString *symbol = @"music.note";
        if ([iconType isEqualToString:@"collab"]) symbol = @"person.3.fill";
        else if ([iconType isEqualToString:@"jam"]) symbol = @"dot.radiowaves.left.and.right";

        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:20.0 weight:UIImageSymbolWeightMedium];
        UIImageView *iconView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol withConfiguration:cfg]];
        iconView.tintColor = [[SCTheme textPrimaryColor] colorWithAlphaComponent:0.86];
        iconView.contentMode = UIViewContentModeScaleAspectFit;
        [iconCircle addSubview:iconView];
        [iconView mas_makeConstraints:^(MASConstraintMaker *make) {
            make.center.equalTo(iconCircle);
            make.size.mas_equalTo(CGSizeMake(24.0, 24.0));
        }];
    }

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.text = title;
    titleLabel.font = [UIFont systemFontOfSize:16.5 weight:UIFontWeightBold];
    titleLabel.textColor = [SCTheme textPrimaryColor];

    UILabel *subLabel = [[UILabel alloc] init];
    subLabel.text = subtitle;
    subLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightRegular];
    subLabel.textColor = [SCTheme textSecondaryColor];

    [row addSubview:iconCircle];
    [row addSubview:titleLabel];
    [row addSubview:subLabel];

    [row mas_makeConstraints:^(MASConstraintMaker *make) {
        make.height.mas_equalTo(66.0);
    }];
    [iconCircle mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(row).offset(6.0);
        make.centerY.equalTo(row);
        make.size.mas_equalTo(CGSizeMake(50.0, 50.0));
    }];
    [titleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(iconCircle.mas_right).offset(14.0);
        make.right.equalTo(row).offset(-8.0);
        make.bottom.equalTo(row.mas_centerY).offset(-1.0);
    }];
    [subLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.right.equalTo(titleLabel);
        make.top.equalTo(row.mas_centerY).offset(3.0);
    }];
    return row;
}

- (void)showInView:(UIView *)parentView aboveAnchorView:(UIView *)tabBar {
    [parentView addSubview:self];
    [parentView bringSubviewToFront:tabBar];
    [self mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.left.right.equalTo(parentView);
        make.bottom.equalTo(tabBar.mas_top);
    }];
    [self.cardView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(self).offset(10.0);
        make.right.equalTo(self).offset(-10.0);
        make.bottom.equalTo(self).offset(-10.0);
    }];
    [parentView layoutIfNeeded];

    self.cardView.transform = CGAffineTransformMakeTranslation(0, 22.0);
    [UIView animateWithDuration:0.24
                          delay:0
         usingSpringWithDamping:0.9
          initialSpringVelocity:0.4
                        options:UIViewAnimationOptionCurveEaseOut
                     animations:^{
        self.dimView.alpha = 1.0;
        self.cardView.alpha = 1.0;
        self.cardView.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (void)dismiss {
    if (self.isDismissing) return;
    self.isDismissing = YES;
    dispatch_block_t onDismissCopy = self.onDismiss;
    self.onDismiss = nil;
    if (onDismissCopy) onDismissCopy();

    [UIView animateWithDuration:0.18 animations:^{
        self.dimView.alpha = 0.0;
        self.cardView.alpha = 0.0;
        self.cardView.transform = CGAffineTransformMakeTranslation(0, 16.0);
    } completion:^(BOOL finished) {
        [self removeFromSuperview];
    }];
}

- (void)handleCreatePlaylist {
    dispatch_block_t callback = self.onCreatePlaylistTap;
    [self dismiss];
    if (callback) callback();
}

- (void)handleUnsupportedTap:(UIControl *)sender {
    NSString *name = sender.accessibilityLabel ?: @"该功能";
    void (^callback)(NSString *) = self.onUnsupportedTap;
    [self dismiss];
    if (callback) callback(name);
}

@end
