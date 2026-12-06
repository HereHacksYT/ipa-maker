#import <UIKit/UIKit.h>

@interface AppDelegate : UIResponder <UIApplicationDelegate>

@property (nonatomic, strong) UIWindow *window;

// Kayıtlı tema rengini tüm pencerelere uygular
- (void)applySavedAccentColor;
+ (UIColor *)colorFromHexString:(NSString *)hexString;

@end
