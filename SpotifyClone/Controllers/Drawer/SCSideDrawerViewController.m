//
//  SCSideDrawerViewController.m
//  SpotifyClone
//
//  【架构定位】MVC - Controller 层（左侧滑出抽屉菜单实现）
//  【视觉结构】：
//  - 顶部当前账号卡片（圆形头像 + 右下角在线/离线状态圆点 + 昵称 + 当前状态文案）
//  - 精简菜单列表：收听统计信息、最近播放、下载内容、好友（带新粉丝红点）、一起听房间、设置和隐私
//  - 底部固定「退出登录」红色胶囊按钮
//  说明：多账号添加/切换已迁至「设置和隐私」；私信消息已集中至底部「社交」Tab。
//

#import "SCSideDrawerViewController.h"
#import "../../Utils/SCTheme.h"
#import "../../Managers/SCUserManager.h"
#import "../../Managers/SCSocialManager.h"
#import <Masonry/Masonry.h>

@interface SCSideDrawerViewController ()

/// 顶部个人资料卡片中的圆形首字母头像标签
@property (nonatomic, strong) UILabel *avatarLabel;
/// 顶部个人资料卡片中的自定义头像图片视图
@property (nonatomic, strong) UIImageView *avatarImageView;
/// 头像右下角在线/离线状态圆点（游客态隐藏）
@property (nonatomic, strong) UIView *statusDot;
/// 用户昵称标签
@property (nonatomic, strong) UILabel *nameLabel;
/// 当前账号状态副标题（在线心情/在线/离线/游客）
@property (nonatomic, strong) UILabel *roleLabel;
/// 「好友」菜单行右侧新粉丝红点
@property (nonatomic, strong) UIView *friendsRedDot;

@end

@implementation SCSideDrawerViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme surfaceElevatedColor];
    [self setupContent];
    [self refreshUserInfo];
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(refreshUserInfo) name:SCUserDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(refreshSocialSection) name:SCSocialStateDidUpdateNotification object:nil];
}

/// 销毁前注销通知观察者，避免通知中心向已释放对象发送消息
- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

/// 搭建固定底部退出栏与中间可滚动个人菜单区域
- (void)setupContent {
    UIView *bottomBar = [[UIView alloc] init];
    bottomBar.backgroundColor = [SCTheme surfaceElevatedColor];
    [self.view addSubview:bottomBar];

    UIView *topDivider = [[UIView alloc] init];
    topDivider.backgroundColor = [SCTheme separatorColor];
    [bottomBar addSubview:topDivider];

    UIButton *logoutButton = [UIButton buttonWithType:UIButtonTypeSystem];
    logoutButton.backgroundColor = [SCTheme cardColor];
    logoutButton.layer.cornerRadius = 23.0;
    [logoutButton setImage:[UIImage systemImageNamed:@"rectangle.portrait.and.arrow.right"] forState:UIControlStateNormal];
    [logoutButton setTitle:@"  退出登录" forState:UIControlStateNormal];
    [logoutButton setTitleColor:[SCTheme errorColor] forState:UIControlStateNormal];
    logoutButton.tintColor = [SCTheme errorColor];
    logoutButton.titleLabel.font = [SCTheme bodyBoldFont];
    [logoutButton addTarget:self action:@selector(handleLogoutTap) forControlEvents:UIControlEventTouchUpInside];
    [bottomBar addSubview:logoutButton];

    [bottomBar mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.right.bottom.equalTo(self.view);
    }];
    [topDivider mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.left.right.equalTo(bottomBar);
        make.height.mas_equalTo(0.5);
    }];
    [logoutButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(bottomBar).offset(12.0);
        make.left.equalTo(bottomBar).offset(16.0);
        make.right.equalTo(bottomBar).offset(-16.0);
        make.height.mas_equalTo(46.0);
        make.bottom.equalTo(bottomBar.mas_safeAreaLayoutGuideBottom).offset(-12.0);
    }];

    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.showsVerticalScrollIndicator = NO;
    scroll.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    [self.view addSubview:scroll];
    [scroll mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.view.mas_safeAreaLayoutGuideTop);
        make.left.right.equalTo(self.view);
        make.bottom.equalTo(bottomBar.mas_top);
    }];

    UIView *content = [[UIView alloc] init];
    [scroll addSubview:content];
    [content mas_makeConstraints:^(MASConstraintMaker *make) {
        make.edges.equalTo(scroll);
        make.width.equalTo(scroll);
    }];

    // 1. 顶部当前账号卡片（仅展示当前账号头像、昵称与状态）
    UIControl *accountCard = [[UIControl alloc] init];
    accountCard.backgroundColor = [SCTheme cardColor];
    accountCard.layer.cornerRadius = SCCornerRadiusLarge;
    accountCard.clipsToBounds = YES;
    [accountCard addTarget:self action:@selector(handleProfileTap) forControlEvents:UIControlEventTouchUpInside];
    [content addSubview:accountCard];

    [accountCard mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(content).offset(10.0);
        make.left.equalTo(content).offset(14.0);
        make.right.equalTo(content).offset(-14.0);
        make.height.mas_equalTo(78.0);
    }];

    _avatarLabel = [[UILabel alloc] init];
    _avatarLabel.textColor = [SCTheme textPrimaryColor];
    _avatarLabel.font = [UIFont systemFontOfSize:22.0 weight:UIFontWeightBold];
    _avatarLabel.textAlignment = NSTextAlignmentCenter;
    _avatarLabel.layer.cornerRadius = 24.0;
    _avatarLabel.clipsToBounds = YES;
    _avatarLabel.userInteractionEnabled = NO;

    _avatarImageView = [[UIImageView alloc] init];
    _avatarImageView.contentMode = UIViewContentModeScaleAspectFill;
    _avatarImageView.layer.cornerRadius = 24.0;
    _avatarImageView.clipsToBounds = YES;
    _avatarImageView.hidden = YES;
    _avatarImageView.userInteractionEnabled = NO;

    _statusDot = [[UIView alloc] init];
    _statusDot.layer.cornerRadius = 6.0;
    _statusDot.layer.borderWidth = 2.0;
    _statusDot.layer.borderColor = [SCTheme cardColor].CGColor;
    _statusDot.userInteractionEnabled = NO;

    _nameLabel = [[UILabel alloc] init];
    _nameLabel.font = [SCTheme sectionTitleFont];
    _nameLabel.textColor = [SCTheme textPrimaryColor];
    _nameLabel.userInteractionEnabled = NO;

    _roleLabel = [[UILabel alloc] init];
    _roleLabel.font = [SCTheme subheadlineFont];
    _roleLabel.textColor = [SCTheme textSecondaryColor];
    _roleLabel.userInteractionEnabled = NO;

    [accountCard addSubview:_avatarLabel];
    [accountCard addSubview:_avatarImageView];
    [accountCard addSubview:_statusDot];
    [accountCard addSubview:_nameLabel];
    [accountCard addSubview:_roleLabel];

    [_avatarLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(accountCard).offset(14.0);
        make.centerY.equalTo(accountCard);
        make.size.mas_equalTo(CGSizeMake(48.0, 48.0));
    }];
    [_avatarImageView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.edges.equalTo(_avatarLabel);
    }];
    [_statusDot mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.bottom.equalTo(_avatarLabel);
        make.size.mas_equalTo(CGSizeMake(12.0, 12.0));
    }];
    [_nameLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(_avatarLabel.mas_right).offset(12.0);
        make.right.equalTo(accountCard).offset(-12.0);
        make.bottom.equalTo(accountCard.mas_centerY).offset(-1.0);
    }];
    [_roleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.right.equalTo(_nameLabel);
        make.top.equalTo(accountCard.mas_centerY).offset(3.0);
    }];

    // 2. 主菜单列表
    UIView *friendsRow = [self buildRowWithIcon:@"person.2" title:@"好友" badge:nil tag:4];
    self.friendsRedDot = [[UIView alloc] init];
    self.friendsRedDot.backgroundColor = [SCTheme errorColor];
    self.friendsRedDot.layer.cornerRadius = 4.0;
    self.friendsRedDot.hidden = YES;
    self.friendsRedDot.userInteractionEnabled = NO;
    [friendsRow addSubview:self.friendsRedDot];
    [self.friendsRedDot mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(friendsRow).offset(-38.0);
        make.centerY.equalTo(friendsRow);
        make.size.mas_equalTo(CGSizeMake(8.0, 8.0));
    }];

    UIStackView *menuStack = [[UIStackView alloc] initWithArrangedSubviews:@[
        [self buildRowWithIcon:@"chart.line.uptrend.xyaxis" title:@"收听统计信息" badge:@"全新" tag:91],
        [self buildRowWithIcon:@"clock.arrow.circlepath" title:@"最近播放" badge:nil tag:1],
        [self buildRowWithIcon:@"arrow.down.circle" title:@"下载内容" badge:nil tag:2],
        friendsRow,
        [self buildRowWithIcon:@"headphones" title:@"一起听房间" badge:nil tag:5],
        [self buildRowWithIcon:@"gearshape" title:@"设置和隐私" badge:nil tag:3]
    ]];
    menuStack.axis = UILayoutConstraintAxisVertical;
    menuStack.spacing = 2.0;
    [content addSubview:menuStack];

    [menuStack mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(accountCard.mas_bottom).offset(14.0);
        make.left.right.equalTo(content);
        make.bottom.equalTo(content).offset(-20.0);
    }];
}

/// 工厂方法：创建侧边抽屉功能菜单行
- (UIView *)buildRowWithIcon:(NSString *)iconName title:(NSString *)title badge:(nullable NSString *)badge tag:(NSInteger)tag {
    UIControl *row = [[UIControl alloc] init];
    row.tag = tag;
    [row addTarget:self action:@selector(handleRowTapped:) forControlEvents:UIControlEventTouchUpInside];

    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:20.0 weight:UIImageSymbolWeightRegular];
    UIImageView *iv = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:iconName withConfiguration:cfg]];
    iv.tintColor = [SCTheme textPrimaryColor];
    iv.contentMode = UIViewContentModeScaleAspectFit;
    iv.userInteractionEnabled = NO;

    UILabel *label = [[UILabel alloc] init];
    label.text = title;
    label.font = [SCTheme bodyBoldFont];
    label.textColor = [SCTheme textPrimaryColor];
    label.userInteractionEnabled = NO;

    UIImageSymbolConfiguration *chevCfg = [UIImageSymbolConfiguration configurationWithPointSize:12.0 weight:UIImageSymbolWeightSemibold];
    UIImageView *chevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right" withConfiguration:chevCfg]];
    chevron.tintColor = [SCTheme textMutedColor];
    chevron.userInteractionEnabled = NO;

    [row addSubview:iv];
    [row addSubview:label];
    [row addSubview:chevron];

    [row mas_makeConstraints:^(MASConstraintMaker *make) {
        make.height.mas_equalTo(badge.length > 0 ? 58.0 : 52.0);
    }];
    [iv mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(row).offset(20.0);
        make.centerY.equalTo(row);
        make.size.mas_equalTo(CGSizeMake(24.0, 24.0));
    }];
    [chevron mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(row).offset(-20.0);
        make.centerY.equalTo(row);
    }];

    if (badge.length > 0) {
        UILabel *badgeLabel = [[UILabel alloc] init];
        badgeLabel.text = badge;
        badgeLabel.font = [SCTheme captionFont];
        badgeLabel.textColor = [SCTheme colorWithHex:0x4EA1FF alpha:1.0];
        badgeLabel.userInteractionEnabled = NO;
        [row addSubview:badgeLabel];

        [label mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(iv.mas_right).offset(16.0);
            make.right.lessThanOrEqualTo(chevron.mas_left).offset(-12.0);
            make.bottom.equalTo(row.mas_centerY).offset(-1.0);
        }];
        [badgeLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(label);
            make.top.equalTo(row.mas_centerY).offset(2.0);
        }];
    } else {
        [label mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(iv.mas_right).offset(16.0);
            make.right.lessThanOrEqualTo(chevron.mas_left).offset(-24.0);
            make.centerY.equalTo(row);
        }];
    }
    return row;
}

/// 读取 SCUserManager 当前用户并刷新头像、昵称及状态文案
- (void)refreshUserInfo {
    SCUserManager *um = [SCUserManager sharedManager];
    SCUserModel *user = um.currentUser;
    UIImage *avatarImg = [um currentUserAvatarImage];
    if (avatarImg) {
        self.avatarImageView.image = avatarImg;
        self.avatarImageView.hidden = NO;
        self.avatarLabel.hidden = YES;
    } else {
        self.avatarImageView.image = nil;
        self.avatarImageView.hidden = YES;
        self.avatarLabel.hidden = NO;
        self.avatarLabel.text = user ? [user avatarInitial] : @"G";
        UIColor *avatarColor = user.isGuest ? [SCTheme colorWithHex:0xB46B48 alpha:1.0] : [SCTheme colorWithHex:0x509BF5 alpha:1.0];
        self.avatarLabel.backgroundColor = avatarColor;
    }
    self.nameLabel.text = user.nickname.length > 0 ? user.nickname : @"游客 (Guest)";
    [self refreshSocialSection];
}

/// 同步更新顶部当前账号在线/心情状态与「好友」菜单行红点
- (void)refreshSocialSection {
    SCUserModel *user = [SCUserManager sharedManager].currentUser;
    SCSocialManager *sm = [SCSocialManager sharedManager];
    BOOL connected = sm.isCloudSessionActive;
    BOOL online = connected && sm.isRealtimeConnected;

    if (user.isGuest) {
        self.statusDot.hidden = YES;
        self.roleLabel.text = @"游客身份 · 查看个人资料";
        self.roleLabel.textColor = [SCTheme textSecondaryColor];
    } else if (connected) {
        self.statusDot.hidden = NO;
        self.statusDot.backgroundColor = online ? [SCTheme brandGreenColor] : [SCTheme textMutedColor];
        SCSocialStatus *status = sm.meProfile.status;
        if (status.emoji.length > 0 || status.text.length > 0) {
            NSString *mood = [[NSString stringWithFormat:@"%@ %@", status.emoji ?: @"", status.text ?: @""] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            self.roleLabel.text = [NSString stringWithFormat:@"%@ · %@", online ? @"在线" : @"离线", mood];
        } else {
            self.roleLabel.text = online ? @"在线 · 查看个人资料" : @"离线 · 查看个人资料";
        }
        self.roleLabel.textColor = online ? [SCTheme brandGreenColor] : [SCTheme textSecondaryColor];
    } else {
        self.statusDot.hidden = NO;
        self.statusDot.backgroundColor = [SCTheme textMutedColor];
        self.roleLabel.text = @"离线 · 查看个人资料";
        self.roleLabel.textColor = [SCTheme textSecondaryColor];
    }

    self.friendsRedDot.hidden = !(connected && sm.unreadFollowerCount > 0);
}

#pragma mark - Actions

- (void)handleProfileTap {
    if (self.onMenuAction) self.onMenuAction(SCDrawerMenuActionProfile);
}

- (void)handleRowTapped:(UIControl *)sender {
    if (sender.tag == 91 && self.onMenuAction) {
        self.onMenuAction(SCDrawerMenuActionListeningStats);
    } else if (sender.tag == 1 && self.onMenuAction) {
        self.onMenuAction(SCDrawerMenuActionRecentPlays);
    } else if (sender.tag == 2 && self.onMenuAction) {
        self.onMenuAction(SCDrawerMenuActionDownloads);
    } else if (sender.tag == 3 && self.onMenuAction) {
        self.onMenuAction(SCDrawerMenuActionSettings);
    } else if (sender.tag == 4 && self.onMenuAction) {
        self.onMenuAction(SCDrawerMenuActionFriends);
    } else if (sender.tag == 5 && self.onMenuAction) {
        self.onMenuAction(SCDrawerMenuActionListenRooms);
    }
}

- (void)handleLogoutTap {
    if (self.onMenuAction) self.onMenuAction(SCDrawerMenuActionLogout);
}

@end
