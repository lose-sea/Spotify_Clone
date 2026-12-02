//
//  SCArtistModel.h
//  SpotifyClone
//

#import <Foundation/Foundation.h>
#import <YYModel/YYModel.h>

NS_ASSUME_NONNULL_BEGIN

@interface SCArtistModel : NSObject <YYModel>

@property (nonatomic, copy) NSString *artistId;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *avatarURL;
@property (nonatomic, copy) NSString *briefDesc;
@property (nonatomic, assign) NSInteger musicCount;
@property (nonatomic, assign) NSInteger albumCount;

@end

NS_ASSUME_NONNULL_END
