// RootTabBarController.m
#import "RootTabBarController.h"
#import "CameraViewController.h"
#import "SettingsViewController.h"
#import "AboutViewController.h"

@implementation RootTabBarController

- (void)viewDidLoad {
    [super viewDidLoad];

    // 1) Kamera
    CameraViewController *camera = [[CameraViewController alloc] init];
    camera.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"Kamera"
                                                      image:[UIImage systemImageNamed:@"camera"]
                                                        tag:0];

    // 2) Ayarlar
    SettingsViewController *settings = [[SettingsViewController alloc] init];
    UINavigationController *settingsNav = [[UINavigationController alloc] initWithRootViewController:settings];
    settingsNav.navigationBar.prefersLargeTitles = YES;
    settingsNav.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"Ayarlar"
                                                           image:[UIImage systemImageNamed:@"gearshape"]
                                                             tag:1];

    // 3) Hakkında
    AboutViewController *about = [[AboutViewController alloc] init];
    UINavigationController *aboutNav = [[UINavigationController alloc] initWithRootViewController:about];
    aboutNav.navigationBar.prefersLargeTitles = YES;
    aboutNav.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"Hakkında"
                                                        image:[UIImage systemImageNamed:@"info.circle"]
                                                          tag:2];

    self.viewControllers = @[camera, settingsNav, aboutNav];

    // iOS 15'te kamera ekranında sekme çubuğu şeffaf kalmasın
    UITabBarAppearance *appearance = [[UITabBarAppearance alloc] init];
    [appearance configureWithDefaultBackground];
    self.tabBar.standardAppearance = appearance;
    self.tabBar.scrollEdgeAppearance = appearance;
}

// Durum çubuğu stilini seçili sekmeye bırak (kamera ekranı açık renkli ister)
- (UIViewController *)childViewControllerForStatusBarStyle {
    return self.selectedViewController;
}

- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    return UIInterfaceOrientationMaskPortrait;
}

@end
