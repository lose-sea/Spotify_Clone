//
//  SCRadioModel.m
//  SpotifyClone
//
//  【架构定位】Models 模型层 - 播客与有声书 YYModel 字段映射与清洗实现。
//

#import "SCRadioModel.h"
#import "../Utils/SCURLHelper.h"

@implementation SCRadioModel

+ (NSDictionary<NSString *, id> *)modelCustomPropertyMapper {
    return @{
        @"radioId": @"id",
        @"coverURL": @[@"picUrl", @"intervenePicUrl"],
        @"desc": @[@"desc", @"rcmdtext", @"rcmdText"]
    };
}

- (BOOL)modelCustomTransformFromDictionary:(NSDictionary *)dic {
    if (self.radioId.length == 0 && dic[@"id"]) {
        self.radioId = [NSString stringWithFormat:@"%@", dic[@"id"]];
    }
    NSDictionary *dj = [dic[@"dj"] isKindOfClass:[NSDictionary class]] ? dic[@"dj"] : nil;
    if (dj && [dj[@"nickname"] isKindOfClass:[NSString class]]) {
        self.creatorName = dj[@"nickname"];
    }
    self.coverURL = [SCURLHelper httpsURLStringFromString:self.coverURL] ?: @"";
    if (self.creatorName.length == 0) {
        self.creatorName = @"播客主播";
    }
    if (self.category.length == 0) {
        self.category = @"";
    }
    if (self.desc.length == 0) {
        self.desc = @"";
    }
    return self.radioId.length > 0 && self.name.length > 0;
}

- (BOOL)isAudiobook {
    if (self.categoryId == 10001 ||
        self.categoryId == 3088097 ||
        self.categoryId == 3080097 ||
        self.categoryId == 3080098 ||
        self.categoryId == 3148096) {
        return YES;
    }
    if (self.category.length > 0) {
        if ([self.category containsString:@"有声书"] ||
            [self.category containsString:@"广播剧"] ||
            [self.category containsString:@"文学"] ||
            [self.category containsString:@"故事"]) {
            return YES;
        }
    }
    return NO;
}

@end
