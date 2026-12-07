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
@property (nonatomic, copy) NSString *briefDesc;    // 歌手简介
@property (nonatomic, assign) NSInteger musicCount;
@property (nonatomic, assign) NSInteger albumCount; // 专辑数量

@end

NS_ASSUME_NONNULL_END
