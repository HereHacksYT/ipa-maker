#import <UIKit/UIKit.h>

// Ayarlarda (geçmiş / hesap / reklam engelleyici) bir değişiklik olduğunda gönderilir
extern NSString * const OsmanSettingsDidChangeNotification;

@interface AppDelegate : UIResponder <UIApplicationDelegate>

@property (nonatomic, strong) UIWindow *window;

// Kayıtlı tema rengini tüm pencerelere uygular
- (void)applySavedAccentColor;
+ (UIColor *)colorFromHexString:(NSString *)hexString;
+ (NSString *)hexStringFromRed:(NSInteger)red green:(NSInteger)green blue:(NSInteger)blue;
+ (void)getRed:(NSInteger *)red green:(NSInteger *)green blue:(NSInteger *)blue fromHexString:(NSString *)hexString;

@end
