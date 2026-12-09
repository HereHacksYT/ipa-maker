#import <UIKit/UIKit.h>

@interface RootTabBarController : UITabBarController

// Dışarıdan gelen bağlantıyı Tarayıcı sekmesinde yeni sekmede açar
- (void)openExternalURL:(NSURL *)url;

@end
