#import <Foundation/Foundation.h>

// Yeni sekmede gösterilen yerleşik başlangıç sayfası (HTML)
@interface StartPage : NSObject

+ (NSString *)htmlForPrivate:(BOOL)isPrivate;

@end
