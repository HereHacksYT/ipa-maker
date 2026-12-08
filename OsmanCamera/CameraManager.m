// CameraManager.m
// Kamera oturumu, CoreImage filtreleri ve fotoğraf çekimi.

#pragma clang diagnostic ignored "-Wdeprecated-declarations"

#import "CameraManager.h"
#import <CoreMedia/CoreMedia.h>
#import <CoreVideo/CoreVideo.h>

static NSString * const kOCErrorDomain = @"com.osmanburda.osmancamera";

// Canlı önizlemede kare bu uzun kenara küçültülüp filtrelenir (akıcılık için)
static const CGFloat kOCLivePreviewMaxDimension = 1280.0;

#pragma mark - Yardımcı fonksiyonlar

// Filtreyi uygular; filtre bulunamazsa girişi aynen döndürür
static CIImage *OCFilter(CIImage *input, NSString *name, NSDictionary *params) {
    CIImage *output = [input imageByApplyingFilter:name withInputParameters:params];
    return output ?: input;
}

// UIImageOrientation -> EXIF yön numarası (CIImage imageByApplyingOrientation: için)
static int OCExifOrientation(UIImageOrientation orientation) {
    switch (orientation) {
        case UIImageOrientationUp:            return 1;
        case UIImageOrientationUpMirrored:    return 2;
        case UIImageOrientationDown:          return 3;
        case UIImageOrientationDownMirrored:  return 4;
        case UIImageOrientationLeftMirrored:  return 5;
        case UIImageOrientationRight:         return 6;
        case UIImageOrientationRightMirrored: return 7;
        case UIImageOrientationLeft:          return 8;
    }
    return 1;
}

// Görüntüyü (0,0) başlangıcına taşır
static CIImage *OCNormalizedImage(CIImage *image) {
    CGRect e = image.extent;
    if (e.origin.x == 0 && e.origin.y == 0) return image;
    return [image imageByApplyingTransform:CGAffineTransformMakeTranslation(-e.origin.x, -e.origin.y)];
}

// Uzun kenarı maxDimension'a indirir (zaten küçükse dokunmaz)
static CIImage *OCScaledImage(CIImage *image, CGFloat maxDimension) {
    CGRect e = image.extent;
    CGFloat longSide = MAX(e.size.width, e.size.height);
    if (longSide <= maxDimension || longSide <= 0) return image;
    CGFloat s = maxDimension / longSide;
    return [image imageByApplyingTransform:CGAffineTransformMakeScale(s, s)];
}

// createCGImage için tam sayılı dikdörtgen
static CGRect OCSafeRect(CGRect r) {
    return CGRectMake(floor(r.origin.x), floor(r.origin.y), floor(r.size.width), floor(r.size.height));
}

// Termal modu için 256x1 renk gradyanı: koyu mavi -> mor -> kırmızı -> turuncu -> sarı
static CIImage *OCThermalGradientImage(void) {
    static CIImage *gradient = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        const NSUInteger width = 256;
        NSMutableData *data = [NSMutableData dataWithLength:width * 4];
        uint8_t *pixels = (uint8_t *)data.mutableBytes;
        // konum, R, G, B
        static const CGFloat stops[5][4] = {
            {0.00, 0.00, 0.00, 0.35},
            {0.25, 0.25, 0.00, 0.70},
            {0.50, 0.90, 0.05, 0.15},
            {0.75, 1.00, 0.55, 0.00},
            {1.00, 1.00, 1.00, 0.30}
        };
        for (NSUInteger i = 0; i < width; i++) {
            CGFloat t = (CGFloat)i / (CGFloat)(width - 1);
            NSUInteger s = 0;
            while (s < 3 && t > stops[s + 1][0]) s++;
            CGFloat f = (t - stops[s][0]) / (stops[s + 1][0] - stops[s][0]);
            for (NSUInteger c = 0; c < 3; c++) {
                CGFloat v = stops[s][c + 1] + (stops[s + 1][c + 1] - stops[s][c + 1]) * f;
                pixels[i * 4 + c] = (uint8_t)lround(255.0 * v);
            }
            pixels[i * 4 + 3] = 255;
        }
        gradient = [CIImage imageWithBitmapData:data
                                    bytesPerRow:width * 4
                                           size:CGSizeMake(width, 1)
                                         format:kCIFormatRGBA8
                                     colorSpace:nil];
    });
    return gradient;
}

#pragma mark - Gizli arayüz

@interface CameraManager ()
@property (nonatomic, strong) AVCaptureSession *session;
@property (nonatomic, strong) AVCaptureDevice *videoDevice;
@property (nonatomic, strong) AVCaptureVideoDataOutput *videoOutput;
@property (nonatomic, strong) AVCapturePhotoOutput *photoOutput;
@property (nonatomic, strong) dispatch_queue_t sessionQueue;     // oturum kurulumu / start / stop
@property (nonatomic, strong) dispatch_queue_t videoQueue;       // canlı kare callback'i
@property (nonatomic, strong) dispatch_queue_t processingQueue;  // fotoğraf filtreleme
@property (nonatomic, strong) CIContext *ciContext;
@property (nonatomic, assign) BOOL configured;
@property (atomic, assign) BOOL displayPending;                  // ana kuyruk yetişmediyse kare atla
@property (nonatomic, strong) NSMutableDictionary<NSNumber *, NSDictionary *> *pendingCaptures;
@end

@implementation CameraManager

#pragma mark - Singleton

+ (instancetype)sharedManager {
    static CameraManager *shared = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ shared = [[CameraManager alloc] init]; });
    return shared;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _session = [[AVCaptureSession alloc] init];
        _sessionQueue = dispatch_queue_create("com.osmanburda.osmancamera.session", DISPATCH_QUEUE_SERIAL);
        _videoQueue = dispatch_queue_create("com.osmanburda.osmancamera.video", DISPATCH_QUEUE_SERIAL);
        _processingQueue = dispatch_queue_create("com.osmanburda.osmancamera.processing", DISPATCH_QUEUE_SERIAL);
        _pendingCaptures = [NSMutableDictionary dictionary];
        _currentMode = OCCameraModeNormal;
        // Renk yönetimi kapalı + ara sonuç önbelleği kapalı: canlı akışta daha hızlı ve az bellek
        _ciContext = [CIContext contextWithOptions:@{
            kCIContextWorkingColorSpace : [NSNull null],
            kCIContextCacheIntermediates : @NO
        }];
    }
    return self;
}

#pragma mark - Mod isimleri / simgeleri

+ (NSArray<NSString *> *)modeNames {
    return @[@"Normal", @"Gece Görüşü", @"Termal", @"Siyah Beyaz", @"Sepya", @"Negatif", @"Neon",
             @"Ayna", @"Kızılötesi", @"Çizim", @"Çizgi Film", @"Piksel", @"Bulanık", @"Vintage"];
}

+ (NSArray<NSString *> *)modeSymbolNames {
    return @[@"camera", @"moon.stars.fill", @"thermometer.sun.fill", @"circle.lefthalf.filled",
             @"photo.fill", @"circle.righthalf.filled", @"sparkles", @"arrow.left.and.right",
             @"dot.radiowaves.left.and.right", @"pencil", @"paintbrush.fill", @"square.grid.3x3.fill",
             @"drop.fill", @"film"];
}

#pragma mark - Hata yardımcıları

- (NSError *)errorWithMessage:(NSString *)message {
    return [NSError errorWithDomain:kOCErrorDomain code:-1 userInfo:@{NSLocalizedDescriptionKey : message}];
}

- (void)deliverImage:(UIImage *)image error:(NSError *)error completion:(void (^)(UIImage *, NSError *))completion {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (completion) completion(image, error);
    });
}

#pragma mark - Oturum kurulumu

- (void)prepareWithCompletion:(void (^)(BOOL, NSString * _Nullable))completion {
    OC_WEAK_SELF;

    // Oturumu kendi kuyruğunda kurar, sonucu ana kuyruğa bildirir
    void (^configure)(void) = ^{
        OC_STRONG_SELF;
        dispatch_async(strongSelf.sessionQueue, ^{
            NSString *problem = [strongSelf configureSessionIfNeeded];
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(problem == nil, problem);
            });
        });
    };
    void (^deny)(NSString *) = ^(NSString *message) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(NO, message);
        });
    };

    switch ([AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeVideo]) {
        case AVAuthorizationStatusAuthorized: {
            configure();
            break;
        }
        case AVAuthorizationStatusNotDetermined: {
            [AVCaptureDevice requestAccessForMediaType:AVMediaTypeVideo completionHandler:^(BOOL granted) {
                if (granted) configure();
                else deny(@"Kamera izni verilmedi.");
            }];
            break;
        }
        default: {
            deny(@"Kamera izni kapalı. Ayarlar > OsmanCamera > Kamera bölümünden izin ver.");
            break;
        }
    }
}

// sessionQueue üzerinde çağrılır. Sorun varsa Türkçe mesaj, yoksa nil döner.
- (NSString *)configureSessionIfNeeded {
    if (self.configured) return nil;

    // Arka kamera
    AVCaptureDevice *device = [AVCaptureDevice defaultDeviceWithDeviceType:AVCaptureDeviceTypeBuiltInWideAngleCamera
                                                                 mediaType:AVMediaTypeVideo
                                                                  position:AVCaptureDevicePositionBack];
    if (!device) return @"Arka kamera bulunamadı.";

    NSError *error = nil;
    AVCaptureDeviceInput *input = [AVCaptureDeviceInput deviceInputWithDevice:device error:&error];
    if (!input) return error.localizedDescription ?: @"Kamera girişi oluşturulamadı.";

    // Canlı kareler (filtre için) ve fotoğraf çıkışı
    AVCaptureVideoDataOutput *videoOutput = [[AVCaptureVideoDataOutput alloc] init];
    videoOutput.alwaysDiscardsLateVideoFrames = YES;   // işlem yetişmezse eski kareleri at
    [videoOutput setSampleBufferDelegate:self queue:self.videoQueue];
    AVCapturePhotoOutput *photoOutput = [[AVCapturePhotoOutput alloc] init];

    [self.session beginConfiguration];
    if ([self.session canSetSessionPreset:AVCaptureSessionPresetPhoto]) {
        self.session.sessionPreset = AVCaptureSessionPresetPhoto;
    } else if ([self.session canSetSessionPreset:AVCaptureSessionPresetHigh]) {
        self.session.sessionPreset = AVCaptureSessionPresetHigh;
    }

    if (![self.session canAddInput:input]) {
        [self.session commitConfiguration];
        return @"Kamera girişi eklenemedi.";
    }
    [self.session addInput:input];

    if (![self.session canAddOutput:videoOutput]) {
        [self.session commitConfiguration];
        return @"Video çıkışı eklenemedi.";
    }
    [self.session addOutput:videoOutput];

    if (![self.session canAddOutput:photoOutput]) {
        [self.session commitConfiguration];
        return @"Fotoğraf çıkışı eklenemedi.";
    }
    [self.session addOutput:photoOutput];

    // Fotoğraf dikey (portrait) çekilsin
    AVCaptureConnection *photoConnection = [photoOutput connectionWithMediaType:AVMediaTypeVideo];
    if (photoConnection.isVideoOrientationSupported) {
        photoConnection.videoOrientation = AVCaptureVideoOrientationPortrait;
    }
    [self.session commitConfiguration];

    self.videoDevice = device;
    self.videoOutput = videoOutput;
    self.photoOutput = photoOutput;
    self.configured = YES;
    return nil;
}

- (void)startRunning {
    OC_WEAK_SELF;
    dispatch_async(self.sessionQueue, ^{
        OC_STRONG_SELF;
        if (strongSelf.configured && !strongSelf.session.isRunning) {
            [strongSelf.session startRunning];
        }
    });
}

- (void)stopRunning {
    OC_WEAK_SELF;
    dispatch_async(self.sessionQueue, ^{
        OC_STRONG_SELF;
        if (strongSelf.session.isRunning) {
            [strongSelf.session stopRunning];
        }
    });
}

#pragma mark - Yakınlaştırma / odak

- (CGFloat)zoomFactor {
    return self.videoDevice ? self.videoDevice.videoZoomFactor : 1.0;
}

- (void)applyZoomFactor:(CGFloat)factor {
    OC_WEAK_SELF;
    dispatch_async(self.sessionQueue, ^{
        OC_STRONG_SELF;
        AVCaptureDevice *device = strongSelf.videoDevice;
        if (!device) return;
        CGFloat maxZoom = MIN(device.activeFormat.videoMaxZoomFactor, 6.0);
        CGFloat zoom = MAX(1.0, MIN(factor, maxZoom));
        NSError *error = nil;
        if ([device lockForConfiguration:&error]) {
            device.videoZoomFactor = zoom;
            [device unlockForConfiguration];
        }
    });
}

- (void)focusAtDevicePoint:(CGPoint)devicePoint {
    OC_WEAK_SELF;
    dispatch_async(self.sessionQueue, ^{
        OC_STRONG_SELF;
        AVCaptureDevice *device = strongSelf.videoDevice;
        if (!device) return;
        NSError *error = nil;
        if (![device lockForConfiguration:&error]) return;
        if (device.isFocusPointOfInterestSupported &&
            [device isFocusModeSupported:AVCaptureFocusModeContinuousAutoFocus]) {
            device.focusPointOfInterest = devicePoint;
            device.focusMode = AVCaptureFocusModeContinuousAutoFocus;
        }
        if (device.isExposurePointOfInterestSupported &&
            [device isExposureModeSupported:AVCaptureExposureModeContinuousAutoExposure]) {
            device.exposurePointOfInterest = devicePoint;
            device.exposureMode = AVCaptureExposureModeContinuousAutoExposure;
        }
        [device unlockForConfiguration];
    });
}

#pragma mark - Canlı kare (AVCaptureVideoDataOutputSampleBufferDelegate)

- (void)captureOutput:(AVCaptureOutput *)output
didOutputSampleBuffer:(CMSampleBufferRef)sampleBuffer
       fromConnection:(AVCaptureConnection *)connection {

    // Normal modda filtre yok: AVCaptureVideoPreviewLayer ham görüntüyü zaten gösteriyor
    OCCameraMode mode = self.currentMode;
    if (mode == OCCameraModeNormal || self.displayPending) return;

    // ÖNEMLİ: sampleBuffer bu delegate'e +0 (sahipliği sistemde) gelir; CFRelease ETME.
    // Kareyi bu metottan sonra da saklayacak olsaydık CFRetain/CFRelease çifti şarttı.
    CVPixelBufferRef pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer);
    if (!pixelBuffer) return;

    @autoreleasepool {
        CIImage *frame = [CIImage imageWithCVPixelBuffer:pixelBuffer];
        // Sensör yataydır; dikey göstermek için 90° döndür (EXIF 6), sonra küçült
        frame = OCNormalizedImage([frame imageByApplyingOrientation:6]);
        frame = OCScaledImage(frame, kOCLivePreviewMaxDimension);

        CIImage *filtered = [self applyMode:mode toImage:frame];
        CGImageRef cgImage = [self.ciContext createCGImage:filtered fromRect:OCSafeRect(frame.extent)];
        if (!cgImage) return;
        UIImage *image = [UIImage imageWithCGImage:cgImage];
        CGImageRelease(cgImage);   // UIImage kendi referansını tutuyor; bizimkini bırak

        self.displayPending = YES;
        OC_WEAK_SELF;
        dispatch_async(dispatch_get_main_queue(), ^{
            OC_STRONG_SELF;
            strongSelf.displayPending = NO;
            id<CameraManagerDelegate> delegate = strongSelf.delegate;
            if ([delegate respondsToSelector:@selector(cameraManager:didOutputFilteredFrame:)]) {
                [delegate cameraManager:strongSelf didOutputFilteredFrame:image];
            }
        });
    }
}

#pragma mark - Fotoğraf çekimi (AVCapturePhotoCaptureDelegate)

- (void)capturePhotoWithCompletion:(void (^)(UIImage * _Nullable, NSError * _Nullable))completion {
    void (^done)(UIImage *, NSError *) = completion ?: ^(UIImage *i, NSError *e) {};
    OCCameraMode modeAtShutter = self.currentMode;   // çekim anındaki filtre
    OC_WEAK_SELF;
    dispatch_async(self.sessionQueue, ^{
        OC_STRONG_SELF;
        if (!strongSelf.configured || !strongSelf.session.isRunning) {
            [strongSelf deliverImage:nil error:[strongSelf errorWithMessage:@"Kamera hazır değil."] completion:done];
            return;
        }
        AVCapturePhotoSettings *settings;
        if ([strongSelf.photoOutput.availablePhotoCodecTypes containsObject:AVVideoCodecTypeJPEG]) {
            settings = [AVCapturePhotoSettings photoSettingsWithFormat:@{AVVideoCodecKey : AVVideoCodecTypeJPEG}];
        } else {
            settings = [AVCapturePhotoSettings photoSettings];
        }
        @synchronized (strongSelf.pendingCaptures) {
            strongSelf.pendingCaptures[@(settings.uniqueID)] = @{ @"completion" : [done copy],
                                                                  @"mode" : @(modeAtShutter) };
        }
        [strongSelf.photoOutput capturePhotoWithSettings:settings delegate:strongSelf];
    });
}

- (void)captureOutput:(AVCapturePhotoOutput *)output
didFinishProcessingPhoto:(AVCapturePhoto *)photo
                error:(NSError *)error {
    NSNumber *key = @(photo.resolvedSettings.uniqueID);
    NSDictionary *info = nil;
    @synchronized (self.pendingCaptures) {
        info = self.pendingCaptures[key];
        [self.pendingCaptures removeObjectForKey:key];
    }
    if (!info) return;

    void (^completion)(UIImage *, NSError *) = info[@"completion"];
    OCCameraMode mode = (OCCameraMode)[info[@"mode"] integerValue];
    NSData *data = error ? nil : [photo fileDataRepresentation];
    if (!data) {
        [self deliverImage:nil error:(error ?: [self errorWithMessage:@"Fotoğraf verisi alınamadı."]) completion:completion];
        return;
    }

    // Ağır filtreleme kamera kuyruğunu bloklamasın
    OC_WEAK_SELF;
    dispatch_async(self.processingQueue, ^{
        OC_STRONG_SELF;
        @autoreleasepool {
            UIImage *image = [strongSelf renderedImageFromPhotoData:data mode:mode];
            NSError *renderError = image ? nil : [strongSelf errorWithMessage:@"Fotoğraf işlenemedi."];
            [strongSelf deliverImage:image error:renderError completion:completion];
        }
    });
}

// JPEG verisini yönünü düzelterek CIImage'a çevirir, filtreyi uygular, UIImage döndürür
- (UIImage *)renderedImageFromPhotoData:(NSData *)data mode:(OCCameraMode)mode {
    UIImage *source = [UIImage imageWithData:data];
    if (!source) return nil;
    if (mode == OCCameraModeNormal || !source.CGImage) return source;

    CIImage *ciImage = [CIImage imageWithCGImage:source.CGImage];
    ciImage = OCNormalizedImage([ciImage imageByApplyingOrientation:OCExifOrientation(source.imageOrientation)]);

    CIImage *filtered = [self applyMode:mode toImage:ciImage];
    CGImageRef cgImage = [self.ciContext createCGImage:filtered fromRect:OCSafeRect(ciImage.extent)];
    if (!cgImage) return source;
    UIImage *result = [UIImage imageWithCGImage:cgImage scale:1.0 orientation:UIImageOrientationUp];
    CGImageRelease(cgImage);
    return result;
}

#pragma mark - 14 CoreImage filtresi

- (CIImage *)applyMode:(OCCameraMode)mode toImage:(CIImage *)image {
    if (mode == OCCameraModeNormal) return image;

    CGRect extent = image.extent;
    CGFloat longSide = MAX(extent.size.width, extent.size.height);
    CIImage *result = image;

    switch (mode) {
        case OCCameraModeNightVision: {
            // Parlaklığı yeşil kanala topla, kontrastı artır, kenarları karart
            result = OCFilter(result, @"CIColorMatrix", @{
                @"inputRVector"    : [CIVector vectorWithX:0.036 Y:0.072 Z:0.012 W:0],
                @"inputGVector"    : [CIVector vectorWithX:0.345 Y:0.690 Z:0.115 W:0],
                @"inputBVector"    : [CIVector vectorWithX:0.036 Y:0.072 Z:0.012 W:0],
                @"inputAVector"    : [CIVector vectorWithX:0 Y:0 Z:0 W:1],
                @"inputBiasVector" : [CIVector vectorWithX:0 Y:0.03 Z:0 W:0]
            });
            result = OCFilter(result, @"CIColorControls", @{ @"inputContrast" : @1.45,
                                                              @"inputBrightness" : @0.06,
                                                              @"inputSaturation" : @1.0 });
            result = OCFilter(result, @"CIVignette", @{ @"inputIntensity" : @0.9, @"inputRadius" : @1.3 });
            break;
        }
        case OCCameraModeThermal: {
            // Gri tona çevir, sonra CIColorMap ile mavi/kırmızı/sarı ısı haritasına eşle
            CIImage *mono = OCFilter(result, @"CIColorControls", @{ @"inputSaturation" : @0.0,
                                                                     @"inputContrast" : @1.3 });
            result = OCFilter(mono, @"CIColorMap", @{ @"inputGradientImage" : OCThermalGradientImage() });
            break;
        }
        case OCCameraModeBlackWhite: {
            // Gri (0.5) renkli monokrom = parlaklığı koruyan nötr siyah-beyaz
            result = OCFilter(result, @"CIColorMonochrome", @{ @"inputColor" : [CIColor colorWithRed:0.5 green:0.5 blue:0.5],
                                                                @"inputIntensity" : @1.0 });
            result = OCFilter(result, @"CIColorControls", @{ @"inputContrast" : @1.15 });
            break;
        }
        case OCCameraModeSepia: {
            result = OCFilter(result, @"CISepiaTone", @{ @"inputIntensity" : @1.0 });
            result = OCFilter(result, @"CIVignette", @{ @"inputIntensity" : @0.6, @"inputRadius" : @1.4 });
            break;
        }
        case OCCameraModeNegative: {
            result = OCFilter(result, @"CIColorInvert", nil);
            break;
        }
        case OCCameraModeNeon: {
            // Renk kaydırma + yüksek doygunluk
            result = OCFilter(result, @"CIHueAdjust", @{ @"inputAngle" : @2.0 });
            result = OCFilter(result, @"CIColorControls", @{ @"inputSaturation" : @2.6,
                                                              @"inputContrast" : @1.3,
                                                              @"inputBrightness" : @0.02 });
            break;
        }
        case OCCameraModeMirror: {
            // Yatay çevir (CGAffineTransform)
            CGAffineTransform flip = CGAffineTransformMake(-1, 0, 0, 1, 2 * extent.origin.x + extent.size.width, 0);
            result = [result imageByApplyingTransform:flip];
            break;
        }
        case OCCameraModeInfrared: {
            // Kırmızı ağırlıklı kanal karışımı: yeşil kanal kırmızıyı besler, yapraklar pembe/kırmızı olur
            result = OCFilter(result, @"CIColorMatrix", @{
                @"inputRVector"    : [CIVector vectorWithX:0.25 Y:0.85 Z:0.15 W:0],
                @"inputGVector"    : [CIVector vectorWithX:0.40 Y:0.15 Z:0.25 W:0],
                @"inputBVector"    : [CIVector vectorWithX:0.25 Y:0.20 Z:0.35 W:0],
                @"inputAVector"    : [CIVector vectorWithX:0 Y:0 Z:0 W:1],
                @"inputBiasVector" : [CIVector vectorWithX:0.04 Y:0 Z:0 W:0]
            });
            result = OCFilter(result, @"CIColorControls", @{ @"inputSaturation" : @1.25, @"inputContrast" : @1.15 });
            break;
        }
        case OCCameraModeSketch: {
            // CILineOverlay siyah çizgileri şeffaf zemin üzerinde üretir; kâğıt rengi üstüne bindir
            CIImage *lines = [image imageByApplyingFilter:@"CILineOverlay" withInputParameters:@{
                @"inputNRNoiseLevel"  : @0.07,
                @"inputNRSharpness"   : @0.71,
                @"inputEdgeIntensity" : @1.0,
                @"inputThreshold"     : @0.1,
                @"inputContrast"      : @50.0
            }];
            CIImage *paper = [[CIImage imageWithColor:[CIColor colorWithRed:0.97 green:0.96 blue:0.92]]
                              imageByCroppingToRect:extent];
            result = lines ? [lines imageByCompositingOverImage:paper] : image;
            break;
        }
        case OCCameraModeComic: {
            result = OCFilter(result, @"CIPhotoEffectProcess", nil);
            result = OCFilter(result, @"CIColorControls", @{ @"inputSaturation" : @1.5, @"inputContrast" : @1.2 });
            result = OCFilter(result, @"CIColorPosterize", @{ @"inputLevels" : @5.0 });
            break;
        }
        case OCCameraModePixel: {
            // Blok boyutu görüntü boyutuna orantılı (canlı kare ile fotoğraf aynı görünsün)
            CGFloat block = MAX(4.0, longSide / 90.0);
            result = OCFilter(result, @"CIPixellate", @{ @"inputCenter" : [CIVector vectorWithX:0 Y:0],
                                                          @"inputScale" : @(block) });
            result = OCFilter(result, @"CIColorControls", @{ @"inputSaturation" : @1.35, @"inputContrast" : @1.1 });
            result = OCFilter(result, @"CIColorPosterize", @{ @"inputLevels" : @8.0 });
            break;
        }
        case OCCameraModeBlur: {
            // Arka planı bulanıklaştır, ortadaki konu keskin kalsın
            CGFloat radius = MAX(6.0, longSide * 0.014);
            CIImage *blurred = [[image imageByClampingToExtent] imageByApplyingFilter:@"CIGaussianBlur"
                                                                  withInputParameters:@{ @"inputRadius" : @(radius) }];
            blurred = [blurred imageByCroppingToRect:extent];
            CIFilter *gradient = [CIFilter filterWithName:@"CIRadialGradient" withInputParameters:@{
                @"inputCenter"  : [CIVector vectorWithX:CGRectGetMidX(extent) Y:CGRectGetMidY(extent)],
                @"inputRadius0" : @(longSide * 0.16),
                @"inputRadius1" : @(longSide * 0.36),
                @"inputColor0"  : [CIColor colorWithRed:1 green:1 blue:1 alpha:1],
                @"inputColor1"  : [CIColor colorWithRed:0 green:0 blue:0 alpha:0]
            }];
            CIImage *mask = gradient.outputImage;
            if (mask) {
                result = OCFilter(image, @"CIBlendWithMask", @{ @"inputBackgroundImage" : blurred,
                                                                 @"inputMaskImage" : mask });
            } else {
                result = blurred;
            }
            break;
        }
        case OCCameraModeVintage: {
            result = OCFilter(result, @"CIPhotoEffectTransfer", nil);
            result = OCFilter(result, @"CIVignette", @{ @"inputIntensity" : @0.7, @"inputRadius" : @1.3 });
            break;
        }
        default:
            break;
    }
    // Bazı filtreler kenarları taşırır: orijinal çerçeveye kırp
    return [result imageByCroppingToRect:extent];
}

@end
