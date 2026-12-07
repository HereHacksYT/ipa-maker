#import <UIKit/UIKit.h>

// Seçilen arayüz renginin NSUserDefaults anahtarı
extern NSString * const OAThemeColorIndexKey;

@interface AppDelegate : UIResponder <UIApplicationDelegate>

@property (nonatomic, strong) UIWindow *window;

// Tema renkleri için yardımcı sınıf metodları
+ (NSArray<NSString *> *)themeColorNames;
+ (UIColor *)themeColorAtIndex:(NSInteger)index;
+ (NSInteger)currentThemeIndex;
+ (void)applyThemeIndex:(NSInteger)index;

@end
