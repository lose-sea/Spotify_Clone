//
//  SCSongTableViewCell.m
//  SpotifyClone
//
//  【实现说明】：
//  1. SCSongTableViewCell：通过预设互斥 Masonry 约束（activate/deactivate）在复用时平滑切换「带序号 / 无序号」布局，杜绝滚动复用时重复创建约束。
//  2. SCSongActionHelper：把分散在各页面的歌曲操作弹框（喜欢、下一首播放、加入歌单、离线下载、从歌单移除、新建歌单）收敛为一处，保证跨页面行为与提示一致。
//

#import "SCSongTableViewCell.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCURLHelper.h"
#import "../../Utils/SCToast.h"
#import "../../Managers/SCLibraryManager.h"
#import "../../Managers/SCMusicPlayerManager.h"
#import "../../Managers/SCDownloadManager.h"
#import "../../Managers/SCSocialManager.h"
#import <Masonry/Masonry.h>
#import <SDWebImage/SDWebImage.h>

@interface SCSongTableViewCell ()
/// 可选左侧排名序号标签（indexNumber > 0 时显示）
@property (nonatomic, strong) UILabel *indexLabel;
/// 48pt 正方形歌曲封面
@property (nonatomic, strong) UIImageView *coverView;
/// 歌曲名称标签
@property (nonatomic, strong) UILabel *titleLabel;
/// 副标题标签（按「↓ 已下载 · VIP · 歌手 · 专辑」动态拼接）
@property (nonatomic, strong) UILabel *subtitleLabel;
/// 右侧「···」更多操作按钮
@property (nonatomic, strong) UIButton *moreButton;
/// 互斥约束 A：无序号模式时，封面左边直接对齐 contentView 左边距
@property (nonatomic, strong) MASConstraint *coverLeftToContentConstraint;
/// 互斥约束 B：有序号模式时，封面左边紧跟在 indexLabel 右侧
@property (nonatomic, strong) MASConstraint *coverLeftToIndexConstraint;
@end

@implementation SCSongTableViewCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.contentView.backgroundColor = [UIColor clearColor];
        // 自定义深色选中态背景，覆盖 UITableViewCell 默认浅灰色高亮
        UIView *selBg = [[UIView alloc] init];
        selBg.backgroundColor = [SCTheme cardColor];
        self.selectedBackgroundView = selBg;

        _indexLabel = [[UILabel alloc] init];
        _indexLabel.font = [SCTheme subheadlineFont];
        _indexLabel.textColor = [SCTheme textSecondaryColor];
        _indexLabel.textAlignment = NSTextAlignmentCenter;

        _coverView = [[UIImageView alloc] init];
        _coverView.contentMode = UIViewContentModeScaleAspectFill;
        _coverView.layer.cornerRadius = SCCornerRadiusSmall;
        _coverView.clipsToBounds = YES;
        _coverView.backgroundColor = [SCTheme cardColor];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.font = [SCTheme bodyBoldFont];
        _titleLabel.textColor = [SCTheme textPrimaryColor];

        _subtitleLabel = [[UILabel alloc] init];
        _subtitleLabel.font = [SCTheme subheadlineFont];
        _subtitleLabel.textColor = [SCTheme textSecondaryColor];

        _moreButton = [UIButton buttonWithType:UIButtonTypeSystem];
        [_moreButton setImage:[UIImage systemImageNamed:@"ellipsis"] forState:UIControlStateNormal];
        _moreButton.tintColor = [SCTheme textSecondaryColor];
        [_moreButton addTarget:self action:@selector(handleMoreTapped) forControlEvents:UIControlEventTouchUpInside];

        [self.contentView addSubview:_indexLabel];
        [self.contentView addSubview:_coverView];
        [self.contentView addSubview:_titleLabel];
        [self.contentView addSubview:_subtitleLabel];
        [self.contentView addSubview:_moreButton];

        // 【Masonry 纪律】：全部约束（包括两条互斥左约束）均只在 initWithStyle: 创建一次
        [_indexLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(self.contentView).offset(12.0);
            make.centerY.equalTo(self.contentView);
            make.width.mas_equalTo(24.0);
        }];
        [_coverView mas_makeConstraints:^(MASConstraintMaker *make) {
            self.coverLeftToContentConstraint = make.left.equalTo(self.contentView).offset(SCMarginHorizontal);
            self.coverLeftToIndexConstraint = make.left.equalTo(_indexLabel.mas_right).offset(8.0);
            make.centerY.equalTo(self.contentView);
            make.size.mas_equalTo(CGSizeMake(48.0, 48.0));
        }];
        // 默认先停用有序号模式约束，避免两条左约束同时激活导致 Auto Layout 冲突
        [self.coverLeftToIndexConstraint deactivate];

        [_moreButton mas_makeConstraints:^(MASConstraintMaker *make) {
            make.right.equalTo(self.contentView).offset(-8.0);
            make.centerY.equalTo(self.contentView);
            make.size.mas_equalTo(CGSizeMake(40.0, 40.0));
        }];
        [_titleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.equalTo(_coverView.mas_right).offset(12.0);
            make.right.equalTo(_moreButton.mas_left).offset(-6.0);
            make.bottom.equalTo(self.contentView.mas_centerY).offset(-1.0);
        }];
        [_subtitleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.left.right.equalTo(_titleLabel);
            make.top.equalTo(self.contentView.mas_centerY).offset(2.0);
        }];
    }
    return self;
}

/// 绑定歌曲展示信息，并在复用阶段仅通过 activate/deactivate 切换互斥约束
- (void)configureWithSong:(SCSongModel *)song index:(NSInteger)indexNumber isCurrentPlaying:(BOOL)isCurrentPlaying isOffline:(BOOL)isOffline {
    BOOL showIdx = (indexNumber > 0);
    self.indexLabel.hidden = !showIdx;
    self.indexLabel.text = showIdx ? [NSString stringWithFormat:@"%ld", (long)indexNumber] : @"";
    // 先停用旧约束再激活新约束，确保同一时刻只有一条 left 约束生效（比 mas_remakeConstraints 更轻量高效）
    if (showIdx) {
        [self.coverLeftToContentConstraint deactivate];
        [self.coverLeftToIndexConstraint activate];
    } else {
        [self.coverLeftToIndexConstraint deactivate];
        [self.coverLeftToContentConstraint activate];
    }

    self.titleLabel.text = isCurrentPlaying ? [NSString stringWithFormat:@"♫ %@", song.name] : song.name;
    self.titleLabel.textColor = isCurrentPlaying ? [SCTheme brandGreenColor] : [SCTheme textPrimaryColor];

    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    if (isOffline) [parts addObject:@"↓ 已下载"];
    if (song.fee == 1) [parts addObject:@"VIP"];
    if (song.artistName.length > 0) [parts addObject:song.artistName];
    if (song.albumName.length > 0) [parts addObject:song.albumName];
    self.subtitleLabel.text = [parts componentsJoinedByString:@" · "];

    NSURL *url = [SCURLHelper imageURLWithString:song.coverURL size:160];
    [self.coverView sd_setImageWithURL:url placeholderImage:[UIImage systemImageNamed:@"music.note"]];
    self.coverView.tintColor = [SCTheme textMutedColor];
}

/// 转发右侧「···」按钮点击事件
- (void)handleMoreTapped {
    if (self.onMoreTap) self.onMoreTap();
}

@end

#pragma mark - SCSongActionHelper

@implementation SCSongActionHelper

/// 展示统一歌曲操作 ActionSheet
/// @note 本方法为类方法，不持有 viewController 成员变量；但各 UIAlertAction handler 会强捕获参数 viewController/onUpdated，
///       直到 UIAlertController 销毁时由系统释放其 actions，因此不会与 ViewController 形成永久循环引用。
+ (void)presentActionsForSong:(SCSongModel *)song
           fromViewController:(UIViewController *)viewController
          removablePlaylistId:(NSString *)removablePlaylistId
                    onUpdated:(dispatch_block_t)onUpdated {
    if (!song || !viewController) return;
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:song.name
                                                                   message:song.artistName
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    sheet.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;

    BOOL liked = [[SCLibraryManager sharedManager] isSongLiked:song.songId];
    [sheet addAction:[UIAlertAction actionWithTitle:(liked ? @"取消喜欢" : @"添加到「我喜欢的歌曲」")
                                              style:UIAlertActionStyleDefault
                                            handler:^(__unused UIAlertAction *action) {
        [[SCLibraryManager sharedManager] toggleLikeSong:song completion:^(BOOL isLiked) {
            [SCToast showMessage:isLiked ? @"已添加到我喜欢的歌曲" : @"已取消喜欢"];
            if (onUpdated) onUpdated();
        }];
    }]];

    [sheet addAction:[UIAlertAction actionWithTitle:@"下一首播放"
                                              style:UIAlertActionStyleDefault
                                            handler:^(__unused UIAlertAction *action) {
        [[SCMusicPlayerManager sharedManager].queueManager insertNextSong:song];
        [SCToast showMessage:@"已加入下一首播放队列"];
    }]];

    [sheet addAction:[UIAlertAction actionWithTitle:@"添加到自建歌单"
                                              style:UIAlertActionStyleDefault
                                            handler:^(__unused UIAlertAction *action) {
        [self presentAddSong:song toPlaylistPickerFromVC:viewController];
    }]];

    BOOL isDownloaded = ([[SCDownloadManager sharedManager] localAudioURLForSongId:song.songId] != nil);
    [sheet addAction:[UIAlertAction actionWithTitle:(isDownloaded ? @"已离线下载" : @"下载离线音频")
                                              style:UIAlertActionStyleDefault
                                            handler:^(__unused UIAlertAction *action) {
        [[SCDownloadManager sharedManager] downloadSong:song];
    }]];

    // 社交会话激活时提供「分享给好友」与（在房中时）「加入一起听队列」
    if ([SCSocialManager sharedManager].isCloudSessionActive) {
        [sheet addAction:[UIAlertAction actionWithTitle:@"分享给好友"
                                                  style:UIAlertActionStyleDefault
                                                handler:^(__unused UIAlertAction *action) {
            NSArray<SCSocialUser *> *friends = [SCSocialManager sharedManager].friends;
            if (friends.count == 0) {
                [SCToast showMessage:@"暂无好友，请先到「社交」添加好友"];
                return;
            }
            UIAlertController *picker = [UIAlertController alertControllerWithTitle:@"选择好友"
                                                                          message:song.name
                                                                   preferredStyle:UIAlertControllerStyleActionSheet];
            picker.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
            for (SCSocialUser *u in friends) {
                [picker addAction:[UIAlertAction actionWithTitle:(u.nickname.length > 0 ? u.nickname : u.username)
                                                           style:UIAlertActionStyleDefault
                                                         handler:^(__unused UIAlertAction *a) {
                    [[SCSocialManager sharedManager] shareSong:song toFriendId:u.userId completion:^(BOOL ok, NSString *err) {
                        [SCToast showMessage:ok ? [NSString stringWithFormat:@"已分享给 %@", u.nickname] : (err ?: @"分享失败")];
                    }];
                }]];
            }
            [picker addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
            [viewController presentViewController:picker animated:YES completion:nil];
        }]];

        if ([SCSocialManager sharedManager].activeRoom) {
            [sheet addAction:[UIAlertAction actionWithTitle:@"加入一起听队列"
                                                      style:UIAlertActionStyleDefault
                                                    handler:^(__unused UIAlertAction *action) {
                [[SCSocialManager sharedManager] roomAddSongToQueue:song completion:^(NSError *err) {
                    [SCToast showMessage:err ? err.localizedDescription : [NSString stringWithFormat:@"已将《%@》加入房间队列", song.name]];
                }];
            }]];
        }
    }

    // 仅在自建歌单详情页传入 removablePlaylistId 时才展示「从此歌单移除」选项
    if (removablePlaylistId.length > 0) {
        [sheet addAction:[UIAlertAction actionWithTitle:@"从此歌单移除"
                                                  style:UIAlertActionStyleDestructive
                                                handler:^(__unused UIAlertAction *action) {
            [[SCLibraryManager sharedManager] removeSongId:song.songId fromPlaylistId:removablePlaylistId completion:^(BOOL ok) {
                [SCToast showMessage:@"已从歌单移除"];
                if (onUpdated) onUpdated();
            }];
        }]];
    }

    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [viewController presentViewController:sheet animated:YES completion:nil];
}

/// 异步读取当前用户的自建歌单列表后，弹出歌单选择 ActionSheet
/// @param song 待加入歌单的歌曲
/// @param vc 宿主控制器（注意：fetchUserPlaylistsWithCompletion 内部在后台读取 WCDB 后已切回主线程回调，可安全 present）
+ (void)presentAddSong:(SCSongModel *)song toPlaylistPickerFromVC:(UIViewController *)vc {
    [[SCLibraryManager sharedManager] fetchUserPlaylistsWithCompletion:^(NSArray<SCPlaylistModel *> *playlists) {
        UIAlertController *picker = [UIAlertController alertControllerWithTitle:@"添加到歌单"
                                                                        message:song.name
                                                                 preferredStyle:UIAlertControllerStyleActionSheet];
        picker.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;

        [picker addAction:[UIAlertAction actionWithTitle:@"+ 新建歌单并加入"
                                                   style:UIAlertActionStyleDefault
                                                 handler:^(__unused UIAlertAction *action) {
            [self presentCreatePlaylistAlertFromViewController:vc completion:^(SCPlaylistModel * _Nullable created) {
                if (created) {
                    [[SCLibraryManager sharedManager] addSong:song toPlaylistId:created.playlistId completion:^(BOOL ok) {
                        [SCToast showMessage:[NSString stringWithFormat:@"已加入歌单《%@》", created.name]];
                    }];
                }
            }];
        }]];

        for (SCPlaylistModel *pl in playlists) {
            [picker addAction:[UIAlertAction actionWithTitle:pl.name
                                                       style:UIAlertActionStyleDefault
                                                     handler:^(__unused UIAlertAction *action) {
                [[SCLibraryManager sharedManager] addSong:song toPlaylistId:pl.playlistId completion:^(BOOL ok) {
                    [SCToast showMessage:[NSString stringWithFormat:@"已加入歌单《%@》", pl.name]];
                }];
            }]];
        }

        [picker addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
        [vc presentViewController:picker animated:YES completion:nil];
    }];
}

/// 弹出带文本输入框的「新建歌单」Alert，确认后调用 SCLibraryManager 持久化至当前用户的 WCDB 分区
+ (void)presentCreatePlaylistAlertFromViewController:(UIViewController *)viewController
                                          completion:(void (^)(SCPlaylistModel * _Nullable))completion {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"新建歌单"
                                                                   message:@"为你的新歌单起一个名字"
                                                            preferredStyle:UIAlertControllerStyleAlert];
    alert.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    [alert addTextFieldWithConfigurationHandler:^(UITextField *textField) {
        textField.placeholder = @"例如：深夜循环";
        textField.textColor = [SCTheme textPrimaryColor];
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:^(__unused UIAlertAction *a) {
        if (completion) completion(nil);
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"创建" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        NSString *name = alert.textFields.firstObject.text ?: @"";
        [[SCLibraryManager sharedManager] createPlaylistWithName:name completion:^(SCPlaylistModel * _Nullable playlist) {
            if (playlist) {
                [SCToast showMessage:[NSString stringWithFormat:@"已创建歌单《%@》", playlist.name]];
            } else {
                [SCToast showMessage:@"歌单名称不能为空"];
            }
            if (completion) completion(playlist);
        }];
    }]];
    [viewController presentViewController:alert animated:YES completion:nil];
}

@end
