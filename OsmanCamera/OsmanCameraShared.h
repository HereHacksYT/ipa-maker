// OsmanCameraShared.h
// Ortak sabitler, makrolar ve ayar yardımcıları (yalnızca başlık dosyası).

#import <UIKit/UIKit.h>

// Retain cycle olmasın diye zayıf/güçlü self makroları (bloklarda kullanılır)
#define OC_WEAK_SELF   __weak typeof(self) weakSelf = self
#define OC_STRONG_SELF __strong typeof(weakSelf) strongSelf = weakSelf; if (!strongSelf) { return; }

// 14 kamera modu. Sıra, CameraManager'daki isim/simge dizileriyle aynı olmalı.
typedef NS_ENUM(NSInteger, OCCameraMode) {
    OCCameraModeNormal = 0,
    OCCameraModeNightVision,
    OCCameraModeThermal,
    OCCameraModeBlackWhite,
    OCCameraModeSepia,
    OCCameraModeNegative,
    OCCameraModeNeon,
    OCCameraModeMirror,
    OCCameraModeInfrared,
    OCCameraModeSketch,
    OCCameraModeComic,
    OCCameraModePixel,
    OCCameraModeBlur,
    OCCameraModeVintage,
    OCCameraModeCount          // toplam 14
};

// NSUserDefaults anahtarları
static NSString * const kOCDefaultsTintIndex   = @"OsmanCamera.tintColorIndex";
static NSString * const kOCDefaultsShowGrid    = @"OsmanCamera.showGrid";
static NSString * const kOCDefaultsDefaultMode = @"OsmanCamera.defaultMode";

// Arayüz renk isimleri (Ayarlar'daki 5 buton)
static inline NSArray<NSString *> *OCTintColorNames(void) {
    return @[@"Mavi", @"Kırmızı", @"Yeşil", @"Mor", @"Turuncu"];
}

static inline UIColor *OCTintColorForIndex(NSInteger index) {
    switch (index) {
        case 1:  return [UIColor systemRedColor];
        case 2:  return [UIColor systemGreenColor];
        case 3:  return [UIColor systemPurpleColor];
        case 4:  return [UIColor systemOrangeColor];
        default: return [UIColor systemBlueColor];
    }
}

static inline NSInteger OCSavedTintIndex(void) {
    NSInteger i = [[NSUserDefaults standardUserDefaults] integerForKey:kOCDefaultsTintIndex];
    return (i >= 0 && i < 5) ? i : 0;
}

static inline BOOL OCSavedShowGrid(void) {
    return [[NSUserDefaults standardUserDefaults] boolForKey:kOCDefaultsShowGrid];
}

static inline NSInteger OCSavedDefaultMode(void) {
    NSInteger i = [[NSUserDefaults standardUserDefaults] integerForKey:kOCDefaultsDefaultMode];
    return (i >= 0 && i < OCCameraModeCount) ? i : 0;
}

// Seçilen rengi uygulamanın tintColor'ı yapar (pencere üzerinden tüm arayüze yayılır)
static inline void OCApplyTintColorIndex(NSInteger index) {
    UIWindow *window = [UIApplication sharedApplication].delegate.window;
    window.tintColor = OCTintColorForIndex(index);
}
