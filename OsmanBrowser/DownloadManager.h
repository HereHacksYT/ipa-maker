#import <Foundation/Foundation.h>
#import <WebKit/WebKit.h>

extern NSString * const OsmanDownloadsDidChangeNotification;
extern NSString * const OsmanDownloadFinishedNotification;   // userInfo: @"filename"
extern NSString * const OsmanDownloadFailedNotification;     // userInfo: @"message"

// Devam eden bir indirme
@interface DownloadItem : NSObject
@property (nonatomic, strong) WKDownload *download;
@property (nonatomic, copy) NSString *filename;
@property (nonatomic, strong) NSURL *destination;
@property (nonatomic, assign) double progress;
@property (nonatomic, assign) double lastNotified;
@property (nonatomic, strong) NSProgress *observedProgress;
@end

@interface DownloadManager : NSObject <WKDownloadDelegate>

+ (instancetype)shared;

// Documents/Downloads (Dosyalar uygulamasında da görünür)
+ (NSURL *)downloadsDirectory;

- (NSArray<DownloadItem *> *)activeItems;
- (void)registerDownload:(WKDownload *)download;
- (void)cancelItem:(DownloadItem *)item;
- (void)cancelAllDownloads;

// Downloads klasöründe çakışmayan bir hedef adresi üretir (dosya adı temizlenir)
+ (NSURL *)uniqueDestinationForFilename:(NSString *)filename;

// Biten dosyalar, en yeni en üstte: @{@"name", @"url", @"size", @"date"}
- (NSArray<NSDictionary *> *)finishedFiles;
- (void)deleteFileAtURL:(NSURL *)url;

@end
