//
//  SCCommentSheetViewController.m
//  SpotifyClone
//

#import "SCCommentSheetViewController.h"
#import "../../Models/SCCommentModel.h"
#import "../../Services/SCCommentService.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCToast.h"
#import <Masonry/Masonry.h>
#import <SDWebImage/SDWebImage.h>

static const NSInteger kSCCommentInitialReplyCount = 3;
static const NSInteger kSCCommentReplyPageSize = 15;

@interface SCCommentSheetViewController () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, copy) NSString *songId;
@property (nonatomic, assign) NSInteger commentCount;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIActivityIndicatorView *loadingView;
@property (nonatomic, strong) UILabel *stateLabel;
@property (nonatomic, strong) UIButton *retryButton;
@property (nonatomic, copy) NSArray<SCCommentModel *> *comments;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSNumber *> *expandedReplyCounts;
@end

@interface SCCommentTableViewCell : UITableViewCell
- (void)configureWithComment:(SCCommentModel *)comment visibleReplyCount:(NSInteger)visibleReplyCount onExpand:(void (^)(void))onExpand;
@end

@implementation SCCommentTableViewCell

- (void)configureWithComment:(SCCommentModel *)comment visibleReplyCount:(NSInteger)visibleReplyCount onExpand:(void (^)(void))onExpand {
    for (UIView *view in self.contentView.subviews) [view removeFromSuperview];
    self.backgroundColor = [SCTheme backgroundColor];
    self.selectionStyle = UITableViewCellSelectionStyleNone;

    UIImageView *avatarView = [[UIImageView alloc] init];
    avatarView.backgroundColor = [SCTheme cardColor];
    avatarView.layer.cornerRadius = 18.0;
    avatarView.clipsToBounds = YES;
    avatarView.contentMode = UIViewContentModeScaleAspectFill;
    avatarView.image = [UIImage systemImageNamed:@"person.crop.circle.fill"];
    avatarView.tintColor = [SCTheme textMutedColor];
    [avatarView sd_setImageWithURL:[NSURL URLWithString:comment.user.avatarURL ?: @""]
                  placeholderImage:[UIImage systemImageNamed:@"person.crop.circle.fill"]];

    UILabel *userLabel = [[UILabel alloc] init];
    userLabel.text = comment.user.nickname.length > 0 ? comment.user.nickname : @"网易云用户";
    userLabel.font = [SCTheme subheadlineBoldFont];
    userLabel.textColor = [SCTheme textSecondaryColor];

    UILabel *contentLabel = [[UILabel alloc] init];
    contentLabel.text = comment.content ?: @"";
    contentLabel.font = [SCTheme bodyFont];
    contentLabel.textColor = [SCTheme textPrimaryColor];
    contentLabel.numberOfLines = 0;

    UILabel *metaLabel = [[UILabel alloc] init];
    metaLabel.text = [NSString stringWithFormat:@"%@  ·  赞 %ld", comment.timeText ?: @"", (long)comment.likedCount];
    metaLabel.font = [SCTheme captionFont];
    metaLabel.textColor = [SCTheme textMutedColor];

    UIStackView *replyStack = [[UIStackView alloc] init];
    replyStack.axis = UILayoutConstraintAxisVertical;
    replyStack.spacing = 6.0;
    replyStack.backgroundColor = [SCTheme surfaceColor];
    replyStack.layoutMargins = UIEdgeInsetsMake(8.0, 10.0, 8.0, 10.0);
    replyStack.layoutMarginsRelativeArrangement = YES;

    NSInteger count = MIN(visibleReplyCount, (NSInteger)comment.beReplied.count);
    for (NSInteger index = 0; index < count; index++) {
        SCCommentModel *reply = comment.beReplied[index];
        UILabel *replyLabel = [[UILabel alloc] init];
        replyLabel.numberOfLines = 0;
        replyLabel.font = [SCTheme subheadlineFont];
        replyLabel.textColor = [SCTheme textSecondaryColor];
        replyLabel.text = [NSString stringWithFormat:@"%@：%@", reply.user.nickname.length > 0 ? reply.user.nickname : @"用户", reply.content ?: @""];

        UIImageView *replyAvatar = [[UIImageView alloc] init];
        replyAvatar.backgroundColor = [SCTheme cardColor];
        replyAvatar.layer.cornerRadius = 12.0;
        replyAvatar.clipsToBounds = YES;
        replyAvatar.contentMode = UIViewContentModeScaleAspectFill;
        replyAvatar.image = [UIImage systemImageNamed:@"person.crop.circle.fill"];
        replyAvatar.tintColor = [SCTheme textMutedColor];
        [replyAvatar sd_setImageWithURL:[NSURL URLWithString:reply.user.avatarURL ?: @""]
                       placeholderImage:[UIImage systemImageNamed:@"person.crop.circle.fill"]];

        UIView *replyRow = [[UIView alloc] init];
        [replyRow addSubview:replyAvatar];
        [replyRow addSubview:replyLabel];
        [replyAvatar mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.top.equalTo(replyRow);
            make.size.mas_equalTo(CGSizeMake(24.0, 24.0));
        }];
        [replyLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.top.right.bottom.equalTo(replyRow);
            make.left.equalTo(replyAvatar.mas_right).offset(6.0);
        }];
        [replyStack addArrangedSubview:replyRow];
    }

    UIButton *replyButton = nil;
    if (comment.beReplied.count > 0) {
        replyButton = [UIButton buttonWithType:UIButtonTypeSystem];
        BOOL allShown = count >= (NSInteger)comment.beReplied.count;
        NSString *title = allShown ? @"收起" : [NSString stringWithFormat:@"展开更多回复（剩余 %ld 条）", (long)(comment.beReplied.count - count)];
        [replyButton setTitle:title forState:UIControlStateNormal];
        [replyButton setTitleColor:[SCTheme brandGreenColor] forState:UIControlStateNormal];
        replyButton.titleLabel.font = [SCTheme subheadlineBoldFont];
        [replyButton addAction:[UIAction actionWithHandler:^(__kindof UIAction * _Nonnull action) {
            if (onExpand) onExpand();
        }] forControlEvents:UIControlEventTouchUpInside];
    }

    [self.contentView addSubview:avatarView];
    [self.contentView addSubview:userLabel];
    [self.contentView addSubview:contentLabel];
    [self.contentView addSubview:metaLabel];
    [self.contentView addSubview:replyStack];
    if (replyButton) [self.contentView addSubview:replyButton];

    [avatarView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.contentView).offset(12.0);
        make.left.equalTo(self.contentView).offset(16.0);
        make.size.mas_equalTo(CGSizeMake(36.0, 36.0));
    }];
    [userLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.contentView).offset(14.0);
        make.left.equalTo(avatarView.mas_right).offset(10.0);
        make.right.equalTo(self.contentView).offset(-16.0);
    }];
    [contentLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(userLabel.mas_bottom).offset(5.0);
        make.left.equalTo(userLabel);
        make.right.equalTo(self.contentView).offset(-16.0);
    }];
    [metaLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(contentLabel.mas_bottom).offset(7.0);
        make.left.right.equalTo(userLabel);
    }];
    if (comment.beReplied.count > 0) {
        [replyStack mas_makeConstraints:^(MASConstraintMaker *make) {
            make.top.equalTo(metaLabel.mas_bottom).offset(8.0);
            make.left.right.equalTo(userLabel);
        }];
        if (replyButton) {
            [replyButton mas_makeConstraints:^(MASConstraintMaker *make) {
                make.top.equalTo(replyStack.mas_bottom).offset(4.0);
                make.left.equalTo(userLabel);
                make.height.mas_equalTo(30.0);
                make.bottom.equalTo(self.contentView).offset(-10.0);
            }];
        } else {
            [replyStack mas_makeConstraints:^(MASConstraintMaker *make) {
                make.bottom.equalTo(self.contentView).offset(-12.0);
            }];
        }
    } else {
        [metaLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.bottom.equalTo(self.contentView).offset(-14.0);
        }];
    }
}

@end

@implementation SCCommentSheetViewController

- (instancetype)initWithSongId:(NSString *)songId commentCount:(NSInteger)commentCount {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _songId = [songId copy];
        _commentCount = commentCount;
        _comments = @[];
        _expandedReplyCounts = [NSMutableDictionary dictionary];
        self.modalPresentationStyle = UIModalPresentationPageSheet;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme backgroundColor];
    [self setupUI];
    [self loadComments];
}

- (void)setupUI {
    UIView *handle = [[UIView alloc] init];
    handle.backgroundColor = [SCTheme textMutedColor];
    handle.layer.cornerRadius = 2.0;
    [self.view addSubview:handle];

    UILabel *title = [[UILabel alloc] init];
    title.text = self.commentCount > 0 ? [NSString stringWithFormat:@"评论 %ld", (long)self.commentCount] : @"评论";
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
    [self.tableView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(title.mas_bottom).offset(12.0);
        make.left.right.bottom.equalTo(self.view);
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
    [self.loadingView startAnimating];
    self.stateLabel.hidden = YES;
    self.retryButton.hidden = YES;
    __weak typeof(self) weakSelf = self;
    [SCCommentService fetchCommentsForSongId:self.songId limit:20 offset:0 completion:^(SCCommentPage * _Nullable page, NSError * _Nullable error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        [strongSelf.loadingView stopAnimating];
        if (error) {
            strongSelf.stateLabel.text = [NSString stringWithFormat:@"评论加载失败\n%@", error.localizedDescription ?: @"请稍后重试"];
            strongSelf.stateLabel.hidden = NO;
            strongSelf.retryButton.hidden = NO;
            return;
        }
        strongSelf.comments = page.comments ?: @[];
        strongSelf.stateLabel.text = strongSelf.comments.count > 0 ? @"" : @"还没有评论";
        strongSelf.stateLabel.hidden = (strongSelf.comments.count > 0);
        [strongSelf.tableView reloadData];
    }];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.comments.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    SCCommentTableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"CommentCell" forIndexPath:indexPath];
    if (indexPath.row >= (NSInteger)self.comments.count) return cell;
    SCCommentModel *comment = self.comments[indexPath.row];
    NSInteger defaultCount = MIN(kSCCommentInitialReplyCount, (NSInteger)comment.beReplied.count);
    NSInteger visibleCount = self.expandedReplyCounts[comment.commentId].integerValue;
    if (visibleCount <= 0) visibleCount = defaultCount;
    __weak typeof(self) weakSelf = self;
    [cell configureWithComment:comment visibleReplyCount:visibleCount onExpand:^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        NSInteger current = strongSelf.expandedReplyCounts[comment.commentId].integerValue;
        if (current <= 0) current = defaultCount;
        NSInteger total = (NSInteger)comment.beReplied.count;
        strongSelf.expandedReplyCounts[comment.commentId] = (current >= total) ? @(defaultCount) : @(MIN(current + kSCCommentReplyPageSize, total));
        [strongSelf.tableView reloadRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationAutomatic];
    }];
    return cell;
}

- (void)handleClose {
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end
