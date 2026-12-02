//
//  SCEmailAuthViewController.m
//  SpotifyClone
//

#import "SCEmailAuthViewController.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCToast.h"
#import <Masonry/Masonry.h>

@interface SCEmailAuthViewController () <UITextFieldDelegate>

@property (nonatomic, assign) SCEmailAuthMode mode;
@property (nonatomic, strong) UITextField *emailField;
@property (nonatomic, strong) UITextField *passwordField;
@property (nonatomic, strong) UIButton *togglePasswordButton;
@property (nonatomic, strong) UILabel *errorLabel;

@end

@implementation SCEmailAuthViewController

- (instancetype)initWithMode:(SCEmailAuthMode)mode {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _mode = mode;
    }
    return self;
}

- (UIStatusBarStyle)preferredStatusBarStyle {
    return UIStatusBarStyleLightContent;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme backgroundColor];
    [self setupHeaderAndForm];
    [self setupFooterSocialAndLegal];
}

/// 点击页面空白区域自动收起键盘
- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [super touchesBegan:touches withEvent:event];
    [self.view endEditing:YES];
}

#pragma mark - UI Setup

- (void)setupHeaderAndForm {
    // 1. 左上角返回按钮（保持 44x44 触控热区）
    UIButton *backButton = [UIButton buttonWithType:UIButtonTypeSystem];
    UIImageSymbolConfiguration *backCfg = [UIImageSymbolConfiguration configurationWithPointSize:20.0 weight:UIImageSymbolWeightSemibold];
    [backButton setImage:[UIImage systemImageNamed:@"chevron.left" withConfiguration:backCfg] forState:UIControlStateNormal];
    backButton.tintColor = [SCTheme textPrimaryColor];
    [backButton addTarget:self action:@selector(handleBackTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:backButton];

    [backButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.view.mas_safeAreaLayoutGuideTop).offset(8.0);
        make.left.equalTo(self.view.mas_safeAreaLayoutGuideLeft).offset(8.0);
        make.size.mas_equalTo(CGSizeMake(44.0, 44.0));
    }];

    // 2. 居中标题与副标题（对应图 3「Create account / It's free and easy.」）
    BOOL isRegister = (self.mode == SCEmailAuthModeRegister);
    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.text = isRegister ? @"创建账号" : @"邮箱登录";
    titleLabel.textColor = [SCTheme textPrimaryColor];
    titleLabel.font = [SCTheme pageTitleFont];
    titleLabel.textAlignment = NSTextAlignmentCenter;
    [self.view addSubview:titleLabel];

    UILabel *subtitleLabel = [[UILabel alloc] init];
    subtitleLabel.text = isRegister ? @"免费注册，立刻畅听。" : @"欢迎回来，继续你的音乐旅程。";
    subtitleLabel.textColor = [SCTheme textSecondaryColor];
    subtitleLabel.font = [SCTheme subheadlineFont];
    subtitleLabel.textAlignment = NSTextAlignmentCenter;
    [self.view addSubview:subtitleLabel];

    [titleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(backButton.mas_bottom).offset(20.0);
        make.left.equalTo(self.view.mas_safeAreaLayoutGuideLeft).offset(24.0);
        make.right.equalTo(self.view.mas_safeAreaLayoutGuideRight).offset(-24.0);
    }];
    [subtitleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(titleLabel.mas_bottom).offset(8.0);
        make.left.right.equalTo(titleLabel);
    }];

    // 3. 邮箱地址输入框
    self.emailField = [self buildStyledTextFieldWithPlaceholder:@"邮箱地址" isPassword:NO];
    self.emailField.keyboardType = UIKeyboardTypeEmailAddress;
    self.emailField.returnKeyType = UIReturnKeyNext;
    [self.view addSubview:self.emailField];

    [self.emailField mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(subtitleLabel.mas_bottom).offset(32.0);
        make.left.right.equalTo(titleLabel);
        make.height.mas_equalTo(52.0);
    }];

    // 4. 密码输入框（右侧内置密码显隐切换按钮）
    self.passwordField = [self buildStyledTextFieldWithPlaceholder:@"密码（至少 6 位）" isPassword:YES];
    self.passwordField.returnKeyType = UIReturnKeyDone;
    [self.view addSubview:self.passwordField];

    [self.passwordField mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.emailField.mas_bottom).offset(14.0);
        make.left.right.height.equalTo(self.emailField);
    }];

    // 5. 行内校验错误提示（默认隐藏，出错时展示）
    self.errorLabel = [[UILabel alloc] init];
    self.errorLabel.textColor = [SCTheme errorColor];
    self.errorLabel.font = [SCTheme captionFont];
    self.errorLabel.numberOfLines = 2;
    self.errorLabel.hidden = YES;
    [self.view addSubview:self.errorLabel];

    [self.errorLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.passwordField.mas_bottom).offset(8.0);
        make.left.right.equalTo(self.passwordField);
    }];

    // 6. 绿色提交主按钮
    UIButton *submitButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [submitButton setTitle:(isRegister ? @"注册" : @"登录") forState:UIControlStateNormal];
    [submitButton setTitleColor:[SCTheme pureBlackColor] forState:UIControlStateNormal];
    submitButton.titleLabel.font = [SCTheme bodyBoldFont];
    submitButton.backgroundColor = [SCTheme brandGreenColor];
    submitButton.layer.cornerRadius = 25.0;
    [submitButton addTarget:self action:@selector(handleSubmitTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:submitButton];

    [submitButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.passwordField.mas_bottom).offset(34.0);
        make.left.right.equalTo(self.emailField);
        make.height.mas_equalTo(50.0);
    }];
}

- (void)setupFooterSocialAndLegal {
    // 底部协议说明小字（锚定安全区底部）
    UILabel *legalLabel = [[UILabel alloc] init];
    legalLabel.text = @"继续即表示同意 SpotifyClone 服务条款与隐私政策（本地学习项目）";
    legalLabel.textColor = [SCTheme textMutedColor];
    legalLabel.font = [SCTheme captionFont];
    legalLabel.textAlignment = NSTextAlignmentCenter;
    legalLabel.numberOfLines = 2;
    [self.view addSubview:legalLabel];

    [legalLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(self.view.mas_safeAreaLayoutGuideLeft).offset(28.0);
        make.right.equalTo(self.view.mas_safeAreaLayoutGuideRight).offset(-28.0);
        make.bottom.equalTo(self.view.mas_safeAreaLayoutGuideBottom).offset(-18.0);
    }];

    // Google / Apple / Facebook 三个圆形占位按钮
    UIStackView *socialStack = [[UIStackView alloc] initWithArrangedSubviews:@[
        [self buildSocialCircleWithTag:201],
        [self buildSocialCircleWithTag:202],
        [self buildSocialCircleWithTag:203]
    ]];
    socialStack.axis = UILayoutConstraintAxisHorizontal;
    socialStack.alignment = UIStackViewAlignmentCenter;
    socialStack.spacing = 28.0;
    [self.view addSubview:socialStack];

    [socialStack mas_makeConstraints:^(MASConstraintMaker *make) {
        make.centerX.equalTo(self.view);
        make.bottom.equalTo(legalLabel.mas_top).offset(-24.0);
        make.height.mas_equalTo(46.0);
    }];

    UILabel *orLabel = [[UILabel alloc] init];
    orLabel.text = @"或通过以下方式继续";
    orLabel.textColor = [SCTheme textMutedColor];
    orLabel.font = [SCTheme captionFont];
    [self.view addSubview:orLabel];

    [orLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.centerX.equalTo(self.view);
        make.bottom.equalTo(socialStack.mas_top).offset(-18.0);
    }];
}

- (UITextField *)buildStyledTextFieldWithPlaceholder:(NSString *)placeholder isPassword:(BOOL)isPassword {
    UITextField *field = [[UITextField alloc] init];
    field.delegate = self;
    field.backgroundColor = [SCTheme cardColor];
    field.textColor = [SCTheme textPrimaryColor];
    field.tintColor = [SCTheme brandGreenColor];
    field.font = [SCTheme bodyFont];
    field.layer.cornerRadius = SCCornerRadiusMedium;
    field.layer.borderWidth = 1.0;
    field.layer.borderColor = [UIColor clearColor].CGColor;
    field.autocapitalizationType = UITextAutocapitalizationTypeNone;
    field.autocorrectionType = UITextAutocorrectionTypeNo;
    field.attributedPlaceholder = [[NSAttributedString alloc] initWithString:placeholder
                                                                  attributes:@{NSForegroundColorAttributeName: [SCTheme textMutedColor]}];

    // 左侧 16pt 内边距占位视图
    field.leftView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 16.0, 1.0)];
    field.leftViewMode = UITextFieldViewModeAlways;

    if (isPassword) {
        field.secureTextEntry = YES;
        UIButton *eyeBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        eyeBtn.frame = CGRectMake(0, 0, 44.0, 44.0);
        eyeBtn.tintColor = [SCTheme textSecondaryColor];
        [eyeBtn setImage:[UIImage systemImageNamed:@"eye.slash"] forState:UIControlStateNormal];
        [eyeBtn addTarget:self action:@selector(handleTogglePasswordVisibility) forControlEvents:UIControlEventTouchUpInside];
        self.togglePasswordButton = eyeBtn;
        field.rightView = eyeBtn;
        field.rightViewMode = UITextFieldViewModeAlways;
    } else {
        field.clearButtonMode = UITextFieldViewModeWhileEditing;
    }
    return field;
}

- (UIButton *)buildSocialCircleWithTag:(NSInteger)tag {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    btn.tag = tag;
    btn.layer.cornerRadius = 23.0;
    [btn addTarget:self action:@selector(handleSocialTapped:) forControlEvents:UIControlEventTouchUpInside];

    if (tag == 201) {
        btn.backgroundColor = [SCTheme textPrimaryColor];
        [btn setTitle:@"G" forState:UIControlStateNormal];
        [btn setTitleColor:[SCTheme colorWithHex:0xEA4335 alpha:1.0] forState:UIControlStateNormal];
        btn.titleLabel.font = [UIFont systemFontOfSize:21.0 weight:UIFontWeightHeavy];
    } else if (tag == 202) {
        btn.backgroundColor = [SCTheme textPrimaryColor];
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:19.0 weight:UIImageSymbolWeightMedium];
        [btn setImage:[UIImage systemImageNamed:@"apple.logo" withConfiguration:cfg] forState:UIControlStateNormal];
        btn.tintColor = [SCTheme pureBlackColor];
    } else {
        btn.backgroundColor = [SCTheme colorWithHex:0x1877F2 alpha:1.0];
        [btn setTitle:@"f" forState:UIControlStateNormal];
        [btn setTitleColor:[SCTheme textPrimaryColor] forState:UIControlStateNormal];
        btn.titleLabel.font = [UIFont systemFontOfSize:23.0 weight:UIFontWeightHeavy];
    }

    [btn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.size.mas_equalTo(CGSizeMake(46.0, 46.0));
    }];
    return btn;
}

#pragma mark - Actions & Validation

- (void)handleBackTapped {
    [self.navigationController popViewControllerAnimated:YES];
}

- (void)handleTogglePasswordVisibility {
    // 切换密文前保存光标状态，防止部分 iOS 版本在切换 secureTextEntry 时光标跳乱
    BOOL wasFirstResponder = self.passwordField.isFirstResponder;
    self.passwordField.secureTextEntry = !self.passwordField.secureTextEntry;
    NSString *iconName = self.passwordField.secureTextEntry ? @"eye.slash" : @"eye";
    [self.togglePasswordButton setImage:[UIImage systemImageNamed:iconName] forState:UIControlStateNormal];
    if (wasFirstResponder) {
        NSString *currentText = self.passwordField.text;
        self.passwordField.text = @"";
        self.passwordField.text = currentText;
    }
}

- (void)handleSubmitTapped {
    [self.view endEditing:YES];
    NSString *email = [self.emailField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *password = self.passwordField.text ?: @"";

    if (email.length == 0 || ![email containsString:@"@"] || ![email containsString:@"."]) {
        [self showInlineError:@"请输入有效的邮箱地址（例如 user@example.com）"];
        return;
    }
    if (password.length < 6) {
        [self showInlineError:@"密码长度至少需要 6 位"];
        return;
    }

    self.errorLabel.hidden = YES;
    if (self.onAuthSubmit) {
        self.onAuthSubmit(email, password, self.mode);
    }
}

- (void)showInlineError:(NSString *)message {
    self.errorLabel.text = message;
    self.errorLabel.hidden = NO;
}

- (void)handleSocialTapped:(UIButton *)sender {
    NSString *provider = (sender.tag == 201) ? @"Google" : (sender.tag == 202 ? @"Apple" : @"Facebook");
    [SCToast showMessage:[NSString stringWithFormat:@"%@ 登录暂未支持，请使用邮箱或游客模式", provider]];
}

#pragma mark - UITextFieldDelegate

- (void)textFieldDidBeginEditing:(UITextField *)textField {
    // 聚焦时边框柔和亮起，失焦恢复透明
    textField.layer.borderColor = [SCTheme textSecondaryColor].CGColor;
    self.errorLabel.hidden = YES;
}

- (void)textFieldDidEndEditing:(UITextField *)textField {
    textField.layer.borderColor = [UIColor clearColor].CGColor;
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    if (textField == self.emailField) {
        [self.passwordField becomeFirstResponder];
    } else {
        [self handleSubmitTapped];
    }
    return YES;
}

@end
