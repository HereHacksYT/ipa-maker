#import <Foundation/Foundation.h>

extern NSString * const OsmanSpeedDialDidChangeNotification;

// Başlangıç ekranındaki hızlı erişim (yer imi) kutuları, en fazla 4 adet
@interface SpeedDialManager : NSObject

+ (NSUInteger)maxCount;
// Her öğe: @{@"title": NSString, @"url": NSString}
+ (NSArray<NSDictionary *> *)items;
+ (BOOL)isFull;
// Adres https:// ile tamamlanır. Dolu veya geçersizse NO döner.
+ (BOOL)addTitle:(NSString *)title urlString:(NSString *)urlString;
+ (void)removeAtIndex:(NSUInteger)index;

@end
