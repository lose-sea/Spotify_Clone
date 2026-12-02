//
//  SCArtistDetailViewController.h
//  SpotifyClone
//

#import <UIKit/UIKit.h>
#import "../../Models/SCArtistModel.h"

NS_ASSUME_NONNULL_BEGIN

@interface SCArtistDetailViewController : UIViewController
- (instancetype)initWithArtist:(SCArtistModel *)artist;
@end

NS_ASSUME_NONNULL_END
