//
//  SCSideDrawerViewController.m
//  SpotifyClone
//
//  【架构定位】MVC - Controller 层（左侧滑出抽屉菜单实现）
//  【视觉结构】严格对照用户实机截图（侧边抽屉视图）还原：
//  - 顶部融合卡片（头像+用户名+查看个人资料 / 分割线 / + 添加账号）
//  - 收听统计信息（附蓝色「全新」标签）、最近播放、你的更新、设置和隐私、下载内容
//  - 圆形「活动（开启）」与「邀请好友」快捷圆标
//  - 底部「消息 >」引导文案与「新消息」入口，最下方固定「退出登录」按钮
//  【核心知识点】
//  1. 底部固定栏 bottomBar + 中间 UIScrollView（关闭自动内边距调整 contentInsetAdjustmentBehavior）的经典抽屉布局
//  2. UIControl 容器内嵌装饰性子视图时关闭 userInteractionEnabled 防止吞噬点击事件
//  3. NSNotificationCenter 监听 SCUserDidChangeNotification 自动同步账号状态，并在 dealloc 注销
//

#import "SCSideDrawerViewController.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCToast.h"
#import "../../Managers/SCUserManager.h"
#import <Masonry/Masonry.h>

@interface SCSideDrawerViewController ()

/// 顶部个人资料卡片中的圆形首字母头像标签
@property (nonatomic, strong) UILabel *avatarLabel;
/// 中部「活动」圆环内的半透明头像标签
@property (nonatomic, strong) UILabel *activityAvatarLabel;
/// 用户昵称标签
@property (nonatomic, strong) UILabel *nameLabel;
/// 身份/个人资料副标题标签（区分游客与正式账号文案）
@property (nonatomic, strong) UILabel *roleLabel;

@end

@implementation SCSideDrawerViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme surfaceElevatedColor];
    [self setupContent];
    [self refreshUserInfo];
    // 订阅账号变更通知（登录、注册、切换、登出时自动更新抽屉头像与名称）
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refreshUserInfo) name:SCUserDidChangeNotification object:nil];
}

/// 销毁前注销通知观察者，避免通知中心向已释放对象发送消息
- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

/// 搭建固定底部退出栏与中间可滚动个人菜单区域
- (void)setupContent {
    // 底部固定退出登录区域（不随菜单滚动，始终锚定安全区底边）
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
    // 顶部已通过 mas_safeAreaLayoutGuideTop 显式避开状态栏/灵动岛，关闭系统自动内边距调整避免顶部出现双倍留白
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

    // 1. 顶部组合账号卡片（查看个人资料 + 添加帐号）
    UIView *accountCard = [[UIView alloc] init];
    accountCard.backgroundColor = [SCTheme cardColor];
    accountCard.layer.cornerRadius = SCCornerRadiusLarge;
    accountCard.clipsToBounds = YES;
    [content addSubview:accountCard];

    [accountCard mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(content).offset(10.0);
        make.left.equalTo(content).offset(14.0);
        make.right.equalTo(content).offset(-14.0);
    }];

    UIControl *profileRow = [[UIControl alloc] init];
    [profileRow addTarget:self action:@selector(handleProfileTap) forControlEvents:UIControlEventTouchUpInside];
    [accountCard addSubview:profileRow];

    _avatarLabel = [[UILabel alloc] init];
    _avatarLabel.textColor = [SCTheme textPrimaryColor];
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

    [profileRow addSubview:_avatarLabel];
    [profileRow addSubview:_nameLabel];
    [profileRow addSubview:_roleLabel];

    UIView *cardDivider = [[UIView alloc] init];
    cardDivider.backgroundColor = [SCTheme colorWithHex:0x383838 alpha:1.0];
    [accountCard addSubview:cardDivider];

    UIControl *addAccountRow = [[UIControl alloc] init];
    [addAccountRow addTarget:self action:@selector(handleAddAccountTap) forControlEvents:UIControlEventTouchUpInside];
    [accountCard addSubview:addAccountRow];

    UIView *plusCircle = [[UIView alloc] init];
    plusCircle.backgroundColor = [SCTheme colorWithHex:0x3A3A3A alpha:1.0];
    plusCircle.layer.cornerRadius = 15.0;
    // 关闭装饰子视图交互，确保点击落在整个 UIControl 行上都能顺畅触发 TouchUpInside
    plusCircle.userInteractionEnabled = NO;
    UIImageView *plusIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"plus"]];
    plusIcon.tintColor = [SCTheme textSecondaryColor];
    [plusCircle addSubview:plusIcon];

    UILabel *addAccLabel = [[UILabel alloc] init];
    addAccLabel.text = @"添加账号";
    addAccLabel.font = [SCTheme bodyBoldFont];
    addAccLabel.textColor = [SCTheme textPrimaryColor];

    [addAccountRow addSubview:plusCircle];
    [addAccountRow addSubview:addAccLabel];

    [profileRow mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.left.right.equalTo(accountCard);
        make.height.mas_equalTo(78.0);
    }];
    [_avatarLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(profileRow).offset(14.0);
        make.centerY.equalTo(profileRow);
        make.size.mas_equalTo(CGSizeMake(48.0, 48.0));
    }];
    [_nameLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(_avatarLabel.mas_right).offset(12.0);
        make.right.equalTo(profileRow).offset(-12.0);
        make.bottom.equalTo(profileRow.mas_centerY).offset(-1.0);
    }];
    [_roleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.right.equalTo(_nameLabel);
        make.top.equalTo(profileRow.mas_centerY).offset(3.0);
    }];
    [cardDivider mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(profileRow.mas_bottom);
        make.left.right.equalTo(accountCard);
        make.height.mas_equalTo(0.5);
    }];
    [addAccountRow mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(cardDivider.mas_bottom);
        make.left.right.bottom.equalTo(accountCard);
        make.height.mas_equalTo(52.0);
    }];
    [plusCircle mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(addAccountRow).offset(16.0);
        make.centerY.equalTo(addAccountRow);
        make.size.mas_equalTo(CGSizeMake(30.0, 30.0));
    }];
    [plusIcon mas_makeConstraints:^(MASConstraintMaker *make) {
        make.center.equalTo(plusCircle);
        make.size.mas_equalTo(CGSizeMake(14.0, 14.0));
    }];
    [addAccLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(plusCircle.mas_right).offset(12.0);
        make.centerY.equalTo(addAccountRow);
    }];

    // 2. 主菜单列表（对齐实机截图顺序与蓝色「全新」标识）
    UIStackView *menuStack = [[UIStackView alloc] initWithArrangedSubviews:@[
        [self buildRowWithIcon:@"chart.line.uptrend.xyaxis" title:@"收听统计信息" badge:@"全新" tag:91],
        [self buildRowWithIcon:@"clock.arrow.circlepath" title:@"最近播放" badge:nil tag:1],
        [self buildRowWithIcon:@"megaphone" title:@"你的更新" badge:nil tag:92],
        [self buildRowWithIcon:@"arrow.down.circle" title:@"下载内容" badge:nil tag:2],
        [self buildRowWithIcon:@"gearshape" title:@"设置和隐私" badge:nil tag:3]
    ]];
    menuStack.axis = UILayoutConstraintAxisVertical;
    menuStack.spacing = 2.0;
    [content addSubview:menuStack];

    [menuStack mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(accountCard.mas_bottom).offset(14.0);
        make.left.right.equalTo(content);
    }];

    // 3. 圆形「活动（开启）」与「邀请好友」区域
    UIView *socialCirclesRow = [[UIView alloc] init];
    [content addSubview:socialCirclesRow];
    [socialCirclesRow mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(menuStack.mas_bottom).offset(20.0);
        make.left.equalTo(content).offset(20.0);
        make.right.equalTo(content).offset(-20.0);
        make.height.mas_equalTo(106.0);
    }];

    UIView *activityRing = [[UIView alloc] init];
    activityRing.layer.cornerRadius = 31.0;
    activityRing.layer.borderWidth = 2.0;
    activityRing.layer.borderColor = [SCTheme textSecondaryColor].CGColor;

    _activityAvatarLabel = [[UILabel alloc] init];
    _activityAvatarLabel.backgroundColor = [SCTheme colorWithHex:0x6E4A36 alpha:1.0];
    _activityAvatarLabel.textColor = [SCTheme textPrimaryColor];
    _activityAvatarLabel.font = [UIFont systemFontOfSize:22.0 weight:UIFontWeightBold];
    _activityAvatarLabel.textAlignment = NSTextAlignmentCenter;
    _activityAvatarLabel.layer.cornerRadius = 26.0;
    _activityAvatarLabel.clipsToBounds = YES;
    [activityRing addSubview:_activityAvatarLabel];
    [_activityAvatarLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.center.equalTo(activityRing);
        make.size.mas_equalTo(CGSizeMake(52.0, 52.0));
    }];

    UILabel *actTitle = [[UILabel alloc] init];
    actTitle.text = @"活动";
    actTitle.font = [SCTheme subheadlineBoldFont];
    actTitle.textColor = [SCTheme textPrimaryColor];
    actTitle.textAlignment = NSTextAlignmentCenter;

    UILabel *actSub = [[UILabel alloc] init];
    actSub.text = @"开启";
    actSub.font = [SCTheme captionFont];
    actSub.textColor = [SCTheme textSecondaryColor];
    actSub.textAlignment = NSTextAlignmentCenter;

    UIControl *inviteBtn = [[UIControl alloc] init];
    inviteBtn.backgroundColor = [SCTheme cardColor];
    inviteBtn.layer.cornerRadius = 28.0;
    [inviteBtn addTarget:self action:@selector(handleUnsupportedFeature) forControlEvents:UIControlEventTouchUpInside];
    UIImageView *invPlus = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"plus"]];
    invPlus.tintColor = [SCTheme textPrimaryColor];
    [inviteBtn addSubview:invPlus];
    [invPlus mas_makeConstraints:^(MASConstraintMaker *make) {
        make.center.equalTo(inviteBtn);
        make.size.mas_equalTo(CGSizeMake(22.0, 22.0));
    }];

    UILabel *invTitle = [[UILabel alloc] init];
    invTitle.text = @"邀请好友";
    invTitle.font = [SCTheme subheadlineBoldFont];
    invTitle.textColor = [SCTheme textPrimaryColor];
    invTitle.textAlignment = NSTextAlignmentCenter;

    [socialCirclesRow addSubview:activityRing];
    [socialCirclesRow addSubview:actTitle];
    [socialCirclesRow addSubview:actSub];
    [socialCirclesRow addSubview:inviteBtn];
    [socialCirclesRow addSubview:invTitle];

    [activityRing mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.top.equalTo(socialCirclesRow);
        make.size.mas_equalTo(CGSizeMake(62.0, 62.0));
    }];
    [actTitle mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(activityRing.mas_bottom).offset(6.0);
        make.centerX.equalTo(activityRing);
    }];
    [actSub mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(actTitle.mas_bottom).offset(2.0);
        make.centerX.equalTo(activityRing);
    }];
    [inviteBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(activityRing.mas_right).offset(28.0);
        make.centerY.equalTo(activityRing);
        make.size.mas_equalTo(CGSizeMake(56.0, 56.0));
    }];
    [invTitle mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(actTitle);
        make.centerX.equalTo(inviteBtn);
    }];

    // 4. 底部「消息 >」区域（1:1 对齐截图）
    UILabel *msgHeader = [[UILabel alloc] init];
    msgHeader.text = @"消息  >";
    msgHeader.font = [SCTheme sectionTitleFont];
    msgHeader.textColor = [SCTheme textPrimaryColor];

    UIButton *composeTopBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [composeTopBtn setImage:[UIImage systemImageNamed:@"square.and.pencil"] forState:UIControlStateNormal];
    composeTopBtn.tintColor = [SCTheme textPrimaryColor];
    [composeTopBtn addTarget:self action:@selector(handleUnsupportedFeature) forControlEvents:UIControlEventTouchUpInside];

    UILabel *msgDesc = [[UILabel alloc] init];
    msgDesc.text = @"直接在 Spotify 上与好友分享你的心头好。";
    msgDesc.font = [SCTheme subheadlineFont];
    msgDesc.textColor = [SCTheme textSecondaryColor];
    msgDesc.numberOfLines = 2;

    UIControl *newMsgRow = [[UIControl alloc] init];
    [newMsgRow addTarget:self action:@selector(handleUnsupportedFeature) forControlEvents:UIControlEventTouchUpInside];

    UIView *msgCircle = [[UIView alloc] init];
    msgCircle.backgroundColor = [SCTheme cardColor];
    msgCircle.layer.cornerRadius = 24.0;
    msgCircle.userInteractionEnabled = NO;
    UIImageView *msgEditIv = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"square.and.pencil"]];
    msgEditIv.tintColor = [SCTheme textSecondaryColor];
    [msgCircle addSubview:msgEditIv];
    [msgEditIv mas_makeConstraints:^(MASConstraintMaker *make) {
        make.center.equalTo(msgCircle);
        make.size.mas_equalTo(CGSizeMake(20.0, 20.0));
    }];

    UILabel *newMsgLabel = [[UILabel alloc] init];
    newMsgLabel.text = @"新消息";
    newMsgLabel.font = [SCTheme bodyBoldFont];
    newMsgLabel.textColor = [SCTheme textPrimaryColor];

    [newMsgRow addSubview:msgCircle];
    [newMsgRow addSubview:newMsgLabel];

    [content addSubview:msgHeader];
    [content addSubview:composeTopBtn];
    [content addSubview:msgDesc];
    [content addSubview:newMsgRow];

    [msgHeader mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(socialCirclesRow.mas_bottom).offset(20.0);
        make.left.equalTo(content).offset(20.0);
    }];
    [composeTopBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.centerY.equalTo(msgHeader);
        make.right.equalTo(content).offset(-20.0);
        make.size.mas_equalTo(CGSizeMake(32.0, 32.0));
    }];
    [msgDesc mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(msgHeader.mas_bottom).offset(12.0);
        make.left.equalTo(content).offset(20.0);
        make.right.equalTo(content).offset(-20.0);
    }];
    [newMsgRow mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(msgDesc.mas_bottom).offset(16.0);
        make.left.equalTo(content).offset(20.0);
        make.right.equalTo(content).offset(-20.0);
        make.height.mas_equalTo(52.0);
        make.bottom.equalTo(content).offset(-20.0);
    }];
    [msgCircle mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.centerY.equalTo(newMsgRow);
        make.size.mas_equalTo(CGSizeMake(48.0, 48.0));
    }];
    [newMsgLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(msgCircle.mas_right).offset(14.0);
        make.centerY.equalTo(newMsgRow);
    }];
}

/// 工厂方法：创建侧边抽屉功能菜单行（支持可选副标题徽章与 tag 路由标识）
/// @param iconName 左侧 SF Symbol 图标名
/// @param title 主标题文本
/// @param badge 可选蓝色角标副标题（如「全新」，传入 nil 则垂直居中单行布局）
/// @param tag 用于在 handleRowTapped: 中区分具体菜单项或占位提示项
- (UIView *)buildRowWithIcon:(NSString *)iconName title:(NSString *)title badge:(nullable NSString *)badge tag:(NSInteger)tag {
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
        make.height.mas_equalTo(badge.length > 0 ? 58.0 : 52.0);
    }];
    [iv mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(row).offset(20.0);
        make.centerY.equalTo(row);
        make.size.mas_equalTo(CGSizeMake(24.0, 24.0));
    }];

    if (badge.length > 0) {
        UILabel *badgeLabel = [[UILabel alloc] init];
        badgeLabel.text = badge;
        badgeLabel.font = [SCTheme captionFont];
        badgeLabel.textColor = [SCTheme colorWithHex:0x4EA1FF alpha:1.0];
        [row addSubview:badgeLabel];

        [label mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(iv.mas_right).offset(16.0);
            make.right.equalTo(row).offset(-16.0);
            make.bottom.equalTo(row.mas_centerY).offset(-1.0);
        }];
        [badgeLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(label);
            make.top.equalTo(row.mas_centerY).offset(2.0);
        }];
    } else {
        [label mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(iv.mas_right).offset(16.0);
            make.right.equalTo(row).offset(-16.0);
            make.centerY.equalTo(row);
        }];
    }
    return row;
}

/// 读取 SCUserManager 当前用户并刷新头像文字、区分色及昵称/身份文案
- (void)refreshUserInfo {
    SCUserModel *user = [SCUserManager sharedManager].currentUser;
    NSString *initial = user ? [user avatarInitial] : @"G";
    self.avatarLabel.text = initial;
    self.activityAvatarLabel.text = initial;
    // 游客使用暖棕色调头像，正式登录用户使用品牌蓝头像，便于用户一眼识别当前身份
    UIColor *avatarColor = user.isGuest ? [SCTheme colorWithHex:0xB46B48 alpha:1.0] : [SCTheme colorWithHex:0x509BF5 alpha:1.0];
    self.avatarLabel.backgroundColor = avatarColor;
    self.activityAvatarLabel.backgroundColor = [avatarColor colorWithAlphaComponent:0.55];
    self.nameLabel.text = user.nickname.length > 0 ? user.nickname : @"游客 (Guest)";
    self.roleLabel.text = user.isGuest ? @"游客身份 · 查看个人资料" : @"查看个人资料";
}

#pragma mark - Actions

/// 点击顶部个人资料行
- (void)handleProfileTap {
    if (self.onMenuAction) self.onMenuAction(SCDrawerMenuActionProfile);
}

/// 根据菜单行 tag 分发真实页面路由或弹出暂未支持 Toast 提示
- (void)handleRowTapped:(UIControl *)sender {
    if (sender.tag == 1 && self.onMenuAction) {
        self.onMenuAction(SCDrawerMenuActionRecentPlays);
    } else if (sender.tag == 2 && self.onMenuAction) {
        self.onMenuAction(SCDrawerMenuActionDownloads);
    } else if (sender.tag == 3 && self.onMenuAction) {
        self.onMenuAction(SCDrawerMenuActionSettings);
    } else if (sender.tag == 91) {
        [SCToast showMessage:@"收听统计信息暂未支持"];
    } else if (sender.tag == 92) {
        [SCToast showMessage:@"你的更新动态暂未支持"];
    }
}

/// 点击「添加账号」占位提示
- (void)handleAddAccountTap {
    [SCToast showMessage:@"多账号添加暂未支持，如需更换账号请点击下方「退出登录」"];
}

/// 点击底部「退出登录」按钮，通过 onMenuAction 交由外层执行登出与切回登录页
- (void)handleLogoutTap {
    if (self.onMenuAction) self.onMenuAction(SCDrawerMenuActionLogout);
}

/// 社交/私信占位入口统一 Toast 提示
- (void)handleUnsupportedFeature {
    [SCToast showMessage:@"好友社交与私信功能暂未支持"];
}

@end
