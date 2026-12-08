#import "RootTabBarController.h"
#import "BrowserViewController.h"
#import "HistoryViewController.h"
#import "SettingsViewController.h"

@implementation RootTabBarController

- (void)viewDidLoad {
    [super viewDidLoad];

    // Tarayıcı sekmesini yapılandır
    BrowserViewController *browserVC = [[BrowserViewController alloc] init];
    browserVC.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"Tarayıcı"
                                                         image:[UIImage systemImageNamed:@"safari"]
                                                           tag:0];

    // Geçmiş sekmesini yapılandır
    HistoryViewController *historyVC = [[HistoryViewController alloc] initWithStyle:UITableViewStylePlain];
    UINavigationController *historyNav = [[UINavigationController alloc] initWithRootViewController:historyVC];
    historyNav.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"Geçmiş"
                                                          image:[UIImage systemImageNamed:@"clock"]
                                                            tag:1];

    // Geçmişten bir sayfa seçilince Tarayıcı sekmesine dön ve sayfayı aç
    __weak typeof(self) weakSelf = self;
    __weak BrowserViewController *weakBrowser = browserVC;
    historyVC.onSelectURL = ^(NSURL *url) {
        weakSelf.selectedIndex = 0;
        [weakBrowser loadURL:url];
    };

    // Ayarlar sekmesini ve navigasyon denetleyicisini yapılandır
    SettingsViewController *settingsVC = [[SettingsViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    UINavigationController *settingsNav = [[UINavigationController alloc] initWithRootViewController:settingsVC];
    settingsNav.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"Ayarlar"
                                                           image:[UIImage systemImageNamed:@"gearshape"]
                                                             tag:2];

    // Sekmeleri ekle ve varsayılan olarak Tarayıcı'yı seç
    self.viewControllers = @[browserVC, historyNav, settingsNav];
    self.selectedIndex = 0;

    // Tab bar görünümünü modernize et
    UITabBarAppearance *appearance = [[UITabBarAppearance alloc] init];
    [appearance configureWithDefaultBackground];
    self.tabBar.standardAppearance = appearance;
    self.tabBar.scrollEdgeAppearance = appearance;
}

@end
