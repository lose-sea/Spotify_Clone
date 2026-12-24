//
//  SCListeningStatsCharts.m
//  SpotifyClone
//
//  深色主题收听曲线与 24 小时声波分布绘制实现。
//  约束纪律：纯 CALayer / UIBezierPath 在 layoutSubviews 中更新几何尺寸，不触碰 Masonry。
//

#import "SCListeningStatsCharts.h"
#import "../../Utils/SCTheme.h"

#pragma mark - SCListeningCurveChartView

@interface SCListeningCurveChartView ()

@property (nonatomic, copy, readwrite) NSArray<SCListeningChartPoint *> *points;
@property (nonatomic, assign, readwrite) NSInteger selectedIndex;

@property (nonatomic, strong) CAShapeLayer *gridLayer;
@property (nonatomic, strong) CAGradientLayer *areaGradientLayer;
@property (nonatomic, strong) CAShapeLayer *areaMaskLayer;
@property (nonatomic, strong) CAShapeLayer *lineLayer;
@property (nonatomic, strong) CAShapeLayer *dotsLayer;
@property (nonatomic, strong) CAShapeLayer *cursorLineLayer;
@property (nonatomic, strong) CAShapeLayer *cursorHaloLayer;
@property (nonatomic, strong) CAShapeLayer *cursorDotLayer;

@property (nonatomic, strong) UILabel *yMaxLabel;
@property (nonatomic, strong) UILabel *yMidLabel;
@property (nonatomic, strong) NSMutableArray<UILabel *> *xLabels;
@property (nonatomic, strong) NSArray<NSValue *> *plottedCoords;

@property (nonatomic, strong) UISelectionFeedbackGenerator *selectionHaptic;
@property (nonatomic, assign) BOOL pendingEntranceAnimation;
@property (nonatomic, assign) CGFloat yAxisMaxValue;

@end

@implementation SCListeningCurveChartView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        _points = @[];
        _selectedIndex = 0;
        _accentColor = [SCTheme brandGreenColor];
        _xLabels = [NSMutableArray array];
        _plottedCoords = @[];
        _selectionHaptic = [[UISelectionFeedbackGenerator alloc] init];
        self.backgroundColor = [UIColor clearColor];
        [self setupLayersAndLabels];
        [self setupGestures];
    }
    return self;
}

- (void)setupLayersAndLabels {
    _gridLayer = [CAShapeLayer layer];
    _gridLayer.fillColor = [UIColor clearColor].CGColor;
    _gridLayer.strokeColor = [UIColor colorWithWhite:1.0 alpha:0.07].CGColor;
    _gridLayer.lineWidth = 0.75;
    [self.layer addSublayer:_gridLayer];

    _areaMaskLayer = [CAShapeLayer layer];
    _areaGradientLayer = [CAGradientLayer layer];
    _areaGradientLayer.startPoint = CGPointMake(0.5, 0.0);
    _areaGradientLayer.endPoint = CGPointMake(0.5, 1.0);
    _areaGradientLayer.mask = _areaMaskLayer;
    [self.layer addSublayer:_areaGradientLayer];

    _lineLayer = [CAShapeLayer layer];
    _lineLayer.fillColor = [UIColor clearColor].CGColor;
    _lineLayer.lineWidth = 2.4;
    _lineLayer.lineCap = kCALineCapRound;
    _lineLayer.lineJoin = kCALineJoinRound;
    [self.layer addSublayer:_lineLayer];

    _dotsLayer = [CAShapeLayer layer];
    _dotsLayer.strokeColor = [UIColor clearColor].CGColor;
    [self.layer addSublayer:_dotsLayer];

    _cursorLineLayer = [CAShapeLayer layer];
    _cursorLineLayer.fillColor = [UIColor clearColor].CGColor;
    _cursorLineLayer.strokeColor = [UIColor colorWithWhite:1.0 alpha:0.18].CGColor;
    _cursorLineLayer.lineWidth = 1.0;
    _cursorLineLayer.lineDashPattern = @[@3, @3];
    [self.layer addSublayer:_cursorLineLayer];

    _cursorHaloLayer = [CAShapeLayer layer];
    _cursorHaloLayer.strokeColor = [UIColor clearColor].CGColor;
    [self.layer addSublayer:_cursorHaloLayer];

    _cursorDotLayer = [CAShapeLayer layer];
    _cursorDotLayer.strokeColor = [SCTheme backgroundColor].CGColor;
    _cursorDotLayer.lineWidth = 2.2;
    [self.layer addSublayer:_cursorDotLayer];

    UIFont *axisFont = [UIFont monospacedDigitSystemFontOfSize:10.0 weight:UIFontWeightMedium];
    _yMaxLabel = [[UILabel alloc] init];
    _yMaxLabel.font = axisFont;
    _yMaxLabel.textColor = [SCTheme textMutedColor];
    _yMaxLabel.textAlignment = NSTextAlignmentRight;
    [self addSubview:_yMaxLabel];

    _yMidLabel = [[UILabel alloc] init];
    _yMidLabel.font = axisFont;
    _yMidLabel.textColor = [SCTheme textMutedColor];
    _yMidLabel.textAlignment = NSTextAlignmentRight;
    [self addSubview:_yMidLabel];

    [self applyAccentColor];
}

- (void)setupGestures {
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleTouchGesture:)];
    [self addGestureRecognizer:tap];

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handleTouchGesture:)];
    [self addGestureRecognizer:pan];
}

- (void)setAccentColor:(UIColor *)accentColor {
    _accentColor = accentColor ?: [SCTheme brandGreenColor];
    [self applyAccentColor];
    [self updateCursorAppearance];
}

- (void)applyAccentColor {
    self.lineLayer.strokeColor = self.accentColor.CGColor;
    self.dotsLayer.fillColor = [self.accentColor colorWithAlphaComponent:0.45].CGColor;
    self.cursorHaloLayer.fillColor = [self.accentColor colorWithAlphaComponent:0.22].CGColor;
    self.cursorDotLayer.fillColor = self.accentColor.CGColor;
    self.areaGradientLayer.colors = @[
        (__bridge id)[self.accentColor colorWithAlphaComponent:0.32].CGColor,
        (__bridge id)[self.accentColor colorWithAlphaComponent:0.08].CGColor,
        (__bridge id)[self.accentColor colorWithAlphaComponent:0.0].CGColor
    ];
    self.areaGradientLayer.locations = @[@0.0, @0.65, @1.0];
}

- (void)configureWithPoints:(NSArray<SCListeningChartPoint *> *)points animated:(BOOL)animated {
    self.points = points ?: @[];
    [self rebuildXLabels];

    if (self.points.count == 0) {
        self.selectedIndex = 0;
    } else if (self.selectedIndex < 0 || self.selectedIndex >= (NSInteger)self.points.count) {
        NSInteger highlighted = -1;
        for (NSInteger i = 0; i < (NSInteger)self.points.count; i++) {
            if (self.points[i].isHighlighted) {
                highlighted = i;
                break;
            }
        }
        self.selectedIndex = (highlighted >= 0) ? highlighted : (NSInteger)self.points.count - 1;
    }

    self.pendingEntranceAnimation = animated;
    [self setNeedsLayout];
    if (CGRectGetWidth(self.bounds) > 0 && CGRectGetHeight(self.bounds) > 0) {
        [self layoutIfNeeded];
    }
}

- (void)selectIndex:(NSInteger)index notify:(BOOL)notify {
    if (self.points.count == 0) return;
    NSInteger clamped = MAX(0, MIN(index, (NSInteger)self.points.count - 1));
    BOOL changed = (clamped != self.selectedIndex);
    self.selectedIndex = clamped;
    [self updateCursorAppearance];
    [self updateXLabelHighlights];

    if (notify && self.onSelectPoint) {
        if (changed) {
            [self.selectionHaptic selectionChanged];
        }
        self.onSelectPoint(clamped, self.points[clamped]);
    }
}

- (void)handleTouchGesture:(UIGestureRecognizer *)gesture {
    if (self.points.count == 0 || self.plottedCoords.count == 0) return;
    if (gesture.state == UIGestureRecognizerStateBegan) {
        [self.selectionHaptic prepare];
    }
    CGPoint location = [gesture locationInView:self];
    NSInteger nearestIdx = 0;
    CGFloat bestDist = CGFLOAT_MAX;
    for (NSInteger i = 0; i < (NSInteger)self.plottedCoords.count; i++) {
        CGPoint p = [self.plottedCoords[i] CGPointValue];
        CGFloat d = fabs(p.x - location.x);
        if (d < bestDist) {
            bestDist = d;
            nearestIdx = i;
        }
    }
    [self selectIndex:nearestIdx notify:YES];
}

- (void)rebuildXLabels {
    for (UILabel *lbl in self.xLabels) {
        [lbl removeFromSuperview];
    }
    [self.xLabels removeAllObjects];

    UIFont *font = [UIFont monospacedDigitSystemFontOfSize:10.0 weight:UIFontWeightMedium];
    NSInteger count = (NSInteger)self.points.count;
    for (NSInteger i = 0; i < count; i++) {
        UILabel *lbl = [[UILabel alloc] init];
        lbl.font = font;
        lbl.textAlignment = NSTextAlignmentCenter;
        lbl.textColor = [SCTheme textMutedColor];
        lbl.text = self.points[i].label;
        lbl.hidden = ![self shouldShowXLabelAtIndex:i total:count];
        [self addSubview:lbl];
        [self.xLabels addObject:lbl];
    }
}

- (BOOL)shouldShowXLabelAtIndex:(NSInteger)index total:(NSInteger)total {
    if (total <= 7) return YES;
    if (index == 0 || index == total - 1) return YES;
    NSInteger stride = (total <= 12) ? 3 : 4;
    return (index % stride == 0) && (index < total - 1);
}

- (void)updateXLabelHighlights {
    for (NSInteger i = 0; i < (NSInteger)self.xLabels.count; i++) {
        UILabel *lbl = self.xLabels[i];
        BOOL selected = (i == self.selectedIndex);
        lbl.textColor = selected ? [SCTheme textPrimaryColor] : [SCTheme textMutedColor];
        if (selected && self.points.count > 7) {
            lbl.hidden = NO;
        } else {
            lbl.hidden = ![self shouldShowXLabelAtIndex:i total:(NSInteger)self.points.count];
        }
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];

    CGFloat w = CGRectGetWidth(self.bounds);
    CGFloat h = CGRectGetHeight(self.bounds);
    if (w <= 40.0 || h <= 40.0) return;

    CGFloat leftPad = 8.0;
    CGFloat rightPad = 36.0;
    CGFloat topPad = 14.0;
    CGFloat bottomPad = 28.0;
    CGRect plotRect = CGRectMake(leftPad, topPad, w - leftPad - rightPad, h - topPad - bottomPad);
    if (plotRect.size.width <= 0 || plotRect.size.height <= 0) return;

    // 水平参考网格线（顶 / 中 / 底）
    UIBezierPath *gridPath = [UIBezierPath bezierPath];
    for (NSInteger row = 0; row < 3; row++) {
        CGFloat y = CGRectGetMinY(plotRect) + (plotRect.size.height * row) / 2.0;
        [gridPath moveToPoint:CGPointMake(CGRectGetMinX(plotRect), y)];
        [gridPath addLineToPoint:CGPointMake(CGRectGetMaxX(plotRect), y)];
    }
    self.gridLayer.frame = self.bounds;
    self.gridLayer.path = gridPath.CGPath;

    NSInteger count = (NSInteger)self.points.count;
    if (count == 0) {
        self.lineLayer.path = nil;
        self.areaMaskLayer.path = nil;
        self.dotsLayer.path = nil;
        self.plottedCoords = @[];
        self.yMaxLabel.text = @"";
        self.yMidLabel.text = @"";
        [self updateCursorAppearance];
        return;
    }

    double maxVal = 0;
    for (SCListeningChartPoint *pt in self.points) {
        double v = pt.minutes;
        if (isfinite(v) && v > maxVal) maxVal = v;
    }
    BOOL allZero = (maxVal <= 0.001);
    CGFloat yMax = allZero ? 10.0 : (CGFloat)MAX(1.0, maxVal * 1.18);
    self.yAxisMaxValue = yMax;

    self.yMaxLabel.text = [self formatAxisMinutes:yMax];
    self.yMidLabel.text = [self formatAxisMinutes:yMax * 0.5];
    self.yMaxLabel.frame = CGRectMake(CGRectGetMaxX(plotRect) + 4.0, CGRectGetMinY(plotRect) - 7.0, rightPad - 4.0, 14.0);
    self.yMidLabel.frame = CGRectMake(CGRectGetMaxX(plotRect) + 4.0, CGRectGetMidY(plotRect) - 7.0, rightPad - 4.0, 14.0);

    NSMutableArray<NSValue *> *coords = [NSMutableArray arrayWithCapacity:count];
    UIBezierPath *dotsPath = [UIBezierPath bezierPath];
    CGFloat baselineY = CGRectGetMaxY(plotRect);

    for (NSInteger i = 0; i < count; i++) {
        CGFloat xRatio = (count > 1) ? ((CGFloat)i / (CGFloat)(count - 1)) : 0.5;
        CGFloat x = CGRectGetMinX(plotRect) + plotRect.size.width * xRatio;
        double v = MAX(0.0, self.points[i].minutes);
        CGFloat yRatio = allZero ? 0.0 : (CGFloat)(v / yMax);
        CGFloat y = baselineY - plotRect.size.height * MIN(1.0, MAX(0.0, yRatio));
        CGPoint p = CGPointMake(x, y);
        [coords addObject:[NSValue valueWithCGPoint:p]];

        if (!allZero && v > 0.001) {
            [dotsPath appendPath:[UIBezierPath bezierPathWithArcCenter:p radius:2.6 startAngle:0 endAngle:(CGFloat)(M_PI * 2.0) clockwise:YES]];
        }

        if (i < (NSInteger)self.xLabels.count) {
            UILabel *lbl = self.xLabels[i];
            CGFloat lblW = 42.0;
            CGFloat clampedX = MAX(0.0, MIN(w - lblW, x - lblW * 0.5));
            lbl.frame = CGRectMake(clampedX, baselineY + 8.0, lblW, 16.0);
        }
    }
    self.plottedCoords = [coords copy];

    UIBezierPath *curvePath = [self monotoneCubicPathWithPoints:coords];
    UIBezierPath *areaPath = [curvePath copy];
    if (coords.count > 0) {
        CGPoint lastP = [coords.lastObject CGPointValue];
        CGPoint firstP = [coords.firstObject CGPointValue];
        [areaPath addLineToPoint:CGPointMake(lastP.x, baselineY)];
        [areaPath addLineToPoint:CGPointMake(firstP.x, baselineY)];
        [areaPath closePath];
    }

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.areaGradientLayer.frame = self.bounds;
    self.areaMaskLayer.frame = self.bounds;
    self.areaMaskLayer.path = allZero ? nil : areaPath.CGPath;
    self.lineLayer.frame = self.bounds;
    self.lineLayer.path = curvePath.CGPath;
    self.dotsLayer.frame = self.bounds;
    self.dotsLayer.path = dotsPath.CGPath;
    [CATransaction commit];

    if (self.pendingEntranceAnimation) {
        self.pendingEntranceAnimation = NO;
        [self.lineLayer removeAnimationForKey:@"strokeReveal"];
        CABasicAnimation *anim = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
        anim.fromValue = @0.0;
        anim.toValue = @1.0;
        anim.duration = 0.42;
        anim.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
        [self.lineLayer addAnimation:anim forKey:@"strokeReveal"];
    }

    [self updateCursorAppearance];
    [self updateXLabelHighlights];
}

- (void)updateCursorAppearance {
    if (self.plottedCoords.count == 0 || self.selectedIndex < 0 || self.selectedIndex >= (NSInteger)self.plottedCoords.count) {
        self.cursorLineLayer.hidden = YES;
        self.cursorHaloLayer.hidden = YES;
        self.cursorDotLayer.hidden = YES;
        return;
    }

    CGFloat topPad = 14.0;
    CGFloat baselineY = CGRectGetHeight(self.bounds) - 28.0;
    CGPoint p = [self.plottedCoords[self.selectedIndex] CGPointValue];

    UIBezierPath *vLine = [UIBezierPath bezierPath];
    [vLine moveToPoint:CGPointMake(p.x, topPad)];
    [vLine addLineToPoint:CGPointMake(p.x, baselineY)];

    UIBezierPath *halo = [UIBezierPath bezierPathWithArcCenter:p radius:10.0 startAngle:0 endAngle:(CGFloat)(M_PI * 2.0) clockwise:YES];
    UIBezierPath *dot = [UIBezierPath bezierPathWithArcCenter:p radius:4.8 startAngle:0 endAngle:(CGFloat)(M_PI * 2.0) clockwise:YES];

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.cursorLineLayer.hidden = NO;
    self.cursorHaloLayer.hidden = NO;
    self.cursorDotLayer.hidden = NO;
    self.cursorLineLayer.path = vLine.CGPath;
    self.cursorHaloLayer.path = halo.CGPath;
    self.cursorDotLayer.path = dot.CGPath;
    [CATransaction commit];
}

/// Fritsch-Carlson 单调三次样条插值：避免普通三次样条在零值点附近过冲到负数区域
- (UIBezierPath *)monotoneCubicPathWithPoints:(NSArray<NSValue *> *)points {
    UIBezierPath *path = [UIBezierPath bezierPath];
    NSInteger n = (NSInteger)points.count;
    if (n == 0) return path;

    CGPoint p0 = [points[0] CGPointValue];
    [path moveToPoint:p0];
    if (n == 1) return path;
    if (n == 2) {
        [path addLineToPoint:[points[1] CGPointValue]];
        return path;
    }

    CGFloat *dx = calloc((size_t)(n - 1), sizeof(CGFloat));
    CGFloat *dy = calloc((size_t)(n - 1), sizeof(CGFloat));
    CGFloat *m = calloc((size_t)(n - 1), sizeof(CGFloat));
    CGFloat *tangents = calloc((size_t)n, sizeof(CGFloat));

    for (NSInteger i = 0; i < n - 1; i++) {
        CGPoint a = [points[i] CGPointValue];
        CGPoint b = [points[i + 1] CGPointValue];
        dx[i] = MAX(0.0001, b.x - a.x);
        dy[i] = b.y - a.y;
        m[i] = dy[i] / dx[i];
    }

    tangents[0] = m[0];
    tangents[n - 1] = m[n - 2];
    for (NSInteger i = 1; i < n - 1; i++) {
        if (m[i - 1] * m[i] <= 0.0) {
            tangents[i] = 0.0;
        } else {
            tangents[i] = (m[i - 1] + m[i]) * 0.5;
        }
    }

    for (NSInteger i = 0; i < n - 1; i++) {
        if (fabs(m[i]) < 0.00001) {
            tangents[i] = 0.0;
            tangents[i + 1] = 0.0;
        } else {
            CGFloat a = tangents[i] / m[i];
            CGFloat b = tangents[i + 1] / m[i];
            CGFloat s = a * a + b * b;
            if (s > 9.0) {
                CGFloat t = 3.0 / sqrt(s);
                tangents[i] = t * a * m[i];
                tangents[i + 1] = t * b * m[i];
            }
        }
    }

    for (NSInteger i = 0; i < n - 1; i++) {
        CGPoint a = [points[i] CGPointValue];
        CGPoint b = [points[i + 1] CGPointValue];
        CGFloat segDx = dx[i];
        CGPoint cp1 = CGPointMake(a.x + segDx / 3.0, a.y + tangents[i] * segDx / 3.0);
        CGPoint cp2 = CGPointMake(b.x - segDx / 3.0, b.y - tangents[i + 1] * segDx / 3.0);
        [path addCurveToPoint:b controlPoint1:cp1 controlPoint2:cp2];
    }

    free(dx);
    free(dy);
    free(m);
    free(tangents);
    return path;
}

- (NSString *)formatAxisMinutes:(CGFloat)minutes {
    if (minutes >= 10.0) {
        return [NSString stringWithFormat:@"%.0fm", minutes];
    }
    return [NSString stringWithFormat:@"%.1fm", minutes];
}

@end

#pragma mark - SCAcousticRhythmView

@interface SCAcousticRhythmView ()

@property (nonatomic, copy) NSArray<NSNumber *> *hourlyMinutes;
@property (nonatomic, copy) NSArray<NSNumber *> *hourlyPlays;
@property (nonatomic, assign) NSInteger peakHour;
@property (nonatomic, strong) NSMutableArray<CALayer *> *barLayers;
@property (nonatomic, strong) NSMutableArray<UILabel *> *tickLabels;

@end

@implementation SCAcousticRhythmView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        _hourlyMinutes = @[];
        _hourlyPlays = @[];
        _peakHour = -1;
        _barLayers = [NSMutableArray arrayWithCapacity:24];
        _tickLabels = [NSMutableArray arrayWithCapacity:5];
        self.backgroundColor = [UIColor clearColor];

        for (NSInteger i = 0; i < 24; i++) {
            CALayer *bar = [CALayer layer];
            bar.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.09].CGColor;
            [self.layer addSublayer:bar];
            [_barLayers addObject:bar];
        }

        NSArray<NSString *> *ticks = @[@"00:00", @"06:00", @"12:00", @"18:00", @"23:00"];
        UIFont *font = [UIFont monospacedDigitSystemFontOfSize:10.0 weight:UIFontWeightMedium];
        for (NSString *text in ticks) {
            UILabel *lbl = [[UILabel alloc] init];
            lbl.text = text;
            lbl.font = font;
            lbl.textColor = [SCTheme textMutedColor];
            lbl.textAlignment = NSTextAlignmentCenter;
            [self addSubview:lbl];
            [_tickLabels addObject:lbl];
        }
    }
    return self;
}

- (void)configureWithHourlyMinutes:(NSArray<NSNumber *> *)minutes
                       hourlyPlays:(NSArray<NSNumber *> *)plays
                          peakHour:(NSInteger)peakHour {
    self.hourlyMinutes = minutes ?: @[];
    self.hourlyPlays = plays ?: @[];
    self.peakHour = peakHour;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];

    CGFloat w = CGRectGetWidth(self.bounds);
    CGFloat h = CGRectGetHeight(self.bounds);
    if (w <= 20.0 || h <= 24.0) return;

    CGFloat bottomLabelH = 18.0;
    CGFloat barAreaTop = 8.0;
    CGFloat barAreaH = MAX(16.0, h - barAreaTop - bottomLabelH - 6.0);
    CGFloat gap = 4.0;
    CGFloat barW = MAX(2.0, (w - gap * 23.0) / 24.0);

    double maxScore = 0;
    for (NSInteger i = 0; i < 24; i++) {
        double mins = (i < (NSInteger)self.hourlyMinutes.count) ? [self.hourlyMinutes[i] doubleValue] : 0;
        NSInteger plays = (i < (NSInteger)self.hourlyPlays.count) ? [self.hourlyPlays[i] integerValue] : 0;
        double score = (mins > 0) ? mins : (plays * 0.25);
        if (score > maxScore) maxScore = score;
    }

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    for (NSInteger i = 0; i < 24; i++) {
        CALayer *bar = self.barLayers[i];
        double mins = (i < (NSInteger)self.hourlyMinutes.count) ? [self.hourlyMinutes[i] doubleValue] : 0;
        NSInteger plays = (i < (NSInteger)self.hourlyPlays.count) ? [self.hourlyPlays[i] integerValue] : 0;
        double score = (mins > 0) ? mins : (plays * 0.25);

        BOOL isActive = (mins > 0.001 || plays > 0);
        BOOL isPeak = (isActive && i == self.peakHour);
        CGFloat ratio = (maxScore > 0 && isActive) ? (CGFloat)(score / maxScore) : 0.0;
        CGFloat barH = isActive ? MAX(8.0, barAreaH * ratio) : 4.0;
        CGFloat x = i * (barW + gap);
        CGFloat y = barAreaTop + (barAreaH - barH);

        bar.frame = CGRectMake(x, y, barW, barH);
        bar.cornerRadius = MIN(barW * 0.5, barH * 0.5);
        if (isPeak) {
            bar.backgroundColor = [SCTheme brandGreenColor].CGColor;
        } else if (isActive) {
            CGFloat alpha = 0.28 + 0.42 * ratio;
            bar.backgroundColor = [[SCTheme brandGreenColor] colorWithAlphaComponent:alpha].CGColor;
        } else {
            bar.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.09].CGColor;
        }
    }
    [CATransaction commit];

    NSArray<NSNumber *> *tickHours = @[@0, @6, @12, @18, @23];
    for (NSInteger i = 0; i < (NSInteger)self.tickLabels.count; i++) {
        UILabel *lbl = self.tickLabels[i];
        NSInteger hour = tickHours[i].integerValue;
        CGFloat centerX = hour * (barW + gap) + barW * 0.5;
        CGFloat lblW = 36.0;
        CGFloat x = MAX(0.0, MIN(w - lblW, centerX - lblW * 0.5));
        lbl.frame = CGRectMake(x, h - bottomLabelH, lblW, bottomLabelH);
    }
}

@end
