#import <Foundation/Foundation.h>

extern NSString * const OsmanHistoryDidChangeNotification;

// Gezinme geçmişini NSUserDefaults içinde saklar (en yeni en üstte, en fazla 500 kayıt)
@interface HistoryManager : NSObject

+ (instancetype)shared;
+ (BOOL)isEnabled;

// Her kayıt: @{@"url": NSString, @"title": NSString, @"date": NSDate}
- (NSArray<NSDictionary *> *)entries;
- (void)addURL:(NSURL *)url title:(NSString *)title;
- (void)removeEntryAtIndex:(NSUInteger)index;
- (void)clearAll;
// Bekleyen kaydı hemen diske yazar (arka plana geçerken)
- (void)flush;

@end
