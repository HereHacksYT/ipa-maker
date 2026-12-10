#import <Foundation/Foundation.h>

// Tüm veriler sıfırlandıktan sonra gönderilir
extern NSString * const OsmanDataDidResetNotification;

@interface DataReset : NSObject

// Geçmiş, çerezler, önbellek, indirilenler ve tüm ayarları siler (Sites klasörü hariç)
+ (void)resetEverythingWithCompletion:(void (^)(void))completion;

@end
