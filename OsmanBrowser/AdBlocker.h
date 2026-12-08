#import <Foundation/Foundation.h>
#import <WebKit/WebKit.h>

// WKContentRuleList tabanlı basit reklam / izleyici engelleyici
@interface AdBlocker : NSObject

// enabled = YES ise kuralları controller'a ekler, NO ise tüm kuralları kaldırır.
// Kurallar derlenirken sayfa yüklenmesin diye iş bitince completion ana kuyrukta çağrılır.
+ (void)setEnabled:(BOOL)enabled
     forController:(WKUserContentController *)controller
        completion:(void (^)(void))completion;

@end
