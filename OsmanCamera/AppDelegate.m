// AppDelegate.m
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

#import "AppDelegate.h"
#import "RootTabBarController.h"
#import "OsmanCameraShared.h"

@implementation AppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    // Varsayılan ayar değerleri
    [[NSUserDefaults standardUserDefaults] registerDefaults:@{
        kOCDefaultsTintIndex   : @0,
        kOCDefaultsShowGrid    : @NO,
        kOCDefaultsDefaultMode : @0
    }];

    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    // Kamera uygulaması için koyu tema (istemezsen bu satırı sil)
    self.window.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.window.rootViewController = [[RootTabBarController alloc] init];
    [self.window makeKeyAndVisible];

    // Kayıtlı arayüz rengini uygula
    OCApplyTintColorIndex(OCSavedTintIndex());
    return YES;
}

// Uygulama yalnızca dikey çalışır
- (UIInterfaceOrientationMask)application:(UIApplication *)application supportedInterfaceOrientationsForWindow:(UIWindow *)window {
    return UIInterfaceOrientationMaskPortrait;
}

@end
