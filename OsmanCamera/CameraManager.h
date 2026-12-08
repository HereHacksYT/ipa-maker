// CameraManager.h
// Kamera oturumu + canlı CoreImage filtreleri + fotoğraf çekimi (Singleton).

#import <Foundation/Foundation.h>
#import <AVFoundation/AVFoundation.h>
#import <CoreImage/CoreImage.h>
#import <UIKit/UIKit.h>
#import "OsmanCameraShared.h"

NS_ASSUME_NONNULL_BEGIN

@class CameraManager;

@protocol CameraManagerDelegate <NSObject>
@optional
/// Filtrelenmiş canlı kare hazır (ana kuyrukta çağrılır, Normal modda çağrılmaz).
- (void)cameraManager:(CameraManager *)manager didOutputFilteredFrame:(UIImage *)image;
@end

@interface CameraManager : NSObject <AVCaptureVideoDataOutputSampleBufferDelegate, AVCapturePhotoCaptureDelegate>

@property (nonatomic, readonly) AVCaptureSession *session;
@property (nonatomic, weak, nullable) id<CameraManagerDelegate> delegate;
@property (atomic, assign) OCCameraMode currentMode;
@property (nonatomic, readonly) CGFloat zoomFactor;

+ (instancetype)sharedManager;

/// 14 modun Türkçe adları ve SF Symbol simgeleri (OCCameraMode sırasıyla).
+ (NSArray<NSString *> *)modeNames;
+ (NSArray<NSString *> *)modeSymbolNames;

/// Kamera iznini ister ve oturumu kurar. Sonuç ana kuyrukta bildirilir.
- (void)prepareWithCompletion:(void (^)(BOOL success, NSString * _Nullable message))completion;
- (void)startRunning;
- (void)stopRunning;

/// Fotoğraf çeker, çekim anındaki filtreyi uygular. Sonuç ana kuyrukta döner.
- (void)capturePhotoWithCompletion:(void (^)(UIImage * _Nullable image, NSError * _Nullable error))completion;

- (void)applyZoomFactor:(CGFloat)factor;
- (void)focusAtDevicePoint:(CGPoint)devicePoint;

/// Seçilen modun CoreImage filtresini uygular (canlı kare ve fotoğraf için ortak).
- (CIImage *)applyMode:(OCCameraMode)mode toImage:(CIImage *)image;

@end

NS_ASSUME_NONNULL_END
