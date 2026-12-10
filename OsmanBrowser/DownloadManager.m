#import "DownloadManager.h"

NSString * const OsmanDownloadsDidChangeNotification = @"OsmanBrowserDownloadsDidChange";
NSString * const OsmanDownloadFinishedNotification = @"OsmanBrowserDownloadFinished";
NSString * const OsmanDownloadFailedNotification = @"OsmanBrowserDownloadFailed";

static void *kProgressContext = &kProgressContext;

@implementation DownloadItem
@end

@interface DownloadManager ()
@property (nonatomic, strong) NSMutableArray<DownloadItem *> *items;
@end

@implementation DownloadManager

+ (instancetype)shared {
    static DownloadManager *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[DownloadManager alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _items = [NSMutableArray array];
    }
    return self;
}

+ (NSURL *)downloadsDirectory {
    NSURL *docs = [[[NSFileManager defaultManager] URLsForDirectory:NSDocumentDirectory
                                                          inDomains:NSUserDomainMask] firstObject];
    NSURL *dir = [docs URLByAppendingPathComponent:@"Downloads" isDirectory:YES];
    [[NSFileManager defaultManager] createDirectoryAtURL:dir
                             withIntermediateDirectories:YES
                                              attributes:nil
                                                   error:nil];
    return dir;
}

#pragma mark - Durum

- (NSArray<DownloadItem *> *)activeItems {
    return [self.items copy];
}

- (void)notifyChanged {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:OsmanDownloadsDidChangeNotification object:nil];
    });
}

- (DownloadItem *)itemForDownload:(WKDownload *)download {
    for (DownloadItem *item in self.items) {
        if (item.download == download) return item;
    }
    return nil;
}

- (void)stopObserving:(DownloadItem *)item {
    if (item.observedProgress) {
        @try {
            [item.observedProgress removeObserver:self forKeyPath:@"fractionCompleted" context:kProgressContext];
        } @catch (NSException *e) {}
        item.observedProgress = nil;
    }
}

#pragma mark - Kayıt

- (void)registerDownload:(WKDownload *)download {
    DownloadItem *item = [[DownloadItem alloc] init];
    item.download = download;
    item.filename = download.originalRequest.URL.lastPathComponent ?: @"indirme";
    [self.items addObject:item];
    download.delegate = self;
    [self notifyChanged];
}

- (void)cancelItem:(DownloadItem *)item {
    __weak typeof(self) weakSelf = self;
    [item.download cancel:^(NSData *resumeData) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf cleanupItem:item removePartialFile:YES];
        });
    }];
}

- (void)cancelAllDownloads {
    for (DownloadItem *item in [self.items copy]) {
        [self cancelItem:item];
    }
}

+ (NSURL *)uniqueDestinationForFilename:(NSString *)filename {
    DownloadManager *manager = [self shared];
    NSString *clean = [manager sanitizedFilename:filename ?: @"indirme"];
    return [manager uniqueURLInDirectory:[self downloadsDirectory] forFilename:clean];
}

- (void)cleanupItem:(DownloadItem *)item removePartialFile:(BOOL)removeFile {
    if (![self.items containsObject:item]) return;
    [self stopObserving:item];
    [self.items removeObject:item];
    if (removeFile && item.destination) {
        [[NSFileManager defaultManager] removeItemAtURL:item.destination error:nil];
    }
    [self notifyChanged];
}

#pragma mark - Dosya adı yardımcıları

- (NSString *)sanitizedFilename:(NSString *)name {
    NSString *clean = [name stringByReplacingOccurrencesOfString:@"/" withString:@"_"];
    clean = [clean stringByReplacingOccurrencesOfString:@":" withString:@"_"];
    clean = [clean stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (clean.length == 0 || [clean isEqualToString:@"."] || [clean isEqualToString:@".."]) {
        clean = @"indirme";
    }
    return clean;
}

- (NSURL *)uniqueURLInDirectory:(NSURL *)dir forFilename:(NSString *)filename {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSURL *candidate = [dir URLByAppendingPathComponent:filename];
    if (![fm fileExistsAtPath:candidate.path]) return candidate;

    NSString *base = [filename stringByDeletingPathExtension];
    NSString *ext = [filename pathExtension];
    for (NSInteger i = 1; i < 1000; i++) {
        NSString *name = ext.length > 0
            ? [NSString stringWithFormat:@"%@ (%ld).%@", base, (long)i, ext]
            : [NSString stringWithFormat:@"%@ (%ld)", base, (long)i];
        candidate = [dir URLByAppendingPathComponent:name];
        if (![fm fileExistsAtPath:candidate.path]) return candidate;
    }
    return [dir URLByAppendingPathComponent:[NSString stringWithFormat:@"%@-%@", [[NSUUID UUID] UUIDString], filename]];
}

#pragma mark - WKDownloadDelegate

- (void)download:(WKDownload *)download
decideDestinationUsingResponse:(NSURLResponse *)response
suggestedFilename:(NSString *)suggestedFilename
completionHandler:(void (^)(NSURL * _Nullable destination))completionHandler {
    DownloadItem *item = [self itemForDownload:download];
    if (!item) {
        completionHandler(nil);
        return;
    }

    NSString *name = [self sanitizedFilename:suggestedFilename];
    NSURL *destination = [self uniqueURLInDirectory:[DownloadManager downloadsDirectory] forFilename:name];
    item.filename = destination.lastPathComponent;
    item.destination = destination;

    item.observedProgress = download.progress;
    [item.observedProgress addObserver:self
                            forKeyPath:@"fractionCompleted"
                               options:NSKeyValueObservingOptionNew
                               context:kProgressContext];

    completionHandler(destination);
    [self notifyChanged];
}

- (void)downloadDidFinish:(WKDownload *)download {
    DownloadItem *item = [self itemForDownload:download];
    if (!item) return;
    NSString *name = item.filename ?: @"dosya";
    [self cleanupItem:item removePartialFile:NO];
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:OsmanDownloadFinishedNotification
                                                            object:nil
                                                          userInfo:@{@"filename": name}];
    });
}

- (void)download:(WKDownload *)download didFailWithError:(NSError *)error resumeData:(NSData *)resumeData {
    DownloadItem *item = [self itemForDownload:download];
    if (!item) return;
    [self cleanupItem:item removePartialFile:YES];

    if (error.code != NSURLErrorCancelled) {
        NSString *message = [NSString stringWithFormat:@"İndirme başarısız: %@", error.localizedDescription];
        dispatch_async(dispatch_get_main_queue(), ^{
            [[NSNotificationCenter defaultCenter] postNotificationName:OsmanDownloadFailedNotification
                                                                object:nil
                                                              userInfo:@{@"message": message}];
        });
    }
}

#pragma mark - İlerleme (KVO)

- (void)observeValueForKeyPath:(NSString *)keyPath
                      ofObject:(id)object
                        change:(NSDictionary<NSKeyValueChangeKey,id> *)change
                       context:(void *)context {
    if (context != kProgressContext) {
        [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
        return;
    }
    NSProgress *progress = (NSProgress *)object;
    double fraction = progress.fractionCompleted;
    dispatch_async(dispatch_get_main_queue(), ^{
        for (DownloadItem *item in self.items) {
            if (item.observedProgress == progress) {
                if (fraction - item.lastNotified >= 0.01 || fraction >= 1.0) {
                    item.progress = fraction;
                    item.lastNotified = fraction;
                    [self notifyChanged];
                }
                break;
            }
        }
    });
}

#pragma mark - Biten dosyalar

- (NSArray<NSDictionary *> *)finishedFiles {
    NSURL *dir = [DownloadManager downloadsDirectory];
    NSArray<NSURLResourceKey> *keys = @[NSURLContentModificationDateKey, NSURLFileSizeKey, NSURLIsDirectoryKey];
    NSArray<NSURL *> *urls = [[NSFileManager defaultManager] contentsOfDirectoryAtURL:dir
                                                           includingPropertiesForKeys:keys
                                                                              options:NSDirectoryEnumerationSkipsHiddenFiles
                                                                                error:nil];
    NSMutableSet<NSString *> *activePaths = [NSMutableSet set];
    for (DownloadItem *item in self.items) {
        if (item.destination.path) [activePaths addObject:item.destination.path];
    }

    NSMutableArray<NSDictionary *> *result = [NSMutableArray array];
    for (NSURL *url in urls) {
        if ([activePaths containsObject:url.path]) continue;

        NSNumber *isDir = nil;
        [url getResourceValue:&isDir forKey:NSURLIsDirectoryKey error:nil];
        if (isDir.boolValue) continue;

        NSDate *date = nil;
        NSNumber *size = nil;
        [url getResourceValue:&date forKey:NSURLContentModificationDateKey error:nil];
        [url getResourceValue:&size forKey:NSURLFileSizeKey error:nil];

        [result addObject:@{
            @"name": url.lastPathComponent,
            @"url": url,
            @"size": size ?: @0,
            @"date": date ?: [NSDate dateWithTimeIntervalSince1970:0]
        }];
    }

    [result sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [b[@"date"] compare:a[@"date"]];
    }];
    return result;
}

- (void)deleteFileAtURL:(NSURL *)url {
    [[NSFileManager defaultManager] removeItemAtURL:url error:nil];
    [self notifyChanged];
}

@end
