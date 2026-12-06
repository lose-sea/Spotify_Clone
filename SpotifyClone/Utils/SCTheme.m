//
//  SCTheme.m
//  SpotifyClone
//

#import "SCTheme.h"

const CGFloat SCMarginHorizontal    = 16.0;
const CGFloat SCSectionSpacing      = 24.0;
const CGFloat SCCardSpacing         = 12.0;
const CGFloat SCCornerRadiusSmall   = 4.0;
const CGFloat SCCornerRadiusMedium  = 8.0;
const CGFloat SCCornerRadiusLarge   = 12.0;
const CGFloat SCMiniPlayerHeight    = 58.0;
const CGFloat SCTabBarContentHeight = 49.0;
const CGFloat SCHeaderAvatarSize    = 32.0;
const CGFloat SCChipHeight          = 32.0;

@implementation SCTheme

+ (UIColor *)colorWithHex:(uint32_t)hex alpha:(CGFloat)alpha {
    CGFloat red   = ((hex >> 16) & 0xFF) / 255.0;
    CGFloat green = ((hex >> 8)  & 0xFF) / 255.0;
    CGFloat blue  = (hex         & 0xFF) / 255.0;
    return [UIColor colorWithRed:red green:green blue:blue alpha:alpha];
}

+ (UIColor *)dominantDarkTintFromImage:(nullable UIImage *)image fallback:(UIColor *)fallback {
    if (!image || !image.CGImage) {
        return fallback;
    }
    uint8_t rgba[4] = {0, 0, 0, 0};
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGBitmapInfo bitmapInfo = (CGBitmapInfo)kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big;
    CGContextRef ctx = CGBitmapContextCreate(rgba, 1, 1, 8, 4, cs, bitmapInfo);
    CGColorSpaceRelease(cs);
    if (!ctx) return fallback;

    CGContextDrawImage(ctx, CGRectMake(0, 0, 1, 1), image.CGImage);
    CGContextRelease(ctx);

    UIColor *raw = [UIColor colorWithRed:rgba[0] / 255.0 green:rgba[1] / 255.0 blue:rgba[2] / 255.0 alpha:1.0];
    CGFloat h = 0, s = 0, b = 0, a = 0;
    if ([raw getHue:&h saturation:&s brightness:&b alpha:&a]) {
        // 压低过亮亮度至 0.24~0.44 区间，保留色彩氛围同时确保前景白色文案清晰可读
        CGFloat clampedB = MAX(0.22, MIN(0.44, b * 0.62));
        CGFloat clampedS = MIN(0.75, MAX(0.18, s));
        return [UIColor colorWithHue:h saturation:clampedS brightness:clampedB alpha:1.0];
    }
    return fallback;
}

#pragma mark - Colors

+ (UIColor *)backgroundColor      { return [self colorWithHex:0x121212 alpha:1.0]; }
+ (UIColor *)pureBlackColor       { return [self colorWithHex:0x000000 alpha:1.0]; }
+ (UIColor *)surfaceColor         { return [self colorWithHex:0x181818 alpha:1.0]; }
+ (UIColor *)surfaceElevatedColor { return [self colorWithHex:0x1F1F1F alpha:1.0]; }
+ (UIColor *)cardColor            { return [self colorWithHex:0x282828 alpha:1.0]; }
+ (UIColor *)cardHighlightColor   { return [self colorWithHex:0x333333 alpha:1.0]; }
+ (UIColor *)brandGreenColor      { return [self colorWithHex:0x1ED760 alpha:1.0]; }
+ (UIColor *)brandGreenDarkColor  { return [self colorWithHex:0x1DB954 alpha:1.0]; }
+ (UIColor *)textPrimaryColor     { return [UIColor whiteColor]; }
+ (UIColor *)textSecondaryColor   { return [self colorWithHex:0xB3B3B3 alpha:1.0]; }
+ (UIColor *)textMutedColor       { return [self colorWithHex:0x727272 alpha:1.0]; }
+ (UIColor *)separatorColor       { return [self colorWithHex:0x2A2A2A alpha:1.0]; }
+ (UIColor *)overlayColor         { return [self colorWithHex:0x000000 alpha:0.6]; }
+ (UIColor *)errorColor           { return [self colorWithHex:0xE91429 alpha:1.0]; }

#pragma mark - Fonts

+ (UIFont *)heroTitleFont       { return [UIFont systemFontOfSize:28.0 weight:UIFontWeightBold]; }
+ (UIFont *)pageTitleFont       { return [UIFont systemFontOfSize:24.0 weight:UIFontWeightBold]; }
+ (UIFont *)sectionTitleFont    { return [UIFont systemFontOfSize:20.0 weight:UIFontWeightBold]; }
+ (UIFont *)playerTitleFont     { return [UIFont systemFontOfSize:22.0 weight:UIFontWeightBold]; }
+ (UIFont *)lyricActiveFont     { return [UIFont systemFontOfSize:22.0 weight:UIFontWeightBold]; }
+ (UIFont *)bodyBoldFont        { return [UIFont systemFontOfSize:16.0 weight:UIFontWeightSemibold]; }
+ (UIFont *)bodyFont            { return [UIFont systemFontOfSize:15.0 weight:UIFontWeightRegular]; }
+ (UIFont *)subheadlineFont     { return [UIFont systemFontOfSize:13.0 weight:UIFontWeightRegular]; }
+ (UIFont *)subheadlineBoldFont { return [UIFont systemFontOfSize:13.0 weight:UIFontWeightSemibold]; }
+ (UIFont *)captionFont         { return [UIFont systemFontOfSize:11.0 weight:UIFontWeightRegular]; }

@end
