#import "AppDelegate.h"
#import "RootTabBarController.h"

@implementation AppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    // Varsayılan ayarları ilk açılışta tanımla
    NSDictionary *defaults = @{
        @"accentColorHex": @"#007AFF",
        @"searchEngine": @"Google"
    };
    [[NSUserDefaults standardUserDefaults] registerDefaults:defaults];

    // Ana pencereyi oluştur ve kök denetleyiciyi ata
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    RootTabBarController *rootVC = [[RootTabBarController alloc] init];
    self.window.rootViewController = rootVC;

    // Tema rengini uygula
    [self applySavedAccentColor];

    // Tema rengi değişim bildirimlerini dinle
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(applySavedAccentColor)
                                                 name:@"OsmanBrowserAccentColorDidChange"
                                               object:nil];

    [self.window makeKeyAndVisible];
    return YES;
}

- (void)applySavedAccentColor {
    NSString *hex = [[NSUserDefaults standardUserDefaults] stringForKey:@"accentColorHex"];
    UIColor *accent = [AppDelegate colorFromHexString:hex];
    self.window.tintColor = accent;
    [UIView appearance].tintColor = accent;
}

+ (UIColor *)colorFromHexString:(NSString *)hexString {
    if (!hexString || hexString.length == 0) {
        return [UIColor systemBlueColor];
    }
    NSString *cleanString = [hexString stringByReplacingOccurrencesOfString:@"#" withString:@""];
    if (cleanString.length != 6) {
        return [UIColor systemBlueColor];
    }
    unsigned int rgbValue = 0;
    NSScanner *scanner = [NSScanner scannerWithString:cleanString];
    if (![scanner scanHexInt:&rgbValue]) {
        return [UIColor systemBlueColor];
    }
    CGFloat red = ((rgbValue & 0xFF0000) >> 16) / 255.0;
    CGFloat green = ((rgbValue & 0x00FF00) >> 8) / 255.0;
    CGFloat blue = (rgbValue & 0x0000FF) / 255.0;
    return [UIColor colorWithRed:red green:green blue:blue alpha:1.0];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

@end
