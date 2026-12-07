#import "AppDelegate.h"
#import "RootTabBarController.h"
#import "AudioManager.h"

NSString * const OAThemeColorIndexKey = @"OAThemeColorIndex";

@implementation AppDelegate

#pragma mark - Tema yardımcıları

+ (NSArray<NSString *> *)themeColorNames {
    return @[@"Mavi", @"Kırmızı", @"Yeşil", @"Mor", @"Turuncu"];
}

+ (UIColor *)themeColorAtIndex:(NSInteger)index {
    NSArray<UIColor *> *colors = @[
        [UIColor systemBlueColor],
        [UIColor systemRedColor],
        [UIColor systemGreenColor],
        [UIColor systemPurpleColor],
        [UIColor systemOrangeColor]
    ];
    if (index < 0 || index >= (NSInteger)colors.count) index = 0;
    return colors[index];
}

+ (NSInteger)currentThemeIndex {
    return [[NSUserDefaults standardUserDefaults] integerForKey:OAThemeColorIndexKey];
}

+ (void)applyThemeIndex:(NSInteger)index {
    // Seçimi kaydet
    [[NSUserDefaults standardUserDefaults] setInteger:index forKey:OAThemeColorIndexKey];
    UIColor *color = [self themeColorAtIndex:index];
    
    // Tüm pencerelerin genel tintColor'ını değiştir
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    for (UIWindow *window in [UIApplication sharedApplication].windows) {
        window.tintColor = color;
    }
#pragma clang diagnostic pop
}

#pragma mark - UIApplicationDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    [[NSUserDefaults standardUserDefaults] registerDefaults:@{
        OAThemeColorIndexKey: @0
    }];

    // AudioManager'ı erken başlat (varsayılan ayarları kaydeder)
    [AudioManager sharedManager];

    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.window.rootViewController = [[RootTabBarController alloc] init];
    self.window.tintColor = [AppDelegate themeColorAtIndex:[AppDelegate currentThemeIndex]];
    [self.window makeKeyAndVisible];
    return YES;
}

- (void)applicationWillTerminate:(UIApplication *)application {
    // Devam eden kayıt varsa dosyayı düzgünce kapat
    AudioManager *manager = [AudioManager sharedManager];
    if (manager.recording) {
        [manager stopRecording];
    }
}

@end
