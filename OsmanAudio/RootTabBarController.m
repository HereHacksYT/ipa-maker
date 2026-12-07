#import "RootTabBarController.h"
#import "PlayerViewController.h"
#import "LibraryViewController.h"
#import "SettingsViewController.h"
#import "AboutViewController.h"

@implementation RootTabBarController

- (void)viewDidLoad {
    [super viewDidLoad];

    // 4 sekme: Çalar, Kütüphane, Ayarlar, Hakkında
    UINavigationController *player = [self navigationWithController:[[PlayerViewController alloc] init]
                                                              title:@"Çalar"
                                                             symbol:@"play.circle"];
    UINavigationController *library = [self navigationWithController:[[LibraryViewController alloc] init]
                                                               title:@"Kütüphane"
                                                              symbol:@"folder"];
    UINavigationController *settings = [self navigationWithController:[[SettingsViewController alloc] init]
                                                                title:@"Ayarlar"
                                                               symbol:@"gearshape"];
    UINavigationController *about = [self navigationWithController:[[AboutViewController alloc] init]
                                                             title:@"Hakkında"
                                                            symbol:@"info.circle"];
    self.viewControllers = @[player, library, settings, about];

    // iOS 15'te tab bar'ın saydam kalmaması için
    UITabBarAppearance *appearance = [[UITabBarAppearance alloc] init];
    [appearance configureWithDefaultBackground];
    self.tabBar.standardAppearance = appearance;
    self.tabBar.scrollEdgeAppearance = appearance;
}

// Bir ekranı navigation controller'a sarıp sekme öğesini hazırlar
- (UINavigationController *)navigationWithController:(UIViewController *)controller
                                               title:(NSString *)title
                                              symbol:(NSString *)symbol {
    controller.title = title;
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:controller];
    nav.tabBarItem = [[UITabBarItem alloc] initWithTitle:title
                                                   image:[UIImage systemImageNamed:symbol]
                                           selectedImage:nil];
    return nav;
}

@end
