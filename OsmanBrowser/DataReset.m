#import "DataReset.h"
#import "AppDelegate.h"
#import "HistoryManager.h"
#import "DownloadManager.h"
#import "LocalServer.h"
#import <WebKit/WebKit.h>

NSString * const OsmanDataDidResetNotification = @"OsmanBrowserDataDidReset";

@implementation DataReset

+ (void)resetEverythingWithCompletion:(void (^)(void))completion {
    NSFileManager *fm = [NSFileManager defaultManager];

    // Çalışan işlemleri durdur
    [[DownloadManager shared] cancelAllDownloads];
    [[LocalServer shared] stop];

    // Geçmiş
    [[HistoryManager shared] clearAll];

    // İndirilenler klasörü
    NSURL *downloads = [DownloadManager downloadsDirectory];
    for (NSURL *url in [fm contentsOfDirectoryAtURL:downloads includingPropertiesForKeys:nil options:0 error:nil]) {
        [fm removeItemAtURL:url error:nil];
    }

    // Geçici dosyalar ve ağ önbelleği
    for (NSString *name in [fm contentsOfDirectoryAtPath:NSTemporaryDirectory() error:nil]) {
        [fm removeItemAtPath:[NSTemporaryDirectory() stringByAppendingPathComponent:name] error:nil];
    }
    [[NSURLCache sharedURLCache] removeAllCachedResponses];

    // Tüm ayarlar: ilk kurulumdaki varsayılanlara dön
    NSString *bundleID = [[NSBundle mainBundle] bundleIdentifier];
    if (bundleID) {
        [[NSUserDefaults standardUserDefaults] removePersistentDomainForName:bundleID];
    }
    [AppDelegate registerDefaultSettings];

    // Çerezler, oturumlar, önbellek, yerel depolama
    WKWebsiteDataStore *store = [WKWebsiteDataStore defaultDataStore];
    [store removeDataOfTypes:[WKWebsiteDataStore allWebsiteDataTypes]
               modifiedSince:[NSDate dateWithTimeIntervalSince1970:0]
           completionHandler:^{
        dispatch_async(dispatch_get_main_queue(), ^{
            [[NSNotificationCenter defaultCenter] postNotificationName:OsmanDataDidResetNotification object:nil];
            if (completion) completion();
        });
    }];
}

@end
