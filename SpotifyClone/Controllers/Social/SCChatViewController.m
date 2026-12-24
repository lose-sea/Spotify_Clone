//
//  SCChatViewController.m
//  SpotifyClone
//

#import "SCChatViewController.h"
#import "SCListenRoomViewController.h"
#import "../../Managers/SCSocialManager.h"
#import "../../Managers/SCMusicPlayerManager.h"
#import "../../Services/SCSocialAPIClient.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCURLHelper.h"
#import "../../Utils/SCToast.h"
#import <Masonry/Masonry.h>
#import <SDWebImage/SDWebImage.h>

#pragma mark - 会话列表 Cell

@interface SCConversationCell : UITableViewCell
- (void)configureWithConversation:(SCSocialConversation *)conv;
@end

@implementation SCConversationCell {
    UIView *_avatarView;
    UILabel *_avatarLabel;
    UIView *_onlineDot;
    UILabel *_nameLabel;
    UILabel *_previewLabel;
    UILabel *_badgeLabel;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.selectionStyle = UITableViewCellSelectionStyleNone;

        _avatarView = [UIView new];
        _avatarView.layer.cornerRadius = 24.0;
        _avatarLabel = [UILabel new];
        _avatarLabel.font = [SCTheme sectionTitleFont];
        _avatarLabel.textColor = [SCTheme pureBlackColor];
        _avatarLabel.textAlignment = NSTextAlignmentCenter;
        [_avatarView addSubview:_avatarLabel];

        _onlineDot = [UIView new];
        _onlineDot.backgroundColor = [SCTheme brandGreenColor];
        _onlineDot.layer.cornerRadius = 6.0;
        _onlineDot.layer.borderWidth = 2.0;
        _onlineDot.layer.borderColor = [SCTheme backgroundColor].CGColor;

        _nameLabel = [UILabel new];
        _nameLabel.font = [SCTheme bodyBoldFont];
        _nameLabel.textColor = [SCTheme textPrimaryColor];

        _previewLabel = [UILabel new];
        _previewLabel.font = [SCTheme subheadlineFont];
        _previewLabel.textColor = [SCTheme textSecondaryColor];

        _badgeLabel = [UILabel new];
        _badgeLabel.backgroundColor = [SCTheme brandGreenColor];
        _badgeLabel.textColor = [SCTheme pureBlackColor];
        _badgeLabel.font = [UIFont systemFontOfSize:11.0 weight:UIFontWeightBold];
        _badgeLabel.textAlignment = NSTextAlignmentCenter;
        _badgeLabel.layer.cornerRadius = 10.0;
        _badgeLabel.clipsToBounds = YES;

        [self.contentView addSubview:_avatarView];
        [self.contentView addSubview:_onlineDot];
        [self.contentView addSubview:_nameLabel];
        [self.contentView addSubview:_previewLabel];
        [self.contentView addSubview:_badgeLabel];

        [_avatarView mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(self.contentView).offset(SCMarginHorizontal);
            make.centerY.equalTo(self.contentView);
            make.size.mas_equalTo(CGSizeMake(48.0, 48.0));
        }];
        [_avatarLabel mas_makeConstraints:^(MASConstraintMaker *make) { make.edges.equalTo(_avatarView); }];
        [_onlineDot mas_makeConstraints:^(MASConstraintMaker *make) {
            make.right.bottom.equalTo(_avatarView);
            make.size.mas_equalTo(CGSizeMake(12.0, 12.0));
        }];
        [_badgeLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.right.equalTo(self.contentView).offset(-SCMarginHorizontal);
            make.centerY.equalTo(self.contentView);
            make.width.mas_greaterThanOrEqualTo(20.0);
            make.height.mas_equalTo(20.0);
        }];
        [_nameLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(_avatarView.mas_right).offset(12.0);
            make.right.lessThanOrEqualTo(_badgeLabel.mas_left).offset(-8.0);
            make.bottom.equalTo(self.contentView.mas_centerY).offset(-2.0);
        }];
        [_previewLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(_nameLabel);
            make.right.equalTo(_badgeLabel.mas_left).offset(-8.0);
            make.top.equalTo(self.contentView.mas_centerY).offset(2.0);
        }];
    }
    return self;
}

- (void)configureWithConversation:(SCSocialConversation *)conv {
    uint32_t palette[] = {0x1ED760, 0x509BF5, 0xFFA276, 0xB2A8F6, 0xFF9EBC};
    _avatarView.backgroundColor = [SCTheme colorWithHex:palette[conv.peer.userId % 5] alpha:1.0];
    _avatarLabel.text = [conv.peer avatarInitial];
    _onlineDot.hidden = !conv.peer.isOnline;
    _nameLabel.text = conv.peer.nickname.length > 0 ? conv.peer.nickname : conv.peer.username;

    if ([conv.lastMessage.type isEqualToString:@"track_share"]) {
        _previewLabel.text = [NSString stringWithFormat:@"[歌曲分享] %@", conv.lastMessage.sharedTrack.name ?: conv.lastMessage.body];
    } else if ([conv.lastMessage.type isEqualToString:@"room_invite"]) {
        _previewLabel.text = [NSString stringWithFormat:@"[一起听邀请] %@", conv.lastMessage.invitedRoomName ?: conv.lastMessage.body];
    } else {
        _previewLabel.text = conv.lastMessage.body.length > 0 ? conv.lastMessage.body : @"开始聊天吧";
    }

    _badgeLabel.hidden = (conv.unreadCount <= 0);
    _badgeLabel.text = conv.unreadCount > 99 ? @"99+" : [NSString stringWithFormat:@"%ld", (long)conv.unreadCount];
}

@end

#pragma mark - 会话列表控制器

@interface SCConversationsViewController () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UILabel *emptyLabel;
@end

@implementation SCConversationsViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme backgroundColor];
    [self setupUI];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadData) name:SCSocialStateDidUpdateNotification object:nil];
    [[SCSocialManager sharedManager] refreshConversationsWithCompletion:nil];
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }

- (void)setupUI {
    UIButton *backBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [backBtn setImage:[UIImage systemImageNamed:@"chevron.left"] forState:UIControlStateNormal];
    backBtn.tintColor = [SCTheme textPrimaryColor];
    [backBtn addTarget:self action:@selector(goBack) forControlEvents:UIControlEventTouchUpInside];

    UILabel *title = [UILabel new];
    title.text = @"消息";
    title.font = [SCTheme pageTitleFont];
    title.textColor = [SCTheme textPrimaryColor];

    UIButton *newBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [newBtn setImage:[UIImage systemImageNamed:@"square.and.pencil"] forState:UIControlStateNormal];
    newBtn.tintColor = [SCTheme brandGreenColor];
    [newBtn addTarget:self action:@selector(startNewChat) forControlEvents:UIControlEventTouchUpInside];

    _tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _tableView.backgroundColor = [UIColor clearColor];
    _tableView.separatorColor = [SCTheme separatorColor];
    _tableView.rowHeight = 72.0;
    _tableView.dataSource = self;
    _tableView.delegate = self;
    _tableView.contentInset = UIEdgeInsetsMake(0, 0, SCMiniPlayerHeight + 24.0, 0);
    [_tableView registerClass:[SCConversationCell class] forCellReuseIdentifier:@"ConvCell"];

    _emptyLabel = [UILabel new];
    _emptyLabel.text = @"还没有私信会话，点右上角给好友发消息吧";
    _emptyLabel.font = [SCTheme bodyFont];
    _emptyLabel.textColor = [SCTheme textSecondaryColor];
    _emptyLabel.textAlignment = NSTextAlignmentCenter;

    [self.view addSubview:backBtn];
    [self.view addSubview:title];
    [self.view addSubview:newBtn];
    [self.view addSubview:_tableView];
    [self.view addSubview:_emptyLabel];

    [backBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.view.mas_safeAreaLayoutGuideTop).offset(8.0);
        make.left.equalTo(self.view.mas_safeAreaLayoutGuideLeft).offset(8.0);
        make.size.mas_equalTo(CGSizeMake(40.0, 40.0));
    }];
    [title mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(backBtn.mas_right).offset(4.0);
        make.centerY.equalTo(backBtn);
    }];
    [newBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(self.view.mas_safeAreaLayoutGuideRight).offset(-12.0);
        make.centerY.equalTo(backBtn);
        make.size.mas_equalTo(CGSizeMake(40.0, 40.0));
    }];
    [_tableView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(backBtn.mas_bottom).offset(12.0);
        make.left.right.bottom.equalTo(self.view);
    }];
    [_emptyLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.center.equalTo(_tableView);
    }];
    [self reloadData];
}

- (void)reloadData {
    NSArray *list = [SCSocialManager sharedManager].conversations;
    self.emptyLabel.hidden = (list.count > 0);
    [self.tableView reloadData];
}

- (void)goBack { [self.navigationController popViewControllerAnimated:YES]; }

- (void)startNewChat {
    NSArray<SCSocialUser *> *friends = [SCSocialManager sharedManager].friends;
    if (friends.count == 0) {
        [SCToast showMessage:@"暂无好友，请先去「好友」页关注"];
        return;
    }
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"选择聊天好友" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    sheet.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    __weak typeof(self) weakSelf = self;
    for (SCSocialUser *u in friends) {
        [sheet addAction:[UIAlertAction actionWithTitle:(u.nickname.length > 0 ? u.nickname : u.username) style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            [weakSelf.navigationController pushViewController:[[SCChatViewController alloc] initWithPeer:u conversationId:0] animated:YES];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:sheet animated:YES completion:nil];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)[SCSocialManager sharedManager].conversations.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    SCConversationCell *cell = [tableView dequeueReusableCellWithIdentifier:@"ConvCell" forIndexPath:indexPath];
    [cell configureWithConversation:[SCSocialManager sharedManager].conversations[indexPath.row]];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    SCSocialConversation *conv = [SCSocialManager sharedManager].conversations[indexPath.row];
    SCChatViewController *chatVC = [[SCChatViewController alloc] initWithPeer:conv.peer conversationId:conv.conversationId];
    [self.navigationController pushViewController:chatVC animated:YES];
}

@end

#pragma mark - 聊天气泡 Cell

@interface SCChatMessageCell : UITableViewCell
@property (nonatomic, copy, nullable) dispatch_block_t onCardTap;
- (void)configureWithMessage:(SCSocialMessage *)msg isMine:(BOOL)isMine;
@end

@implementation SCChatMessageCell {
    UIView *_bubble;
    UILabel *_bodyLabel;
    UIView *_cardView;
    UIImageView *_cardCover;
    UILabel *_cardTitle;
    UILabel *_cardSub;
    MASConstraint *_bubbleLeft;
    MASConstraint *_bubbleRight;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.selectionStyle = UITableViewCellSelectionStyleNone;

        _bubble = [UIView new];
        _bubble.layer.cornerRadius = 14.0;
        [self.contentView addSubview:_bubble];

        _bodyLabel = [UILabel new];
        _bodyLabel.font = [SCTheme bodyFont];
        _bodyLabel.numberOfLines = 0;

        _cardView = [UIView new];
        _cardView.backgroundColor = [[SCTheme pureBlackColor] colorWithAlphaComponent:0.22];
        _cardView.layer.cornerRadius = 10.0;
        _cardView.userInteractionEnabled = YES;
        [_cardView addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleCardTap)]];

        _cardCover = [UIImageView new];
        _cardCover.contentMode = UIViewContentModeScaleAspectFill;
        _cardCover.layer.cornerRadius = 6.0;
        _cardCover.clipsToBounds = YES;
        _cardCover.backgroundColor = [SCTheme cardColor];
        _cardCover.tintColor = [SCTheme brandGreenColor];

        _cardTitle = [UILabel new];
        _cardTitle.font = [SCTheme subheadlineBoldFont];
        _cardTitle.textColor = [SCTheme textPrimaryColor];

        _cardSub = [UILabel new];
        _cardSub.font = [SCTheme captionFont];
        _cardSub.textColor = [SCTheme textSecondaryColor];

        [_cardView addSubview:_cardCover];
        [_cardView addSubview:_cardTitle];
        [_cardView addSubview:_cardSub];

        UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[_bodyLabel, _cardView]];
        stack.axis = UILayoutConstraintAxisVertical;
        stack.spacing = 8.0;
        [_bubble addSubview:stack];

        [_bubble mas_makeConstraints:^(MASConstraintMaker *make) {
            make.top.bottom.equalTo(self.contentView).inset(6.0);
            make.width.mas_lessThanOrEqualTo(270.0);
            _bubbleLeft = make.left.equalTo(self.contentView).offset(SCMarginHorizontal);
            _bubbleRight = make.right.equalTo(self.contentView).offset(-SCMarginHorizontal);
        }];
        [_bubbleRight uninstall];

        [stack mas_makeConstraints:^(MASConstraintMaker *make) {
            make.edges.equalTo(_bubble).insets(UIEdgeInsetsMake(10.0, 12.0, 10.0, 12.0));
        }];
        [_cardCover mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.top.bottom.equalTo(_cardView).inset(8.0);
            make.size.mas_equalTo(CGSizeMake(42.0, 42.0));
        }];
        [_cardTitle mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(_cardCover.mas_right).offset(10.0);
            make.right.equalTo(_cardView).offset(-10.0);
            make.bottom.equalTo(_cardView.mas_centerY);
        }];
        [_cardSub mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.right.equalTo(_cardTitle);
            make.top.equalTo(_cardView.mas_centerY).offset(2.0);
        }];
    }
    return self;
}

- (void)configureWithMessage:(SCSocialMessage *)msg isMine:(BOOL)isMine {
    if (isMine) {
        [_bubbleLeft uninstall];
        [_bubbleRight install];
        _bubble.backgroundColor = [SCTheme brandGreenDarkColor];
        _bodyLabel.textColor = [SCTheme pureBlackColor];
        _cardTitle.textColor = [SCTheme textPrimaryColor];
        _cardSub.textColor = [[SCTheme textPrimaryColor] colorWithAlphaComponent:0.85];
    } else {
        [_bubbleRight uninstall];
        [_bubbleLeft install];
        _bubble.backgroundColor = [SCTheme cardColor];
        _bodyLabel.textColor = [SCTheme textPrimaryColor];
        _cardTitle.textColor = [SCTheme textPrimaryColor];
        _cardSub.textColor = [SCTheme textSecondaryColor];
    }

    _bodyLabel.text = msg.body;
    _bodyLabel.hidden = (msg.body.length == 0);

    if ([msg.type isEqualToString:@"track_share"] && msg.sharedTrack) {
        _cardView.hidden = NO;
        _cardTitle.text = msg.sharedTrack.name;
        _cardSub.text = [NSString stringWithFormat:@"%@ · 点击播放", msg.sharedTrack.artistName];
        [_cardCover sd_setImageWithURL:[SCURLHelper imageURLWithString:msg.sharedTrack.coverURL size:120]
                      placeholderImage:[UIImage systemImageNamed:@"music.note"]];
    } else if ([msg.type isEqualToString:@"room_invite"]) {
        _cardView.hidden = NO;
        _cardTitle.text = msg.invitedRoomName ?: @"一起听房间";
        _cardSub.text = [NSString stringWithFormat:@"邀请码 %@ · 点击加入", msg.invitedRoomInviteCode ?: @""];
        _cardCover.image = [UIImage systemImageNamed:@"headphones"];
        _cardCover.contentMode = UIViewContentModeCenter;
    } else {
        _cardView.hidden = YES;
    }
}

- (void)handleCardTap { if (self.onCardTap) self.onCardTap(); }

@end

#pragma mark - 聊天页控制器

@interface SCChatViewController () <UITableViewDataSource, UITextFieldDelegate>
@property (nonatomic, strong) SCSocialUser *peer;
@property (nonatomic, assign) int64_t conversationId;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIView *inputBar;
@property (nonatomic, strong) UITextField *inputField;
@property (nonatomic, strong) MASConstraint *inputBottomConstraint;
@property (nonatomic, copy) NSArray<SCSocialMessage *> *messages;
@end

@implementation SCChatViewController

- (instancetype)initWithPeer:(SCSocialUser *)peer conversationId:(int64_t)conversationId {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _peer = peer;
        _conversationId = conversationId;
        _messages = @[];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme backgroundColor];
    [self setupUI];

    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(handleIncomingMessage:) name:SCSocialMessageDidReceiveNotification object:nil];
    [nc addObserver:self selector:@selector(handleKeyboard:) name:UIKeyboardWillChangeFrameNotification object:nil];

    [self ensureConversationAndLoadMessages];
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }

- (void)setupUI {
    UIButton *backBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [backBtn setImage:[UIImage systemImageNamed:@"chevron.left"] forState:UIControlStateNormal];
    backBtn.tintColor = [SCTheme textPrimaryColor];
    [backBtn addTarget:self action:@selector(goBack) forControlEvents:UIControlEventTouchUpInside];

    UILabel *title = [UILabel new];
    title.text = self.peer.nickname.length > 0 ? self.peer.nickname : self.peer.username;
    title.font = [SCTheme sectionTitleFont];
    title.textColor = [SCTheme textPrimaryColor];

    _tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _tableView.backgroundColor = [UIColor clearColor];
    _tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    _tableView.dataSource = self;
    _tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeInteractive;
    _tableView.estimatedRowHeight = 76.0;
    _tableView.rowHeight = UITableViewAutomaticDimension;
    [_tableView registerClass:[SCChatMessageCell class] forCellReuseIdentifier:@"MsgCell"];

    _inputBar = [UIView new];
    _inputBar.backgroundColor = [SCTheme surfaceElevatedColor];

    UIButton *plusBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [plusBtn setImage:[UIImage systemImageNamed:@"plus.circle.fill"] forState:UIControlStateNormal];
    plusBtn.tintColor = [SCTheme brandGreenColor];
    [plusBtn addTarget:self action:@selector(openShareSheet) forControlEvents:UIControlEventTouchUpInside];

    _inputField = [UITextField new];
    _inputField.backgroundColor = [SCTheme cardColor];
    _inputField.textColor = [SCTheme textPrimaryColor];
    _inputField.tintColor = [SCTheme brandGreenColor];
    _inputField.font = [SCTheme bodyFont];
    _inputField.layer.cornerRadius = 18.0;
    _inputField.leftView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 14.0, 36.0)];
    _inputField.leftViewMode = UITextFieldViewModeAlways;
    _inputField.returnKeyType = UIReturnKeySend;
    _inputField.delegate = self;
    _inputField.attributedPlaceholder = [[NSAttributedString alloc] initWithString:@"输入消息..." attributes:@{NSForegroundColorAttributeName: [SCTheme textMutedColor]}];

    UIButton *sendBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [sendBtn setTitle:@"发送" forState:UIControlStateNormal];
    sendBtn.titleLabel.font = [SCTheme subheadlineBoldFont];
    [sendBtn setTitleColor:[SCTheme pureBlackColor] forState:UIControlStateNormal];
    sendBtn.backgroundColor = [SCTheme brandGreenColor];
    sendBtn.layer.cornerRadius = 17.0;
    [sendBtn addTarget:self action:@selector(sendTextMessage) forControlEvents:UIControlEventTouchUpInside];

    [self.view addSubview:backBtn];
    [self.view addSubview:title];
    [self.view addSubview:_tableView];
    [self.view addSubview:_inputBar];
    [_inputBar addSubview:plusBtn];
    [_inputBar addSubview:_inputField];
    [_inputBar addSubview:sendBtn];

    [backBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.view.mas_safeAreaLayoutGuideTop).offset(8.0);
        make.left.equalTo(self.view.mas_safeAreaLayoutGuideLeft).offset(8.0);
        make.size.mas_equalTo(CGSizeMake(40.0, 40.0));
    }];
    [title mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(backBtn.mas_right).offset(4.0);
        make.centerY.equalTo(backBtn);
    }];
    [_inputBar mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.right.equalTo(self.view);
        self.inputBottomConstraint = make.bottom.equalTo(self.view.mas_safeAreaLayoutGuideBottom).offset(-(SCMiniPlayerHeight + 58.0));
        make.height.mas_equalTo(56.0);
    }];
    [plusBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(_inputBar).offset(10.0);
        make.centerY.equalTo(_inputBar);
        make.size.mas_equalTo(CGSizeMake(36.0, 36.0));
    }];
    [sendBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(_inputBar).offset(-12.0);
        make.centerY.equalTo(_inputBar);
        make.size.mas_equalTo(CGSizeMake(56.0, 34.0));
    }];
    [_inputField mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(plusBtn.mas_right).offset(8.0);
        make.right.equalTo(sendBtn.mas_left).offset(-8.0);
        make.centerY.equalTo(_inputBar);
        make.height.mas_equalTo(36.0);
    }];
    [_tableView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(backBtn.mas_bottom).offset(8.0);
        make.left.right.equalTo(self.view);
        make.bottom.equalTo(_inputBar.mas_top);
    }];
}

- (void)ensureConversationAndLoadMessages {
    __weak typeof(self) weakSelf = self;
    void (^loadMsgs)(int64_t) = ^(int64_t cid) {
        weakSelf.conversationId = cid;
        [[SCSocialAPIClient sharedClient] fetchMessagesForConversationId:cid completion:^(NSArray<SCSocialMessage *> *msgs, NSError *err) {
            if (err) { [SCToast showMessage:err.localizedDescription]; return; }
            weakSelf.messages = msgs ?: @[];
            [weakSelf.tableView reloadData];
            [weakSelf scrollToBottomAnimated:NO];
            SCSocialMessage *last = weakSelf.messages.lastObject;
            if (last) {
                [[SCSocialAPIClient sharedClient] markConversationRead:cid lastReadMessageId:last.messageId completion:^(NSError * __unused e) {
                    [[SCSocialManager sharedManager] refreshConversationsWithCompletion:nil];
                }];
            }
        }];
    };

    if (self.conversationId > 0) {
        loadMsgs(self.conversationId);
    } else {
        [[SCSocialAPIClient sharedClient] openConversationWithPeerId:self.peer.userId completion:^(SCSocialConversation *conv, NSError *err) {
            if (err || !conv) { [SCToast showMessage:err.localizedDescription ?: @"创建会话失败"]; return; }
            loadMsgs(conv.conversationId);
        }];
    }
}

- (void)handleIncomingMessage:(NSNotification *)note {
    SCSocialMessage *msg = note.object;
    if (![msg isKindOfClass:[SCSocialMessage class]] || msg.conversationId != self.conversationId) return;
    for (SCSocialMessage *old in self.messages) {
        if (old.messageId == msg.messageId) return;
    }
    NSMutableArray *arr = [self.messages mutableCopy];
    [arr addObject:msg];
    self.messages = arr;
    [self.tableView reloadData];
    [self scrollToBottomAnimated:YES];
    [[SCSocialAPIClient sharedClient] markConversationRead:self.conversationId lastReadMessageId:msg.messageId completion:nil];
}

- (void)handleKeyboard:(NSNotification *)note {
    CGRect endFrame = [note.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    CGRect converted = [self.view convertRect:endFrame fromView:nil];
    CGFloat overlap = MAX(0, CGRectGetHeight(self.view.bounds) - CGRectGetMinY(converted) - self.view.safeAreaInsets.bottom);
    CGFloat baseOffset = SCMiniPlayerHeight + 58.0;
    self.inputBottomConstraint.mas_equalTo(-(MAX(baseOffset, overlap + 6.0)));
    [UIView animateWithDuration:0.25 animations:^{ [self.view layoutIfNeeded]; }];
}

- (void)scrollToBottomAnimated:(BOOL)animated {
    if (self.messages.count == 0) return;
    NSIndexPath *last = [NSIndexPath indexPathForRow:self.messages.count - 1 inSection:0];
    [self.tableView scrollToRowAtIndexPath:last atScrollPosition:UITableViewScrollPositionBottom animated:animated];
}

- (void)sendTextMessage {
    NSString *text = [self.inputField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (text.length == 0 || self.conversationId <= 0) return;
    self.inputField.text = @"";
    [[SCSocialAPIClient sharedClient] sendMessageToConversationId:self.conversationId
                                                      clientMsgId:NSUUID.UUID.UUIDString
                                                             type:@"text"
                                                             body:text
                                                          payload:nil
                                                       completion:^(__unused SCSocialMessage *msg, NSError *err) {
        if (err) [SCToast showMessage:err.localizedDescription ?: @"发送失败"];
    }];
}

- (void)openShareSheet {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"分享内容" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    sheet.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    __weak typeof(self) weakSelf = self;

    SCSongModel *curSong = [SCMusicPlayerManager sharedManager].currentSong;
    if (curSong.songId.length > 0) {
        [sheet addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"分享当前歌曲《%@》", curSong.name]
                                                  style:UIAlertActionStyleDefault
                                                handler:^(__unused UIAlertAction *a) {
            [[SCSocialManager sharedManager] shareSong:curSong toFriendId:weakSelf.peer.userId completion:^(BOOL ok, NSString *err) {
                [SCToast showMessage:ok ? @"已发送歌曲卡片" : (err ?: @"分享失败")];
            }];
        }]];
    }

    SCSocialRoom *room = [SCSocialManager sharedManager].activeRoom;
    if (room) {
        [sheet addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"邀请TA加入《%@》", room.name]
                                                  style:UIAlertActionStyleDefault
                                                handler:^(__unused UIAlertAction *a) {
            [[SCSocialManager sharedManager] inviteFriendId:weakSelf.peer.userId toActiveRoomWithCompletion:^(BOOL ok, NSString *err) {
                [SCToast showMessage:ok ? @"已发送房间邀请" : (err ?: @"发送失败")];
            }];
        }]];
    }

    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:sheet animated:YES completion:nil];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [self sendTextMessage];
    return YES;
}

- (void)goBack { [self.navigationController popViewControllerAnimated:YES]; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.messages.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    SCChatMessageCell *cell = [tableView dequeueReusableCellWithIdentifier:@"MsgCell" forIndexPath:indexPath];
    SCSocialMessage *msg = self.messages[indexPath.row];
    BOOL isMine = (msg.senderId == [SCSocialManager sharedManager].meProfile.userId);
    [cell configureWithMessage:msg isMine:isMine];

    __weak typeof(self) weakSelf = self;
    cell.onCardTap = ^{
        if ([msg.type isEqualToString:@"track_share"] && msg.sharedTrack) {
            [[SCMusicPlayerManager sharedManager] playSong:[msg.sharedTrack toSongModel]];
            [SCToast showMessage:[NSString stringWithFormat:@"正在播放《%@》", msg.sharedTrack.name]];
        } else if ([msg.type isEqualToString:@"room_invite"]) {
            [[SCSocialManager sharedManager] joinRoomWithId:msg.invitedRoomId inviteCode:msg.invitedRoomInviteCode completion:^(SCSocialRoom *room, NSError *err) {
                if (err || !room) { [SCToast showMessage:err.localizedDescription ?: @"加入房间失败"]; return; }
                [weakSelf.navigationController pushViewController:[[SCListenRoomViewController alloc] init] animated:YES];
            }];
        }
    };
    return cell;
}

@end
