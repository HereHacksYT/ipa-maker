#import "HistoryManager.h"

NSString * const OsmanHistoryDidChangeNotification = @"OsmanBrowserHistoryDidChange";

static NSString * const kHistoryStorageKey = @"browsingHistory";
static const NSUInteger kHistoryMaxEntries = 500;

@interface HistoryManager ()
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *items;
@end

@implementation HistoryManager

+ (instancetype)shared {
    static HistoryManager *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[HistoryManager alloc] init];
    });
    return instance;
}

+ (BOOL)isEnabled {
    return [[NSUserDefaults standardUserDefaults] boolForKey:@"historyEnabled"];
}

- (instancetype)init {
    self = [super init];
    if (self) {
        NSArray *saved = [[NSUserDefaults standardUserDefaults] arrayForKey:kHistoryStorageKey];
        _items = saved ? [saved mutableCopy] : [NSMutableArray array];
    }
    return self;
}

- (NSArray<NSDictionary *> *)entries {
    return [self.items copy];
}

- (void)addURL:(NSURL *)url title:(NSString *)title {
    if (![HistoryManager isEnabled] || !url) {
        return;
    }
    NSString *scheme = url.scheme.lowercaseString;
    if (![scheme isEqualToString:@"http"] && ![scheme isEqualToString:@"https"]) {
        return;
    }

    NSString *urlString = url.absoluteString;
    NSString *cleanTitle = [title stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (cleanTitle.length == 0) {
        cleanTitle = url.host ?: urlString;
    }

    NSDictionary *entry = @{ @"url": urlString, @"title": cleanTitle, @"date": [NSDate date] };

    // Aynı sayfa üst üste kaydedilmesin, sadece güncellensin
    NSDictionary *first = self.items.firstObject;
    if (first && [first[@"url"] isEqualToString:urlString]) {
        [self.items replaceObjectAtIndex:0 withObject:entry];
    } else {
        [self.items insertObject:entry atIndex:0];
    }

    while (self.items.count > kHistoryMaxEntries) {
        [self.items removeLastObject];
    }
    [self save];
}

- (void)removeEntryAtIndex:(NSUInteger)index {
    if (index >= self.items.count) {
        return;
    }
    [self.items removeObjectAtIndex:index];
    [self save];
}

- (void)clearAll {
    [self.items removeAllObjects];
    [self save];
}

- (void)save {
    [[NSUserDefaults standardUserDefaults] setObject:[self.items copy] forKey:kHistoryStorageKey];
    [[NSNotificationCenter defaultCenter] postNotificationName:OsmanHistoryDidChangeNotification object:nil];
}

@end
