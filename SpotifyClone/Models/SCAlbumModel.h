//
//  SCAlbumModel.h
//  SpotifyClone
//

#import <Foundation/Foundation.h>
#import <YYModel/YYModel.h>

NS_ASSUME_NONNULL_BEGIN

@interface SCAlbumModel : NSObject <YYModel>

@property (nonatomic, copy) NSString *albumId;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *artistId;
@property (nonatomic, copy) NSString *artistName;
@property (nonatomic, copy) NSString *coverURL;
@property (nonatomic, copy) NSString *desc;
@property (nonatomic, assign) long long publishTime;
@property (nonatomic, assign) NSInteger songCount;

@end

NS_ASSUME_NONNULL_END
