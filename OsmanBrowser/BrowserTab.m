#import "BrowserTab.h"

@implementation BrowserTab

- (NSString *)displayTitle {
    if (self.title.length > 0) {
        return self.title;
    }
    NSString *host = self.webView.URL.host;
    if (host.length > 0) {
        return host;
    }
    return self.isPrivate ? @"Gizli Sekme" : @"Yeni Sekme";
}

@end
