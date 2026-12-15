//
//  SCPremiumPlaceholderViewController.m
//  SpotifyClone
//
//  【架构定位】MVC - Controller 层（Premium 方案展示页实现）
//  【核心知识点】
//  1. NSNotificationCenter 监听 SCUserDidChangeNotification 并在 dealloc 中移除观察者
//  2. UIScrollView 底部预留 SCMiniPlayerHeight 内边距，避免悬浮迷你播放器遮挡最下方卡片
//  3. UIStackView 垂直编排多种会员方案卡片与暗黑风格 UIAlertController 提示交互
//

#import "SCPremiumPlaceholderViewController.h"
#import "../../Managers/SCUserManager.h"
#import "../../Utils/SCTheme.h"
#import <Masonry/Masonry.h>

@interface SCPremiumPlaceholderViewController ()
/// 顶部栏左侧圆形用户头像按钮（显示昵称首字母并区分正式账号/游客背景色）
@property (nonatomic, strong) UIButton *avatarButton;
@end

@implementation SCPremiumPlaceholderViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme backgroundColor];
    [self setupUI];
    [self refreshAvatar];
    // 监听全局账号变更通知，确保切号/退出登录后左上角头像实时同步
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refreshAvatar) name:SCUserDidChangeNotification object:nil];
}

/// 控制器销毁时务必注销通知监听，防止野指针崩溃
- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

/// 从 SCUserManager 读取当前用户状态，更新头像首字母与游客/正式账号区分色
- (void)refreshAvatar {
    SCUserModel *u = [SCUserManager sharedManager].currentUser;
    [self.avatarButton setTitle:(u ? [u avatarInitial] : @"G") forState:UIControlStateNormal];
    self.avatarButton.backgroundColor = u.isGuest ? [SCTheme colorWithHex:0xB46B48 alpha:1.0] : [SCTheme colorWithHex:0x509BF5 alpha:1.0];
}

/// 搭建顶部头像标题栏、滚动容器、深绿 Hero 卡片及 3 张订阅方案卡片
- (void)setupUI {
    // 顶部「头像 + Premium」栏（支持呼出侧边抽屉）
    UIView *topHeader = [[UIView alloc] init];
    topHeader.backgroundColor = [SCTheme backgroundColor];
    [self.view addSubview:topHeader];
    [topHeader mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.view.mas_safeAreaLayoutGuideTop);
        make.left.right.equalTo(self.view);
        make.height.mas_equalTo(52.0);
    }];

    self.avatarButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.avatarButton.layer.cornerRadius = SCHeaderAvatarSize * 0.5;
    self.avatarButton.clipsToBounds = YES;
    self.avatarButton.titleLabel.font = [SCTheme bodyBoldFont];
    [self.avatarButton setTitleColor:[SCTheme pureBlackColor] forState:UIControlStateNormal];
    [self.avatarButton addTarget:self action:@selector(handleAvatarTapped) forControlEvents:UIControlEventTouchUpInside];
    [topHeader addSubview:self.avatarButton];

    UILabel *pageTitle = [[UILabel alloc] init];
    pageTitle.text = @"Premium";
    pageTitle.font = [SCTheme pageTitleFont];
    pageTitle.textColor = [SCTheme textPrimaryColor];
    [topHeader addSubview:pageTitle];

    [self.avatarButton mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(topHeader).offset(SCMarginHorizontal);
        make.centerY.equalTo(topHeader);
        make.size.mas_equalTo(CGSizeMake(SCHeaderAvatarSize, SCHeaderAvatarSize));
    }];
    [pageTitle mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(self.avatarButton.mas_right).offset(12.0);
        make.centerY.equalTo(self.avatarButton);
    }];

    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.showsVerticalScrollIndicator = NO;
    // 底部预留 MiniPlayer 高度 + 36pt 呼吸间距，防止最底部方案按钮被常驻迷你播放器遮挡
    scroll.contentInset = UIEdgeInsetsMake(0, 0, SCMiniPlayerHeight + 36.0, 0);
    [self.view addSubview:scroll];
    [scroll mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(topHeader.mas_bottom);
        make.left.right.bottom.equalTo(self.view);
    }];

    UIView *content = [[UIView alloc] init];
    [scroll addSubview:content];
    [content mas_makeConstraints:^(MASConstraintMaker *make) {
        make.edges.equalTo(scroll);
        make.width.equalTo(scroll);
    }];

    // 1. 深绿 Hero 卡片（1:1 复刻 Spotify_product）
    UIView *hero = [[UIView alloc] init];
    hero.backgroundColor = [SCTheme colorWithHex:0x125C34 alpha:1.0];
    hero.layer.cornerRadius = 16.0;
    [content addSubview:hero];

    UILabel *badge = [[UILabel alloc] init];
    badge.text = @"SPOTIFY PREMIUM";
    badge.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightBold];
    badge.textColor = [SCTheme brandGreenColor];
    [hero addSubview:badge];

    UILabel *heroTitle = [[UILabel alloc] init];
    heroTitle.text = @"畅享无广告音乐，\n随时随地离线收听。";
    heroTitle.font = [UIFont systemFontOfSize:26.0 weight:UIFontWeightBold];
    heroTitle.textColor = [SCTheme textPrimaryColor];
    heroTitle.numberOfLines = 0;
    [hero addSubview:heroTitle];

    UIButton *tryBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    tryBtn.backgroundColor = [SCTheme textPrimaryColor];
    [tryBtn setTitle:@"免费试用 Premium 1 个月" forState:UIControlStateNormal];
    [tryBtn setTitleColor:[SCTheme pureBlackColor] forState:UIControlStateNormal];
    tryBtn.titleLabel.font = [UIFont systemFontOfSize:15.5 weight:UIFontWeightBold];
    tryBtn.layer.cornerRadius = 24.0;
    [tryBtn addTarget:self action:@selector(handlePlanTapped) forControlEvents:UIControlEventTouchUpInside];
    [hero addSubview:tryBtn];

    [hero mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(content).offset(12.0);
        make.left.equalTo(content).offset(SCMarginHorizontal);
        make.right.equalTo(content).offset(-SCMarginHorizontal);
    }];
    [badge mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.left.equalTo(hero).offset(20.0);
    }];
    [heroTitle mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(badge.mas_bottom).offset(10.0);
        make.left.equalTo(hero).offset(20.0);
        make.right.equalTo(hero).offset(-20.0);
    }];
    [tryBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(heroTitle.mas_bottom).offset(20.0);
        make.left.equalTo(hero).offset(20.0);
        make.right.equalTo(hero).offset(-20.0);
        make.height.mas_equalTo(48.0);
        make.bottom.equalTo(hero).offset(-20.0);
    }];

    // 2. 个人 / 双人 / 家庭 3 张主题方案卡（保持美元演示价与粉/金/蓝配色）
    UIStackView *plansStack = [[UIStackView alloc] init];
    plansStack.axis = UILayoutConstraintAxisVertical;
    plansStack.spacing = 14.0;
    [content addSubview:plansStack];

    [plansStack addArrangedSubview:[self buildPlanCardWithTitle:@"Premium 个人方案"
                                                          price:@"$11.99 / 月"
                                                           desc:@"• 无广告干扰畅听全部曲库\n• 下载音乐离线播放\n• 320kbps 高解析度音质"
                                                    accentColor:[SCTheme colorWithHex:0xFFB4C8 alpha:1.0]]];
    [plansStack addArrangedSubview:[self buildPlanCardWithTitle:@"Premium 双人方案"
                                                          price:@"$16.99 / 月"
                                                           desc:@"• 2 个独立 Premium 账号\n• 随时取消，无合约绑定"
                                                    accentColor:[SCTheme colorWithHex:0xFFC864 alpha:1.0]]];
    [plansStack addArrangedSubview:[self buildPlanCardWithTitle:@"Premium 家庭方案"
                                                          price:@"$19.99 / 月"
                                                           desc:@"• 最多支持 6 个独立账号\n• 专属 Spotify Kids 音乐体验"
                                                    accentColor:[SCTheme colorWithHex:0xA5BBD1 alpha:1.0]]];

    [plansStack mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(hero.mas_bottom).offset(22.0);
        make.left.equalTo(content).offset(SCMarginHorizontal);
        make.right.equalTo(content).offset(-SCMarginHorizontal);
        make.bottom.equalTo(content).offset(-24.0);
    }];
}

/// 工厂方法：构建单张 Premium 会员方案卡片（含方案标题、美元价格、权益说明与胶囊按钮）
- (UIView *)buildPlanCardWithTitle:(NSString *)title
                             price:(NSString *)price
                              desc:(NSString *)desc
                       accentColor:(UIColor *)accent {
    UIView *card = [[UIView alloc] init];
    card.backgroundColor = [SCTheme surfaceElevatedColor];
    card.layer.cornerRadius = 14.0;

    UILabel *tLabel = [[UILabel alloc] init];
    tLabel.text = title;
    tLabel.font = [UIFont systemFontOfSize:19.0 weight:UIFontWeightBold];
    tLabel.textColor = accent;
    [card addSubview:tLabel];

    UILabel *pLabel = [[UILabel alloc] init];
    pLabel.text = price;
    pLabel.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightSemibold];
    pLabel.textColor = [SCTheme textPrimaryColor];
    [card addSubview:pLabel];

    UILabel *dLabel = [[UILabel alloc] init];
    dLabel.text = desc;
    dLabel.font = [UIFont systemFontOfSize:13.5];
    dLabel.textColor = [SCTheme textSecondaryColor];
    dLabel.numberOfLines = 0;
    [card addSubview:dLabel];

    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    btn.backgroundColor = accent;
    [btn setTitle:@"了解方案" forState:UIControlStateNormal];
    [btn setTitleColor:[SCTheme pureBlackColor] forState:UIControlStateNormal];
    btn.titleLabel.font = [UIFont systemFontOfSize:14.5 weight:UIFontWeightBold];
    btn.layer.cornerRadius = 20.0;
    [btn addTarget:self action:@selector(handlePlanTapped) forControlEvents:UIControlEventTouchUpInside];
    [card addSubview:btn];

    [tLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.left.equalTo(card).offset(18.0);
    }];
    [pLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.centerY.equalTo(tLabel);
        make.right.equalTo(card).offset(-18.0);
    }];
    [dLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(tLabel.mas_bottom).offset(10.0);
        make.left.equalTo(card).offset(18.0);
        make.right.equalTo(card).offset(-18.0);
    }];
    [btn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(dLabel.mas_bottom).offset(14.0);
        make.left.equalTo(card).offset(18.0);
        make.right.equalTo(card).offset(-18.0);
        make.height.mas_equalTo(40.0);
        make.bottom.equalTo(card).offset(-16.0);
    }];
    return card;
}

#pragma mark - Actions

/// 点击左上角头像，通知外层容器展开侧边抽屉
- (void)handleAvatarTapped {
    if (self.onAvatarTap) self.onAvatarTap();
}

/// 点击试用或了解方案按钮，弹出深色风格本地演示说明提示框
- (void)handlePlanTapped {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Premium 演示提示"
                                                                   message:@"当前为本地演示版，全部搜索、播放、歌词同步与离线下载功能均已免费开放，暂不涉及真实支付订阅。"
                                                            preferredStyle:UIAlertControllerStyleAlert];
    // 显式强制暗色外观，与全应用深色主题保持一致
    alert.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    [alert addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end
