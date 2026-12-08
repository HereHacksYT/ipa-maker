// CameraViewController.m
// Tam ekran kamera: önizleme, filtre çubuğu, "Çek" butonu, ızgara, kaydedildi animasyonu.

#pragma clang diagnostic ignored "-Wdeprecated-declarations"

#import "CameraViewController.h"
#import "CameraManager.h"
#import "OsmanCameraShared.h"

#pragma mark - Önizleme görünümü (layerClass = AVCaptureVideoPreviewLayer)

@interface OCPreviewView : UIView
@property (nonatomic, readonly) AVCaptureVideoPreviewLayer *previewLayer;
@end

@implementation OCPreviewView
+ (Class)layerClass { return [AVCaptureVideoPreviewLayer class]; }
- (AVCaptureVideoPreviewLayer *)previewLayer { return (AVCaptureVideoPreviewLayer *)self.layer; }
@end

#pragma mark - 3x3 ızgara görünümü

@interface OCGridView : UIView
@end

@implementation OCGridView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.userInteractionEnabled = NO;
        self.contentMode = UIViewContentModeRedraw;
    }
    return self;
}

- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGFloat w = CGRectGetWidth(self.bounds), h = CGRectGetHeight(self.bounds);
    CGContextSetStrokeColorWithColor(ctx, [UIColor colorWithWhite:1.0 alpha:0.55].CGColor);
    CGContextSetLineWidth(ctx, 0.8);
    for (int i = 1; i <= 2; i++) {
        CGContextMoveToPoint(ctx, w * i / 3.0, 0);
        CGContextAddLineToPoint(ctx, w * i / 3.0, h);
        CGContextMoveToPoint(ctx, 0, h * i / 3.0);
        CGContextAddLineToPoint(ctx, w, h * i / 3.0);
    }
    CGContextStrokePath(ctx);
}

@end

#pragma mark - CameraViewController

@interface CameraViewController () <CameraManagerDelegate>
@property (nonatomic, strong) OCPreviewView *previewView;
@property (nonatomic, strong) UIImageView *filteredImageView;
@property (nonatomic, strong) OCGridView *gridView;
@property (nonatomic, strong) UILabel *modeLabel;
@property (nonatomic, strong) UIView *bottomBar;
@property (nonatomic, strong) UIScrollView *modeScrollView;
@property (nonatomic, strong) NSMutableArray<UIButton *> *modeButtons;
@property (nonatomic, strong) UIButton *shutterButton;
@property (nonatomic, strong) UIView *shutterInner;
@property (nonatomic, strong) UIView *flashView;
@property (nonatomic, strong) UIView *toastView;
@property (nonatomic, strong) UIView *permissionView;
@property (nonatomic, assign) NSInteger selectedMode;
@property (nonatomic, assign) BOOL capturing;
@property (nonatomic, assign) CGFloat pinchStartZoom;
@end

@implementation CameraViewController

#pragma mark - Yaşam döngüsü

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];
    self.modeButtons = [NSMutableArray array];

    // 1) Ham kamera önizlemesi (Normal mod burayı doğrudan gösterir)
    self.previewView = [[OCPreviewView alloc] init];
    self.previewView.previewLayer.videoGravity = AVLayerVideoGravityResizeAspectFill;
    self.previewView.previewLayer.session = [CameraManager sharedManager].session;
    [self.view addSubview:self.previewView];

    // 2) Filtrelenmiş canlı görüntü (filtreli modlarda önizlemenin üstüne biner)
    self.filteredImageView = [[UIImageView alloc] init];
    self.filteredImageView.contentMode = UIViewContentModeScaleAspectFill;
    self.filteredImageView.clipsToBounds = YES;
    self.filteredImageView.hidden = YES;
    [self.view addSubview:self.filteredImageView];

    // 3) 3x3 ızgara
    self.gridView = [[OCGridView alloc] init];
    [self.view addSubview:self.gridView];

    // 4) Üstteki mod adı hapı
    self.modeLabel = [[UILabel alloc] init];
    self.modeLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    self.modeLabel.textColor = [UIColor whiteColor];
    self.modeLabel.textAlignment = NSTextAlignmentCenter;
    self.modeLabel.backgroundColor = [UIColor colorWithWhite:0 alpha:0.45];
    self.modeLabel.layer.cornerRadius = 15.0;
    self.modeLabel.clipsToBounds = YES;
    [self.view addSubview:self.modeLabel];

    // 5) Alt bölüm: mod seçici + deklanşör
    self.bottomBar = [[UIView alloc] init];
    self.bottomBar.backgroundColor = [UIColor colorWithWhite:0 alpha:0.35];
    [self.view addSubview:self.bottomBar];

    self.modeScrollView = [[UIScrollView alloc] init];
    self.modeScrollView.showsHorizontalScrollIndicator = NO;
    self.modeScrollView.alwaysBounceHorizontal = YES;
    [self.view addSubview:self.modeScrollView];
    [self buildModeChips];
    [self buildShutterButton];

    // 6) Çekim flaşı
    self.flashView = [[UIView alloc] init];
    self.flashView.backgroundColor = [UIColor whiteColor];
    self.flashView.alpha = 0.0;
    self.flashView.userInteractionEnabled = NO;
    [self.view addSubview:self.flashView];

    // 7) Dokunarak odak + parmak sıkıştırarak yakınlaştırma
    [self.previewView addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleFocusTap:)]];
    [self.previewView addGestureRecognizer:[[UIPinchGestureRecognizer alloc] initWithTarget:self action:@selector(handlePinch:)]];

    // Başlangıç modu (Ayarlar > Varsayılan Mod)
    [self selectMode:OCSavedDefaultMode() userInitiated:NO];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    CameraManager *manager = [CameraManager sharedManager];
    manager.delegate = self;
    self.gridView.hidden = !OCSavedShowGrid();   // Ayarlar'daki ızgara anahtarı
    [self updateModeSelectionAnimated:NO];       // tema rengi değişmiş olabilir

    OC_WEAK_SELF;
    [manager prepareWithCompletion:^(BOOL success, NSString *message) {
        OC_STRONG_SELF;
        if (success) {
            [strongSelf.permissionView removeFromSuperview];
            strongSelf.permissionView = nil;
            [strongSelf updatePreviewOrientation];
            [[CameraManager sharedManager] startRunning];
        } else {
            [strongSelf showPermissionMessage:(message ?: @"Kamera başlatılamadı.")];
        }
    }];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self centerSelectedChipAnimated:NO];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    [[CameraManager sharedManager] stopRunning];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect bounds = self.view.bounds;
    CGFloat width = CGRectGetWidth(bounds), height = CGRectGetHeight(bounds);

    self.previewView.frame = bounds;
    self.filteredImageView.frame = bounds;
    self.gridView.frame = bounds;
    self.flashView.frame = bounds;

    // Alt güvenli alan sekme çubuğunu da kapsar; kontroller onun üstünde durur
    CGFloat safeBottom = self.view.safeAreaInsets.bottom;
    const CGFloat shutterSize = 78.0, barHeight = 74.0;
    CGFloat shutterTop = height - safeBottom - 14.0 - shutterSize;
    self.shutterButton.frame = CGRectMake((width - shutterSize) / 2.0, shutterTop, shutterSize, shutterSize);
    self.modeScrollView.frame = CGRectMake(0, shutterTop - 10.0 - barHeight, width, barHeight);
    CGFloat barTop = CGRectGetMinY(self.modeScrollView.frame) - 8.0;
    self.bottomBar.frame = CGRectMake(0, barTop, width, height - barTop);

    [self.modeLabel sizeToFit];
    CGFloat labelWidth = CGRectGetWidth(self.modeLabel.frame);
    self.modeLabel.frame = CGRectMake((width - labelWidth) / 2.0, self.view.safeAreaInsets.top + 8.0, labelWidth, 30.0);

    [self updatePreviewOrientation];
}

- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleLightContent; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskPortrait; }

- (void)updatePreviewOrientation {
    AVCaptureConnection *connection = self.previewView.previewLayer.connection;
    if (connection.isVideoOrientationSupported) {
        connection.videoOrientation = AVCaptureVideoOrientationPortrait;
    }
}

#pragma mark - Mod çubuğu

- (void)buildModeChips {
    NSArray<NSString *> *names = [CameraManager modeNames];
    NSArray<NSString *> *symbols = [CameraManager modeSymbolNames];
    const CGFloat chipWidth = 88.0, chipHeight = 64.0, gap = 10.0, padding = 14.0;

    for (NSUInteger i = 0; i < names.count; i++) {
        UIButton *chip = [UIButton buttonWithType:UIButtonTypeCustom];
        chip.frame = CGRectMake(padding + i * (chipWidth + gap), 5.0, chipWidth, chipHeight);
        chip.tag = (NSInteger)i;
        chip.layer.cornerRadius = 14.0;
        chip.accessibilityLabel = names[i];
        [chip addTarget:self action:@selector(modeChipTapped:) forControlEvents:UIControlEventTouchUpInside];

        UIImageView *icon = [[UIImageView alloc] initWithFrame:CGRectMake((chipWidth - 26.0) / 2.0, 8.0, 26.0, 26.0)];
        icon.image = [UIImage systemImageNamed:symbols[i]];
        icon.tintColor = [UIColor whiteColor];
        icon.contentMode = UIViewContentModeScaleAspectFit;
        [chip addSubview:icon];

        UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(4.0, 38.0, chipWidth - 8.0, 20.0)];
        title.text = names[i];
        title.textColor = [UIColor whiteColor];
        title.font = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
        title.textAlignment = NSTextAlignmentCenter;
        title.adjustsFontSizeToFitWidth = YES;
        title.minimumScaleFactor = 0.7;
        [chip addSubview:title];

        [self.modeScrollView addSubview:chip];
        [self.modeButtons addObject:chip];
    }
    self.modeScrollView.contentSize = CGSizeMake(padding * 2.0 + names.count * chipWidth + (names.count - 1) * gap, 74.0);
}

- (void)modeChipTapped:(UIButton *)sender {
    [self selectMode:sender.tag userInitiated:YES];
}

- (void)selectMode:(NSInteger)index userInitiated:(BOOL)userInitiated {
    index = MAX((NSInteger)0, MIN(index, (NSInteger)(OCCameraModeCount - 1)));
    self.selectedMode = index;
    [CameraManager sharedManager].currentMode = (OCCameraMode)index;

    if (index == OCCameraModeNormal) {
        // Normal modda ham önizleme görünür; filtreli katmanı kaldır
        self.filteredImageView.hidden = YES;
        self.filteredImageView.image = nil;
    }
    self.modeLabel.text = [NSString stringWithFormat:@"  %@  ", [CameraManager modeNames][index]];
    [self.view setNeedsLayout];
    [self updateModeSelectionAnimated:userInitiated];

    if (userInitiated) {
        [self centerSelectedChipAnimated:YES];
        UIImpactFeedbackGenerator *haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
        [haptic impactOccurred];
    }
}

// Seçili modun etrafına renkli çerçeve çizer
- (void)updateModeSelectionAnimated:(BOOL)animated {
    UIColor *tint = self.view.tintColor;
    void (^apply)(void) = ^{
        for (UIButton *chip in self.modeButtons) {
            BOOL selected = (chip.tag == self.selectedMode);
            chip.layer.borderColor = tint.CGColor;
            chip.layer.borderWidth = selected ? 3.0 : 0.0;
            chip.backgroundColor = selected ? [tint colorWithAlphaComponent:0.30]
                                            : [UIColor colorWithWhite:0 alpha:0.45];
            chip.transform = selected ? CGAffineTransformMakeScale(1.04, 1.04) : CGAffineTransformIdentity;
        }
    };
    if (animated) {
        [UIView animateWithDuration:0.2 animations:apply];
    } else {
        apply();
    }
}

- (void)centerSelectedChipAnimated:(BOOL)animated {
    if (self.selectedMode < 0 || self.selectedMode >= (NSInteger)self.modeButtons.count) return;
    UIButton *chip = self.modeButtons[self.selectedMode];
    CGFloat viewWidth = CGRectGetWidth(self.modeScrollView.bounds);
    CGFloat x = CGRectGetMidX(chip.frame) - viewWidth / 2.0;
    CGFloat maxX = MAX(0.0, self.modeScrollView.contentSize.width - viewWidth);
    x = MAX(0.0, MIN(x, maxX));
    [self.modeScrollView setContentOffset:CGPointMake(x, 0) animated:animated];
}

#pragma mark - Deklanşör

- (void)buildShutterButton {
    const CGFloat size = 78.0;
    self.shutterButton = [UIButton buttonWithType:UIButtonTypeCustom];
    self.shutterButton.frame = CGRectMake(0, 0, size, size);
    self.shutterButton.layer.cornerRadius = size / 2.0;
    self.shutterButton.layer.borderWidth = 4.0;
    self.shutterButton.layer.borderColor = [UIColor whiteColor].CGColor;
    self.shutterButton.accessibilityLabel = @"Çek";

    // İç beyaz daire + "Çek" yazısı
    self.shutterInner = [[UIView alloc] initWithFrame:CGRectMake(7.0, 7.0, size - 14.0, size - 14.0)];
    self.shutterInner.backgroundColor = [UIColor whiteColor];
    self.shutterInner.layer.cornerRadius = (size - 14.0) / 2.0;
    self.shutterInner.userInteractionEnabled = NO;
    UILabel *label = [[UILabel alloc] initWithFrame:self.shutterInner.bounds];
    label.text = @"Çek";
    label.textAlignment = NSTextAlignmentCenter;
    label.font = [UIFont systemFontOfSize:18 weight:UIFontWeightBold];
    label.textColor = [UIColor colorWithWhite:0.1 alpha:1.0];
    [self.shutterInner addSubview:label];
    [self.shutterButton addSubview:self.shutterInner];

    [self.shutterButton addTarget:self action:@selector(shutterTouchDown) forControlEvents:UIControlEventTouchDown];
    [self.shutterButton addTarget:self action:@selector(shutterTouchUp)
                 forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    [self.shutterButton addTarget:self action:@selector(shutterTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.shutterButton];
}

- (void)shutterTouchDown {
    [UIView animateWithDuration:0.1 animations:^{
        self.shutterInner.transform = CGAffineTransformMakeScale(0.86, 0.86);
    }];
}

- (void)shutterTouchUp {
    [UIView animateWithDuration:0.25 delay:0 usingSpringWithDamping:0.6 initialSpringVelocity:0.5
                        options:UIViewAnimationOptionAllowUserInteraction
                     animations:^{ self.shutterInner.transform = CGAffineTransformIdentity; }
                     completion:nil];
}

- (void)shutterTapped {
    if (self.capturing) return;
    self.capturing = YES;
    self.shutterButton.enabled = NO;
    self.shutterButton.alpha = 0.55;

    UIImpactFeedbackGenerator *haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
    [haptic impactOccurred];

    // Flaş efekti
    self.flashView.alpha = 0.8;
    [UIView animateWithDuration:0.3 animations:^{ self.flashView.alpha = 0.0; }];

    OC_WEAK_SELF;
    [[CameraManager sharedManager] capturePhotoWithCompletion:^(UIImage *image, NSError *error) {
        OC_STRONG_SELF;
        if (!image) {
            [strongSelf finishCapture];
            [strongSelf showToast:@"Fotoğraf çekilemedi" success:NO];
            return;
        }
        // Filtreli fotoğrafı Fotoğraflar'a kaydet
        UIImageWriteToSavedPhotosAlbum(image, strongSelf, @selector(image:didFinishSavingWithError:contextInfo:), NULL);
    }];
}

- (void)finishCapture {
    self.capturing = NO;
    self.shutterButton.enabled = YES;
    self.shutterButton.alpha = 1.0;
}

// UIImageWriteToSavedPhotosAlbum geri çağrısı
- (void)image:(UIImage *)image didFinishSavingWithError:(NSError *)error contextInfo:(void *)contextInfo {
    [self finishCapture];
    if (error) {
        [self showToast:@"Kaydedilemedi (Fotoğraflar izni?)" success:NO];
    } else {
        [self showToast:@"Fotoğraf Kaydedildi" success:YES];
    }
}

#pragma mark - "Fotoğraf Kaydedildi" animasyonu

- (void)showToast:(NSString *)text success:(BOOL)success {
    [self.toastView removeFromSuperview];

    UIView *toast = [[UIView alloc] init];
    toast.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.9];
    toast.layer.cornerRadius = 22.0;

    UIImageView *icon = [[UIImageView alloc] initWithImage:
        [UIImage systemImageNamed:(success ? @"checkmark.circle.fill" : @"exclamationmark.triangle.fill")]];
    icon.tintColor = success ? [UIColor systemGreenColor] : [UIColor systemRedColor];
    icon.contentMode = UIViewContentModeScaleAspectFit;

    UILabel *label = [[UILabel alloc] init];
    label.text = text;
    label.textColor = [UIColor whiteColor];
    label.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    [label sizeToFit];

    CGFloat width = MIN(46.0 + CGRectGetWidth(label.frame) + 18.0, CGRectGetWidth(self.view.bounds) - 32.0);
    toast.frame = CGRectMake(0, 0, width, 44.0);
    icon.frame = CGRectMake(14.0, 10.0, 24.0, 24.0);
    label.frame = CGRectMake(46.0, 0, width - 46.0 - 12.0, 44.0);
    [toast addSubview:icon];
    [toast addSubview:label];

    toast.center = CGPointMake(CGRectGetMidX(self.view.bounds), CGRectGetMinY(self.bottomBar.frame) - 40.0);
    toast.alpha = 0.0;
    toast.transform = CGAffineTransformMakeScale(0.7, 0.7);
    icon.transform = CGAffineTransformMakeScale(0.2, 0.2);
    [self.view addSubview:toast];
    self.toastView = toast;

    // Belirme + simge sıçraması
    [UIView animateWithDuration:0.45 delay:0 usingSpringWithDamping:0.6 initialSpringVelocity:0.8 options:0
                     animations:^{ toast.alpha = 1.0; toast.transform = CGAffineTransformIdentity; }
                     completion:nil];
    [UIView animateWithDuration:0.5 delay:0.1 usingSpringWithDamping:0.45 initialSpringVelocity:1.0 options:0
                     animations:^{ icon.transform = CGAffineTransformIdentity; }
                     completion:nil];
    // Kısa süre sonra kaybol
    [UIView animateWithDuration:0.35 delay:1.7 options:UIViewAnimationOptionCurveEaseIn
                     animations:^{ toast.alpha = 0.0; toast.transform = CGAffineTransformMakeScale(0.9, 0.9); }
                     completion:^(BOOL finished) { [toast removeFromSuperview]; }];
}

#pragma mark - Jestler (odak / yakınlaştırma)

- (void)handleFocusTap:(UITapGestureRecognizer *)gesture {
    CGPoint point = [gesture locationInView:self.previewView];
    CGPoint devicePoint = [self.previewView.previewLayer captureDevicePointOfInterestForPoint:point];
    [[CameraManager sharedManager] focusAtDevicePoint:devicePoint];

    // Sarı odak karesi
    UIView *box = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 76.0, 76.0)];
    box.center = [gesture locationInView:self.view];
    box.layer.borderColor = [UIColor systemYellowColor].CGColor;
    box.layer.borderWidth = 1.5;
    box.userInteractionEnabled = NO;
    box.alpha = 0.0;
    box.transform = CGAffineTransformMakeScale(1.5, 1.5);
    [self.view addSubview:box];
    [UIView animateWithDuration:0.25 animations:^{
        box.alpha = 1.0;
        box.transform = CGAffineTransformIdentity;
    } completion:^(BOOL finished) {
        [UIView animateWithDuration:0.3 delay:0.6 options:0 animations:^{ box.alpha = 0.0; }
                         completion:^(BOOL done) { [box removeFromSuperview]; }];
    }];
}

- (void)handlePinch:(UIPinchGestureRecognizer *)gesture {
    CameraManager *manager = [CameraManager sharedManager];
    if (gesture.state == UIGestureRecognizerStateBegan) {
        self.pinchStartZoom = manager.zoomFactor;
    }
    [manager applyZoomFactor:self.pinchStartZoom * gesture.scale];
}

#pragma mark - İzin mesajı

- (void)showPermissionMessage:(NSString *)message {
    [self.permissionView removeFromSuperview];

    UILabel *label = [[UILabel alloc] init];
    label.text = message;
    label.textColor = [UIColor whiteColor];
    label.numberOfLines = 0;
    label.textAlignment = NSTextAlignmentCenter;
    label.font = [UIFont systemFontOfSize:16];

    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:@"Ayarları Aç" forState:UIControlStateNormal];
    button.titleLabel.font = [UIFont boldSystemFontOfSize:17];
    [button addTarget:self action:@selector(openSettingsTapped) forControlEvents:UIControlEventTouchUpInside];

    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[label, button]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 14.0;
    stack.alignment = UIStackViewAlignmentCenter;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [stack.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor constant:-40.0],
        [stack.widthAnchor constraintLessThanOrEqualToAnchor:self.view.widthAnchor constant:-60.0]
    ]];
    self.permissionView = stack;
}

- (void)openSettingsTapped {
    NSURL *url = [NSURL URLWithString:UIApplicationOpenSettingsURLString];
    if (url) [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
}

#pragma mark - CameraManagerDelegate

- (void)cameraManager:(CameraManager *)manager didOutputFilteredFrame:(UIImage *)image {
    if (self.selectedMode == OCCameraModeNormal) return;
    self.filteredImageView.image = image;
    if (self.filteredImageView.hidden) self.filteredImageView.hidden = NO;
}

@end
