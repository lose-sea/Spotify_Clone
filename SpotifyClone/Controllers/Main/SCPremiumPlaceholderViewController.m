//
//  SCPremiumPlaceholderViewController.m
//  SpotifyClone
//

#import "SCPremiumPlaceholderViewController.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCToast.h"
#import <Masonry/Masonry.h>

@implementation SCPremiumPlaceholderViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme backgroundColor];

    UIView *card = [[UIView alloc] init];
    card.backgroundColor = [SCTheme surfaceElevatedColor];
    card.layer.cornerRadius = SCCornerRadiusLarge;

    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:44.0 weight:UIImageSymbolWeightBold];
    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"waveform.circle.fill" withConfiguration:cfg]];
    icon.tintColor = [SCTheme brandGreenColor];

    UILabel *title = [[UILabel alloc] init];
    title.text = @"Spotify Premium";
    title.font = [SCTheme heroTitleFont];
    title.textColor = [SCTheme textPrimaryColor];
    title.textAlignment = NSTextAlignmentCenter;

    UILabel *desc = [[UILabel alloc] init];
    desc.text = @"本应用为 Objective-C / iOS 个人学习与界面还原项目，Premium 会员支付与订阅功能暂未支持。\n\n你可以免费使用本地网易云 API 搜索、播放、歌词同步、自建歌单与离线下载全部功能。";
    desc.font = [SCTheme bodyFont];
    desc.textColor = [SCTheme textSecondaryColor];
    desc.textAlignment = NSTextAlignmentCenter;
    desc.numberOfLines = 0;

    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    [btn setTitle:@"了解更多（暂未支持）" forState:UIControlStateNormal];
    [btn setTitleColor:[SCTheme pureBlackColor] forState:UIControlStateNormal];
    btn.titleLabel.font = [SCTheme bodyBoldFont];
    btn.backgroundColor = [SCTheme brandGreenColor];
    btn.layer.cornerRadius = 24.0;
    [btn addTarget:self action:@selector(handleTap) forControlEvents:UIControlEventTouchUpInside];

    [self.view addSubview:card];
    [card addSubview:icon];
    [card addSubview:title];
    [card addSubview:desc];
    [card addSubview:btn];

    [card mas_makeConstraints:^(MASConstraintMaker *make) {
        make.centerY.equalTo(self.view.mas_safeAreaLayoutGuide).offset(-20.0);
        make.left.equalTo(self.view).offset(20.0);
        make.right.equalTo(self.view).offset(-20.0);
    }];
    [icon mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(card).offset(28.0);
        make.centerX.equalTo(card);
    }];
    [title mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(icon.mas_bottom).offset(14.0);
        make.left.equalTo(card).offset(20.0);
        make.right.equalTo(card).offset(-20.0);
    }];
    [desc mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(title.mas_bottom).offset(12.0);
        make.left.right.equalTo(title);
    }];
    [btn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(desc.mas_bottom).offset(24.0);
        make.left.equalTo(card).offset(24.0);
        make.right.equalTo(card).offset(-24.0);
        make.bottom.equalTo(card).offset(-28.0);
        make.height.mas_equalTo(48.0);
    }];
}

- (void)handleTap {
    [SCToast showMessage:@"Premium 订阅功能暂未支持"];
}

@end
