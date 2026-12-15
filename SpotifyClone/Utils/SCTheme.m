//
//  SCTheme.m
//  SpotifyClone
//

//  【架构定位】Utils 工具层 - 全局尺寸常量定义、取色工具与主题色板实现。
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

/// 位运算拆解 24 位 RGB 十六进制色值并构造 UIColor
+ (UIColor *)colorWithHex:(uint32_t)hex alpha:(CGFloat)alpha {
    CGFloat red   = ((hex >> 16) & 0xFF) / 255.0; // 右移 16 位取高 8 位红色通道
    CGFloat green = ((hex >> 8)  & 0xFF) / 255.0; // 右移 8 位取中间 8 位绿色通道
    CGFloat blue  = (hex         & 0xFF) / 255.0; // 掩码 0xFF 取低 8 位蓝色通道
    return [UIColor colorWithRed:red green:green blue:blue alpha:alpha];
}

/// 通过 CoreGraphics 1x1 缩略采样 + HSB 色彩空间限幅，从专辑封面提取高可读性的暗调背景色
+ (UIColor *)dominantDarkTintFromImage:(nullable UIImage *)image fallback:(UIColor *)fallback {
    if (!image || !image.CGImage) {
        return fallback;
    }
    // 原理：把整张封面绘制到一个只有 1x1 像素的位图上下文中，CoreGraphics 会自动对全图像素做双线性降采样平均，
    // 相比遍历全部像素耗时极低（O(1) 4 字节缓冲区），非常适合播放器切歌时即时提取主色调
    uint8_t rgba[4] = {0, 0, 0, 0};
    // 显式指定 Big-Endian 32 位像素布局（R-G-B-A 顺序），确保 rgba[0..2] 严格对应 R/G/B
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGBitmapInfo bitmapInfo = (CGBitmapInfo)kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big;
    CGContextRef ctx = CGBitmapContextCreate(rgba, 1, 1, 8, 4, cs, bitmapInfo);
    CGColorSpaceRelease(cs);
    if (!ctx) return fallback;

    // CoreGraphics 对象不受 ARC 管理，Create 出来的 CGColorSpaceRef / CGContextRef 必须手动 Release 防止内存泄漏
    CGContextDrawImage(ctx, CGRectMake(0, 0, 1, 1), image.CGImage);
    CGContextRelease(ctx);

    UIColor *raw = [UIColor colorWithRed:rgba[0] / 255.0 green:rgba[1] / 255.0 blue:rgba[2] / 255.0 alpha:1.0];
    CGFloat h = 0, s = 0, b = 0, a = 0;
    // 转到 HSB（色相 Hue、饱和度 Saturation、亮度 Brightness）空间进行视觉约束：
    // 为什么不能直接用平均 RGB？因为纯白/高饱和封面会导致背景刺眼或白色歌词/标题看不清，纯黑封面又会完全失去色彩氛围
    if ([raw getHue:&h saturation:&s brightness:&b alpha:&a]) {
        // 压低过亮亮度至 0.24~0.44 区间，保留色彩氛围同时确保前景白色文案清晰可读
        CGFloat clampedB = MAX(0.22, MIN(0.44, b * 0.62));
        // 饱和度钳位在 0.18~0.75：灰白封面提一点饱和度避免死灰，霓虹封面降一点饱和度避免视觉刺眼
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
