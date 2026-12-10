#import <UIKit/UIKit.h>

// Sayfadaki tüm görsel ve videoları thumbnail'larıyla listeler; seçilenleri İndirilenler'e indirir.
// items: @[@{@"url", @"type" ("image"/"video"), @"thumb" (opsiyonel), @"w", @"h"}]
@interface MediaDownloaderViewController : UIViewController

- (instancetype)initWithItems:(NSArray<NSDictionary *> *)items
                      pageURL:(NSURL *)pageURL
                      cookies:(NSArray<NSHTTPCookie *> *)cookies;

@end
