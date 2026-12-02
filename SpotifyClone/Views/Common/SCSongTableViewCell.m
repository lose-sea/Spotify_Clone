//
//  SCSongTableViewCell.m
//  SpotifyClone
//

#import "SCSongTableViewCell.h"
#import "../../Utils/SCTheme.h"
#import "../../Utils/SCURLHelper.h"
#import "../../Utils/SCToast.h"
#import "../../Managers/SCLibraryManager.h"
#import "../../Managers/SCMusicPlayerManager.h"
#import "../../Managers/SCDownloadManager.h"
#import <Masonry/Masonry.h>
#import <SDWebImage/SDWebImage.h>

@interface SCSongTableViewCell ()
@property (nonatomic, strong) UILabel *indexLabel;
@property (nonatomic, strong) UIImageView *coverView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *subtitleLabel;
@property (nonatomic, strong) UIButton *moreButton;
@property (nonatomic, strong) MASConstraint *coverLeftToContentConstraint;
@property (nonatomic, strong) MASConstraint *coverLeftToIndexConstraint;
@end

@implementation SCSongTableViewCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.contentView.backgroundColor = [UIColor clearColor];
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

- (void)configureWithSong:(SCSongModel *)song index:(NSInteger)indexNumber isCurrentPlaying:(BOOL)isCurrentPlaying isOffline:(BOOL)isOffline {
    BOOL showIdx = (indexNumber > 0);
    self.indexLabel.hidden = !showIdx;
    self.indexLabel.text = showIdx ? [NSString stringWithFormat:@"%ld", (long)indexNumber] : @"";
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

- (void)handleMoreTapped {
    if (self.onMoreTap) self.onMoreTap();
}

@end

#pragma mark - SCSongActionHelper

@implementation SCSongActionHelper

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
