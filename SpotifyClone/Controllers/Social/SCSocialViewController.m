//
//  SCSocialViewController.m
//  SpotifyClone
//
//  社交 Tab 首页：
//  对接根目录 Server/ Go 社交后端，展示实时连接状态、心情状态、正在一起听横幅、
//  房间预览、好友正在听动态与最近私信会话；未连接或游客态友好引导。
//

#import "SCSocialViewController.h"
#import "SCFriendsViewController.h"
#import "SCChatViewController.h"
#import "SCListenRoomViewController.h"
#import "../../Managers/SCUserManager.h"
#import "../../Managers/SCSocialManager.h"
#import "../../Managers/SCMusicPlayerManager.h"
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
@property (nonatomic, strong) UIButton *msgActionBtn;
@property (nonatomic, strong) UIView *activeRoomBanner;
@property (nonatomic, strong) UILabel *activeRoomBannerLabel;
@property (nonatomic, strong) UIStackView *roomsListStack;
@property (nonatomic, strong) UIStackView *activityListStack;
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

    // 当前房间悬浮横幅
    self.activeRoomBanner = [self buildActiveRoomBanner];
    [self.sections addArrangedSubview:self.activeRoomBanner];

    // 一起听房间
    [self.sections addArrangedSubview:[self sectionHeader:@"一起听房间" actionTitle:@"大厅 >" action:@selector(openRoomsLobby)]];
    self.roomsListStack = [UIStackView new];
    self.roomsListStack.axis = UILayoutConstraintAxisVertical;
    self.roomsListStack.spacing = 8.0;
    [self.sections addArrangedSubview:self.roomsListStack];

    // 好友正在听
    [self.sections addArrangedSubview:[self sectionHeader:@"好友正在听" actionTitle:@"全部好友 >" action:@selector(openFriendsList)]];
    self.activityListStack = [UIStackView new];
    self.activityListStack.axis = UILayoutConstraintAxisVertical;
    self.activityListStack.spacing = 8.0;
    [self.sections addArrangedSubview:self.activityListStack];

    // 最近聊天
    [self.sections addArrangedSubview:[self sectionHeader:@"最近聊天" actionTitle:@"全部消息 >" action:@selector(openConversations)]];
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

    UIButton *friendBtn = [self makeActionPill:@"person.badge.plus" title:@"找朋友" action:@selector(openFindFriends)];
    self.msgActionBtn = [self makeActionPill:@"bubble.left.and.bubble.right" title:@"私聊" action:@selector(openConversations)];
    UIButton *roomBtn = [self makeActionPill:@"headphones" title:@"一起听" action:@selector(openRoomsLobby)];

    UIStackView *actions = [[UIStackView alloc] initWithArrangedSubviews:@[friendBtn, self.msgActionBtn, roomBtn]];
    actions.spacing = 8.0;
    actions.distribution = UIStackViewDistributionFillEqually;

    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[self.nicknameLabel, headline, actions]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 6.0;
    [stack setCustomSpacing:14.0 afterView:headline];
    [self.hero addSubview:stack];
    [stack mas_makeConstraints:^(MASConstraintMaker *make) { make.edges.equalTo(self.hero).inset(SCMarginHorizontal); }];
    [actions mas_makeConstraints:^(MASConstraintMaker *make) { make.height.mas_equalTo(64.0); }];
    return self.hero;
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

- (UIView *)buildActiveRoomBanner {
    UIControl *banner = [UIControl new];
    banner.backgroundColor = [[SCTheme brandGreenColor] colorWithAlphaComponent:0.18];
    banner.layer.cornerRadius = 12.0;
    banner.layer.borderWidth = 1.0;
    banner.layer.borderColor = [[SCTheme brandGreenColor] colorWithAlphaComponent:0.5].CGColor;
    [banner addTarget:self action:@selector(returnToActiveRoom) forControlEvents:UIControlEventTouchUpInside];

    self.activeRoomBannerLabel = [self label:@"" font:[SCTheme subheadlineBoldFont] color:[SCTheme brandGreenColor]];
    [banner addSubview:self.activeRoomBannerLabel];
    [self.activeRoomBannerLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.edges.equalTo(banner).insets(UIEdgeInsetsMake(12.0, 14.0, 12.0, 14.0));
    }];
    return banner;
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

    self.activeRoomBanner.hidden = (sm.activeRoom == nil);
    if (sm.activeRoom) {
        self.activeRoomBannerLabel.text = [NSString stringWithFormat:@"🎧 正在房间《%@》· %ld 人同步中，点击返回 >", sm.activeRoom.name, (long)sm.activeRoom.memberCount];
    }

    // 1. 房间预览
    [self clearStack:self.roomsListStack];
    if (!connected) {
        [self.roomsListStack addArrangedSubview:[self emptyHintCard:@"连接社交后端后查看公开与好友房间"]];
    } else if (sm.rooms.count == 0) {
        [self.roomsListStack addArrangedSubview:[self emptyHintCard:@"暂无活跃房间，点击「一起听」创建房间吧"]];
    } else {
        NSInteger take = MIN((NSInteger)sm.rooms.count, 3);
        for (NSInteger i = 0; i < take; i++) {
            SCSocialRoom *r = sm.rooms[i];
            [self.roomsListStack addArrangedSubview:[self buildRoomPreviewCard:r]];
        }
    }

    // 2. 好友在听
    [self clearStack:self.activityListStack];
    if (!connected || sm.activityFeed.count == 0) {
        [self.activityListStack addArrangedSubview:[self emptyHintCard:(connected ? @"好友们暂无最新动态，快去「找朋友」添加好友吧" : @"登录后可查看好友正在听")]];
    } else {
        NSInteger take = MIN((NSInteger)sm.activityFeed.count, 4);
        for (NSInteger i = 0; i < take; i++) {
            [self.activityListStack addArrangedSubview:[self buildActivityCard:sm.activityFeed[i]]];
        }
    }

    // 3. 最近会话
    [self clearStack:self.dmListStack];
    if (!connected || sm.conversations.count == 0) {
        [self.dmListStack addArrangedSubview:[self emptyHintCard:(connected ? @"暂无聊天记录，点击好友卡片开始私聊吧" : @"登录后可与好友互发歌曲卡片和房间邀请")]];
    } else {
        NSInteger take = MIN((NSInteger)sm.conversations.count, 3);
        for (NSInteger i = 0; i < take; i++) {
            [self.dmListStack addArrangedSubview:[self buildDMPreviewCard:sm.conversations[i]]];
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

- (UIView *)buildRoomPreviewCard:(SCSocialRoom *)room {
    UIControl *card = [UIControl new];
    card.backgroundColor = [SCTheme surfaceElevatedColor];
    card.layer.cornerRadius = 12.0;
    card.tag = (NSInteger)room.roomId;
    [card addTarget:self action:@selector(handleRoomCardTap:) forControlEvents:UIControlEventTouchUpInside];

    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"headphones.circle.fill"]];
    icon.tintColor = [SCTheme brandGreenColor];
    UILabel *name = [self label:[NSString stringWithFormat:@"%@  ·  %ld人", room.name, (long)room.memberCount] font:[SCTheme bodyBoldFont] color:[SCTheme textPrimaryColor]];
    NSString *subText = room.currentTrack.name.length > 0
        ? [NSString stringWithFormat:@"正在播《%@》 · 邀请码 %@", room.currentTrack.name, room.inviteCode]
        : [NSString stringWithFormat:@"房主 %@ · 邀请码 %@", room.hostName, room.inviteCode];
    UILabel *sub = [self label:subText font:[SCTheme captionFont] color:[SCTheme textSecondaryColor]];
    [card addSubview:icon]; [card addSubview:name]; [card addSubview:sub];
    [icon mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.top.bottom.equalTo(card).inset(12.0);
        make.size.mas_equalTo(CGSizeMake(40.0, 40.0));
    }];
    [name mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(icon.mas_right).offset(10.0);
        make.right.equalTo(card).offset(-12.0);
        make.bottom.equalTo(card.mas_centerY);
    }];
    [sub mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.right.equalTo(name);
        make.top.equalTo(card.mas_centerY).offset(2.0);
    }];
    return card;
}

- (UIView *)buildActivityCard:(SCSocialUser *)user {
    UIControl *card = [UIControl new];
    card.backgroundColor = [SCTheme surfaceElevatedColor];
    card.layer.cornerRadius = 12.0;
    card.tag = (NSInteger)user.userId;
    [card addTarget:self action:@selector(handleActivityCardTap:) forControlEvents:UIControlEventTouchUpInside];

    UILabel *av = [self label:[user avatarInitial] font:[SCTheme bodyBoldFont] color:[SCTheme pureBlackColor]];
    av.textAlignment = NSTextAlignmentCenter;
    uint32_t palette[] = {0x1ED760, 0x509BF5, 0xFFA276, 0xB2A8F6, 0xFF9EBC};
    av.backgroundColor = [SCTheme colorWithHex:palette[user.userId % 5] alpha:1.0];
    av.layer.cornerRadius = 20.0;
    av.clipsToBounds = YES;

    NSString *title = user.status.emoji.length > 0 ? [NSString stringWithFormat:@"%@ %@", user.nickname, user.status.emoji] : user.nickname;
    UILabel *name = [self label:title font:[SCTheme bodyBoldFont] color:[SCTheme textPrimaryColor]];
    NSString *subText = user.nowPlaying.track.name.length > 0
        ? [NSString stringWithFormat:@"%@%@ · %@", user.nowPlaying.isPlaying ? @"♪ " : @"", user.nowPlaying.track.name, user.nowPlaying.track.artistName]
        : (user.status.text.length > 0 ? user.status.text : [NSString stringWithFormat:@"@%@", user.username]);
    UILabel *sub = [self label:subText font:[SCTheme captionFont] color:(user.nowPlaying.isPlaying ? [SCTheme brandGreenColor] : [SCTheme textSecondaryColor])];

    [card addSubview:av]; [card addSubview:name]; [card addSubview:sub];
    [av mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.top.bottom.equalTo(card).inset(12.0);
        make.size.mas_equalTo(CGSizeMake(40.0, 40.0));
    }];
    [name mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(av.mas_right).offset(10.0);
        make.right.equalTo(card).offset(-12.0);
        make.bottom.equalTo(card.mas_centerY);
    }];
    [sub mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.right.equalTo(name);
        make.top.equalTo(card.mas_centerY).offset(2.0);
    }];
    return card;
}

- (UIView *)buildDMPreviewCard:(SCSocialConversation *)conv {
    UIControl *card = [UIControl new];
    card.backgroundColor = [SCTheme surfaceElevatedColor];
    card.layer.cornerRadius = 12.0;
    card.tag = (NSInteger)conv.conversationId;
    [card addTarget:self action:@selector(handleDMCardTap:) forControlEvents:UIControlEventTouchUpInside];

    UILabel *name = [self label:conv.peer.nickname font:[SCTheme bodyBoldFont] color:[SCTheme textPrimaryColor]];
    NSString *preview = [conv.lastMessage.type isEqualToString:@"track_share"]
        ? [NSString stringWithFormat:@"[歌曲分享] %@", conv.lastMessage.sharedTrack.name ?: @""]
        : (conv.lastMessage.body ?: @"");
    UILabel *sub = [self label:preview font:[SCTheme captionFont] color:[SCTheme textSecondaryColor]];
    UILabel *badge = [self label:[NSString stringWithFormat:@"%ld", (long)conv.unreadCount] font:[SCTheme captionFont] color:[SCTheme pureBlackColor]];
    badge.backgroundColor = [SCTheme brandGreenColor];
    badge.textAlignment = NSTextAlignmentCenter;
    badge.layer.cornerRadius = 9.0;
    badge.clipsToBounds = YES;
    badge.hidden = (conv.unreadCount <= 0);

    [card addSubview:name]; [card addSubview:sub]; [card addSubview:badge];
    [badge mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(card).offset(-12.0);
        make.centerY.equalTo(card);
        make.size.mas_equalTo(CGSizeMake(18.0, 18.0));
    }];
    [name mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(card).offset(12.0);
        make.left.equalTo(card).offset(14.0);
        make.right.equalTo(badge.mas_left).offset(-8.0);
    }];
    [sub mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(name.mas_bottom).offset(4.0);
        make.left.right.equalTo(name);
        make.bottom.equalTo(card).offset(-12.0);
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
- (void)openFindFriends {
    if (![self requireCloudSession]) return;
    SCFriendsViewController *vc = [SCFriendsViewController new];
    vc.initialSegmentIndex = 3;
    [self.navigationController pushViewController:vc animated:YES];
}
- (void)openConversations { if ([self requireCloudSession]) [self.navigationController pushViewController:[SCConversationsViewController new] animated:YES]; }
- (void)openRoomsLobby { if ([self requireCloudSession]) [self.navigationController pushViewController:[SCRoomsLobbyViewController new] animated:YES]; }
- (void)returnToActiveRoom { if ([SCSocialManager sharedManager].activeRoom) [self.navigationController pushViewController:[SCListenRoomViewController new] animated:YES]; }

- (void)handleRoomCardTap:(UIControl *)sender {
    if (![self requireCloudSession]) return;
    __weak typeof(self) weakSelf = self;
    [[SCSocialManager sharedManager] joinRoomWithId:sender.tag inviteCode:nil completion:^(SCSocialRoom *room, NSError *err) {
        if (err || !room) { [SCToast showMessage:err.localizedDescription ?: @"加入失败"]; return; }
        [weakSelf.navigationController pushViewController:[SCListenRoomViewController new] animated:YES];
    }];
}

- (void)handleActivityCardTap:(UIControl *)sender {
    if (![self requireCloudSession]) return;
    for (SCSocialUser *u in [SCSocialManager sharedManager].activityFeed) {
        if (u.userId == sender.tag) {
            [self.navigationController pushViewController:[[SCChatViewController alloc] initWithPeer:u conversationId:0] animated:YES];
            return;
        }
    }
}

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
