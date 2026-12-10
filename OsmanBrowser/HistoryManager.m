#import "HistoryManager.h"

NSString * const OsmanHistoryDidChangeNotification = @"OsmanBrowserHistoryDidChange";

static const NSUInteger kHistoryMaxEntries = 500;

@interface HistoryManager ()
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *items;
@property (nonatomic, strong) dispatch_queue_t ioQueue;
@property (nonatomic, assign) BOOL savePending;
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

+ (NSURL *)storageURL {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSURL *support = [[fm URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask] firstObject];
    [fm createDirectoryAtURL:support withIntermediateDirectories:YES attributes:nil error:nil];
    return [support URLByAppendingPathComponent:@"history.plist"];
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _ioQueue = dispatch_queue_create("com.osmanburda.osmanbrowser.history", DISPATCH_QUEUE_SERIAL);

        NSArray *saved = [NSArray arrayWithContentsOfURL:[HistoryManager storageURL] error:nil];
        if (!saved) {
            // Eski sürümlerden taşı (NSUserDefaults -> dosya)
            NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
            NSArray *legacy = [defaults arrayForKey:@"browsingHistory"];
            if (legacy) {
                saved = legacy;
                [defaults removeObjectForKey:@"browsingHistory"];
            }
        }
        _items = saved ? [saved mutableCopy] : [NSMutableArray array];
        if (saved) [self scheduleSave];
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
    [self changed];
}

- (void)removeEntryAtIndex:(NSUInteger)index {
    if (index >= self.items.count) {
        return;
    }
    [self.items removeObjectAtIndex:index];
    [self changed];
}

- (void)clearAll {
    [self.items removeAllObjects];
    [self changed];
    [self flush];
}

#pragma mark - Kaydetme (arka planda, gecikmeli)

- (void)changed {
    [[NSNotificationCenter defaultCenter] postNotificationName:OsmanHistoryDidChangeNotification object:nil];
    [self scheduleSave];
}

// Her sayfa yüklemesinde diske yazmak yerine 1.5 sn bekleyip tek seferde arka planda yazar
- (void)scheduleSave {
    if (self.savePending) return;
    self.savePending = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        self.savePending = NO;
        [self writeSnapshotAsync:YES];
    });
}

- (void)flush {
    [self writeSnapshotAsync:NO];
}

- (void)writeSnapshotAsync:(BOOL)async {
    NSArray *snapshot = [self.items copy];
    NSURL *url = [HistoryManager storageURL];
    void (^work)(void) = ^{
        [snapshot writeToURL:url error:nil];
    };
    if (async) {
        dispatch_async(self.ioQueue, work);
    } else {
        dispatch_sync(self.ioQueue, work);
    }
}

@end
