#import <UIKit/UIKit.h>

typedef NS_ENUM(NSInteger, OsmanUIStyle) {
    OsmanUIStyleOsman = 0,    // Logoya uygun siyah / gümüş özel arayüz (varsayılan)
    OsmanUIStyleClassic = 1,  // Sistem renkleri, üstte adres çubuğu
    OsmanUIStyleSafari = 2    // Sistem renkleri (gri tonlu), Safari benzeri
};

@interface OsmanStyle : NSObject

+ (OsmanUIStyle)current;
+ (NSString *)keyForStyle:(OsmanUIStyle)style;

// Osman stilinde araç çubuğu / sekmeler koyu çizilir
+ (BOOL)usesDarkChrome;
// Adres çubuğu altta mı? ("addressBarBottom" ayarı)
+ (BOOL)toolbarAtBottom;

// Ekran yön kilidi: kilitliyken yalnızca dikey, açıkken yan çevirme serbest
+ (UIInterfaceOrientationMask)orientationMask;

+ (UIColor *)chromeBackgroundColor;
+ (UIColor *)chromeFieldColor;
+ (UIColor *)chromeFieldBorderColor;
+ (UIColor *)chromeTextColor;
// nil dönerse uygulamanın tema rengi kullanılır
+ (UIColor *)chromeButtonTint;

// Gizli sekme renkleri
+ (UIColor *)privateBackgroundColor;
+ (UIColor *)privateFieldColor;

@end
