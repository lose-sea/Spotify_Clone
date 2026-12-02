//
//  SCAlbumDetailViewController.h
//  SpotifyClone
//

#import <UIKit/UIKit.h>
#import "../../Models/SCAlbumModel.h"

NS_ASSUME_NONNULL_BEGIN

@interface SCAlbumDetailViewController : UIViewController
- (instancetype)initWithAlbum:(SCAlbumModel *)album;
@end

NS_ASSUME_NONNULL_END
