//
//  SCUserRecordModels.m
//  SpotifyClone
//

//  【架构定位】Models 模型层 - 用户隔离记录模型实现文件。
//  说明：纯数据载体类，WCDB ORMapping 表绑定宏（WCDB_IMPLEMENTATION / WCDB_SYNTHESIZE）集中在 Database/*.mm 中，以隔离 C++ 编译依赖。
//

#import "SCUserRecordModels.h"

@implementation SCFavoriteRecord
@end

@implementation SCPlaylistSongRecord
@end

@implementation SCPlayHistoryRecord
@end

@implementation SCSearchHistoryRecord
@end
