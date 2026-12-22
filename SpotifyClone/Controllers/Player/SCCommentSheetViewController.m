//
//  SCCommentSheetViewController.m
//  SpotifyClone
//

#import "SCCommentSheetViewController.h"
#import "../../Models/SCCommentModel.h"
#import "../../Services/SCCommentService.h"
#import "../../Managers/SCUserManager.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCToast.h"
#import "../../Utils/SCURLHelper.h"
#import <Masonry/Masonry.h>
#import <SDWebImage/SDWebImage.h>

/// 只格式化展示文案：满一万后按千位四舍五入，保留一位小数（含末尾的 0）。
static NSString *SCCommentCountText(NSInteger count) {
    if (count < 10000) return [NSString stringWithFormat:@"%ld", (long)count];
    NSInteger tenths = count / 1000 + (count % 1000 >= 500);
    return [NSString stringWithFormat:@"%ld.%ldw", (long)(tenths / 10), (long)(tenths % 10)];
}

@interface SCCommentSheetViewController () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) SCCommentService *service;
@property (nonatomic, strong) UILabel *heading;
@property (nonatomic, strong) UITextField *input;
@property (nonatomic, strong) UIButton *contextButton;
@property (nonatomic, strong) SCThreadComment *replyRoot, *target;
@property (nonatomic, assign) NSInteger commentCount;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIActivityIndicatorView *loadingView;
@property (nonatomic, strong) UILabel *stateLabel;
@property (nonatomic, strong) UIButton *retryButton;
@property (nonatomic, copy) NSArray<SCThreadComment *> *comments;
@end

/// 每个楼层末尾只有一行操作栏，两个按钮独立响应，收起不必等到最后一页。
@interface SCReplyControlsCell : UITableViewCell
@property (nonatomic, strong) UIButton *expandButton, *collapseButton;
@property (nonatomic, copy) void (^onTap)(BOOL collapse);
- (void)configureWithRoot:(SCThreadComment *)root;
@end

@implementation SCReplyControlsCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if (!(self = [super initWithStyle:style reuseIdentifier:identifier])) return nil;
    self.backgroundColor = SCTheme.backgroundColor;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    UIView *line = [UIView new];
    line.backgroundColor = SCTheme.separatorColor;
    _expandButton = [self buttonWithIcon:@"chevron.down"];
    _collapseButton = [self buttonWithIcon:@"chevron.up"];
    [_collapseButton setTitle:@"收起" forState:UIControlStateNormal];
    UIStackView *buttons = [[UIStackView alloc] initWithArrangedSubviews:@[_expandButton, _collapseButton]];
    buttons.spacing = 18;
    [self.contentView addSubview:line];
    [self.contentView addSubview:buttons];
    [line mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(self.contentView).offset(64);
        make.centerY.equalTo(self.contentView);
        make.size.mas_equalTo(CGSizeMake(22, 1));
    }];
    [buttons mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(line.mas_right).offset(8);
        make.right.lessThanOrEqualTo(self.contentView).offset(-SCMarginHorizontal);
        make.top.bottom.equalTo(self.contentView);
        make.height.mas_equalTo(44).priorityHigh();
    }];
    return self;
}

- (UIButton *)buttonWithIcon:(NSString *)icon {
    UIButtonConfiguration *config = UIButtonConfiguration.plainButtonConfiguration;
    config.image = [UIImage systemImageNamed:icon];
    config.preferredSymbolConfigurationForImage = [UIImageSymbolConfiguration configurationWithTextStyle:UIFontTextStyleCaption2];
    config.imagePlacement = NSDirectionalRectEdgeTrailing;
    config.imagePadding = 4;
    config.contentInsets = NSDirectionalEdgeInsetsMake(0, 4, 0, 4);
    config.baseForegroundColor = SCTheme.textSecondaryColor;
    config.titleTextAttributesTransformer = ^NSDictionary *(NSDictionary *attributes) {
        NSMutableDictionary *result = [attributes mutableCopy];
        result[NSFontAttributeName] = SCTheme.subheadlineBoldFont;
        return result;
    };
    UIButton *button = [UIButton buttonWithConfiguration:config primaryAction:nil];
    [button addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (void)tapped:(UIButton *)sender {
    if (self.onTap) self.onTap(sender == self.collapseButton);
}

- (void)configureWithRoot:(SCThreadComment *)root {
    // 即使服务端已经没有下一页，收起后缓存中仍可能有未展示的回复。
    self.expandButton.hidden = !root.hasMore && root.visibleCount >= (NSInteger)root.replies.count;
    self.collapseButton.hidden = root.visibleCount == 0;
    self.expandButton.enabled = !root.loading;
    NSString *title = root.visibleCount ? @"展开更多" : [NSString stringWithFormat:@"展开%@条回复", SCCommentCountText(root.replyCount)];
    if (root.failed) title = @"加载失败，重试";
    [self.expandButton setTitle:root.loading ? @"正在加载…" : title forState:UIControlStateNormal];
}
@end

/// 主评与回复使用不同复用池，缩进和头像尺寸只在创建时约束一次。
@interface SCCommentTableViewCell : UITableViewCell
@property (nonatomic, strong) UIImageView *avatar;
@property (nonatomic, strong) UILabel *initialLabel;
- (void)showAvatarForComment:(SCThreadComment *)item;
@property (nonatomic, strong) UILabel *author, *body, *meta;
@property (nonatomic, strong) UIButton *heart, *reply;
@property (nonatomic, copy) void (^onAction)(BOOL like);
@end

@implementation SCCommentTableViewCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if (!(self = [super initWithStyle:style reuseIdentifier:identifier])) return nil;
    BOOL nested = [identifier isEqualToString:@"ReplyCell"];
    CGFloat side = nested ? 24 : 38;
    self.backgroundColor = SCTheme.backgroundColor;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    _avatar = [UIImageView new];
    _avatar.contentMode = UIViewContentModeScaleAspectFill;
    _avatar.tintColor = SCTheme.textMutedColor;
    _avatar.layer.cornerRadius = side / 2;
    _avatar.clipsToBounds = YES;
    _initialLabel = [UILabel new];
    _initialLabel.font = nested ? SCTheme.subheadlineBoldFont : SCTheme.bodyBoldFont;
    _initialLabel.textColor = SCTheme.pureBlackColor;
    _initialLabel.textAlignment = NSTextAlignmentCenter;
    [_avatar addSubview:_initialLabel];
    [_initialLabel mas_makeConstraints:^(MASConstraintMaker *make) { make.edges.equalTo(_avatar); }];
    _author = [UILabel new]; _body = [UILabel new]; _meta = [UILabel new];
    _author.font = SCTheme.subheadlineBoldFont;
    _body.font = SCTheme.bodyFont;
    _body.textColor = SCTheme.textPrimaryColor;
    _body.numberOfLines = 0;
    _meta.font = SCTheme.captionFont;
    _author.textColor = _meta.textColor = SCTheme.textSecondaryColor;
    [_meta setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    _reply = [UIButton buttonWithType:UIButtonTypeSystem];
    [_reply setTitle:@"回复" forState:UIControlStateNormal];
    _reply.tintColor = SCTheme.textSecondaryColor;
    _heart = [UIButton buttonWithType:UIButtonTypeSystem];
    for (UIButton *btn in @[_reply, _heart]) {
        btn.titleLabel.font = SCTheme.subheadlineFont;
        [btn addTarget:self action:@selector(tap:) forControlEvents:UIControlEventTouchUpInside];
        [btn mas_makeConstraints:^(MASConstraintMaker *make) { make.width.mas_greaterThanOrEqualTo(44); }];
    }
    UIStackView *actions = [[UIStackView alloc] initWithArrangedSubviews:@[_meta, _reply, [UIView new], _heart]];
    actions.spacing = 6;
    UIStackView *text = [[UIStackView alloc] initWithArrangedSubviews:@[_author, _body, actions]];
    text.axis = UILayoutConstraintAxisVertical;
    [text setCustomSpacing:5 afterView:_author];
    [self.contentView addSubview:_avatar]; [self.contentView addSubview:text];
    [_avatar mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.contentView).offset(10);
        make.left.equalTo(self.contentView).offset(nested ? 64 : SCMarginHorizontal);
        make.size.mas_equalTo(CGSizeMake(side, side));
    }];
    [text mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(_avatar); make.left.equalTo(_avatar.mas_right).offset(10);
        make.right.equalTo(self.contentView).offset(-SCMarginHorizontal); make.bottom.equalTo(self.contentView);
    }];
    [actions mas_makeConstraints:^(MASConstraintMaker *make) { make.height.mas_equalTo(38); }];
    return self;
}

/// 本机账号使用资料页的首字头像。复用网络评论行时先取消图片请求，避免迟到的头像盖住字母。
- (void)showAvatarForComment:(SCThreadComment *)item {
    self.initialLabel.hidden = !item.local;
    if (item.local) {
        [self.avatar sd_cancelCurrentImageLoad];
        self.avatar.image = nil;
        SCUserModel *user = SCUserManager.sharedManager.currentUser;
        self.initialLabel.text = user.avatarInitial ?: @"G";
        self.avatar.backgroundColor = [SCTheme colorWithHex:(user.isGuest ? 0xB46B48 : 0x509BF5) alpha:1.0];
    } else {
        self.avatar.backgroundColor = nil;
        [self.avatar sd_setImageWithURL:[SCURLHelper imageURLWithString:item.user.avatarURL size:100]
                      placeholderImage:[UIImage systemImageNamed:@"person.crop.circle.fill"]];
    }
}

- (void)tap:(UIButton *)sender { if (self.onAction) self.onAction(sender == self.heart); }
- (void)showLiked:(BOOL)liked count:(NSInteger)count {
    self.heart.tintColor = liked ? SCTheme.brandGreenColor : SCTheme.textSecondaryColor;
    [self.heart setImage:[UIImage systemImageNamed:liked ? @"heart.fill" : @"heart"] forState:UIControlStateNormal];
    NSInteger total = count + (liked ? 1 : 0);
    [self.heart setTitle:total ? [NSString stringWithFormat:@" %@", SCCommentCountText(total)] : nil forState:UIControlStateNormal];
    self.heart.accessibilityLabel = liked ? @"取消喜欢（仅本机）" : @"喜欢（仅本机）";
}
@end

@implementation SCCommentSheetViewController

- (instancetype)initWithSongId:(NSString *)songId commentCount:(NSInteger)commentCount {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _service = [[SCCommentService alloc] initWithSongId:songId];
        _commentCount = commentCount;
        _comments = @[];
        self.modalPresentationStyle = UIModalPresentationPageSheet;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme backgroundColor];
    [self setupUI];
    [self loadComments];
    // 抽屉跨午夜或系统时间变化时，重新计算本机评论的日期标签。
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refreshCommentTimes:)
                                              name:UIApplicationSignificantTimeChangeNotification object:nil];
}

- (void)refreshCommentTimes:(NSNotification *)notification {
    [self.tableView reloadData];
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)setupUI {
    UIView *handle = [[UIView alloc] init];
    handle.backgroundColor = [SCTheme textMutedColor];
    handle.layer.cornerRadius = 2.0;
    [self.view addSubview:handle];

    UILabel *title = self.heading = [[UILabel alloc] init];
    title.text = self.commentCount > 0 ? [NSString stringWithFormat:@"%@ 条评论", SCCommentCountText(self.commentCount)] : @"评论";
    title.font = [SCTheme bodyBoldFont];
    title.textColor = [SCTheme textPrimaryColor];
    title.textAlignment = NSTextAlignmentCenter;
    [self.view addSubview:title];

    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    [close setImage:[UIImage systemImageNamed:@"chevron.down"] forState:UIControlStateNormal];
    close.tintColor = [SCTheme textPrimaryColor];
    [close addTarget:self action:@selector(handleClose) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:close];

    self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    self.tableView.backgroundColor = [SCTheme backgroundColor];
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 110.0;
    [self.tableView registerClass:[SCCommentTableViewCell class] forCellReuseIdentifier:@"CommentCell"];
    [self.view addSubview:self.tableView];

    self.loadingView = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleLarge];
    self.loadingView.color = [SCTheme brandGreenColor];
    [self.view addSubview:self.loadingView];

    self.stateLabel = [[UILabel alloc] init];
    self.stateLabel.font = [SCTheme bodyFont];
    self.stateLabel.textColor = [SCTheme textSecondaryColor];
    self.stateLabel.textAlignment = NSTextAlignmentCenter;
    self.stateLabel.numberOfLines = 0;
    self.stateLabel.hidden = YES;
    [self.view addSubview:self.stateLabel];

    self.retryButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.retryButton setTitle:@"重新加载" forState:UIControlStateNormal];
    [self.retryButton setTitleColor:[SCTheme pureBlackColor] forState:UIControlStateNormal];
    self.retryButton.backgroundColor = [SCTheme textPrimaryColor];
    self.retryButton.layer.cornerRadius = 20.0;
    self.retryButton.hidden = YES;
    [self.retryButton addTarget:self action:@selector(loadComments) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.retryButton];

    [handle mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.view).offset(8.0);
        make.centerX.equalTo(self.view);
        make.size.mas_equalTo(CGSizeMake(40.0, 4.0));
    }];
    [title mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(handle.mas_bottom).offset(12.0);
        make.centerX.equalTo(self.view);
    }];
    [close mas_makeConstraints:^(MASConstraintMaker *make) {
        make.centerY.equalTo(title);
        make.right.equalTo(self.view).offset(-16.0);
        make.size.mas_equalTo(CGSizeMake(36.0, 36.0));
    }];
    [self.tableView registerClass:SCCommentTableViewCell.class forCellReuseIdentifier:@"ReplyCell"];
    [self.tableView registerClass:SCReplyControlsCell.class forCellReuseIdentifier:@"Expand"];
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    self.contextButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.contextButton.titleLabel.font = SCTheme.captionFont;
    self.contextButton.tintColor = SCTheme.textSecondaryColor;
    [self.contextButton addTarget:self action:@selector(cancelReply) forControlEvents:UIControlEventTouchUpInside];
    self.input = [UITextField new];
    self.input.font = SCTheme.bodyFont;
    self.input.textColor = SCTheme.textPrimaryColor;
    self.input.clearButtonMode = UITextFieldViewModeWhileEditing;
    self.input.returnKeyType = UIReturnKeySend;
    [self.input addTarget:self action:@selector(sendText) forControlEvents:UIControlEventEditingDidEndOnExit];
    UIButton *send = [UIButton buttonWithType:UIButtonTypeSystem];
    [send setTitle:@"发送" forState:UIControlStateNormal];
    send.tintColor = SCTheme.brandGreenColor;
    [send addTarget:self action:@selector(sendText) forControlEvents:UIControlEventTouchUpInside];
    UIStackView *bar = [[UIStackView alloc] initWithArrangedSubviews:@[self.input, send]];
    bar.backgroundColor = SCTheme.cardColor; bar.layer.cornerRadius = 22;
    bar.layoutMarginsRelativeArrangement = YES; bar.layoutMargins = UIEdgeInsetsMake(0,16,0,12);
    [self.view addSubview:bar]; [self.view addSubview:self.contextButton];
    [self cancelReply];
    // 键盘收起时跟随底部安全区，弹起时输入栏自动上移。
    MASViewAttribute *keyboard = [[MASViewAttribute alloc] initWithView:self.view item:self.view.keyboardLayoutGuide layoutAttribute:NSLayoutAttributeTop];
    [bar mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.right.equalTo(self.view).inset(SCMarginHorizontal); make.height.mas_equalTo(44);
        make.bottom.equalTo(keyboard).offset(-6);
    }];
    [send mas_makeConstraints:^(MASConstraintMaker *make) { make.width.mas_equalTo(48); }];
    [self.contextButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.right.equalTo(bar); make.height.mas_equalTo(30); make.bottom.equalTo(bar.mas_top);
    }];
    [self.tableView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(title.mas_bottom).offset(12.0);
        make.left.right.equalTo(self.view); make.bottom.equalTo(self.contextButton.mas_top);
    }];
    [self.loadingView mas_makeConstraints:^(MASConstraintMaker *make) { make.center.equalTo(self.tableView); }];
    [self.stateLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.center.equalTo(self.tableView);
        make.left.equalTo(self.view).offset(32.0);
        make.right.equalTo(self.view).offset(-32.0);
    }];
    [self.retryButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.stateLabel.mas_bottom).offset(16.0);
        make.centerX.equalTo(self.view);
        make.size.mas_equalTo(CGSizeMake(120.0, 40.0));
    }];
}

- (void)loadComments {
    self.input.enabled = NO;
    [self.loadingView startAnimating];
    self.stateLabel.hidden = YES;
    self.retryButton.hidden = YES;
    __weak typeof(self) weakSelf = self;
    [self.service fetchThreads:^(NSArray<SCThreadComment *> *items, NSInteger total, NSError *error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        [strongSelf.loadingView stopAnimating];
        if (error) {
            strongSelf.stateLabel.text = [NSString stringWithFormat:@"评论加载失败\n%@", error.localizedDescription ?: @"请稍后重试"];
            strongSelf.stateLabel.hidden = NO;
            strongSelf.retryButton.hidden = NO;
            return;
        }
        strongSelf.input.enabled = YES;
        strongSelf.comments = items;
        strongSelf.commentCount = total;
        strongSelf.heading.text = [NSString stringWithFormat:@"%@ 条评论", SCCommentCountText(total)];
        strongSelf.stateLabel.text = strongSelf.comments.count > 0 ? @"" : @"还没有评论";
        strongSelf.stateLabel.hidden = (strongSelf.comments.count > 0);
        [strongSelf.tableView reloadData];
    }];
}

/// 一条主评对应一个分区：主评、已展开的回复、最后一行展开/收起。
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return self.comments.count; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    SCThreadComment *root = self.comments[section];
    return 1 + root.visibleCount + (root.replyCount > 0);
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    SCThreadComment *root = self.comments[path.section];
    if (path.row > root.visibleCount) {
        SCReplyControlsCell *cell = [tableView dequeueReusableCellWithIdentifier:@"Expand" forIndexPath:path];
        [cell configureWithRoot:root];
        __weak typeof(self) weakSelf = self;
        cell.onTap = ^(BOOL collapse) {
            [weakSelf updateThread:root collapse:collapse];
        };
        return cell;
    }
    SCThreadComment *item = path.row ? root.replies[path.row-1] : root;
    SCCommentTableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:path.row ? @"ReplyCell" : @"CommentCell" forIndexPath:path];
    NSString *name = item.user.nickname.length ? item.user.nickname : @"用户";
    NSString *to = item.replyTo;
    cell.author.text = to.length ? [NSString stringWithFormat:@"%@  ▸  %@", name, to] : name;
    cell.body.text = item.content;
    NSString *place = item.local ? @"仅本机" : item.ipLocation[@"location"];
    NSString *time = [item displayTimeAtDate:NSDate.date];
    cell.meta.text = [place isKindOfClass:NSString.class] && place.length ? [NSString stringWithFormat:@"%@ · %@", time, place] : time;
    [cell showAvatarForComment:item];
    [cell showLiked:[self.service isLiked:item] count:item.likedCount];
    __weak typeof(self) weakSelf = self;
    __weak SCCommentTableViewCell *weakCell = cell;
    cell.onAction = ^(BOOL like) {
        if (like) {
            [weakSelf.service toggleLike:item];
            [weakCell showLiked:[weakSelf.service isLiked:item] count:item.likedCount];
        } else {
            weakSelf.replyRoot = root; weakSelf.target = item;
            weakSelf.contextButton.enabled = YES;
            weakSelf.input.placeholder = [@"回复 " stringByAppendingString:name];
            [weakSelf.contextButton setTitle:[NSString stringWithFormat:@"回复 %@ · 仅本机 · 取消", name] forState:UIControlStateNormal];
            [weakSelf.input becomeFirstResponder];
        }
    };
    return cell;
}

/// 通过楼主对象查当前分区，避免发新评论后使用旧 indexPath。
- (void)updateThread:(SCThreadComment *)root collapse:(BOOL)collapse {
    NSUInteger section = [self.comments indexOfObjectIdenticalTo:root];
    if (section == NSNotFound) return;
    if (collapse) {
        [self.service collapseThread:root];
        [self.tableView reloadData];
        [self.tableView scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:section] atScrollPosition:UITableViewScrollPositionNone animated:NO];
        return;
    }
    __weak typeof(self) weakSelf = self;
    [self.service expandThread:root completion:^(NSError *error) {
        [weakSelf.tableView reloadData];
        if (weakSelf && error) [SCToast showMessage:@"回复加载失败，请重试"];
    }];
    if (root.loading) [self.tableView reloadData];
}

- (void)cancelReply {
    self.replyRoot = nil; self.target = nil;
    self.contextButton.enabled = NO;
    self.input.placeholder = @"善语结善缘，恶言伤人心";
    [self.contextButton setTitle:@"喜欢和发言仅本机可见" forState:UIControlStateNormal];
}

/// 通过模型定位楼层，避免异步分页或插入主评论后沿用旧下标。
- (void)sendText {
    NSString *text = [self.input.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!self.input.enabled || self.input.markedTextRange || !text.length) return;
    SCThreadComment *root = self.replyRoot;
    SCThreadComment *post = [self.service saveText:text root:root target:self.target];
    if (!root) {
        self.comments = [@[post] arrayByAddingObjectsFromArray:self.comments];
        self.commentCount++;
        self.heading.text = [NSString stringWithFormat:@"%@ 条评论", SCCommentCountText(self.commentCount)];
    }
    self.input.text = @""; [self.input resignFirstResponder]; [self cancelReply];
    self.stateLabel.hidden = YES;
    [self.tableView reloadData];
    NSInteger section = root ? [self.comments indexOfObjectIdenticalTo:root] : 0;
    if (section != NSNotFound) [self.tableView scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:root ? 1 : 0 inSection:section] atScrollPosition:UITableViewScrollPositionNone animated:YES];
}

- (void)handleClose {
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end
