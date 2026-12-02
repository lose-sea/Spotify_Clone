//
//  SCLoginWelcomeViewController.m
//  SpotifyClone
//

#import "SCLoginWelcomeViewController.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCToast.h"
#import <Masonry/Masonry.h>

@interface SCLoginWelcomeViewController ()

@property (nonatomic, strong) UIImageView *heroImageView;
@property (nonatomic, strong) CAGradientLayer *heroGradientLayer;

@end

@implementation SCLoginWelcomeViewController

- (UIStatusBarStyle)preferredStatusBarStyle {
    return UIStatusBarStyleLightContent;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme backgroundColor];
    [self setupHeroBackground];
    [self setupContentViews];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    // CALayer 不参与 Auto Layout，必须在 viewDidLayoutSubviews 中同步更新渐变层 frame
    self.heroGradientLayer.frame = self.heroImageView.bounds;
}

#pragma mark - UI Setup

- (void)setupHeroBackground {
    self.heroImageView = [[UIImageView alloc] initWithImage:[UIImage imageNamed:@"login_hero_bg"]];
    self.heroImageView.contentMode = UIViewContentModeScaleAspectFill;
    self.heroImageView.clipsToBounds = YES;
    self.heroImageView.backgroundColor = [SCTheme colorWithHex:0x2B1447 alpha:1.0];
    [self.view addSubview:self.heroImageView];

    self.heroGradientLayer = [CAGradientLayer layer];
    self.heroGradientLayer.colors = @[
        (id)[UIColor clearColor].CGColor,
        (id)[[SCTheme backgroundColor] colorWithAlphaComponent:0.28].CGColor,
        (id)[[SCTheme backgroundColor] colorWithAlphaComponent:0.88].CGColor,
        (id)[SCTheme backgroundColor].CGColor
    ];
    self.heroGradientLayer.locations = @[@0.0, @0.45, @0.80, @1.0];
    self.heroGradientLayer.startPoint = CGPointMake(0.5, 0.0);
    self.heroGradientLayer.endPoint = CGPointMake(0.5, 1.0);
    [self.heroImageView.layer addSublayer:self.heroGradientLayer];

    [self.heroImageView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.left.right.equalTo(self.view);
        make.height.equalTo(self.view.mas_height).multipliedBy(0.52);
    }];
}

- (void)setupContentViews {
    // 1. 底部游客入口（锚定安全区底部，反向向上排布，确保各尺寸 iPhone 一屏完整不遮挡）
    UIButton *guestButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [guestButton setTitle:@"以游客身份继续" forState:UIControlStateNormal];
    [guestButton setTitleColor:[SCTheme textSecondaryColor] forState:UIControlStateNormal];
    guestButton.titleLabel.font = [SCTheme subheadlineBoldFont];
    [guestButton addTarget:self action:@selector(handleGuestTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:guestButton];

    [guestButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.centerX.equalTo(self.view);
        make.bottom.equalTo(self.view.mas_safeAreaLayoutGuideBottom).offset(-12.0);
        make.height.mas_equalTo(44.0);
    }];

    // 2. 第三方圆形占位入口（Google / Apple / Facebook，点击均提示暂未支持）
    UIStackView *socialStack = [[UIStackView alloc] initWithArrangedSubviews:@[
        [self buildSocialButtonWithTag:101],
        [self buildSocialButtonWithTag:102],
        [self buildSocialButtonWithTag:103]
    ]];
    socialStack.axis = UILayoutConstraintAxisHorizontal;
    socialStack.alignment = UIStackViewAlignmentCenter;
    socialStack.distribution = UIStackViewDistributionEqualSpacing;
    socialStack.spacing = 28.0;
    [self.view addSubview:socialStack];

    [socialStack mas_makeConstraints:^(MASConstraintMaker *make) {
        make.centerX.equalTo(self.view);
        make.bottom.equalTo(guestButton.mas_top).offset(-18.0);
        make.height.mas_equalTo(48.0);
    }];

    // 3. 分隔线「或」
    UIView *dividerRow = [self buildDividerView];
    [self.view addSubview:dividerRow];
    [dividerRow mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(self.view.mas_safeAreaLayoutGuideLeft).offset(28.0);
        make.right.equalTo(self.view.mas_safeAreaLayoutGuideRight).offset(-28.0);
        make.bottom.equalTo(socialStack.mas_top).offset(-20.0);
        make.height.mas_equalTo(20.0);
    }];

    // 4. 次按钮「免费注册」（描边胶囊）
    UIButton *registerButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [registerButton setTitle:@"免费注册" forState:UIControlStateNormal];
    [registerButton setTitleColor:[SCTheme textPrimaryColor] forState:UIControlStateNormal];
    registerButton.titleLabel.font = [SCTheme bodyBoldFont];
    registerButton.backgroundColor = [UIColor clearColor];
    registerButton.layer.cornerRadius = 25.0;
    registerButton.layer.borderWidth = 1.0;
    registerButton.layer.borderColor = [SCTheme textMutedColor].CGColor;
    [registerButton addTarget:self action:@selector(handleRegisterTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:registerButton];

    [registerButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(self.view.mas_safeAreaLayoutGuideLeft).offset(24.0);
        make.right.equalTo(self.view.mas_safeAreaLayoutGuideRight).offset(-24.0);
        make.bottom.equalTo(dividerRow.mas_top).offset(-20.0);
        make.height.mas_equalTo(50.0);
    }];

    // 5. 主按钮「登录」（Spotify 品牌绿胶囊）
    UIButton *loginButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [loginButton setTitle:@"登录" forState:UIControlStateNormal];
    [loginButton setTitleColor:[SCTheme pureBlackColor] forState:UIControlStateNormal];
    loginButton.titleLabel.font = [SCTheme bodyBoldFont];
    loginButton.backgroundColor = [SCTheme brandGreenColor];
    loginButton.layer.cornerRadius = 25.0;
    [loginButton addTarget:self action:@selector(handleLoginTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:loginButton];

    [loginButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.right.height.equalTo(registerButton);
        make.bottom.equalTo(registerButton.mas_top).offset(-12.0);
    }];

    // 6. 大标语（叠加在暗紫渐变下沿，对应图 2 左对齐醒目白字）
    UILabel *headlineLabel = [[UILabel alloc] init];
    headlineLabel.text = @"海量曲库，\n畅听无界。";
    headlineLabel.textColor = [SCTheme textPrimaryColor];
    headlineLabel.font = [SCTheme heroTitleFont];
    headlineLabel.numberOfLines = 2;
    [self.view addSubview:headlineLabel];

    [headlineLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.right.equalTo(loginButton);
        make.bottom.equalTo(loginButton.mas_top).offset(-28.0);
    }];
}

- (UIView *)buildDividerView {
    UIView *container = [[UIView alloc] init];

    UILabel *orLabel = [[UILabel alloc] init];
    orLabel.text = @"或";
    orLabel.textColor = [SCTheme textMutedColor];
    orLabel.font = [SCTheme subheadlineFont];
    [container addSubview:orLabel];

    UIView *leftLine = [[UIView alloc] init];
    leftLine.backgroundColor = [SCTheme separatorColor];
    [container addSubview:leftLine];

    UIView *rightLine = [[UIView alloc] init];
    rightLine.backgroundColor = [SCTheme separatorColor];
    [container addSubview:rightLine];

    [orLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.center.equalTo(container);
    }];
    [leftLine mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.centerY.equalTo(container);
        make.right.equalTo(orLabel.mas_left).offset(-12.0);
        make.height.mas_equalTo(0.5);
    }];
    [rightLine mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.centerY.equalTo(container);
        make.left.equalTo(orLabel.mas_right).offset(12.0);
        make.height.mas_equalTo(0.5);
    }];

    return container;
}

- (UIButton *)buildSocialButtonWithTag:(NSInteger)tag {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.tag = tag;
    button.layer.cornerRadius = 24.0;
    button.clipsToBounds = YES;
    [button addTarget:self action:@selector(handleSocialTapped:) forControlEvents:UIControlEventTouchUpInside];

    if (tag == 101) {
        // Google 圆形按钮
        button.backgroundColor = [SCTheme textPrimaryColor];
        [button setTitle:@"G" forState:UIControlStateNormal];
        [button setTitleColor:[SCTheme colorWithHex:0xEA4335 alpha:1.0] forState:UIControlStateNormal];
        button.titleLabel.font = [UIFont systemFontOfSize:22.0 weight:UIFontWeightHeavy];
    } else if (tag == 102) {
        // Apple 圆形按钮（使用系统 SF Symbol apple.logo）
        button.backgroundColor = [SCTheme textPrimaryColor];
        UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:20.0 weight:UIImageSymbolWeightMedium];
        [button setImage:[UIImage systemImageNamed:@"apple.logo" withConfiguration:config] forState:UIControlStateNormal];
        button.tintColor = [SCTheme pureBlackColor];
    } else {
        // Facebook 圆形按钮
        button.backgroundColor = [SCTheme colorWithHex:0x1877F2 alpha:1.0];
        [button setTitle:@"f" forState:UIControlStateNormal];
        [button setTitleColor:[SCTheme textPrimaryColor] forState:UIControlStateNormal];
        button.titleLabel.font = [UIFont systemFontOfSize:24.0 weight:UIFontWeightHeavy];
    }

    [button mas_makeConstraints:^(MASConstraintMaker *make) {
        make.size.mas_equalTo(CGSizeMake(48.0, 48.0));
    }];
    return button;
}

#pragma mark - Actions

- (void)handleLoginTapped {
    if (self.onEmailLoginTap) {
        self.onEmailLoginTap();
    }
}

- (void)handleRegisterTapped {
    if (self.onRegisterTap) {
        self.onRegisterTap();
    }
}

- (void)handleGuestTapped {
    if (self.onGuestContinueTap) {
        self.onGuestContinueTap();
    }
}

- (void)handleSocialTapped:(UIButton *)sender {
    NSString *provider = @"第三方";
    if (sender.tag == 101) {
        provider = @"Google";
    } else if (sender.tag == 102) {
        provider = @"Apple";
    } else if (sender.tag == 103) {
        provider = @"Facebook";
    }
    [SCToast showMessage:[NSString stringWithFormat:@"%@ 登录暂未支持，请使用邮箱或游客模式", provider]];
}

@end
