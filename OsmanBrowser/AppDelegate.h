#import <UIKit/UIKit.h>

// Ayarlarda bir değişiklik olduğunda gönderilir (userInfo[@"key"] = değişen ayar anahtarı)
extern NSString * const OsmanSettingsDidChangeNotification;

@interface AppDelegate : UIResponder <UIApplicationDelegate>

@property (nonatomic, strong) UIWindow *window;

// Kayıtlı tema rengini tüm pencerelere uygular
- (void)applySavedAccentColor;
// Ayarların ilk kurulumdaki varsayılanlarını kaydeder
+ (void)registerDefaultSettings;
+ (UIColor *)colorFromHexString:(NSString *)hexString;
+ (NSString *)hexStringFromRed:(NSInteger)red green:(NSInteger)green blue:(NSInteger)blue;
+ (void)getRed:(NSInteger *)red green:(NSInteger *)green blue:(NSInteger *)blue fromHexString:(NSString *)hexString;

@end
