#import "RootTabBarController.h"
#import "BrowserViewController.h"
#import "SettingsViewController.h"

@implementation RootTabBarController

- (void)viewDidLoad {
    [super viewDidLoad];

    // Tarayıcı sekmesini yapılandır
    BrowserViewController *browserVC = [[BrowserViewController alloc] init];
    browserVC.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"Tarayıcı"
                                                         image:[UIImage systemImageNamed:@"safari"]
                                                           tag:0];

    // Ayarlar sekmesini ve navigasyon denetleyicisini yapılandır
    SettingsViewController *settingsVC = [[SettingsViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    UINavigationController *settingsNav = [[UINavigationController alloc] initWithRootViewController:settingsVC];
    settingsNav.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"Ayarlar"
                                                           image:[UIImage systemImageNamed:@"gearshape"]
                                                             tag:1];

    // Sekmeleri ekle ve varsayılan olarak Tarayıcı'yı seç
    self.viewControllers = @[browserVC, settingsNav];
    self.selectedIndex = 0;

    // Tab bar görünümünü modernize et
    UITabBarAppearance *appearance = [[UITabBarAppearance alloc] init];
    [appearance configureWithDefaultBackground];
    self.tabBar.standardAppearance = appearance;
    self.tabBar.scrollEdgeAppearance = appearance;
}

@end
