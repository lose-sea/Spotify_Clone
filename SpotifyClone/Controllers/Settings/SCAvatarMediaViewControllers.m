//
//  SCAvatarMediaViewControllers.m
//  SpotifyClone
//

#import "SCAvatarMediaViewControllers.h"
#import "../../Utils/SCTheme.h"
#import <Masonry/Masonry.h>

#pragma mark - Image Orientation & Rotation Helpers

static UIImage *SCNormalizeImageOrientation(UIImage *image) {
    if (!image) return nil;
    if (image.imageOrientation == UIImageOrientationUp) return image;
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.scale = 1.0;
    fmt.opaque = NO;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:image.size format:fmt];
    return [renderer imageWithActions:^(__unused UIGraphicsImageRendererContext *ctx) {
        [image drawInRect:(CGRect){CGPointZero, image.size}];
    }];
}

static UIImage *SCRotateImageClockwise90(UIImage *image) {
    if (!image) return nil;
    CGSize newSize = CGSizeMake(image.size.height, image.size.width);
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.scale = 1.0;
    fmt.opaque = YES;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:newSize format:fmt];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGContextRef cg = ctx.CGContext;
        CGContextTranslateCTM(cg, newSize.width * 0.5, newSize.height * 0.5);
        CGContextRotateCTM(cg, M_PI_2);
        [image drawInRect:CGRectMake(-image.size.width * 0.5, -image.size.height * 0.5, image.size.width, image.size.height)];
    }];
}

#pragma mark - SCAvatarPreviewViewController

@interface SCAvatarPreviewViewController () <UIScrollViewDelegate>
@property (nonatomic, strong, nullable) UIImage *avatarImage;
@property (nonatomic, copy) NSString *fallbackInitial;
@property (nonatomic, strong) UIColor *fallbackColor;

@property (nonatomic, strong) UIScrollView *scrollView;
@property (nonatomic, strong) UIImageView *imageView;
@property (nonatomic, strong) UILabel *initialCircleLabel;
@end

@implementation SCAvatarPreviewViewController

- (instancetype)initWithAvatarImage:(nullable UIImage *)image
                    fallbackInitial:(NSString *)initial
                      fallbackColor:(UIColor *)color {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _avatarImage = image;
        _fallbackInitial = initial.length > 0 ? initial : @"G";
        _fallbackColor = color ?: [SCTheme colorWithHex:0x509BF5 alpha:1.0];
        self.modalPresentationStyle = UIModalPresentationFullScreen;
        self.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
    }
    return self;
}

- (UIStatusBarStyle)preferredStatusBarStyle {
    return UIStatusBarStyleLightContent;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme colorWithHex:0x0A0A0A alpha:1.0];

    if (self.avatarImage) {
        _scrollView = [[UIScrollView alloc] init];
        _scrollView.delegate = self;
        _scrollView.minimumZoomScale = 1.0;
        _scrollView.maximumZoomScale = 3.0;
        _scrollView.showsHorizontalScrollIndicator = NO;
        _scrollView.showsVerticalScrollIndicator = NO;
        _scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
        [self.view addSubview:_scrollView];

        _imageView = [[UIImageView alloc] initWithImage:self.avatarImage];
        _imageView.contentMode = UIViewContentModeScaleAspectFit;
        [_scrollView addSubview:_imageView];

        [_scrollView mas_makeConstraints:^(MASConstraintMaker *make) {
            make.edges.equalTo(self.view);
        }];
        [_imageView mas_makeConstraints:^(MASConstraintMaker *make) {
            make.edges.equalTo(_scrollView);
            make.width.height.equalTo(_scrollView);
        }];

        UITapGestureRecognizer *doubleTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleDoubleTap:)];
        doubleTap.numberOfTapsRequired = 2;
        [self.scrollView addGestureRecognizer:doubleTap];

        UITapGestureRecognizer *singleTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleClose)];
        [singleTap requireGestureRecognizerToFail:doubleTap];
        [self.scrollView addGestureRecognizer:singleTap];
    } else {
        UITapGestureRecognizer *singleTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleClose)];
        [self.view addGestureRecognizer:singleTap];

        _initialCircleLabel = [[UILabel alloc] init];
        _initialCircleLabel.text = self.fallbackInitial;
        _initialCircleLabel.font = [UIFont systemFontOfSize:104.0 weight:UIFontWeightHeavy];
        _initialCircleLabel.textColor = [SCTheme pureBlackColor];
        _initialCircleLabel.backgroundColor = self.fallbackColor;
        _initialCircleLabel.textAlignment = NSTextAlignmentCenter;
        _initialCircleLabel.layer.cornerRadius = 110.0;
        _initialCircleLabel.clipsToBounds = YES;
        [self.view addSubview:_initialCircleLabel];

        [_initialCircleLabel mas_makeConstraints:^(MASConstraintMaker *make) {
            make.center.equalTo(self.view);
            make.size.mas_equalTo(CGSizeMake(220.0, 220.0));
        }];
    }

    // 右上角关闭按钮
    UIButton *closeBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    UIImageSymbolConfiguration *xCfg = [UIImageSymbolConfiguration configurationWithPointSize:18.0 weight:UIImageSymbolWeightSemibold];
    [closeBtn setImage:[UIImage systemImageNamed:@"xmark" withConfiguration:xCfg] forState:UIControlStateNormal];
    closeBtn.tintColor = [SCTheme textPrimaryColor];
    closeBtn.backgroundColor = [[SCTheme pureBlackColor] colorWithAlphaComponent:0.45];
    closeBtn.layer.cornerRadius = 20.0;
    [closeBtn addTarget:self action:@selector(handleClose) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:closeBtn];

    // 底部「更换头像」胶囊按钮
    UIButton *changeBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [changeBtn setTitle:@"更换头像" forState:UIControlStateNormal];
    [changeBtn setTitleColor:[SCTheme pureBlackColor] forState:UIControlStateNormal];
    changeBtn.titleLabel.font = [SCTheme bodyBoldFont];
    changeBtn.backgroundColor = [SCTheme brandGreenColor];
    changeBtn.layer.cornerRadius = 22.0;
    [changeBtn addTarget:self action:@selector(handleChangeAvatar) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:changeBtn];

    [closeBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.view.mas_safeAreaLayoutGuideTop).offset(12.0);
        make.right.equalTo(self.view.mas_safeAreaLayoutGuideRight).offset(-16.0);
        make.size.mas_equalTo(CGSizeMake(40.0, 40.0));
    }];
    [changeBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.bottom.equalTo(self.view.mas_safeAreaLayoutGuideBottom).offset(-28.0);
        make.centerX.equalTo(self.view);
        make.size.mas_equalTo(CGSizeMake(164.0, 44.0));
    }];
}

- (UIView *)viewForZoomingInScrollView:(UIScrollView *)scrollView {
    return self.imageView;
}

- (void)handleDoubleTap:(UITapGestureRecognizer *)gesture {
    if (self.scrollView.zoomScale > 1.05) {
        [self.scrollView setZoomScale:1.0 animated:YES];
    } else {
        CGPoint pt = [gesture locationInView:self.imageView];
        CGFloat zoomScale = 2.2;
        CGFloat w = CGRectGetWidth(self.scrollView.bounds) / zoomScale;
        CGFloat h = CGRectGetHeight(self.scrollView.bounds) / zoomScale;
        CGRect rect = CGRectMake(pt.x - w * 0.5, pt.y - h * 0.5, w, h);
        [self.scrollView zoomToRect:rect animated:YES];
    }
}

- (void)handleClose {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)handleChangeAvatar {
    dispatch_block_t callback = self.onChangeAvatarTap;
    [self dismissViewControllerAnimated:YES completion:^{
        if (callback) callback();
    }];
}

@end

#pragma mark - SCAvatarCropViewController

@interface SCAvatarCropViewController () <UIScrollViewDelegate>
@property (nonatomic, strong) UIImage *workingImage;
@property (nonatomic, strong) UIScrollView *scrollView;
@property (nonatomic, strong) UIImageView *imageView;
@property (nonatomic, strong) UIView *maskContainerView;
@property (nonatomic, strong) CAShapeLayer *maskLayer;
@property (nonatomic, strong) CAShapeLayer *ringLayer;

@property (nonatomic, assign) CGRect cropRect;
@property (nonatomic, assign) CGSize lastLayoutSize;
@end

@implementation SCAvatarCropViewController

- (instancetype)initWithSourceImage:(UIImage *)sourceImage {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _workingImage = SCNormalizeImageOrientation(sourceImage);
        self.modalPresentationStyle = UIModalPresentationFullScreen;
    }
    return self;
}

- (UIStatusBarStyle)preferredStatusBarStyle {
    return UIStatusBarStyleLightContent;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SCTheme pureBlackColor];

    _scrollView = [[UIScrollView alloc] init];
    _scrollView.delegate = self;
    _scrollView.showsHorizontalScrollIndicator = NO;
    _scrollView.showsVerticalScrollIndicator = NO;
    _scrollView.alwaysBounceHorizontal = YES;
    _scrollView.alwaysBounceVertical = YES;
    _scrollView.decelerationRate = UIScrollViewDecelerationRateFast;
    _scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    [self.view addSubview:_scrollView];

    _imageView = [[UIImageView alloc] initWithImage:self.workingImage];
    _imageView.contentMode = UIViewContentModeScaleAspectFill;
    [_scrollView addSubview:_imageView];

    // 半透明挖空遮罩层（禁止交互，保证下方 UIScrollView 流畅接收拖动与双指缩放）
    _maskContainerView = [[UIView alloc] init];
    _maskContainerView.userInteractionEnabled = NO;
    [self.view addSubview:_maskContainerView];

    _maskLayer = [CAShapeLayer layer];
    _maskLayer.fillRule = kCAFillRuleEvenOdd;
    _maskLayer.fillColor = [[SCTheme pureBlackColor] colorWithAlphaComponent:0.65].CGColor;
    [_maskContainerView.layer addSublayer:_maskLayer];

    _ringLayer = [CAShapeLayer layer];
    _ringLayer.fillColor = [UIColor clearColor].CGColor;
    _ringLayer.strokeColor = [[SCTheme textPrimaryColor] colorWithAlphaComponent:0.85].CGColor;
    _ringLayer.lineWidth = 1.5;
    [_maskContainerView.layer addSublayer:_ringLayer];

    UILabel *hintLabel = [[UILabel alloc] init];
    hintLabel.text = @"移动和缩放";
    hintLabel.font = [SCTheme sectionTitleFont];
    hintLabel.textColor = [SCTheme textPrimaryColor];
    hintLabel.textAlignment = NSTextAlignmentCenter;
    [self.view addSubview:hintLabel];

    UIView *bottomBar = [[UIView alloc] init];
    [self.view addSubview:bottomBar];

    UIButton *cancelBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [cancelBtn setTitle:@"取消" forState:UIControlStateNormal];
    [cancelBtn setTitleColor:[SCTheme textPrimaryColor] forState:UIControlStateNormal];
    cancelBtn.titleLabel.font = [SCTheme bodyFont];
    [cancelBtn addTarget:self action:@selector(handleCancel) forControlEvents:UIControlEventTouchUpInside];

    UIButton *rotateBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    UIImageSymbolConfiguration *rCfg = [UIImageSymbolConfiguration configurationWithPointSize:20.0 weight:UIImageSymbolWeightMedium];
    [rotateBtn setImage:[UIImage systemImageNamed:@"rotate.right" withConfiguration:rCfg] forState:UIControlStateNormal];
    rotateBtn.tintColor = [SCTheme textPrimaryColor];
    rotateBtn.backgroundColor = [[SCTheme cardColor] colorWithAlphaComponent:0.85];
    rotateBtn.layer.cornerRadius = 22.0;
    [rotateBtn addTarget:self action:@selector(handleRotate) forControlEvents:UIControlEventTouchUpInside];

    UIButton *doneBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [doneBtn setTitle:@"使用头像" forState:UIControlStateNormal];
    [doneBtn setTitleColor:[SCTheme pureBlackColor] forState:UIControlStateNormal];
    doneBtn.titleLabel.font = [SCTheme subheadlineBoldFont];
    doneBtn.backgroundColor = [SCTheme brandGreenColor];
    doneBtn.layer.cornerRadius = 20.0;
    [doneBtn addTarget:self action:@selector(handleConfirm) forControlEvents:UIControlEventTouchUpInside];

    [bottomBar addSubview:cancelBtn];
    [bottomBar addSubview:rotateBtn];
    [bottomBar addSubview:doneBtn];

    [_scrollView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.edges.equalTo(self.view);
    }];
    [_maskContainerView mas_makeConstraints:^(MASConstraintMaker *make) {
        make.edges.equalTo(self.view);
    }];
    [hintLabel mas_makeConstraints:^(MASConstraintMaker *make) {
        make.top.equalTo(self.view.mas_safeAreaLayoutGuideTop).offset(16.0);
        make.centerX.equalTo(self.view);
    }];
    [bottomBar mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.right.equalTo(self.view);
        make.bottom.equalTo(self.view.mas_safeAreaLayoutGuideBottom).offset(-12.0);
        make.height.mas_equalTo(56.0);
    }];
    [cancelBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.left.equalTo(bottomBar).offset(20.0);
        make.centerY.equalTo(bottomBar);
        make.height.mas_equalTo(40.0);
    }];
    [rotateBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.center.equalTo(bottomBar);
        make.size.mas_equalTo(CGSizeMake(44.0, 44.0));
    }];
    [doneBtn mas_makeConstraints:^(MASConstraintMaker *make) {
        make.right.equalTo(bottomBar).offset(-20.0);
        make.centerY.equalTo(bottomBar);
        make.size.mas_equalTo(CGSizeMake(96.0, 40.0));
    }];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGSize boundsSize = self.view.bounds.size;
    if (boundsSize.width <= 0 || boundsSize.height <= 0) return;
    if (CGSizeEqualToSize(boundsSize, self.lastLayoutSize)) return;
    self.lastLayoutSize = boundsSize;

    CGFloat diameter = floor(MIN(boundsSize.width - 48.0, boundsSize.height - 260.0));
    diameter = MAX(220.0, MIN(320.0, diameter));
    self.cropRect = CGRectMake((boundsSize.width - diameter) * 0.5,
                               (boundsSize.height - diameter) * 0.5,
                               diameter,
                               diameter);
    [self updateMaskPaths];
    [self resetScrollViewForWorkingImage];
}

- (void)updateMaskPaths {
    CGRect full = self.view.bounds;
    self.maskLayer.frame = full;
    self.ringLayer.frame = full;

    UIBezierPath *outer = [UIBezierPath bezierPathWithRect:full];
    UIBezierPath *circle = [UIBezierPath bezierPathWithOvalInRect:self.cropRect];
    [outer appendPath:circle];
    outer.usesEvenOddFillRule = YES;
    self.maskLayer.path = outer.CGPath;
    self.ringLayer.path = circle.CGPath;
}

- (void)resetScrollViewForWorkingImage {
    CGSize imgSize = self.workingImage.size;
    CGFloat cropSide = CGRectGetWidth(self.cropRect);
    if (imgSize.width <= 0 || imgSize.height <= 0 || cropSide <= 0) return;

    self.scrollView.zoomScale = 1.0;
    // 短边正好贴合圆形裁剪窗直径，确保缩放比例 1.0 时图片完全填满圆框无黑边
    CGFloat baseScale = MAX(cropSide / imgSize.width, cropSide / imgSize.height);
    CGSize baseSize = CGSizeMake(imgSize.width * baseScale, imgSize.height * baseScale);

    self.imageView.image = self.workingImage;
    self.imageView.frame = CGRectMake(0, 0, baseSize.width, baseSize.height);
    self.scrollView.contentSize = baseSize;
    self.scrollView.minimumZoomScale = 1.0;
    self.scrollView.maximumZoomScale = 5.0;

    // contentInset 设为裁剪圆四边到屏幕边缘的距离，使用户刚好可将图片任意角落拖到圆框边缘
    CGFloat topInset = CGRectGetMinY(self.cropRect);
    CGFloat leftInset = CGRectGetMinX(self.cropRect);
    CGFloat bottomInset = CGRectGetHeight(self.view.bounds) - CGRectGetMaxY(self.cropRect);
    CGFloat rightInset = CGRectGetWidth(self.view.bounds) - CGRectGetMaxX(self.cropRect);
    self.scrollView.contentInset = UIEdgeInsetsMake(topInset, leftInset, bottomInset, rightInset);

    CGFloat offsetX = (baseSize.width - cropSide) * 0.5 - leftInset;
    CGFloat offsetY = (baseSize.height - cropSide) * 0.5 - topInset;
    self.scrollView.contentOffset = CGPointMake(offsetX, offsetY);
}

- (UIView *)viewForZoomingInScrollView:(UIScrollView *)scrollView {
    return self.imageView;
}

#pragma mark - Actions

- (void)handleCancel {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)handleRotate {
    self.workingImage = SCRotateImageClockwise90(self.workingImage);
    [self resetScrollViewForWorkingImage];
}

- (void)handleConfirm {
    UIImage *cropped = [self renderCroppedAvatar];
    void (^callback)(UIImage *) = self.onComplete;
    [self dismissViewControllerAnimated:YES completion:^{
        if (callback && cropped) {
            callback(cropped);
        }
    }];
}

- (UIImage *)renderCroppedAvatar {
    UIImage *src = self.workingImage;
    if (!src || src.size.width <= 0 || src.size.height <= 0) return src;

    // 将屏幕上圆形裁剪框的外接正方形映射至 imageView 内部坐标，再等比映射到原图像素坐标
    CGRect rectInImageView = [self.view convertRect:self.cropRect toView:self.imageView];
    CGSize ivBounds = self.imageView.bounds.size;
    if (ivBounds.width <= 0 || ivBounds.height <= 0) return src;

    CGFloat scaleX = src.size.width / ivBounds.width;
    CGFloat scaleY = src.size.height / ivBounds.height;
    CGRect pixelRect = CGRectMake(rectInImageView.origin.x * scaleX,
                                  rectInImageView.origin.y * scaleY,
                                  rectInImageView.size.width * scaleX,
                                  rectInImageView.size.height * scaleY);

    CGFloat outputSide = 400.0;
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.scale = 1.0;
    fmt.opaque = YES;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(outputSide, outputSide) format:fmt];
    return [renderer imageWithActions:^(__unused UIGraphicsImageRendererContext *ctx) {
        [[SCTheme pureBlackColor] setFill];
        UIRectFill(CGRectMake(0, 0, outputSide, outputSide));

        // 依据 pixelRect 与原图的比例将整张原图平移缩放绘入 400x400 画布（自然兼容微弱边界回弹）
        CGFloat drawScaleX = outputSide / pixelRect.size.width;
        CGFloat drawScaleY = outputSide / pixelRect.size.height;
        CGRect drawRect = CGRectMake(-pixelRect.origin.x * drawScaleX,
                                     -pixelRect.origin.y * drawScaleY,
                                     src.size.width * drawScaleX,
                                     src.size.height * drawScaleY);
        [src drawInRect:drawRect];
    }];
}

@end
