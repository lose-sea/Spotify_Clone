//
//  SCTheme.h
//  SpotifyClone
//
//  【架构定位】Utils 工具层 - 全局视觉设计系统（Design Tokens）。
//  全局深色视觉设计 Token 与布局尺寸常量（见 Docs/逐文件深度学习指南.md 第 08 站）。
//  所有 Controller 与自定义 View 必须通过本类取色与取字号，严禁硬编码色值。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

#pragma mark - 布局间距与常用尺寸常量（extern 声明，定义在 SCTheme.m）

// FOUNDATION_EXPORT 是苹果 Foundation 框架提供的宏，写在 .h 里用来对外公开声明一个全局常量（相比 #define 有类型检查且全局仅一份内存）

FOUNDATION_EXPORT const CGFloat SCMarginHorizontal;      // 16pt 页边距
FOUNDATION_EXPORT const CGFloat SCSectionSpacing;        // 24pt 分区间距
FOUNDATION_EXPORT const CGFloat SCCardSpacing;           // 12pt 卡片列距/行距
FOUNDATION_EXPORT const CGFloat SCCornerRadiusSmall;     // 4pt  小封面圆角
FOUNDATION_EXPORT const CGFloat SCCornerRadiusMedium;    // 8pt  中大封面/MiniPlayer 圆角
FOUNDATION_EXPORT const CGFloat SCCornerRadiusLarge;     // 12pt 歌词卡/弹窗圆角
FOUNDATION_EXPORT const CGFloat SCMiniPlayerHeight;      // 58pt 悬浮迷你播放器高度
FOUNDATION_EXPORT const CGFloat SCTabBarContentHeight;   // 49pt TabBar 内容区高度
FOUNDATION_EXPORT const CGFloat SCHeaderAvatarSize;      // 32pt 顶栏圆形头像尺寸
FOUNDATION_EXPORT const CGFloat SCChipHeight;            // 32pt 顶部筛选 Chip 高度

@interface SCTheme : NSObject

#pragma mark - 颜色工具

/// 根据 0xRRGGBB 十六进制数值生成 UIColor（通过位运算拆分红/绿/蓝三通道）
+ (UIColor *)colorWithHex:(uint32_t)hex alpha:(CGFloat)alpha;

/// 提取封面图的暗调主色（用于 MiniPlayer、完整播放器与歌单详情动态渐变背景，保证白字高对比度）
/// @param image 待分析的专辑/歌单封面图（为 nil 或无 CGImage 时直接返回 fallback）
/// @param fallback 兜底暗色（如 [SCTheme cardColor]）
+ (UIColor *)dominantDarkTintFromImage:(nullable UIImage *)image fallback:(UIColor *)fallback;

#pragma mark - Spotify 原生深色色板

+ (UIColor *)backgroundColor;         // #121212 主背景
+ (UIColor *)pureBlackColor;          // #000000 纯黑底色
+ (UIColor *)surfaceColor;            // #181818 次级背景 / 弹窗底色
+ (UIColor *)surfaceElevatedColor;    // #1F1F1F 侧边抽屉 / 抬升卡片
+ (UIColor *)cardColor;               // #282828 输入框 / 快捷卡 / 未选 Chip
+ (UIColor *)cardHighlightColor;      // #333333 按压高亮态
+ (UIColor *)brandGreenColor;         // #1ED760 播放大圆钮 / 选中 Chip / 在播歌名
+ (UIColor *)brandGreenDarkColor;     // #1DB954 登录注册主按钮 / 已收藏勾
+ (UIColor *)textPrimaryColor;        // #FFFFFF 主文字
+ (UIColor *)textSecondaryColor;      // #B3B3B3 次级文字 / 歌手名
+ (UIColor *)textMutedColor;          // #727272 占位文字 / 弱提示
+ (UIColor *)separatorColor;          // #2A2A2A 细分割线
+ (UIColor *)overlayColor;            // #000000 60% 遮罩
+ (UIColor *)errorColor;              // #E91429 错误与危险操作提示

#pragma mark - 字体层级

+ (UIFont *)heroTitleFont;            // 28pt Bold
+ (UIFont *)pageTitleFont;            // 24pt Bold
+ (UIFont *)sectionTitleFont;         // 20pt Bold
+ (UIFont *)playerTitleFont;          // 22pt Bold
+ (UIFont *)lyricActiveFont;          // 22pt Bold
+ (UIFont *)bodyBoldFont;             // 16pt Semibold
+ (UIFont *)bodyFont;                 // 15pt Regular
+ (UIFont *)subheadlineFont;          // 13pt Regular
+ (UIFont *)subheadlineBoldFont;      // 13pt Semibold
+ (UIFont *)captionFont;              // 11pt Regular

@end

NS_ASSUME_NONNULL_END
