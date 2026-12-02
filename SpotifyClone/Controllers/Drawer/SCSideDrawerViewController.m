//
//  SCSideDrawerViewController.m
//  SpotifyClone
//

#import "SCSideDrawerViewController.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCToast.h"
#import "../../Managers/SCUserManager.h"
#import <Masonry/Masonry.h>

@interface SCSideDrawerViewController ()

@property (nonatomic, strong) UILabel *avatarLabel;
@property (nonatomic, strong) UILabel *nameLabel;
@property (nonatomic, strong) UILabel *roleLabel;

@end

@implementation SCSideDrawerViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme surfaceElevatedColor];
    [self setupContent];
    [self refreshUserInfo];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refreshUserInfo) name:SCUserDidChangeNotification object:nil];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)setupContent {
    // 顶部用户信息圆角卡片（点击查看个人资料）
    UIControl *userCard = [[UIControl alloc] init];
    userCard.backgroundColor = [SCTheme cardColor];
    userCard.layer.cornerRadius = SCCornerRadiusLarge;
    [userCard addTarget:self action:@selector(handleProfileTap) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:userCard];

    [userCard mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.view.mas_safeAreaLayoutGuideTop).offset(12.0);
        make.left.equalTo(self.view).offset(16.0);
        make.right.equalTo(self.view).offset(-16.0);
        make.height.mas_equalTo(82.0);
    }];

    _avatarLabel = [[UILabel alloc] init];
    _avatarLabel.backgroundColor = [SCTheme colorWithHex:0x509BF5 alpha:1.0];
    _avatarLabel.textColor = [SCTheme pureBlackColor];
    _avatarLabel.font = [UIFont systemFontOfSize:22.0 weight:UIFontWeightBold];
    _avatarLabel.textAlignment = NSTextAlignmentCenter;
    _avatarLabel.layer.cornerRadius = 24.0;
    _avatarLabel.clipsToBounds = YES;

    _nameLabel = [[UILabel alloc] init];
    _nameLabel.font = [SCTheme sectionTitleFont];
    _nameLabel.textColor = [SCTheme textPrimaryColor];

    _roleLabel = [[UILabel alloc] init];
    _roleLabel.font = [SCTheme subheadlineFont];
    _roleLabel.textColor = [SCTheme textSecondaryColor];

    [userCard addSubview:_avatarLabel];
    [userCard addSubview:_nameLabel];
    [userCard addSubview:_roleLabel];

    [_avatarLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(userCard).offset(14.0);
        make.centerY.equalTo(userCard);
        make.size.mas_equalTo(CGSizeMake(48.0, 48.0));
    }];
    [_nameLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(_avatarLabel.mas_right).offset(12.0);
        make.right.equalTo(userCard).offset(-12.0);
        make.bottom.equalTo(userCard.mas_centerY).offset(-1.0);
    }];
    [_roleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.right.equalTo(_nameLabel);
        make.top.equalTo(userCard.mas_centerY).offset(3.0);
    }];

    // 菜单项列表（对齐实机截图）
    UIStackView *menuStack = [[UIStackView alloc] initWithArrangedSubviews:@[
        [self buildRowWithIcon:@"clock.arrow.circlepath" title:@"最近播放" tag:1],
        [self buildRowWithIcon:@"arrow.down.circle" title:@"下载内容" tag:2],
        [self buildRowWithIcon:@"chart.line.uptrend.xyaxis" title:@"收听统计信息" tag:99],
        [self buildRowWithIcon:@"gearshape" title:@"设置和隐私" tag:3]
    ]];
    menuStack.axis = UILayoutConstraintAxisVertical;
    menuStack.spacing = 4.0;
    [self.view addSubview:menuStack];

    [menuStack mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(userCard.mas_bottom).offset(20.0);
        make.left.right.equalTo(self.view);
    }];

    // 底部退出登录按钮
    UIButton *logoutBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [logoutBtn setTitle:@"退出登录" forState:UIControlStateNormal];
    [logoutBtn setTitleColor:[SCTheme textPrimaryColor] forState:UIControlStateNormal];
    logoutBtn.titleLabel.font = [SCTheme bodyBoldFont];
    logoutBtn.backgroundColor = [SCTheme cardColor];
    logoutBtn.layer.cornerRadius = 22.0;
    [logoutBtn addTarget:self action:@selector(handleLogoutTap) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:logoutBtn];

    [logoutBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(self.view).offset(20.0);
        make.right.equalTo(self.view).offset(-20.0);
        make.bottom.equalTo(self.view.mas_safeAreaLayoutGuideBottom).offset(-24.0);
        make.height.mas_equalTo(44.0);
    }];
}

- (UIView *)buildRowWithIcon:(NSString *)iconName title:(NSString *)title tag:(NSInteger)tag {
    UIControl *row = [[UIControl alloc] init];
    row.tag = tag;
    [row addTarget:self action:@selector(handleRowTapped:) forControlEvents:UIControlEventTouchUpInside];

    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:20.0 weight:UIImageSymbolWeightRegular];
    UIImageView *iv = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:iconName withConfiguration:cfg]];
    iv.tintColor = [SCTheme textPrimaryColor];
    iv.contentMode = UIViewContentModeScaleAspectFit;

    UILabel *label = [[UILabel alloc] init];
    label.text = title;
    label.font = [SCTheme bodyBoldFont];
    label.textColor = [SCTheme textPrimaryColor];

    [row addSubview:iv];
    [row addSubview:label];

    [row mas_makeConstraints:^(MASConstraintMaker *make) {
        make.height.mas_equalTo(54.0);
    }];
    [iv mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(row).offset(22.0);
        make.centerY.equalTo(row);
        make.size.mas_equalTo(CGSizeMake(24.0, 24.0));
    }];
    [label mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(iv.mas_right).offset(16.0);
        make.right.equalTo(row).offset(-16.0);
        make.centerY.equalTo(row);
    }];
    return row;
}

- (void)refreshUserInfo {
    SCUserModel *user = [SCUserManager sharedManager].currentUser;
    self.avatarLabel.text = user ? [user avatarInitial] : @"G";
    self.avatarLabel.backgroundColor = user.isGuest ? [SCTheme colorWithHex:0xB46B48 alpha:1.0] : [SCTheme colorWithHex:0x509BF5 alpha:1.0];
    self.nameLabel.text = user.nickname.length > 0 ? user.nickname : @"游客 (Guest)";
    self.roleLabel.text = user.isGuest ? @"游客身份 · 查看个人资料" : @"查看个人资料";
}

#pragma mark - Actions

- (void)handleProfileTap {
    if (self.onMenuAction) self.onMenuAction(SCDrawerMenuActionProfile);
}

- (void)handleRowTapped:(UIControl *)sender {
    if (sender.tag == 1 && self.onMenuAction) {
        self.onMenuAction(SCDrawerMenuActionRecentPlays);
    } else if (sender.tag == 2 && self.onMenuAction) {
        self.onMenuAction(SCDrawerMenuActionDownloads);
    } else if (sender.tag == 3 && self.onMenuAction) {
        self.onMenuAction(SCDrawerMenuActionSettings);
    } else {
        [SCToast showMessage:@"收听统计暂未支持"];
    }
}

- (void)handleLogoutTap {
    if (self.onMenuAction) self.onMenuAction(SCDrawerMenuActionLogout);
}

@end
