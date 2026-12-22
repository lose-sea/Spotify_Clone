// SCSocialViewController.m
// 社交首页：展示本机身份与当前歌曲。未连接社交服务时，不生成好友、会话或房间。
#import "SCSocialViewController.h"
#import "../../Managers/SCUserManager.h"
#import "../../Managers/SCMusicPlayerManager.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCURLHelper.h"
#import <Masonry/Masonry.h>
#import <SDWebImage/SDWebImage.h>

@interface SCSocialViewController ()
@property (nonatomic, strong) UIButton *avatar;
@property (nonatomic, strong) UILabel *nickname;
@property (nonatomic, strong) UIView *hero;
@property (nonatomic, strong) CAGradientLayer *gradient;
@property (nonatomic, strong) UIImageView *cover;
@property (nonatomic, strong) UILabel *songTitle, *artist;
@property (nonatomic, strong) UIButton *shareButton;
@end

@implementation SCSocialViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = SCTheme.backgroundColor;
    [self buildPage];
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserver:self selector:@selector(refreshAccount:) name:SCUserDidChangeNotification object:nil];
    [center addObserver:self selector:@selector(refreshSong:) name:SCPlayerTrackDidChangeNotification object:nil];
    [self refreshAccount:nil];
    [self refreshSong:nil];
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.gradient.frame = self.hero.bounds;
}

- (UILabel *)label:(NSString *)text font:(UIFont *)font color:(UIColor *)color {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = font;
    label.textColor = color;
    return label;
}

/// 标题留在安全区内，内容可滚动，底部留出常驻 MiniPlayer 的空间。
- (void)buildPage {
    self.avatar = [UIButton buttonWithType:UIButtonTypeSystem];
    self.avatar.backgroundColor = SCTheme.brandGreenColor;
    self.avatar.layer.cornerRadius = SCHeaderAvatarSize / 2;
    self.avatar.titleLabel.font = SCTheme.bodyBoldFont;
    self.avatar.accessibilityLabel = @"打开个人菜单";
    [self.avatar setTitleColor:SCTheme.pureBlackColor forState:UIControlStateNormal];
    [self.avatar addTarget:self action:@selector(openDrawer) forControlEvents:UIControlEventTouchUpInside];
    UILabel *title = [self label:@"社交" font:SCTheme.pageTitleFont color:SCTheme.textPrimaryColor];
    [self.view addSubview:self.avatar];
    [self.view addSubview:title];
    [self.avatar mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.view.mas_safeAreaLayoutGuideTop).offset(10);
        make.left.equalTo(self.view.mas_safeAreaLayoutGuideLeft).offset(SCMarginHorizontal);
        make.size.mas_equalTo(CGSizeMake(SCHeaderAvatarSize, SCHeaderAvatarSize));
    }];
    [title mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(self.avatar.mas_right).offset(SCCardSpacing);
        make.centerY.equalTo(self.avatar);
    }];

    UIScrollView *scroll = [UIScrollView new];
    scroll.showsVerticalScrollIndicator = NO;
    [self.view addSubview:scroll];
    [scroll mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.avatar.mas_bottom).offset(SCMarginHorizontal);
        make.left.equalTo(self.view.mas_safeAreaLayoutGuideLeft);
        make.right.equalTo(self.view.mas_safeAreaLayoutGuideRight);
        make.bottom.equalTo(self.view.mas_safeAreaLayoutGuideBottom);
    }];
    UIStackView *sections = [UIStackView new];
    sections.axis = UILayoutConstraintAxisVertical;
    sections.spacing = SCCardSpacing;
    [scroll addSubview:sections];
    [sections mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(scroll);
        make.left.right.equalTo(scroll).inset(SCMarginHorizontal);
        make.width.equalTo(scroll).offset(-2 * SCMarginHorizontal);
        make.bottom.equalTo(scroll).offset(-(SCMiniPlayerHeight + SCSectionSpacing));
    }];
    [sections addArrangedSubview:[self buildHero]];
    [sections setCustomSpacing:SCSectionSpacing afterView:self.hero];
    [sections addArrangedSubview:[self label:@"一起听" font:SCTheme.sectionTitleFont color:SCTheme.textPrimaryColor]];
    UIView *track = [self buildTrackCard];
    [sections addArrangedSubview:track];
    [sections setCustomSpacing:SCSectionSpacing afterView:track];
    [sections addArrangedSubview:[self label:@"好友与最近聊天" font:SCTheme.sectionTitleFont color:SCTheme.textPrimaryColor]];
    UILabel *notice = [self label:@"社交服务尚未接入。好友申请、私聊和同步听歌暂不可用。"
                             font:SCTheme.subheadlineFont color:SCTheme.textSecondaryColor];
    notice.numberOfLines = 0;
    [sections addArrangedSubview:notice];
}

/// 参考 My_music 的渐变卡片；网络身份尚未建立，不把本机账号当作服务器账号。
- (UIView *)buildHero {
    self.hero = [UIView new];
    self.hero.layer.cornerRadius = SCCornerRadiusLarge;
    self.hero.clipsToBounds = YES;
    self.gradient = [CAGradientLayer layer];
    self.gradient.colors = @[(id)SCTheme.surfaceElevatedColor.CGColor,
                             (id)[SCTheme.brandGreenDarkColor colorWithAlphaComponent:0.38].CGColor,
                             (id)SCTheme.surfaceColor.CGColor];
    self.gradient.startPoint = CGPointZero;
    self.gradient.endPoint = CGPointMake(1, 1);
    [self.hero.layer addSublayer:self.gradient];
    UIImageView *wave = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"waveform.path"]];
    wave.contentMode = UIViewContentModeScaleAspectFit;
    wave.tintColor = [SCTheme.textPrimaryColor colorWithAlphaComponent:0.10];
    [self.hero addSubview:wave];
    [wave mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(self.hero).offset(18);
        make.top.equalTo(self.hero).offset(-18);
        make.size.mas_equalTo(CGSizeMake(144, 144));
    }];
    self.nickname = [self label:@"" font:SCTheme.subheadlineBoldFont color:SCTheme.textPrimaryColor];
    UILabel *headline = [self label:@"和同频的人一起听" font:SCTheme.pageTitleFont color:SCTheme.textPrimaryColor];
    headline.numberOfLines = 0;
    UIStackView *actions = [UIStackView new];
    actions.spacing = 8;
    actions.distribution = UIStackViewDistributionFillEqually;
    NSArray *icons = @[@"person.badge.plus", @"bubble.left.and.bubble.right", @"headphones"];
    NSArray *names = @[@"添加好友", @"私聊", @"一起听"];
    for (NSUInteger i = 0; i < names.count; i++) {
        UIButtonConfiguration *config = UIButtonConfiguration.plainButtonConfiguration;
        config.image = [UIImage systemImageNamed:icons[i]];
        config.imagePlacement = NSDirectionalRectEdgeTop;
        config.imagePadding = 6;
        config.contentInsets = NSDirectionalEdgeInsetsMake(8, 2, 8, 2);
        config.attributedTitle = [[NSAttributedString alloc] initWithString:names[i] attributes:@{NSFontAttributeName:SCTheme.subheadlineBoldFont}];
        config.baseForegroundColor = SCTheme.textPrimaryColor;
        config.background.backgroundColor = [SCTheme.textPrimaryColor colorWithAlphaComponent:0.12];
        config.background.cornerRadius = SCCornerRadiusMedium;
        UIButton *button = [UIButton buttonWithConfiguration:config primaryAction:nil];
        button.accessibilityLabel = names[i];
        button.accessibilityHint = @"查看服务状态";
        [button addTarget:self action:@selector(showServiceStatus:) forControlEvents:UIControlEventTouchUpInside];
        [actions addArrangedSubview:button];
    }
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[self.nickname, headline, actions]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 6;
    [stack setCustomSpacing:SCMarginHorizontal afterView:headline];
    [self.hero addSubview:stack];
    [stack mas_makeConstraints:^(MASConstraintMaker *make) { make.edges.equalTo(self.hero).inset(SCMarginHorizontal); }];
    [actions mas_makeConstraints:^(MASConstraintMaker *make) { make.height.mas_equalTo(66); }];
    return self.hero;
}

- (UIView *)buildTrackCard {
    UIView *card = [UIView new];
    card.backgroundColor = SCTheme.surfaceElevatedColor;
    card.layer.cornerRadius = SCCornerRadiusLarge;
    self.cover = [UIImageView new];
    self.cover.contentMode = UIViewContentModeScaleAspectFill;
    self.cover.layer.cornerRadius = SCCornerRadiusSmall;
    self.cover.clipsToBounds = YES;
    self.cover.tintColor = SCTheme.textMutedColor;
    self.songTitle = [self label:@"" font:SCTheme.bodyBoldFont color:SCTheme.textPrimaryColor];
    self.artist = [self label:@"" font:SCTheme.subheadlineFont color:SCTheme.textSecondaryColor];
    UIStackView *info = [[UIStackView alloc] initWithArrangedSubviews:@[self.songTitle, self.artist]];
    info.axis = UILayoutConstraintAxisVertical;
    info.spacing = 4;
    self.shareButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.shareButton.tintColor = SCTheme.brandGreenColor;
    self.shareButton.accessibilityLabel = @"分享歌曲链接";
    [self.shareButton setImage:[UIImage systemImageNamed:@"square.and.arrow.up"] forState:UIControlStateNormal];
    [self.shareButton addTarget:self action:@selector(shareSong) forControlEvents:UIControlEventTouchUpInside];
    [card addSubview:self.cover]; [card addSubview:info]; [card addSubview:self.shareButton];
    [self.cover mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.top.bottom.equalTo(card).inset(SCCardSpacing);
        make.size.mas_equalTo(CGSizeMake(52, 52));
    }];
    [self.shareButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(card).offset(-8); make.centerY.equalTo(card);
        make.size.mas_equalTo(CGSizeMake(44, 44));
    }];
    [info mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(self.cover.mas_right).offset(SCCardSpacing);
        make.right.equalTo(self.shareButton.mas_left).offset(-4); make.centerY.equalTo(card);
    }];
    return card;
}

- (void)refreshAccount:(NSNotification *)note {
    SCUserModel *user = SCUserManager.sharedManager.currentUser;
    [self.avatar setTitle:user.avatarInitial ?: @"G" forState:UIControlStateNormal];
    self.nickname.text = [NSString stringWithFormat:@"%@ · 本机账号", user.nickname.length ? user.nickname : @"游客"];
}

- (void)refreshSong:(NSNotification *)note {
    SCSongModel *song = SCMusicPlayerManager.sharedManager.currentSong;
    self.songTitle.text = song.name.length ? song.name : @"还没有选择歌曲";
    self.artist.text = song.songId.length ? song.artistName : @"先播放一首歌，再分享给朋友";
    self.shareButton.enabled = song.songId.length > 0;
    [self.cover sd_setImageWithURL:[SCURLHelper imageURLWithString:song.coverURL size:160]
                 placeholderImage:[UIImage systemImageNamed:@"music.note"]];
}

- (void)openDrawer {
    if (self.onAvatarTap) self.onAvatarTap();
}

- (void)showServiceStatus:(UIButton *)button {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:button.accessibilityLabel
        message:@"尚未连接社交服务。现在可以用歌曲右侧的分享按钮发送链接，分享不会同步播放进度。"
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

/// 仅分享公开歌曲页，不向外发送临时播放链接、登录信息或本机文件。
- (void)shareSong {
    SCSongModel *song = SCMusicPlayerManager.sharedManager.currentSong;
    if (!song.songId.length) return;
    NSURLComponents *link = [NSURLComponents componentsWithString:@"https://music.163.com/song"];
    link.queryItems = @[[NSURLQueryItem queryItemWithName:@"id" value:song.songId]];
    UIActivityViewController *sheet = [[UIActivityViewController alloc] initWithActivityItems:@[link.URL] applicationActivities:nil];
    sheet.popoverPresentationController.sourceView = self.shareButton;
    sheet.popoverPresentationController.sourceRect = self.shareButton.bounds;
    [self presentViewController:sheet animated:YES completion:nil];
}
@end
