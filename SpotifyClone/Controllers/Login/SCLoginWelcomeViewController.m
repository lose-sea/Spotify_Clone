//
//  SCLoginWelcomeViewController.m
//  SpotifyClone
//

#import "SCLoginWelcomeViewController.h"
#import "../../Managers/SCUserManager.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCToast.h"
#import <Masonry/Masonry.h>

@interface SCLoginWelcomeViewController () <UITextFieldDelegate>

@property (nonatomic, strong) CAGradientLayer *bgGradientLayer;
@property (nonatomic, strong) UIScrollView *scrollView;
@property (nonatomic, strong) UIView *cardView;

// 顶部「登录 / 注册」切换栏 + 绿色短指示条
@property (nonatomic, strong) UIButton *loginTabButton;
@property (nonatomic, strong) UIButton *registerTabButton;
@property (nonatomic, strong) UIView *tabIndicatorView;
@property (nonatomic, strong) MASConstraint *indicatorLoginConstraint;
@property (nonatomic, strong) MASConstraint *indicatorRegisterConstraint;
@property (nonatomic, assign) BOOL isRegisterMode;

// 表单输入框（注册态动态展开确认密码与选填邮箱）
@property (nonatomic, strong) UIStackView *fieldsStackView;
@property (nonatomic, strong) UITextField *usernameField;
@property (nonatomic, strong) UITextField *passwordField;
@property (nonatomic, strong) UITextField *confirmPasswordField;
@property (nonatomic, strong) UITextField *emailField;
@property (nonatomic, strong) UIButton *togglePasswordButton;
@property (nonatomic, strong) UILabel *errorLabel;
@property (nonatomic, strong) UIButton *submitButton;
@property (nonatomic, strong) UIButton *demoLoginButton;
@property (nonatomic, strong) UIActivityIndicatorView *demoSpinner;
@property (nonatomic, assign) BOOL isDemoLoading;

@end

@implementation SCLoginWelcomeViewController

- (UIStatusBarStyle)preferredStatusBarStyle {
    return UIStatusBarStyleLightContent;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme backgroundColor];
    [self setupBackgroundGradient];
    [self setupUI];
    [self updateModeUIAnimated:NO];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.bgGradientLayer.frame = self.view.bounds;
}

#pragma mark - 顶部 Spotify 深翠绿微光渐变

- (void)setupBackgroundGradient {
    self.bgGradientLayer = [CAGradientLayer layer];
    self.bgGradientLayer.startPoint = CGPointMake(0.5, 0.0);
    self.bgGradientLayer.endPoint = CGPointMake(0.5, 0.55);
    self.bgGradientLayer.colors = @[
        (id)[SCTheme colorWithHex:0x0B381F alpha:1.0].CGColor,
        (id)[SCTheme backgroundColor].CGColor
    ];
    [self.view.layer insertSublayer:self.bgGradientLayer atIndex:0];
}

#pragma mark - UI 搭建（参考 Spotify_MusicPlayer 单页卡片式设计）

- (void)setupUI {
    self.scrollView = [[UIScrollView alloc] init];
    self.scrollView.showsVerticalScrollIndicator = NO;
    self.scrollView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    [self.view addSubview:self.scrollView];

    UIView *contentView = [[UIView alloc] init];
    [self.scrollView addSubview:contentView];

    UITapGestureRecognizer *tapBlank = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dismissKeyboard)];
    tapBlank.cancelsTouchesInView = NO;
    [contentView addGestureRecognizer:tapBlank];

    // 1. 顶部原版 Spotify 绿色声波 Logo + 标题 + 副标题
    UIImageView *logoView = [[UIImageView alloc] initWithImage:[UIImage imageNamed:@"SpotifyLogo"]];
    logoView.contentMode = UIViewContentModeScaleAspectFit;
    [contentView addSubview:logoView];

    UILabel *appTitleLabel = [[UILabel alloc] init];
    appTitleLabel.text = @"Spotify";
    appTitleLabel.font = [UIFont systemFontOfSize:32.0 weight:UIFontWeightHeavy];
    appTitleLabel.textColor = [SCTheme textPrimaryColor];
    appTitleLabel.textAlignment = NSTextAlignmentCenter;
    [contentView addSubview:appTitleLabel];

    UILabel *subtitleLabel = [[UILabel alloc] init];
    subtitleLabel.text = @"你的随身音乐宇宙";
    subtitleLabel.font = [UIFont systemFontOfSize:14.5 weight:UIFontWeightRegular];
    subtitleLabel.textColor = [SCTheme textSecondaryColor];
    subtitleLabel.textAlignment = NSTextAlignmentCenter;
    [contentView addSubview:subtitleLabel];

    // 2. 居中大圆角登录/注册卡片
    self.cardView = [[UIView alloc] init];
    self.cardView.backgroundColor = [SCTheme surfaceElevatedColor];
    self.cardView.layer.cornerRadius = 20.0;
    self.cardView.layer.borderWidth = 0.8;
    self.cardView.layer.borderColor = [SCTheme separatorColor].CGColor;
    [contentView addSubview:self.cardView];

    // 2a. 顶部「登录 / 注册」双 Tab + 绿色短指示条
    UIView *tabHeader = [[UIView alloc] init];
    [self.cardView addSubview:tabHeader];

    self.loginTabButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.loginTabButton setTitle:@"登录" forState:UIControlStateNormal];
    self.loginTabButton.titleLabel.font = [UIFont systemFontOfSize:17.0 weight:UIFontWeightBold];
    [self.loginTabButton addTarget:self action:@selector(switchToLoginMode) forControlEvents:UIControlEventTouchUpInside];
    [tabHeader addSubview:self.loginTabButton];

    self.registerTabButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.registerTabButton setTitle:@"注册" forState:UIControlStateNormal];
    self.registerTabButton.titleLabel.font = [UIFont systemFontOfSize:17.0 weight:UIFontWeightBold];
    [self.registerTabButton addTarget:self action:@selector(switchToRegisterMode) forControlEvents:UIControlEventTouchUpInside];
    [tabHeader addSubview:self.registerTabButton];

    self.tabIndicatorView = [[UIView alloc] init];
    self.tabIndicatorView.backgroundColor = [SCTheme brandGreenColor];
    self.tabIndicatorView.layer.cornerRadius = 1.5;
    [tabHeader addSubview:self.tabIndicatorView];

    // 2b. 表单输入区域（UIStackView 自动根据注册/登录态展开或收起）
    self.usernameField = [self buildFieldWithIcon:@"person"
                                      placeholder:@"用户名（3-20 位字母、数字或下划线）"
                                           secure:NO
                                     keyboardType:UIKeyboardTypeASCIICapable
                                    returnKeyType:UIReturnKeyNext];

    self.passwordField = [self buildFieldWithIcon:@"lock"
                                      placeholder:@"密码（至少 6 位）"
                                           secure:YES
                                     keyboardType:UIKeyboardTypeDefault
                                    returnKeyType:UIReturnKeyDone];
    self.togglePasswordButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.togglePasswordButton setImage:[UIImage systemImageNamed:@"eye.slash"] forState:UIControlStateNormal];
    self.togglePasswordButton.tintColor = [SCTheme textSecondaryColor];
    self.togglePasswordButton.frame = CGRectMake(0, 0, 44.0, 44.0);
    [self.togglePasswordButton addTarget:self action:@selector(handleTogglePasswordVisibility) forControlEvents:UIControlEventTouchUpInside];
    self.passwordField.rightView = self.togglePasswordButton;
    self.passwordField.rightViewMode = UITextFieldViewModeAlways;

    self.confirmPasswordField = [self buildFieldWithIcon:@"lock.rotation"
                                             placeholder:@"再次确认密码"
                                                  secure:YES
                                            keyboardType:UIKeyboardTypeDefault
                                           returnKeyType:UIReturnKeyNext];

    self.emailField = [self buildFieldWithIcon:@"envelope"
                                   placeholder:@"邮箱（选填）"
                                        secure:NO
                                  keyboardType:UIKeyboardTypeEmailAddress
                                 returnKeyType:UIReturnKeyDone];

    self.fieldsStackView = [[UIStackView alloc] initWithArrangedSubviews:@[
        self.usernameField,
        self.passwordField,
        self.confirmPasswordField,
        self.emailField
    ]];
    self.fieldsStackView.axis = UILayoutConstraintAxisVertical;
    self.fieldsStackView.spacing = 12.0;
    [self.cardView addSubview:self.fieldsStackView];

    // 2c. 行内错误提示
    self.errorLabel = [[UILabel alloc] init];
    self.errorLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightMedium];
    self.errorLabel.textColor = [SCTheme errorColor];
    self.errorLabel.numberOfLines = 0;
    self.errorLabel.hidden = YES;
    [self.cardView addSubview:self.errorLabel];

    // 2d. 品牌绿全圆角主提交按钮
    self.submitButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.submitButton.backgroundColor = [SCTheme brandGreenColor];
    [self.submitButton setTitleColor:[SCTheme pureBlackColor] forState:UIControlStateNormal];
    self.submitButton.titleLabel.font = [UIFont systemFontOfSize:16.5 weight:UIFontWeightBold];
    self.submitButton.layer.cornerRadius = 25.0;
    [self.submitButton addTarget:self action:@selector(handleSubmitTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.cardView addSubview:self.submitButton];

    // 2e. 「其他登录方式」分隔行
    UIView *dividerRow = [self buildOtherLoginDivider];
    [self.cardView addSubview:dividerRow];

    // 2f. Apple / Google 横排 2 个胶囊占位按钮
    UIStackView *oauthStack = [[UIStackView alloc] initWithArrangedSubviews:@[
        [self buildOAuthPillWithTitle:@"Apple" iconName:@"apple.logo" iconColor:[SCTheme textPrimaryColor]],
        [self buildOAuthPillWithTitle:@"Google" iconName:@"g.circle.fill" iconColor:[SCTheme colorWithHex:0x4285F4 alpha:1.0]],
    ]];
    oauthStack.axis = UILayoutConstraintAxisHorizontal;
    oauthStack.distribution = UIStackViewDistributionFillEqually;
    oauthStack.spacing = 10.0;
    [self.cardView addSubview:oauthStack];

    // 2g. 演示账号一键登录入口（与游客登录等大，WCDB 固定演示账号）
    self.demoLoginButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.demoLoginButton.backgroundColor = [SCTheme cardColor];
    self.demoLoginButton.layer.cornerRadius = 22.0;
    self.demoLoginButton.layer.borderWidth = 0.8;
    self.demoLoginButton.layer.borderColor = [[SCTheme brandGreenColor] colorWithAlphaComponent:0.45].CGColor;
    [self.demoLoginButton setImage:[UIImage systemImageNamed:@"sparkles"] forState:UIControlStateNormal];
    [self.demoLoginButton setTitle:@"  演示账号一键登录" forState:UIControlStateNormal];
    [self.demoLoginButton setTitleColor:[SCTheme textPrimaryColor] forState:UIControlStateNormal];
    self.demoLoginButton.tintColor = [SCTheme brandGreenColor];
    self.demoLoginButton.titleLabel.font = [UIFont systemFontOfSize:14.5 weight:UIFontWeightSemibold];
    [self.demoLoginButton addTarget:self action:@selector(handleDemoLoginTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.cardView addSubview:self.demoLoginButton];

    self.demoSpinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    self.demoSpinner.color = [SCTheme brandGreenColor];
    self.demoSpinner.hidesWhenStopped = YES;
    self.demoSpinner.userInteractionEnabled = NO;
    [self.demoLoginButton addSubview:self.demoSpinner];

    // 2h. 游客登录入口（WCDB 固定 guest 账户，退出后保留数据）
    UIButton *guestButton = [UIButton buttonWithType:UIButtonTypeSystem];
    guestButton.backgroundColor = [SCTheme cardColor];
    guestButton.layer.cornerRadius = 22.0;
    [guestButton setImage:[UIImage systemImageNamed:@"person.circle"] forState:UIControlStateNormal];
    [guestButton setTitle:@"  游客登录" forState:UIControlStateNormal];
    [guestButton setTitleColor:[SCTheme textPrimaryColor] forState:UIControlStateNormal];
    guestButton.tintColor = [SCTheme brandGreenColor];
    guestButton.titleLabel.font = [UIFont systemFontOfSize:14.5 weight:UIFontWeightSemibold];
    [guestButton addTarget:self action:@selector(handleGuestLoginTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.cardView addSubview:guestButton];

    // Masonry 布局
    [self.scrollView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.edges.equalTo(self.view);
    }];

    [contentView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.edges.equalTo(self.scrollView);
        make.width.equalTo(self.scrollView);
    }];

    [logoView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(contentView.mas_safeAreaLayoutGuideTop).offset(28.0);
        make.centerX.equalTo(contentView);
        make.size.mas_equalTo(CGSizeMake(68.0, 68.0));
    }];

    [appTitleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(logoView.mas_bottom).offset(12.0);
        make.centerX.equalTo(contentView);
    }];

    [subtitleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(appTitleLabel.mas_bottom).offset(6.0);
        make.centerX.equalTo(contentView);
    }];

    [self.cardView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(subtitleLabel.mas_bottom).offset(24.0);
        make.left.equalTo(contentView).offset(18.0);
        make.right.equalTo(contentView).offset(-18.0);
        make.bottom.equalTo(contentView).offset(-32.0);
    }];

    [tabHeader mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.cardView).offset(14.0);
        make.left.right.equalTo(self.cardView);
        make.height.mas_equalTo(42.0);
    }];

    [self.loginTabButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.top.bottom.equalTo(tabHeader);
        make.width.equalTo(tabHeader).multipliedBy(0.5);
    }];

    [self.registerTabButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.top.bottom.equalTo(tabHeader);
        make.width.equalTo(tabHeader).multipliedBy(0.5);
    }];

    [self.tabIndicatorView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.bottom.equalTo(tabHeader);
        make.width.mas_equalTo(28.0);
        make.height.mas_equalTo(3.0);
        self.indicatorLoginConstraint = make.centerX.equalTo(self.loginTabButton);
    }];
    [self.tabIndicatorView mas_makeConstraints:^(MASConstraintMaker *make) {
        self.indicatorRegisterConstraint = make.centerX.equalTo(self.registerTabButton);
    }];
    [self.indicatorRegisterConstraint uninstall];

    [self.fieldsStackView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(tabHeader.mas_bottom).offset(18.0);
        make.left.equalTo(self.cardView).offset(18.0);
        make.right.equalTo(self.cardView).offset(-18.0);
    }];

    [self.errorLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.fieldsStackView.mas_bottom).offset(8.0);
        make.left.right.equalTo(self.fieldsStackView);
    }];

    [self.submitButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.errorLabel.mas_bottom).offset(14.0);
        make.left.right.equalTo(self.fieldsStackView);
        make.height.mas_equalTo(50.0);
    }];

    [dividerRow mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.submitButton.mas_bottom).offset(20.0);
        make.left.right.equalTo(self.fieldsStackView);
        make.height.mas_equalTo(20.0);
    }];

    [oauthStack mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(dividerRow.mas_bottom).offset(14.0);
        make.left.right.equalTo(self.fieldsStackView);
        make.height.mas_equalTo(42.0);
    }];

    [self.demoLoginButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(oauthStack.mas_bottom).offset(14.0);
        make.left.right.equalTo(self.fieldsStackView);
        make.height.mas_equalTo(44.0);
    }];

    [self.demoSpinner mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(self.demoLoginButton).offset(-16.0);
        make.centerY.equalTo(self.demoLoginButton);
    }];

    [guestButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.demoLoginButton.mas_bottom).offset(10.0);
        make.left.right.equalTo(self.fieldsStackView);
        make.height.mas_equalTo(44.0);
        make.bottom.equalTo(self.cardView).offset(-18.0);
    }];
}

- (UITextField *)buildFieldWithIcon:(NSString *)iconName
                        placeholder:(NSString *)placeholder
                             secure:(BOOL)secure
                       keyboardType:(UIKeyboardType)keyboardType
                      returnKeyType:(UIReturnKeyType)returnKeyType {
    UITextField *field = [[UITextField alloc] init];
    field.backgroundColor = [SCTheme cardColor];
    field.textColor = [SCTheme textPrimaryColor];
    field.tintColor = [SCTheme brandGreenColor];
    field.font = [UIFont systemFontOfSize:14.5];
    field.layer.cornerRadius = 10.0;
    field.layer.borderWidth = 0.8;
    field.layer.borderColor = [SCTheme separatorColor].CGColor;
    field.autocapitalizationType = UITextAutocapitalizationTypeNone;
    field.autocorrectionType = UITextAutocorrectionTypeNo;
    field.secureTextEntry = secure;
    field.keyboardType = keyboardType;
    field.returnKeyType = returnKeyType;
    field.delegate = self;
    field.attributedPlaceholder = [[NSAttributedString alloc] initWithString:placeholder
                                                                  attributes:@{
        NSForegroundColorAttributeName: [SCTheme textSecondaryColor]
    }];

    UIView *leftWrap = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 40.0, 48.0)];
    UIImageView *iconView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:iconName]];
    iconView.tintColor = [SCTheme textSecondaryColor];
    iconView.contentMode = UIViewContentModeScaleAspectFit;
    iconView.frame = CGRectMake(12.0, 15.0, 18.0, 18.0);
    [leftWrap addSubview:iconView];
    field.leftView = leftWrap;
    field.leftViewMode = UITextFieldViewModeAlways;

    [field mas_makeConstraints:^(MASConstraintMaker *make) {
        make.height.mas_equalTo(48.0);
    }];
    return field;
}

- (UIView *)buildOtherLoginDivider {
    UIView *row = [[UIView alloc] init];
    UIView *leftLine = [[UIView alloc] init];
    leftLine.backgroundColor = [SCTheme separatorColor];
    UIView *rightLine = [[UIView alloc] init];
    rightLine.backgroundColor = [SCTheme separatorColor];

    UILabel *text = [[UILabel alloc] init];
    text.text = @"其他登录方式";
    text.font = [UIFont systemFontOfSize:12.0];
    text.textColor = [SCTheme textSecondaryColor];

    [row addSubview:leftLine];
    [row addSubview:text];
    [row addSubview:rightLine];

    [text mas_makeConstraints:^(MASConstraintMaker *make) {
        make.center.equalTo(row);
    }];
    [leftLine mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(row);
        make.right.equalTo(text.mas_left).offset(-10.0);
        make.centerY.equalTo(row);
        make.height.mas_equalTo(0.5);
    }];
    [rightLine mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(row);
        make.left.equalTo(text.mas_right).offset(10.0);
        make.centerY.equalTo(row);
        make.height.mas_equalTo(0.5);
    }];
    return row;
}

- (UIButton *)buildOAuthPillWithTitle:(NSString *)title iconName:(NSString *)iconName iconColor:(UIColor *)iconColor {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    btn.backgroundColor = [SCTheme cardColor];
    btn.layer.cornerRadius = 21.0;
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:14.0 weight:UIImageSymbolWeightMedium];
    [btn setImage:[UIImage systemImageNamed:iconName withConfiguration:cfg] forState:UIControlStateNormal];
    [btn setTitle:[NSString stringWithFormat:@" %@", title] forState:UIControlStateNormal];
    [btn setTitleColor:[SCTheme textPrimaryColor] forState:UIControlStateNormal];
    btn.tintColor = iconColor;
    btn.titleLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightSemibold];
    btn.titleLabel.adjustsFontSizeToFitWidth = YES;
    btn.titleLabel.minimumScaleFactor = 0.85;
    btn.accessibilityLabel = title;
    [btn addTarget:self action:@selector(handleOAuthPlaceholderTapped:) forControlEvents:UIControlEventTouchUpInside];
    return btn;
}

#pragma mark - 单页切换「登录 / 注册」模式

- (void)switchToLoginMode {
    if (!self.isRegisterMode) return;
    self.isRegisterMode = NO;
    [self updateModeUIAnimated:YES];
}

- (void)switchToRegisterMode {
    if (self.isRegisterMode) return;
    self.isRegisterMode = YES;
    [self updateModeUIAnimated:YES];
}

- (void)updateModeUIAnimated:(BOOL)animated {
    self.errorLabel.hidden = YES;
    self.passwordField.returnKeyType = self.isRegisterMode ? UIReturnKeyNext : UIReturnKeyDone;
    [self.submitButton setTitle:(self.isRegisterMode ? @"注册并登录" : @"登录") forState:UIControlStateNormal];

    [self.loginTabButton setTitleColor:(self.isRegisterMode ? [SCTheme textSecondaryColor] : [SCTheme textPrimaryColor])
                              forState:UIControlStateNormal];
    [self.registerTabButton setTitleColor:(self.isRegisterMode ? [SCTheme textPrimaryColor] : [SCTheme textSecondaryColor])
                                 forState:UIControlStateNormal];

    void (^changes)(void) = ^{
        self.confirmPasswordField.hidden = !self.isRegisterMode;
        self.emailField.hidden = !self.isRegisterMode;

        if (self.isRegisterMode) {
            [self.indicatorLoginConstraint uninstall];
            [self.indicatorRegisterConstraint install];
        } else {
            [self.indicatorRegisterConstraint uninstall];
            [self.indicatorLoginConstraint install];
        }
        [self.view layoutIfNeeded];
    };

    if (animated) {
        [UIView animateWithDuration:0.25
                              delay:0
             usingSpringWithDamping:0.9
              initialSpringVelocity:0.5
                            options:UIViewAnimationOptionCurveEaseInOut
                         animations:changes
                         completion:nil];
    } else {
        changes();
    }
}

#pragma mark - 表单提交与 WCDB 账号校验

- (void)handleSubmitTapped {
    [self dismissKeyboard];

    NSString *username = [self.usernameField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
    NSString *password = self.passwordField.text ?: @"";

    self.submitButton.enabled = NO;
    __weak typeof(self) weakSelf = self;

    if (self.isRegisterMode) {
        NSString *confirm = self.confirmPasswordField.text ?: @"";
        if (![password isEqualToString:confirm]) {
            self.submitButton.enabled = YES;
            [self showError:@"两次输入的密码不一致"];
            return;
        }
        NSString *email = self.emailField.text ?: @"";
        [[SCUserManager sharedManager] registerWithUsername:username
                                                   password:password
                                                      email:email
                                                 completion:^(SCUserModel * _Nullable user, NSString * _Nullable errorMessage) {
            weakSelf.submitButton.enabled = YES;
            if (errorMessage || !user) {
                [weakSelf showError:errorMessage ?: @"注册失败"];
                return;
            }
            weakSelf.errorLabel.hidden = YES;
            if (weakSelf.onAuthSuccess) {
                weakSelf.onAuthSuccess(user, YES);
            }
        }];
    } else {
        [[SCUserManager sharedManager] loginWithUsername:username
                                                password:password
                                              completion:^(SCUserModel * _Nullable user, NSString * _Nullable errorMessage) {
            weakSelf.submitButton.enabled = YES;
            if (errorMessage || !user) {
                [weakSelf showError:errorMessage ?: @"登录失败"];
                return;
            }
            weakSelf.errorLabel.hidden = YES;
            if (weakSelf.onAuthSuccess) {
                weakSelf.onAuthSuccess(user, NO);
            }
        }];
    }
}

- (void)handleDemoLoginTapped {
    if (self.isDemoLoading) return;
    [self dismissKeyboard];
    self.errorLabel.hidden = YES;
    self.isDemoLoading = YES;
    self.demoLoginButton.enabled = NO;
    [self.demoSpinner startAnimating];

    __weak typeof(self) weakSelf = self;
    [[SCUserManager sharedManager] loginAsDemoAccountWithCompletion:^(SCUserModel * _Nullable user, NSString * _Nullable errorMessage) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        strongSelf.isDemoLoading = NO;
        strongSelf.demoLoginButton.enabled = YES;
        [strongSelf.demoSpinner stopAnimating];

        if (errorMessage || !user) {
            [strongSelf showError:errorMessage ?: @"演示账号登录失败"];
            return;
        }
        if (strongSelf.onAuthSuccess) {
            strongSelf.onAuthSuccess(user, NO);
        }
    }];
}

- (void)handleGuestLoginTapped {
    [self dismissKeyboard];
    if (self.onGuestContinueTap) {
        self.onGuestContinueTap();
    }
}

- (void)handleOAuthPlaceholderTapped:(UIButton *)sender {
    NSString *provider = sender.accessibilityLabel ?: @"第三方";
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"%@ 登录", provider]
                                                                   message:@"当前本地学习项目未接入真实第三方 OAuth 授权，请使用上方用户名密码登录/注册，或点击「演示账号一键登录」/「游客登录」。"
                                                            preferredStyle:UIAlertControllerStyleAlert];
    alert.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)handleTogglePasswordVisibility {
    BOOL wasFirstResponder = self.passwordField.isFirstResponder;
    self.passwordField.secureTextEntry = !self.passwordField.secureTextEntry;
    NSString *icon = self.passwordField.secureTextEntry ? @"eye.slash" : @"eye";
    [self.togglePasswordButton setImage:[UIImage systemImageNamed:icon] forState:UIControlStateNormal];
    if (wasFirstResponder) {
        NSString *currentText = self.passwordField.text;
        self.passwordField.text = @"";
        self.passwordField.text = currentText;
    }
}

- (void)showError:(NSString *)message {
    self.errorLabel.text = message;
    self.errorLabel.hidden = NO;
}

- (void)dismissKeyboard {
    [self.view endEditing:YES];
}

#pragma mark - UITextFieldDelegate

- (void)textFieldDidBeginEditing:(UITextField *)textField {
    textField.layer.borderColor = [SCTheme textSecondaryColor].CGColor;
    self.errorLabel.hidden = YES;
}

- (void)textFieldDidEndEditing:(UITextField *)textField {
    textField.layer.borderColor = [SCTheme separatorColor].CGColor;
}

- (BOOL)textField:(UITextField *)textField shouldChangeCharactersInRange:(NSRange)range replacementString:(NSString *)string {
    if (textField == self.usernameField && string.length > 0) {
        NSCharacterSet *allowed = [NSCharacterSet characterSetWithCharactersInString:@"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_"];
        if ([string rangeOfCharacterFromSet:[allowed invertedSet]].location != NSNotFound) {
            [self showError:@"用户名只能输入英文字母、数字或下划线"];
            return NO;
        }
    }
    self.errorLabel.hidden = YES;
    return YES;
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    if (textField == self.usernameField) {
        [self.passwordField becomeFirstResponder];
    } else if (textField == self.passwordField) {
        if (self.isRegisterMode) {
            [self.confirmPasswordField becomeFirstResponder];
        } else {
            [self handleSubmitTapped];
        }
    } else if (textField == self.confirmPasswordField) {
        [self.emailField becomeFirstResponder];
    } else if (textField == self.emailField) {
        [self handleSubmitTapped];
    }
    return YES;
}

@end
