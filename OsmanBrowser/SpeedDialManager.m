#import "SpeedDialManager.h"

NSString * const OsmanSpeedDialDidChangeNotification = @"OsmanBrowserSpeedDialDidChange";

static NSString * const kSpeedDialKey = @"speedDial";
static const NSUInteger kSpeedDialMax = 4;

@implementation SpeedDialManager

+ (NSUInteger)maxCount {
    return kSpeedDialMax;
}

+ (NSArray<NSDictionary *> *)defaultItems {
    return @[
        @{@"title": @"YouTube", @"url": @"https://www.youtube.com"},
        @{@"title": @"GitHub",  @"url": @"https://github.com"}
    ];
}

+ (NSArray<NSDictionary *> *)items {
    NSArray *saved = [[NSUserDefaults standardUserDefaults] arrayForKey:kSpeedDialKey];
    // Hiç kaydedilmediyse örnek siteler gösterilir (silinince boş liste kaydedilir)
    if (!saved) return [self defaultItems];

    NSMutableArray<NSDictionary *> *result = [NSMutableArray array];
    for (id entry in saved) {
        if ([entry isKindOfClass:[NSDictionary class]] && entry[@"url"] && entry[@"title"]) {
            [result addObject:entry];
        }
    }
    return result;
}

+ (BOOL)isFull {
    return [self items].count >= kSpeedDialMax;
}

+ (void)save:(NSArray<NSDictionary *> *)items {
    [[NSUserDefaults standardUserDefaults] setObject:items forKey:kSpeedDialKey];
    [[NSNotificationCenter defaultCenter] postNotificationName:OsmanSpeedDialDidChangeNotification object:nil];
}

+ (BOOL)addTitle:(NSString *)title urlString:(NSString *)urlString {
    NSMutableArray<NSDictionary *> *items = [[self items] mutableCopy];
    if (items.count >= kSpeedDialMax) return NO;

    NSString *raw = [urlString stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (raw.length == 0 || [raw containsString:@" "]) return NO;

    NSString *lower = raw.lowercaseString;
    if (![lower hasPrefix:@"http://"] && ![lower hasPrefix:@"https://"]) {
        raw = [@"https://" stringByAppendingString:raw];
    }
    NSURL *url = [NSURL URLWithString:raw];
    if (!url.host || ![url.host containsString:@"."]) return NO;

    NSString *name = [title stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (name.length == 0) {
        name = url.host;
        if ([name hasPrefix:@"www."]) name = [name substringFromIndex:4];
    }

    [items addObject:@{@"title": name, @"url": url.absoluteString}];
    [self save:items];
    return YES;
}

+ (void)removeAtIndex:(NSUInteger)index {
    NSMutableArray<NSDictionary *> *items = [[self items] mutableCopy];
    if (index >= items.count) return;
    [items removeObjectAtIndex:index];
    [self save:items];
}

@end
