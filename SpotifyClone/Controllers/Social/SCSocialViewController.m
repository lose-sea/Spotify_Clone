//
//  SCSocialViewController.m
//  SpotifyClone
//
//  社交 Tab 首页：
//  对接根目录 Server/ Go 社交后端，展示实时连接状态、心情状态、当前一起听房间入口、
//  我的好友与最近私信会话；未连接或游客态友好引导。
//

#import "SCSocialViewController.h"
#import "SCFriendsViewController.h"
#import "SCChatViewController.h"
#import "SCListenRoomViewController.h"
#import "../../Managers/SCUserManager.h"
#import "../../Managers/SCSocialManager.h"
#import "../../Services/SCSocialAPIClient.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCURLHelper.h"
#import "../../Utils/SCToast.h"
#import <Masonry/Masonry.h>
#import <SDWebImage/SDWebImage.h>

@interface SCSocialViewController ()
@property (nonatomic, strong) UIButton *avatar;
@property (nonatomic, strong) UIButton *connBadge;
@property (nonatomic, strong) UIScrollView *scrollView;
@property (nonatomic, strong) UIRefreshControl *refreshControl;
@property (nonatomic, strong) UIStackView *sections;
@property (nonatomic, strong) UIView *hero;
@property (nonatomic, strong) CAGradientLayer *gradient;
@property (nonatomic, strong) UILabel *nicknameLabel;
@property (nonatomic, strong) UILabel *followingCountLabel;
@property (nonatomic, strong) UILabel *followerCountLabel;
@property (nonatomic, strong) UILabel *friendCountLabel;
@property (nonatomic, strong) UIView *followerRedDot;
@property (nonatomic, strong) UIButton *msgActionBtn;
@property (nonatomic, strong) UIView *msgRedDot;
@property (nonatomic, strong) UIStackView *roomsListStack;
@property (nonatomic, strong) UIStackView *dmListStack;
@property (nonatomic, strong) UIView *offlineCard;
@property (nonatomic, strong) UILabel *offlineTipLabel;
@end

@implementation SCSocialViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme backgroundColor];
    [self buildPage];

    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(refreshUI) name:SCUserDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(refreshUI) name:SCSocialStateDidUpdateNotification object:nil];
    [nc addObserver:self selector:@selector(refreshUI) name:SCSocialRoomDidUpdateNotification object:nil];
    [self refreshUI];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.gradient.frame = self.hero.bounds;
}

- (UILabel *)label:(NSString *)text font:(UIFont *)font color:(UIColor *)color {
    UILabel *l = [UILabel new];
    l.text = text;
    l.font = font;
    l.textColor = color;
    return l;
}

- (void)buildPage {
    self.avatar = [UIButton buttonWithType:UIButtonTypeSystem];
    self.avatar.backgroundColor = [SCTheme brandGreenColor];
    self.avatar.layer.cornerRadius = SCHeaderAvatarSize * 0.5;
    self.avatar.titleLabel.font = [SCTheme bodyBoldFont];
    [self.avatar setTitleColor:[SCTheme pureBlackColor] forState:UIControlStateNormal];
    [self.avatar addTarget:self action:@selector(openDrawer) forControlEvents:UIControlEventTouchUpInside];

    UILabel *title = [self label:@"社交" font:[SCTheme pageTitleFont] color:[SCTheme textPrimaryColor]];

    self.connBadge = [UIButton buttonWithType:UIButtonTypeSystem];
    self.connBadge.titleLabel.font = [SCTheme captionFont];
    self.connBadge.backgroundColor = [SCTheme cardColor];
    self.connBadge.layer.cornerRadius = 12.0;
    self.connBadge.contentEdgeInsets = UIEdgeInsetsMake(0, 10.0, 0, 10.0);
    [self.connBadge addTarget:self action:@selector(handleConnBadgeTap) forControlEvents:UIControlEventTouchUpInside];

    [self.view addSubview:self.avatar];
    [self.view addSubview:title];
    [self.view addSubview:self.connBadge];

    [self.avatar mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.view.mas_safeAreaLayoutGuideTop).offset(10.0);
        make.left.equalTo(self.view.mas_safeAreaLayoutGuideLeft).offset(SCMarginHorizontal);
        make.size.mas_equalTo(CGSizeMake(SCHeaderAvatarSize, SCHeaderAvatarSize));
    }];
    [title mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(self.avatar.mas_right).offset(SCCardSpacing);
        make.centerY.equalTo(self.avatar);
    }];
    [self.connBadge mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(self.view.mas_safeAreaLayoutGuideRight).offset(-SCMarginHorizontal);
        make.centerY.equalTo(self.avatar);
        make.height.mas_equalTo(24.0);
    }];

    self.scrollView = [UIScrollView new];
    self.scrollView.showsVerticalScrollIndicator = NO;
    self.refreshControl = [UIRefreshControl new];
    self.refreshControl.tintColor = [SCTheme brandGreenColor];
    [self.refreshControl addTarget:self action:@selector(pullRefresh) forControlEvents:UIControlEventValueChanged];
    self.scrollView.refreshControl = self.refreshControl;
    [self.view addSubview:self.scrollView];
    [self.scrollView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.avatar.mas_bottom).offset(12.0);
        make.left.right.equalTo(self.view);
        make.bottom.equalTo(self.view.mas_safeAreaLayoutGuideBottom);
    }];

    self.sections = [UIStackView new];
    self.sections.axis = UILayoutConstraintAxisVertical;
    self.sections.spacing = 14.0;
    [self.scrollView addSubview:self.sections];
    [self.sections mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.scrollView);
        make.left.right.equalTo(self.scrollView).inset(SCMarginHorizontal);
        make.width.equalTo(self.scrollView).offset(-2 * SCMarginHorizontal);
        make.bottom.equalTo(self.scrollView).offset(-(SCMiniPlayerHeight + SCSectionSpacing));
    }];

    // Hero
    [self.sections addArrangedSubview:[self buildHero]];

    // 未连接/游客提示卡片
    self.offlineCard = [self buildOfflineCard];
    [self.sections addArrangedSubview:self.offlineCard];

    // 一起听房间（仅展示当前已加入房间；退出后需前往大厅重新发现）
    [self.sections addArrangedSubview:[self sectionHeader:@"一起听房间" actionTitle:@"大厅 >" action:@selector(openRoomsLobby)]];
    self.roomsListStack = [UIStackView new];
    self.roomsListStack.axis = UILayoutConstraintAxisVertical;
    self.roomsListStack.spacing = 8.0;
    [self.sections addArrangedSubview:self.roomsListStack];

    // 消息列表（无论是别人发给我还是我发给他人，均展示于此）
    [self.sections addArrangedSubview:[self sectionHeader:@"消息列表" actionTitle:@"全部消息 >" action:@selector(openConversations)]];
    self.dmListStack = [UIStackView new];
    self.dmListStack.axis = UILayoutConstraintAxisVertical;
    self.dmListStack.spacing = 8.0;
    [self.sections addArrangedSubview:self.dmListStack];
}

- (UIView *)sectionHeader:(NSString *)title actionTitle:(NSString *)actionTitle action:(SEL)action {
    UIView *row = [UIView new];
    UILabel *lbl = [self label:title font:[SCTheme sectionTitleFont] color:[SCTheme textPrimaryColor]];
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    [btn setTitle:actionTitle forState:UIControlStateNormal];
    btn.titleLabel.font = [SCTheme subheadlineBoldFont];
    [btn setTitleColor:[SCTheme textSecondaryColor] forState:UIControlStateNormal];
    [btn addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [row addSubview:lbl];
    [row addSubview:btn];
    [lbl mas_makeConstraints:^(MASConstraintMaker *make) { make.left.top.bottom.equalTo(row); }];
    [btn mas_makeConstraints:^(MASConstraintMaker *make) { make.right.centerY.equalTo(row); }];
    [row mas_makeConstraints:^(MASConstraintMaker *make) { make.height.mas_equalTo(28.0); }];
    return row;
}

- (UIView *)buildHero {
    self.hero = [UIView new];
    self.hero.layer.cornerRadius = SCCornerRadiusLarge;
    self.hero.clipsToBounds = YES;
    self.gradient = [CAGradientLayer layer];
    self.gradient.colors = @[
        (id)[SCTheme surfaceElevatedColor].CGColor,
        (id)[[SCTheme brandGreenDarkColor] colorWithAlphaComponent:0.38].CGColor,
        (id)[SCTheme surfaceColor].CGColor
    ];
    self.gradient.startPoint = CGPointZero;
    self.gradient.endPoint = CGPointMake(1, 1);
    [self.hero.layer addSublayer:self.gradient];

    self.nicknameLabel = [self label:@"" font:[SCTheme subheadlineBoldFont] color:[SCTheme textPrimaryColor]];
    UILabel *headline = [self label:@"和同频的人一起听" font:[SCTheme pageTitleFont] color:[SCTheme textPrimaryColor]];

    // 关注 / 粉丝 / 好友 数据栏（直接展示数量并支持点击进入对应列表）
    UILabel *followingNum = nil;
    UIView *followingItem = [self makeStatItemWithTitle:@"关注" countLabel:&followingNum showRedDot:NO redDotOut:NULL action:@selector(openFollowingList)];
    self.followingCountLabel = followingNum;

    UILabel *followerNum = nil;
    UIView *followerDot = nil;
    UIView *followerItem = [self makeStatItemWithTitle:@"粉丝" countLabel:&followerNum showRedDot:YES redDotOut:&followerDot action:@selector(openFollowersList)];
    self.followerCountLabel = followerNum;
    self.followerRedDot = followerDot;

    UILabel *friendNum = nil;
    UIView *friendItem = [self makeStatItemWithTitle:@"好友" countLabel:&friendNum showRedDot:NO redDotOut:NULL action:@selector(openFriendsList)];
    self.friendCountLabel = friendNum;

    UIStackView *statsBar = [[UIStackView alloc] initWithArrangedSubviews:@[followingItem, followerItem, friendItem]];
    statsBar.axis = UILayoutConstraintAxisHorizontal;
    statsBar.spacing = 8.0;
    statsBar.distribution = UIStackViewDistributionFillEqually;

    UIButton *friendBtn = [self makeActionPill:@"person.badge.plus" title:@"找朋友" action:@selector(openFindFriends)];
    self.msgActionBtn = [self makeActionPill:@"bubble.left.and.bubble.right" title:@"私聊" action:@selector(openConversations)];
    self.msgRedDot = [UIView new];
    self.msgRedDot.backgroundColor = [SCTheme errorColor];
    self.msgRedDot.layer.cornerRadius = 4.0;
    self.msgRedDot.hidden = YES;
    self.msgRedDot.userInteractionEnabled = NO;
    [self.msgActionBtn addSubview:self.msgRedDot];
    [self.msgRedDot mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.msgActionBtn).offset(8.0);
        make.right.equalTo(self.msgActionBtn).offset(-12.0);
        make.size.mas_equalTo(CGSizeMake(8.0, 8.0));
    }];
    UIButton *roomBtn = [self makeActionPill:@"headphones" title:@"一起听" action:@selector(openRoomsLobby)];

    UIStackView *actions = [[UIStackView alloc] initWithArrangedSubviews:@[friendBtn, self.msgActionBtn, roomBtn]];
    actions.spacing = 8.0;
    actions.distribution = UIStackViewDistributionFillEqually;

    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[self.nicknameLabel, headline, statsBar, actions]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 6.0;
    [stack setCustomSpacing:10.0 afterView:headline];
    [stack setCustomSpacing:12.0 afterView:statsBar];
    [self.hero addSubview:stack];
    [stack mas_makeConstraints:^(MASConstraintMaker *make) { make.edges.equalTo(self.hero).inset(SCMarginHorizontal); }];
    [statsBar mas_makeConstraints:^(MASConstraintMaker *make) { make.height.mas_equalTo(44.0); }];
    [actions mas_makeConstraints:^(MASConstraintMaker *make) { make.height.mas_equalTo(64.0); }];
    return self.hero;
}

- (UIView *)makeStatItemWithTitle:(NSString *)title
                       countLabel:(UILabel * __autoreleasing *)countLabelOut
                       showRedDot:(BOOL)showRedDot
                        redDotOut:(UIView * __autoreleasing *)redDotOut
                           action:(SEL)action {
    UIControl *item = [UIControl new];
    [item addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];

    UILabel *countLbl = [self label:@"--" font:[UIFont systemFontOfSize:18.0 weight:UIFontWeightBold] color:[SCTheme textPrimaryColor]];
    countLbl.textAlignment = NSTextAlignmentCenter;
    countLbl.userInteractionEnabled = NO;

    UILabel *titleLbl = [self label:title font:[SCTheme captionFont] color:[[SCTheme textPrimaryColor] colorWithAlphaComponent:0.78]];
    titleLbl.textAlignment = NSTextAlignmentCenter;
    titleLbl.userInteractionEnabled = NO;

    [item addSubview:countLbl];
    [item addSubview:titleLbl];
    [countLbl mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(item).offset(2.0);
        make.centerX.equalTo(item);
    }];
    [titleLbl mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(countLbl.mas_bottom).offset(2.0);
        make.centerX.equalTo(item);
        make.bottom.equalTo(item).offset(-2.0);
    }];

    if (showRedDot) {
        UIView *dot = [UIView new];
        dot.backgroundColor = [SCTheme errorColor];
        dot.layer.cornerRadius = 3.5;
        dot.hidden = YES;
        dot.userInteractionEnabled = NO;
        [item addSubview:dot];
        [dot mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(countLbl.mas_right).offset(3.0);
            make.top.equalTo(countLbl).offset(1.0);
            make.size.mas_equalTo(CGSizeMake(7.0, 7.0));
        }];
        if (redDotOut) *redDotOut = dot;
    }

    if (countLabelOut) *countLabelOut = countLbl;
    return item;
}

- (UIButton *)makeActionPill:(NSString *)icon title:(NSString *)title action:(SEL)action {
    UIButtonConfiguration *config = UIButtonConfiguration.plainButtonConfiguration;
    config.image = [UIImage systemImageNamed:icon];
    config.imagePlacement = NSDirectionalRectEdgeTop;
    config.imagePadding = 6;
    config.contentInsets = NSDirectionalEdgeInsetsMake(8, 2, 8, 2);
    config.attributedTitle = [[NSAttributedString alloc] initWithString:title attributes:@{NSFontAttributeName: [SCTheme subheadlineBoldFont]}];
    config.baseForegroundColor = [SCTheme textPrimaryColor];
    config.background.backgroundColor = [[SCTheme textPrimaryColor] colorWithAlphaComponent:0.12];
    config.background.cornerRadius = SCCornerRadiusMedium;
    UIButton *btn = [UIButton buttonWithConfiguration:config primaryAction:nil];
    [btn addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return btn;
}

- (UIView *)buildOfflineCard {
    UIView *card = [UIView new];
    card.backgroundColor = [SCTheme surfaceElevatedColor];
    card.layer.cornerRadius = 12.0;
    self.offlineTipLabel = [self label:@"" font:[SCTheme subheadlineFont] color:[SCTheme textSecondaryColor]];
    self.offlineTipLabel.numberOfLines = 0;

    UIButton *retryBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [retryBtn setTitle:@"重新连接" forState:UIControlStateNormal];
    retryBtn.titleLabel.font = [SCTheme subheadlineBoldFont];
    [retryBtn setTitleColor:[SCTheme pureBlackColor] forState:UIControlStateNormal];
    retryBtn.backgroundColor = [SCTheme brandGreenColor];
    retryBtn.layer.cornerRadius = 15.0;
    retryBtn.contentEdgeInsets = UIEdgeInsetsMake(0, 14.0, 0, 14.0);
    [retryBtn addTarget:self action:@selector(retryConnect) forControlEvents:UIControlEventTouchUpInside];

    [card addSubview:self.offlineTipLabel];
    [card addSubview:retryBtn];
    [self.offlineTipLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.left.right.equalTo(card).inset(14.0);
    }];
    [retryBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.offlineTipLabel.mas_bottom).offset(10.0);
        make.left.equalTo(card).offset(14.0);
        make.bottom.equalTo(card).offset(-14.0);
        make.height.mas_equalTo(30.0);
    }];
    return card;
}

- (void)clearStack:(UIStackView *)stack {
    for (UIView *v in stack.arrangedSubviews) {
        [stack removeArrangedSubview:v];
        [v removeFromSuperview];
    }
}

- (void)refreshUI {
    SCUserModel *localUser = [SCUserManager sharedManager].currentUser;
    SCSocialManager *sm = [SCSocialManager sharedManager];
    [SCUserManager applyCurrentAvatarToButton:self.avatar fallbackBackgroundColor:[SCTheme brandGreenColor]];

    BOOL connected = sm.isCloudSessionActive;
    BOOL wsLive = sm.isRealtimeConnected;
    if (connected) {
        NSString *badge = wsLive ? @"● 已连接" : @"● 连接中";
        [self.connBadge setTitle:badge forState:UIControlStateNormal];
        [self.connBadge setTitleColor:(wsLive ? [SCTheme brandGreenColor] : [SCTheme textSecondaryColor]) forState:UIControlStateNormal];
        NSString *statusStr = sm.meProfile.status ? [NSString stringWithFormat:@" · %@ %@", sm.meProfile.status.emoji, sm.meProfile.status.text] : @"";
        self.nicknameLabel.text = [NSString stringWithFormat:@"%@ (@%@)%@", sm.meProfile.nickname ?: localUser.nickname, sm.meProfile.username ?: @"", statusStr];
    } else {
        [self.connBadge setTitle:@"○ 未连接" forState:UIControlStateNormal];
        [self.connBadge setTitleColor:[SCTheme textMutedColor] forState:UIControlStateNormal];
        self.nicknameLabel.text = [NSString stringWithFormat:@"%@ · 本机账号", localUser.nickname ?: @"游客"];
    }

    self.offlineCard.hidden = connected;
    if (!connected) {
        self.offlineTipLabel.text = localUser.isGuest
            ? @"游客模式暂不支持社交与一起听。请退出后使用正式账号或「演示账号一键登录」。"
            : [NSString stringWithFormat:@"未连接到 Go 社交后端（%@）。请确认已运行 `cd Server && go run .` 后点重新连接。", [SCSocialAPIClient baseURLString]];
    }

    NSString *msgTitle = sm.totalUnreadCount > 0 ? [NSString stringWithFormat:@"私聊 (%ld)", (long)sm.totalUnreadCount] : @"私聊";
    UIButtonConfiguration *cfg = [self.msgActionBtn.configuration copy];
    cfg.attributedTitle = [[NSAttributedString alloc] initWithString:msgTitle attributes:@{NSFontAttributeName: [SCTheme subheadlineBoldFont]}];
    self.msgActionBtn.configuration = cfg;

    if (connected) {
        NSInteger followingCnt = MAX((NSInteger)sm.following.count, sm.meProfile.followingCount);
        NSInteger followerCnt = MAX((NSInteger)sm.followers.count, sm.meProfile.followerCount);
        NSInteger friendCnt = MAX((NSInteger)sm.friends.count, sm.meProfile.friendCount);
        self.followingCountLabel.text = [NSString stringWithFormat:@"%ld", (long)followingCnt];
        self.followerCountLabel.text = [NSString stringWithFormat:@"%ld", (long)followerCnt];
        self.friendCountLabel.text = [NSString stringWithFormat:@"%ld", (long)friendCnt];
        self.followerRedDot.hidden = (sm.unreadFollowerCount <= 0);
        self.msgRedDot.hidden = (sm.totalUnreadCount <= 0);
    } else {
        self.followingCountLabel.text = @"--";
        self.followerCountLabel.text = @"--";
        self.friendCountLabel.text = @"--";
        self.followerRedDot.hidden = YES;
        self.msgRedDot.hidden = YES;
    }

    // 1. 一起听房间（仅展示当前所在房间；退出后不在首页显示，只能前往大厅重新发现）
    [self clearStack:self.roomsListStack];
    if (!connected) {
        [self.roomsListStack addArrangedSubview:[self emptyHintCard:@"连接社交后端后可前往大厅发现一起听房间"]];
    } else if (sm.activeRoom) {
        [self.roomsListStack addArrangedSubview:[self buildActiveRoomCard:sm.activeRoom]];
    } else {
        [self.roomsListStack addArrangedSubview:[self buildGoLobbyCard]];
    }

    // 2. 消息列表（展示全部双向会话，包含互关问候消息）
    [self clearStack:self.dmListStack];
    if (!connected || sm.conversations.count == 0) {
        [self.dmListStack addArrangedSubview:[self emptyHintCard:(connected ? @"暂无消息，关注好友或点击「私聊」发起对话吧" : @"登录后可查看好友消息、歌曲分享和房间邀请")]];
    } else {
        for (SCSocialConversation *conv in sm.conversations) {
            [self.dmListStack addArrangedSubview:[self buildDMPreviewCard:conv]];
        }
    }
}

- (UIView *)emptyHintCard:(NSString *)text {
    UIView *v = [UIView new];
    v.backgroundColor = [SCTheme surfaceElevatedColor];
    v.layer.cornerRadius = 10.0;
    UILabel *l = [self label:text font:[SCTheme captionFont] color:[SCTheme textMutedColor]];
    l.numberOfLines = 0;
    [v addSubview:l];
    [l mas_makeConstraints:^(MASConstraintMaker *make) { make.edges.equalTo(v).inset(14.0); }];
    return v;
}

- (UIView *)buildActiveRoomCard:(SCSocialRoom *)room {
    UIControl *card = [UIControl new];
    card.backgroundColor = [[SCTheme brandGreenColor] colorWithAlphaComponent:0.16];
    card.layer.cornerRadius = 12.0;
    card.layer.borderWidth = 1.0;
    card.layer.borderColor = [[SCTheme brandGreenColor] colorWithAlphaComponent:0.5].CGColor;
    [card addTarget:self action:@selector(returnToActiveRoom) forControlEvents:UIControlEventTouchUpInside];

    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"headphones.circle.fill"]];
    icon.tintColor = [SCTheme brandGreenColor];
    UILabel *name = [self label:[NSString stringWithFormat:@"%@  ·  %ld人", room.name, (long)room.memberCount]
                           font:[SCTheme bodyBoldFont]
                          color:[SCTheme brandGreenColor]];
    NSString *subText = room.currentTrack.name.length > 0
        ? [NSString stringWithFormat:@"正在播《%@》 · 点击返回", room.currentTrack.name]
        : [NSString stringWithFormat:@"房主 %@ · 点击返回", room.hostName];
    UILabel *sub = [self label:subText font:[SCTheme captionFont] color:[SCTheme textSecondaryColor]];
    UILabel *goLbl = [self label:@"返回 >" font:[SCTheme subheadlineBoldFont] color:[SCTheme brandGreenColor]];

    [card addSubview:icon];
    [card addSubview:name];
    [card addSubview:sub];
    [card addSubview:goLbl];
    [icon mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.top.bottom.equalTo(card).inset(12.0);
        make.size.mas_equalTo(CGSizeMake(40.0, 40.0));
    }];
    [goLbl mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(card).offset(-12.0);
        make.centerY.equalTo(card);
    }];
    [name mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(icon.mas_right).offset(10.0);
        make.right.lessThanOrEqualTo(goLbl.mas_left).offset(-8.0);
        make.bottom.equalTo(card.mas_centerY);
    }];
    [sub mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(name);
        make.right.lessThanOrEqualTo(goLbl.mas_left).offset(-8.0);
        make.top.equalTo(card.mas_centerY).offset(2.0);
    }];
    return card;
}

- (UIView *)buildGoLobbyCard {
    UIControl *card = [UIControl new];
    card.backgroundColor = [SCTheme surfaceElevatedColor];
    card.layer.cornerRadius = 10.0;
    [card addTarget:self action:@selector(openRoomsLobby) forControlEvents:UIControlEventTouchUpInside];
    UILabel *l = [self label:@"当前未加入一起听房间，点击前往「大厅」发现或创建 >" font:[SCTheme captionFont] color:[SCTheme textSecondaryColor]];
    l.numberOfLines = 0;
    [card addSubview:l];
    [l mas_makeConstraints:^(MASConstraintMaker *make) { make.edges.equalTo(card).inset(14.0); }];
    return card;
}

- (UIView *)buildDMPreviewCard:(SCSocialConversation *)conv {
    UIControl *card = [UIControl new];
    card.backgroundColor = [SCTheme surfaceElevatedColor];
    card.layer.cornerRadius = 12.0;
    card.tag = (NSInteger)conv.conversationId;
    [card addTarget:self action:@selector(handleDMCardTap:) forControlEvents:UIControlEventTouchUpInside];

    UILabel *av = [self label:[conv.peer avatarInitial] font:[SCTheme bodyBoldFont] color:[SCTheme pureBlackColor]];
    av.textAlignment = NSTextAlignmentCenter;
    uint32_t palette[] = {0x1ED760, 0x509BF5, 0xFFA276, 0xB2A8F6, 0xFF9EBC};
    av.backgroundColor = [SCTheme colorWithHex:palette[conv.peer.userId % 5] alpha:1.0];
    av.layer.cornerRadius = 20.0;
    av.clipsToBounds = YES;

    UIView *dot = [UIView new];
    dot.backgroundColor = conv.peer.isOnline ? [SCTheme brandGreenColor] : [SCTheme textMutedColor];
    dot.layer.cornerRadius = 6.0;
    dot.layer.borderWidth = 2.0;
    dot.layer.borderColor = [SCTheme surfaceElevatedColor].CGColor;

    UILabel *name = [self label:conv.peer.nickname font:[SCTheme bodyBoldFont] color:[SCTheme textPrimaryColor]];
    [name setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    NSString *preview = conv.lastMessage.body ?: @"";
    if ([conv.lastMessage.type isEqualToString:@"track_share"]) {
        preview = [NSString stringWithFormat:@"[歌曲分享] %@", conv.lastMessage.sharedTrack.name ?: @""];
    } else if ([conv.lastMessage.type isEqualToString:@"room_invite"]) {
        preview = [NSString stringWithFormat:@"[一起听邀请] %@", conv.lastMessage.invitedRoomName ?: @""];
    }
    UILabel *sub = [self label:preview font:[SCTheme captionFont] color:[SCTheme textSecondaryColor]];
    [sub setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];

    NSString *badgeText = nil;
    if (conv.unreadCount > 99) badgeText = @" 99+ ";
    else if (conv.unreadCount >= 10) badgeText = [NSString stringWithFormat:@" %ld ", (long)conv.unreadCount];
    else badgeText = [NSString stringWithFormat:@"%ld", (long)conv.unreadCount];

    UILabel *badge = [self label:badgeText font:[UIFont systemFontOfSize:11.0 weight:UIFontWeightBold] color:[SCTheme textPrimaryColor]];
    badge.backgroundColor = [SCTheme errorColor];
    badge.textAlignment = NSTextAlignmentCenter;
    badge.layer.cornerRadius = 9.0;
    badge.clipsToBounds = YES;
    badge.hidden = (conv.unreadCount <= 0);
    // 锁定水平 Hugging / 抗压缩优先级，避免剩余空白把未读小红圆拉成长红条
    [badge setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [badge setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    [card addSubview:av];
    [card addSubview:dot];
    [card addSubview:name];
    [card addSubview:sub];
    [card addSubview:badge];
    [av mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.top.bottom.equalTo(card).inset(12.0);
        make.size.mas_equalTo(CGSizeMake(40.0, 40.0));
    }];
    [dot mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.bottom.equalTo(av);
        make.size.mas_equalTo(CGSizeMake(12.0, 12.0));
    }];
    [badge mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(card).offset(-12.0);
        make.centerY.equalTo(card);
        make.width.mas_greaterThanOrEqualTo(18.0);
        make.height.mas_equalTo(18.0);
    }];
    [name mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(av.mas_right).offset(10.0);
        make.right.equalTo(badge.mas_left).offset(-8.0);
        make.bottom.equalTo(card.mas_centerY);
    }];
    [sub mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.right.equalTo(name);
        make.top.equalTo(card.mas_centerY).offset(2.0);
    }];
    return card;
}

#pragma mark - Actions

- (void)openDrawer { if (self.onAvatarTap) self.onAvatarTap(); }

- (void)pullRefresh {
    __weak typeof(self) weakSelf = self;
    if ([SCSocialManager sharedManager].isCloudSessionActive) {
        [[SCSocialManager sharedManager] refreshAllDataWithCompletion:^{
            [weakSelf.refreshControl endRefreshing];
        }];
    } else {
        [[SCSocialManager sharedManager] reconnectCloudSessionWithCompletion:^(__unused BOOL ok) {
            [weakSelf.refreshControl endRefreshing];
        }];
    }
}

- (void)handleConnBadgeTap {
    if ([SCSocialManager sharedManager].isCloudSessionActive) {
        [SCFriendsViewController presentStatusEditorFromViewController:self];
    } else {
        [self retryConnect];
    }
}

- (void)retryConnect {
    [[SCSocialManager sharedManager] reconnectCloudSessionWithCompletion:^(BOOL ok) {
        [SCToast showMessage:ok ? @"已连接 Go 社交后端" : @"连接失败，请确认 Server 已启动"];
    }];
}

- (BOOL)requireCloudSession {
    if (![SCSocialManager sharedManager].isCloudSessionActive) {
        [SCToast showMessage:@"请先连接 Go 社交后端并使用正式/演示账号登录"];
        return NO;
    }
    return YES;
}

- (void)openFriendsList { if ([self requireCloudSession]) [self.navigationController pushViewController:[SCFriendsViewController new] animated:YES]; }
- (void)openFollowingList {
    if (![self requireCloudSession]) return;
    SCFriendsViewController *vc = [SCFriendsViewController new];
    vc.initialSegmentIndex = 1;
    [self.navigationController pushViewController:vc animated:YES];
}
- (void)openFollowersList {
    if (![self requireCloudSession]) return;
    SCFriendsViewController *vc = [SCFriendsViewController new];
    vc.initialSegmentIndex = 2;
    [self.navigationController pushViewController:vc animated:YES];
}
- (void)openFindFriends {
    if (![self requireCloudSession]) return;
    SCFriendsViewController *vc = [SCFriendsViewController new];
    vc.initialSegmentIndex = 3;
    [self.navigationController pushViewController:vc animated:YES];
}
- (void)openConversations { if ([self requireCloudSession]) [self.navigationController pushViewController:[SCConversationsViewController new] animated:YES]; }
- (void)openRoomsLobby { if ([self requireCloudSession]) [self.navigationController pushViewController:[SCRoomsLobbyViewController new] animated:YES]; }
- (void)returnToActiveRoom { if ([SCSocialManager sharedManager].activeRoom) [self.navigationController pushViewController:[SCListenRoomViewController new] animated:YES]; }

- (void)handleDMCardTap:(UIControl *)sender {
    if (![self requireCloudSession]) return;
    for (SCSocialConversation *c in [SCSocialManager sharedManager].conversations) {
        if (c.conversationId == sender.tag) {
            [self.navigationController pushViewController:[[SCChatViewController alloc] initWithPeer:c.peer conversationId:c.conversationId] animated:YES];
            return;
        }
    }
}

@end
