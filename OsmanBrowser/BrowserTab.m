#import "BrowserTab.h"

@implementation BrowserTab

- (NSString *)displayTitle {
    if (self.title.length > 0) {
        return self.title;
    }
    NSURL *url = self.webView.URL ?: (self.savedURLString ? [NSURL URLWithString:self.savedURLString] : nil);
    if (url.host.length > 0) {
        return url.host;
    }
    return self.isPrivate ? @"Gizli Sekme" : @"Yeni Sekme";
}

@end
