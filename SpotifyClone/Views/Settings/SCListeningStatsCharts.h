//
//  SCListeningStatsCharts.h
//  SpotifyClone
//
//  【架构层：Views 视图层】
//  收听统计专属可视化视图（从 Controller 拆出，遵循 AGENTS.md 模块拆分规范）：
//  1. SCListeningCurveChartView：支持点击/滑动选点的 Fritsch-Carlson 单调三次样条曲线图
//  2. SCAcousticRhythmView：24 小时声波节奏柱状图（高峰小时品牌绿高亮）
//

#import <UIKit/UIKit.h>
#import "../../Managers/SCListeningStatsManager.h"

NS_ASSUME_NONNULL_BEGIN

/// 可交互单调三次样条收听曲线图
@interface SCListeningCurveChartView : UIView

/// 当前展示的数据点
@property (nonatomic, copy, readonly) NSArray<SCListeningChartPoint *> *points;
/// 曲线主题色（默认 [SCTheme brandGreenColor]）
@property (nonatomic, strong) UIColor *accentColor;
/// 当前选中节点下标
@property (nonatomic, assign, readonly) NSInteger selectedIndex;
/// 点击或拖拽切换选中节点时回调
@property (nonatomic, copy, nullable) void (^onSelectPoint)(NSInteger index, SCListeningChartPoint *point);

/// 配置数据点并刷新曲线与坐标轴
- (void)configureWithPoints:(NSArray<SCListeningChartPoint *> *)points animated:(BOOL)animated;

/// 程序化选中某个节点
- (void)selectIndex:(NSInteger)index notify:(BOOL)notify;

@end

/// 24 小时声波时段分布柱状图
@interface SCAcousticRhythmView : UIView

/// 传入长度为 24 的每小时分钟数、播放次数以及高峰小时下标（无数据时传 -1）
- (void)configureWithHourlyMinutes:(NSArray<NSNumber *> *)minutes
                       hourlyPlays:(NSArray<NSNumber *> *)plays
                          peakHour:(NSInteger)peakHour;

@end

NS_ASSUME_NONNULL_END
