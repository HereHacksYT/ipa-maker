#import "RootTabBarController.h"
#import "BrowserViewController.h"
#import "HistoryViewController.h"
#import "DownloadsViewController.h"
#import "SettingsViewController.h"
#import "AppDelegate.h"
#import "UIStyle.h"
#import "DataReset.h"

@interface RootTabBarController ()
@property (nonatomic, strong) BrowserViewController *browserVC;
@property (nonatomic, strong) NSArray<UIViewController *> *chromeControllers;
@end

@implementation RootTabBarController

- (void)viewDidLoad {
    [super viewDidLoad];

    // Tarayıcı sekmesi
    self.browserVC = [[BrowserViewController alloc] init];
    self.browserVC.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"Tarayıcı"
                                                              image:[UIImage systemImageNamed:@"safari"]
                                                                tag:0];

    // Geçmiş sekmesi
    HistoryViewController *historyVC = [[HistoryViewController alloc] initWithStyle:UITableViewStylePlain];
    UINavigationController *historyNav = [[UINavigationController alloc] initWithRootViewController:historyVC];
    historyNav.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"Geçmiş"
                                                          image:[UIImage systemImageNamed:@"clock"]
                                                            tag:1];

    // Geçmişten bir sayfa seçilince Tarayıcı sekmesine dön ve sayfayı aç
    __weak typeof(self) weakSelf = self;
    __weak BrowserViewController *weakBrowser = self.browserVC;
    historyVC.onSelectURL = ^(NSURL *url) {
        weakSelf.selectedIndex = 0;
        [weakBrowser loadURL:url];
    };

    // İndirilenler sekmesi
    DownloadsViewController *downloadsVC = [[DownloadsViewController alloc] initWithStyle:UITableViewStylePlain];
    UINavigationController *downloadsNav = [[UINavigationController alloc] initWithRootViewController:downloadsVC];
    downloadsNav.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"İndirilenler"
                                                            image:[UIImage systemImageNamed:@"arrow.down.circle"]
                                                              tag:2];

    // Ayarlar sekmesi
    SettingsViewController *settingsVC = [[SettingsViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    UINavigationController *settingsNav = [[UINavigationController alloc] initWithRootViewController:settingsVC];
    settingsNav.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"Ayarlar"
                                                           image:[UIImage systemImageNamed:@"gearshape"]
                                                             tag:3];

    self.chromeControllers = @[historyNav, downloadsNav, settingsNav];
    self.viewControllers = @[self.browserVC, historyNav, downloadsNav, settingsNav];
    self.selectedIndex = 0;

    // Tab bar görünümünü modernize et
    UITabBarAppearance *appearance = [[UITabBarAppearance alloc] init];
    [appearance configureWithDefaultBackground];
    self.tabBar.standardAppearance = appearance;
    self.tabBar.scrollEdgeAppearance = appearance;

    [self applyUIStyle];

    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:self selector:@selector(settingsDidChange:) name:OsmanSettingsDidChangeNotification object:nil];
    [center addObserver:self selector:@selector(dataDidReset:) name:OsmanDataDidResetNotification object:nil];
}

#pragma mark - Dışarıdan bağlantı

- (void)openExternalURL:(NSURL *)url {
    if (!url) return;
    (void)self.view;
    self.selectedIndex = 0;
    [self.browserVC openURLInNewTab:url];
}

#pragma mark - Arayüz stili

- (void)settingsDidChange:(NSNotification *)note {
    NSString *key = note.userInfo[@"key"];
    if ([key isEqualToString:@"uiStyle"]) {
        [self applyUIStyle];
    } else if ([key isEqualToString:@"searchEngine"] && self.selectedIndex != 0) {
        // Arama motoru değişince animasyonla Tarayıcı sekmesine geç; sayfayı tarayıcı yeniler
        [UIView transitionWithView:self.view
                          duration:0.45
                           options:UIViewAnimationOptionTransitionCrossDissolve
                        animations:^{ self.selectedIndex = 0; }
                        completion:nil];
    }
}

- (void)dataDidReset:(NSNotification *)note {
    [self applyUIStyle];
}

// Osman stilinde sekme çubuğu ve diğer ekranlar koyu / gümüş çizilir
- (void)applyUIStyle {
    BOOL dark = [OsmanStyle usesDarkChrome];
    UIUserInterfaceStyle style = dark ? UIUserInterfaceStyleDark : UIUserInterfaceStyleUnspecified;

    self.tabBar.overrideUserInterfaceStyle = style;
    for (UIViewController *controller in self.chromeControllers) {
        controller.overrideUserInterfaceStyle = style;
    }
    // nil -> uygulamanın tema rengi
    self.tabBar.tintColor = [OsmanStyle chromeButtonTint];
    [self setNeedsStatusBarAppearanceUpdate];
}

- (UIViewController *)childViewControllerForStatusBarStyle {
    return self.selectedViewController;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

@end
