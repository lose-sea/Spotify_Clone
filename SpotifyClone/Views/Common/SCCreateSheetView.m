//
//  SCCreateSheetView.m
//  SpotifyClone
//
//  【实现说明】：实现「创建(+)」悬浮深灰菜单的层级搭建、Masonry 一次性约束、弹簧入场/淡出退场动画与防重入保护。
//

#import "SCCreateSheetView.h"
#import "../../Utils/SCTheme.h"
#import <Masonry/Masonry.h>

@interface SCCreateSheetView ()
/// 半透明黑色遮罩视图（点击空白遮罩区域即可关闭菜单）
@property (nonatomic, strong) UIView *dimView;
/// 悬浮深灰圆角内容卡片（承载 4 个纵向选项行）
@property (nonatomic, strong) UIView *cardView;
/// 防重入标志位：避免用户快速连点遮罩/选项或重复调用 dismiss 时多次触发 onDismiss 回调与重叠动画
@property (nonatomic, assign) BOOL isDismissing;
@end

@implementation SCCreateSheetView

#pragma mark - Lifecycle

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor clearColor];

        // 1. 遮罩层初始 alpha=0，入场动画时平滑渐变到 1.0
        _dimView = [[UIView alloc] init];
        _dimView.backgroundColor = [[SCTheme pureBlackColor] colorWithAlphaComponent:0.68];
        _dimView.alpha = 0.0;
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dismiss)];
        [_dimView addGestureRecognizer:tap];
        [self addSubview:_dimView];

        // 2. 悬浮圆角卡片容器（clipsToBounds 裁剪子视图溢出的边角）
        _cardView = [[UIView alloc] init];
        _cardView.backgroundColor = [SCTheme colorWithHex:0x1E1E1E alpha:1.0];
        _cardView.layer.cornerRadius = 18.0;
        _cardView.clipsToBounds = YES;
        _cardView.alpha = 0.0;
        [self addSubview:_cardView];

        // 【Masonry 纪律】：内部子视图约束只在 initWithFrame: 中创建一次，绝不在 layoutSubviews 中重复 mas_makeConstraints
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

#pragma mark - Private Builders

/// 构建单行可点击选项（使用 UIControl 作为行容器以支持 TouchUpInside 响应）
/// @param iconType 图标类型标识（playlist / collab / blend / jam）
/// @param title 主标题（同时写入 accessibilityLabel 便于暂未支持提示回传功能名）
/// @param subtitle 副标题描述
/// @param action 点击触发的 selector
- (UIView *)buildOptionRowWithIconType:(NSString *)iconType
                                 title:(NSString *)title
                              subtitle:(NSString *)subtitle
                                action:(SEL)action {
    UIControl *row = [[UIControl alloc] init];
    row.accessibilityLabel = title;
    [row addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];

    // 圆形图标底座（关闭 userInteractionEnabled 让点击事件直接穿透给外层 UIControl）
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

#pragma mark - Show & Dismiss Animations

/// 将菜单添加到父视图、锚定在 TabBar 上方并执行弹簧入场动画
- (void)showInView:(UIView *)parentView aboveAnchorView:(UIView *)tabBar {
    [parentView addSubview:self];
    // 关键层级控制：把 TabBar 置顶到最前，使遮罩在视觉与手势上止步于 TabBar 顶部，保证底部按钮与白底「×」可点
    [parentView bringSubviewToFront:tabBar];
    // 仅在首次挂载父视图时建立外部锚定约束：遮罩底边贴紧 tabBar.mas_top
    [self mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.left.right.equalTo(parentView);
        make.bottom.equalTo(tabBar.mas_top);
    }];
    [self.cardView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(self).offset(10.0);
        make.right.equalTo(self).offset(-10.0);
        make.bottom.equalTo(self).offset(-10.0);
    }];
    // 强制立即结算 Auto Layout 初始 frame，避免动画块内把初始布局计算过程一起做插值动画
    [parentView layoutIfNeeded];

    // 先下移 22pt 作为弹簧入场起点，再通过阻尼弹簧动画回弹归位（Identity）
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

/// 关闭菜单并执行退场动画（带防重入守卫）
- (void)dismiss {
    // 防重入保护：正在退场时直接忽略后续调用，防止重复触发 onDismiss 或叠加移除动画
    if (self.isDismissing) return;
    self.isDismissing = YES;
    // 先取出并置空 onDismiss，确保回调最多执行一次且尽早解除可能存在的 Block 引用
    dispatch_block_t onDismissCopy = self.onDismiss;
    self.onDismiss = nil;
    if (onDismissCopy) onDismissCopy();

    [UIView animateWithDuration:0.18 animations:^{
        self.dimView.alpha = 0.0;
        self.cardView.alpha = 0.0;
        self.cardView.transform = CGAffineTransformMakeTranslation(0, 16.0);
    } completion:^(BOOL finished) {
        // 动画结束后从父视图彻底移除，释放视图实例及内部子视图
        [self removeFromSuperview];
    }];
}

#pragma mark - Actions

/// 处理「歌单」点击：先用局部变量保留回调，关闭悬浮窗后再执行业务弹窗
- (void)handleCreatePlaylist {
    dispatch_block_t callback = self.onCreatePlaylistTap;
    [self dismiss];
    if (callback) callback();
}

/// 处理暂未支持入口点击：从 accessibilityLabel 读取功能名并回传给宿主展示提示
- (void)handleUnsupportedTap:(UIControl *)sender {
    NSString *name = sender.accessibilityLabel ?: @"该功能";
    void (^callback)(NSString *) = self.onUnsupportedTap;
    [self dismiss];
    if (callback) callback(name);
}

@end
