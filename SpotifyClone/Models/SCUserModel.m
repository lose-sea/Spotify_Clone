//
//  SCUserModel.m
//  SpotifyClone
//

//  【架构定位】Models 模型层 - 用户头像首字母计算实现。
//

#import "SCUserModel.h"

@implementation SCUserModel

/// 提取用于圆形字母头像的展示首字母（游客固定 @"G"，其余优先取昵称首字符并转大写，无内容兜底 @"U"）
- (NSString *)avatarInitial {
    if (self.isGuest) {
        return @"G";
    }
    NSString *source = self.nickname.length > 0 ? self.nickname : self.email;
    if (source.length == 0) {
        return @"U";
    }
    // 注意：substringToIndex:1 对 ASCII 字母与单个常用汉字均安全取首字符
    return [[source substringToIndex:1] uppercaseString];
}

@end
