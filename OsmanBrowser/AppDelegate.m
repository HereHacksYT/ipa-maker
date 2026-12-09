#import "AppDelegate.h"
#import "RootTabBarController.h"
#import "LocalServer.h"

NSString * const OsmanSettingsDidChangeNotification = @"OsmanBrowserSettingsDidChange";

@implementation AppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    // Varsayılan ayarları ilk açılışta tanımla
    NSDictionary *defaults = @{
        @"accentColorHex": @"#007AFF",
        @"searchEngine": @"Google",
        @"historyEnabled": @YES,
        @"saveGoogleAccount": @YES,
        @"adBlockEnabled": @NO,
        @"uiStyle": @"osman",
        @"keepScreenOn": @NO,
        @"localServerEnabled": @NO,
        @"localServerPort": @8080
    };
    [[NSUserDefaults standardUserDefaults] registerDefaults:defaults];

    // Ana pencereyi oluştur ve kök denetleyiciyi ata
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    RootTabBarController *rootVC = [[RootTabBarController alloc] init];
    self.window.rootViewController = rootVC;

    // Tema rengini uygula
    [self applySavedAccentColor];

    // Bildirimleri dinle
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:self selector:@selector(applySavedAccentColor) name:@"OsmanBrowserAccentColorDidChange" object:nil];
    [center addObserver:self selector:@selector(settingsDidChange:) name:OsmanSettingsDidChangeNotification object:nil];

    // Ekranı açık tut ayarı
    [self applyIdleTimer];

    // Yerel sunucu açık bırakıldıysa başlat
    NSUserDefaults *userDefaults = [NSUserDefaults standardUserDefaults];
    if ([userDefaults boolForKey:@"localServerEnabled"]) {
        NSInteger port = [userDefaults integerForKey:@"localServerPort"];
        [[LocalServer shared] startWithPort:(uint16_t)port error:nil];
    }

    [self.window makeKeyAndVisible];
    return YES;
}

- (void)applicationDidBecomeActive:(UIApplication *)application {
    [self applyIdleTimer];

    // iOS arka plandayken soketi kapatmış olabilir; sunucu açık olmalıysa yeniden başlat
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if ([defaults boolForKey:@"localServerEnabled"] && ![LocalServer shared].running) {
        NSInteger port = [defaults integerForKey:@"localServerPort"];
        [[LocalServer shared] startWithPort:(uint16_t)port error:nil];
    }
}

- (void)applicationDidEnterBackground:(UIApplication *)application {
    // Arka planda soket askıya alınır; temiz kapat, öne gelince yeniden açılır
    if ([LocalServer shared].running) {
        [[LocalServer shared] stop];
    }
}

#pragma mark - Ayarlar

- (void)settingsDidChange:(NSNotification *)note {
    [self applyIdleTimer];
}

// "Ekranı Açık Tut" açıksa uygulama öndeyken ekran kendiliğinden kararmaz / kilitlenmez
- (void)applyIdleTimer {
    BOOL keepOn = [[NSUserDefaults standardUserDefaults] boolForKey:@"keepScreenOn"];
    [UIApplication sharedApplication].idleTimerDisabled = keepOn;
}

- (void)applySavedAccentColor {
    NSString *hex = [[NSUserDefaults standardUserDefaults] stringForKey:@"accentColorHex"];
    UIColor *accent = [AppDelegate colorFromHexString:hex];
    self.window.tintColor = accent;
    [UIView appearance].tintColor = accent;
}

#pragma mark - Bağlantı açma (varsayılan tarayıcı, osmanbrowser://, Dosyalar)

- (BOOL)application:(UIApplication *)app openURL:(NSURL *)url options:(NSDictionary<UIApplicationOpenURLOptionsKey,id> *)options {
    NSURL *target = [self resolveIncomingURL:url];
    if (target) {
        RootTabBarController *root = (RootTabBarController *)self.window.rootViewController;
        if ([root isKindOfClass:[RootTabBarController class]]) {
            [root openExternalURL:target];
        }
    }
    return YES;
}

- (NSURL *)resolveIncomingURL:(NSURL *)url {
    NSString *scheme = url.scheme.lowercaseString;

    // osmanbrowser://open?url=https%3A%2F%2Fsite.com  (Kestirmeler / Shortcuts için)
    if ([scheme isEqualToString:@"osmanbrowser"]) {
        NSURLComponents *components = [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];
        NSString *raw = nil;
        for (NSURLQueryItem *item in components.queryItems) {
            if ([item.name isEqualToString:@"url"]) raw = item.value;
        }
        if (raw.length == 0) return nil;

        NSString *lower = raw.lowercaseString;
        if (![lower hasPrefix:@"http://"] && ![lower hasPrefix:@"https://"]) {
            raw = [@"https://" stringByAppendingString:raw];
        }
        return [NSURL URLWithString:raw];
    }

    // Dosyalar'dan gelen dosya: Sites klasörüne kopyala ve oradan aç
    if (url.isFileURL) {
        BOOL accessing = [url startAccessingSecurityScopedResource];
        NSFileManager *fm = [NSFileManager defaultManager];
        NSURL *destination = [[LocalServer rootDirectory] URLByAppendingPathComponent:url.lastPathComponent];
        [fm removeItemAtURL:destination error:nil];
        NSError *error = nil;
        BOOL copied = [fm copyItemAtURL:url toURL:destination error:&error];
        if (accessing) [url stopAccessingSecurityScopedResource];

        if (!copied) return url;

        LocalServer *server = [LocalServer shared];
        if (server.running) {
            NSString *encoded = [url.lastPathComponent stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLPathAllowedCharacterSet]];
            return [NSURL URLWithString:[NSString stringWithFormat:@"%@/%@", [server loopbackAddressString], encoded]];
        }
        return destination;
    }

    // http / https
    if ([scheme isEqualToString:@"http"] || [scheme isEqualToString:@"https"]) {
        return url;
    }
    return nil;
}

#pragma mark - Renk yardımcıları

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

+ (NSString *)hexStringFromRed:(NSInteger)red green:(NSInteger)green blue:(NSInteger)blue {
    red = MAX(0, MIN(255, red));
    green = MAX(0, MIN(255, green));
    blue = MAX(0, MIN(255, blue));
    return [NSString stringWithFormat:@"#%02X%02X%02X", (unsigned int)red, (unsigned int)green, (unsigned int)blue];
}

+ (void)getRed:(NSInteger *)red green:(NSInteger *)green blue:(NSInteger *)blue fromHexString:(NSString *)hexString {
    UIColor *color = [self colorFromHexString:hexString];
    CGFloat r = 0, g = 0, b = 0, a = 0;
    [color getRed:&r green:&g blue:&b alpha:&a];
    if (red)   *red   = (NSInteger)lround(r * 255.0);
    if (green) *green = (NSInteger)lround(g * 255.0);
    if (blue)  *blue  = (NSInteger)lround(b * 255.0);
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

@end
