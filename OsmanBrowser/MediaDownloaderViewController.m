#import "MediaDownloaderViewController.h"
#import "DownloadManager.h"
#import <AVFoundation/AVFoundation.h>
#import <ImageIO/ImageIO.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static NSString * const kMobileUA = @"Mozilla/5.0 (iPhone; CPU iPhone OS 15_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/15.0 Mobile/15E148 Safari/604.1";

// Görseli bellek dostu şekilde küçültür
static UIImage *DownsampledImage(NSData *data, CGFloat maxPixel) {
    CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
    if (!source) return nil;
    NSDictionary *options = @{
        (id)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
        (id)kCGImageSourceCreateThumbnailWithTransform: @YES,
        (id)kCGImageSourceShouldCacheImmediately: @YES,
        (id)kCGImageSourceThumbnailMaxPixelSize: @(maxPixel)
    };
    CGImageRef cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)options);
    CFRelease(source);
    if (!cgImage) return nil;
    UIImage *image = [UIImage imageWithCGImage:cgImage];
    CGImageRelease(cgImage);
    return image;
}

#pragma mark - Hücre

@interface MediaCell : UICollectionViewCell
@property (nonatomic, strong) UIImageView *thumbView;
@property (nonatomic, strong) UIImageView *checkView;
@property (nonatomic, strong) UIImageView *playView;
@property (nonatomic, strong) UILabel *badgeLabel;
@property (nonatomic, copy) NSString *representedKey;
@end

@implementation MediaCell

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.contentView.backgroundColor = [UIColor secondarySystemBackgroundColor];
        self.contentView.layer.cornerRadius = 10.0;
        self.contentView.clipsToBounds = YES;

        _thumbView = [[UIImageView alloc] initWithFrame:self.contentView.bounds];
        _thumbView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _thumbView.contentMode = UIViewContentModeScaleAspectFill;
        _thumbView.clipsToBounds = YES;
        [self.contentView addSubview:_thumbView];

        _playView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"play.circle.fill"]];
        _playView.tintColor = [UIColor colorWithWhite:1.0 alpha:0.92];
        _playView.translatesAutoresizingMaskIntoConstraints = NO;
        _playView.hidden = YES;
        [self.contentView addSubview:_playView];

        _badgeLabel = [[UILabel alloc] init];
        _badgeLabel.translatesAutoresizingMaskIntoConstraints = NO;
        _badgeLabel.font = [UIFont systemFontOfSize:10 weight:UIFontWeightBold];
        _badgeLabel.textColor = [UIColor whiteColor];
        _badgeLabel.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.6];
        _badgeLabel.layer.cornerRadius = 4.0;
        _badgeLabel.clipsToBounds = YES;
        _badgeLabel.textAlignment = NSTextAlignmentCenter;
        [self.contentView addSubview:_badgeLabel];

        _checkView = [[UIImageView alloc] init];
        _checkView.translatesAutoresizingMaskIntoConstraints = NO;
        [self.contentView addSubview:_checkView];

        [NSLayoutConstraint activateConstraints:@[
            [_playView.centerXAnchor constraintEqualToAnchor:self.contentView.centerXAnchor],
            [_playView.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor],
            [_playView.widthAnchor constraintEqualToConstant:36],
            [_playView.heightAnchor constraintEqualToConstant:36],

            [_badgeLabel.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:6],
            [_badgeLabel.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-6],
            [_badgeLabel.heightAnchor constraintEqualToConstant:16],

            [_checkView.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:6],
            [_checkView.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-6],
            [_checkView.widthAnchor constraintEqualToConstant:24],
            [_checkView.heightAnchor constraintEqualToConstant:24]
        ]];
    }
    return self;
}

- (void)setSelectedState:(BOOL)selected tint:(UIColor *)tint {
    self.checkView.image = [UIImage systemImageNamed:selected ? @"checkmark.circle.fill" : @"circle"];
    self.checkView.tintColor = selected ? tint : [UIColor colorWithWhite:1.0 alpha:0.85];
    self.contentView.layer.borderWidth = selected ? 3.0 : 0.0;
    self.contentView.layer.borderColor = tint.CGColor;
}

- (void)prepareForReuse {
    [super prepareForReuse];
    self.thumbView.image = nil;
    self.representedKey = nil;
}

@end

#pragma mark - Denetleyici

@interface MediaDownloaderViewController () <UICollectionViewDataSource, UICollectionViewDelegateFlowLayout>
@property (nonatomic, strong) NSArray<NSDictionary *> *items;
@property (nonatomic, strong) NSURL *pageURL;
@property (nonatomic, strong) NSArray<NSHTTPCookie *> *cookies;
@property (nonatomic, strong) UICollectionView *collectionView;
@property (nonatomic, strong) NSMutableIndexSet *selected;
@property (nonatomic, strong) NSCache<NSString *, UIImage *> *thumbCache;
@property (nonatomic, strong) NSMutableSet<NSString *> *loadingKeys;
@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic, strong) UIBarButtonItem *downloadItem;
@property (nonatomic, strong) UIBarButtonItem *selectAllItem;
@property (nonatomic, assign) BOOL downloading;
@end

@implementation MediaDownloaderViewController

- (instancetype)initWithItems:(NSArray<NSDictionary *> *)items
                      pageURL:(NSURL *)pageURL
                      cookies:(NSArray<NSHTTPCookie *> *)cookies {
    self = [super init];
    if (self) {
        _items = items ?: @[];
        _pageURL = pageURL;
        _cookies = cookies ?: @[];
        _selected = [NSMutableIndexSet indexSet];
        _thumbCache = [[NSCache alloc] init];
        _thumbCache.countLimit = 120;
        _loadingKeys = [NSMutableSet set];

        NSURLSessionConfiguration *config = [NSURLSessionConfiguration ephemeralSessionConfiguration];
        config.HTTPMaximumConnectionsPerHost = 4;
        config.HTTPShouldSetCookies = NO;
        config.timeoutIntervalForRequest = 30;
        _session = [NSURLSession sessionWithConfiguration:config];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Medya İndirici";
    self.view.backgroundColor = [UIColor systemBackgroundColor];

    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Kapat"
                                                                             style:UIBarButtonItemStylePlain
                                                                            target:self
                                                                            action:@selector(closeTapped)];
    self.selectAllItem = [[UIBarButtonItem alloc] initWithTitle:@"Tümünü Seç"
                                                          style:UIBarButtonItemStylePlain
                                                         target:self
                                                         action:@selector(selectAllTapped)];
    self.navigationItem.rightBarButtonItem = self.selectAllItem;

    self.downloadItem = [[UIBarButtonItem alloc] initWithTitle:@"İndir"
                                                         style:UIBarButtonItemStyleDone
                                                        target:self
                                                        action:@selector(downloadTapped)];
    UIBarButtonItem *flex = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace
                                                                          target:nil
                                                                          action:nil];
    self.toolbarItems = @[flex, self.downloadItem, flex];
    [self.navigationController setToolbarHidden:NO animated:NO];

    UICollectionViewFlowLayout *layout = [[UICollectionViewFlowLayout alloc] init];
    layout.minimumInteritemSpacing = 8;
    layout.minimumLineSpacing = 8;
    layout.sectionInset = UIEdgeInsetsMake(10, 10, 10, 10);

    self.collectionView = [[UICollectionView alloc] initWithFrame:self.view.bounds collectionViewLayout:layout];
    self.collectionView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.collectionView.backgroundColor = [UIColor clearColor];
    self.collectionView.dataSource = self;
    self.collectionView.delegate = self;
    [self.collectionView registerClass:[MediaCell class] forCellWithReuseIdentifier:@"MediaCell"];
    [self.view addSubview:self.collectionView];

    if (self.items.count == 0) {
        UILabel *empty = [[UILabel alloc] init];
        empty.text = @"Bu sayfada indirilebilir görsel veya video bulunamadı.";
        empty.textAlignment = NSTextAlignmentCenter;
        empty.numberOfLines = 0;
        empty.textColor = [UIColor secondaryLabelColor];
        self.collectionView.backgroundView = empty;
        self.selectAllItem.enabled = NO;
    }
    [self updateDownloadButton];
}

#pragma mark - Eylemler

- (void)closeTapped {
    [self.session invalidateAndCancel];
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)selectAllTapped {
    if (self.downloading) return;
    BOOL allSelected = (self.selected.count == self.items.count);
    [self.selected removeAllIndexes];
    if (!allSelected) {
        [self.selected addIndexesInRange:NSMakeRange(0, self.items.count)];
    }
    self.selectAllItem.title = allSelected ? @"Tümünü Seç" : @"Seçimi Kaldır";
    [self.collectionView reloadData];
    [self updateDownloadButton];
}

- (void)updateDownloadButton {
    NSUInteger count = self.selected.count;
    self.downloadItem.title = count > 0 ? [NSString stringWithFormat:@"İndir (%lu)", (unsigned long)count] : @"İndir";
    self.downloadItem.enabled = (count > 0 && !self.downloading);
}

#pragma mark - İstek yardımcıları

- (NSArray<NSHTTPCookie *> *)cookiesMatchingURL:(NSURL *)url {
    NSString *host = url.host.lowercaseString;
    BOOL secure = [url.scheme.lowercaseString isEqualToString:@"https"];
    NSString *path = url.path.length > 0 ? url.path : @"/";

    NSMutableArray<NSHTTPCookie *> *matching = [NSMutableArray array];
    for (NSHTTPCookie *cookie in self.cookies) {
        NSString *domain = cookie.domain.lowercaseString;
        if ([domain hasPrefix:@"."]) domain = [domain substringFromIndex:1];
        BOOL hostMatches = [host isEqualToString:domain] || [host hasSuffix:[@"." stringByAppendingString:domain]];
        BOOL pathMatches = [path hasPrefix:cookie.path ?: @"/"];
        BOOL secureOK = !cookie.isSecure || secure;
        if (hostMatches && pathMatches && secureOK) {
            [matching addObject:cookie];
        }
    }
    return matching;
}

- (NSDictionary<NSString *, NSString *> *)headersForURL:(NSURL *)url {
    NSMutableDictionary<NSString *, NSString *> *headers = [NSMutableDictionary dictionary];
    headers[@"User-Agent"] = kMobileUA;
    if (self.pageURL.absoluteString.length > 0) {
        headers[@"Referer"] = self.pageURL.absoluteString;
    }
    NSArray<NSHTTPCookie *> *matching = [self cookiesMatchingURL:url];
    if (matching.count > 0) {
        NSString *cookieHeader = [NSHTTPCookie requestHeaderFieldsWithCookies:matching][@"Cookie"];
        if (cookieHeader) headers[@"Cookie"] = cookieHeader;
    }
    return headers;
}

- (NSURLRequest *)requestForURL:(NSURL *)url {
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    [[self headersForURL:url] enumerateKeysAndObjectsUsingBlock:^(NSString *key, NSString *value, BOOL *stop) {
        [request setValue:value forHTTPHeaderField:key];
    }];
    return request;
}

#pragma mark - Thumbnail yükleme

- (NSString *)thumbnailURLStringForItem:(NSDictionary *)item {
    id thumb = item[@"thumb"];
    if ([thumb isKindOfClass:[NSString class]] && [(NSString *)thumb length] > 0) {
        return thumb;
    }
    if ([item[@"type"] isEqualToString:@"image"]) {
        return item[@"url"];
    }
    return nil;
}

- (void)setThumbnail:(UIImage *)image forKey:(NSString *)key {
    [self.thumbCache setObject:image forKey:key];
    for (MediaCell *cell in self.collectionView.visibleCells) {
        if ([cell isKindOfClass:[MediaCell class]] && [cell.representedKey isEqualToString:key]) {
            cell.thumbView.image = image;
        }
    }
}

- (void)loadThumbnailForItem:(NSDictionary *)item key:(NSString *)key {
    if ([self.loadingKeys containsObject:key]) return;
    [self.loadingKeys addObject:key];

    NSString *thumbString = [self thumbnailURLStringForItem:item];
    if (thumbString) {
        NSURL *thumbURL = [NSURL URLWithString:thumbString];
        if (thumbURL) {
            __weak typeof(self) weakSelf = self;
            [[self.session dataTaskWithRequest:[self requestForURL:thumbURL]
                             completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
                UIImage *image = data ? DownsampledImage(data, 360) : nil;
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (image) [weakSelf setThumbnail:image forKey:key];
                });
            }] resume];
            return;
        }
    }

    // Poster yoksa videodan bir kare yakala
    if ([item[@"type"] isEqualToString:@"video"]) {
        NSURL *videoURL = [NSURL URLWithString:item[@"url"]];
        if (!videoURL) return;

        NSDictionary *options = @{ @"AVURLAssetHTTPHeaderFieldsKey": [self headersForURL:videoURL] };
        AVURLAsset *asset = [AVURLAsset URLAssetWithURL:videoURL options:options];
        AVAssetImageGenerator *generator = [AVAssetImageGenerator assetImageGeneratorWithAsset:asset];
        generator.appliesPreferredTrackTransform = YES;
        generator.maximumSize = CGSizeMake(360, 360);

        __weak typeof(self) weakSelf = self;
        NSValue *time = [NSValue valueWithCMTime:CMTimeMakeWithSeconds(1.0, 600)];
        [generator generateCGImagesAsynchronouslyForTimes:@[time]
                                        completionHandler:^(CMTime requested, CGImageRef cgImage, CMTime actual, AVAssetImageGeneratorResult result, NSError *error) {
            UIImage *image = (result == AVAssetImageGeneratorSucceeded && cgImage) ? [UIImage imageWithCGImage:cgImage] : nil;
            dispatch_async(dispatch_get_main_queue(), ^{
                if (image) [weakSelf setThumbnail:image forKey:key];
                (void)generator; // işlem bitene kadar canlı tut
            });
        }];
    }
}

#pragma mark - UICollectionViewDataSource

- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section {
    return self.items.count;
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath {
    MediaCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"MediaCell" forIndexPath:indexPath];
    NSDictionary *item = self.items[indexPath.item];
    BOOL isVideo = [item[@"type"] isEqualToString:@"video"];

    NSString *key = item[@"url"];
    cell.representedKey = key;
    cell.playView.hidden = !isVideo;

    NSInteger w = [item[@"w"] integerValue];
    NSInteger h = [item[@"h"] integerValue];
    if (isVideo) {
        cell.badgeLabel.text = @"  VİDEO  ";
    } else if (w > 0 && h > 0) {
        cell.badgeLabel.text = [NSString stringWithFormat:@"  %ld×%ld  ", (long)w, (long)h];
    } else {
        cell.badgeLabel.text = @"  GÖRSEL  ";
    }

    UIImage *cached = [self.thumbCache objectForKey:key];
    if (cached) {
        cell.thumbView.image = cached;
    } else {
        cell.thumbView.image = [UIImage systemImageNamed:isVideo ? @"film" : @"photo"];
        cell.thumbView.contentMode = UIViewContentModeScaleAspectFill;
        [self loadThumbnailForItem:item key:key];
    }

    [cell setSelectedState:[self.selected containsIndex:indexPath.item] tint:self.view.tintColor];
    return cell;
}

#pragma mark - UICollectionViewDelegateFlowLayout

- (CGSize)collectionView:(UICollectionView *)collectionView layout:(UICollectionViewLayout *)collectionViewLayout sizeForItemAtIndexPath:(NSIndexPath *)indexPath {
    CGFloat width = floor((collectionView.bounds.size.width - 10 * 2 - 8 * 2) / 3.0);
    return CGSizeMake(MAX(width, 80), MAX(width, 80));
}

- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
    if (self.downloading) return;
    if ([self.selected containsIndex:indexPath.item]) {
        [self.selected removeIndex:indexPath.item];
    } else {
        [self.selected addIndex:indexPath.item];
    }
    self.selectAllItem.title = (self.selected.count == self.items.count) ? @"Seçimi Kaldır" : @"Tümünü Seç";
    [collectionView reloadItemsAtIndexPaths:@[indexPath]];
    [self updateDownloadButton];
}

#pragma mark - İndirme

- (NSString *)filenameForURL:(NSURL *)url response:(NSURLResponse *)response type:(NSString *)type {
    NSString *name = [url.lastPathComponent stringByRemovingPercentEncoding] ?: url.lastPathComponent;
    if (name.length == 0 || [name isEqualToString:@"/"]) {
        name = [type isEqualToString:@"video"] ? @"video" : @"gorsel";
    }
    if (name.pathExtension.length == 0) {
        NSString *ext = nil;
        if (response.MIMEType.length > 0) {
            UTType *utType = [UTType typeWithMIMEType:response.MIMEType];
            ext = utType.preferredFilenameExtension;
        }
        if (ext.length == 0) {
            ext = [type isEqualToString:@"video"] ? @"mp4" : @"jpg";
        }
        name = [name stringByAppendingPathExtension:ext];
    }
    return name;
}

- (void)downloadTapped {
    if (self.downloading || self.selected.count == 0) return;
    self.downloading = YES;
    self.selectAllItem.enabled = NO;
    [self updateDownloadButton];

    NSArray<NSDictionary *> *chosen = [self.items objectsAtIndexes:self.selected];
    NSInteger total = (NSInteger)chosen.count;
    __block NSInteger done = 0;
    __block NSInteger succeeded = 0;
    dispatch_group_t group = dispatch_group_create();

    self.title = [NSString stringWithFormat:@"İndiriliyor 0/%ld", (long)total];

    for (NSDictionary *item in chosen) {
        NSURL *url = [NSURL URLWithString:item[@"url"]];
        if (!url) { done++; continue; }

        NSString *type = item[@"type"];
        dispatch_group_enter(group);
        NSURLSessionDownloadTask *task = [self.session downloadTaskWithRequest:[self requestForURL:url]
                                                             completionHandler:^(NSURL *tempURL, NSURLResponse *response, NSError *error) {
            BOOL ok = NO;
            NSInteger status = [response isKindOfClass:[NSHTTPURLResponse class]] ? ((NSHTTPURLResponse *)response).statusCode : 200;
            if (tempURL && !error && status >= 200 && status < 300) {
                NSString *name = [self filenameForURL:url response:response type:type];
                NSURL *destination = [DownloadManager uniqueDestinationForFilename:name];
                // Geçici dosya bu blok bitince silinir; burada taşımak şart
                ok = [[NSFileManager defaultManager] moveItemAtURL:tempURL toURL:destination error:nil];
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                done++;
                if (ok) succeeded++;
                self.title = [NSString stringWithFormat:@"İndiriliyor %ld/%ld", (long)done, (long)total];
                dispatch_group_leave(group);
            });
        }];
        [task resume];
    }

    dispatch_group_notify(group, dispatch_get_main_queue(), ^{
        self.downloading = NO;
        self.title = @"Medya İndirici";
        [[NSNotificationCenter defaultCenter] postNotificationName:OsmanDownloadsDidChangeNotification object:nil];

        if (succeeded > 0) {
            [[NSNotificationCenter defaultCenter] postNotificationName:OsmanDownloadFinishedNotification
                                                                object:nil
                                                              userInfo:@{@"filename": [NSString stringWithFormat:@"%ld dosya", (long)succeeded]}];
        }
        if (succeeded == total) {
            [self.session finishTasksAndInvalidate];
            [self dismissViewControllerAnimated:YES completion:nil];
        } else {
            self.selectAllItem.enabled = YES;
            [self updateDownloadButton];
            NSString *message = [NSString stringWithFormat:@"%ld dosya indirildi, %ld dosya indirilemedi (site engellemiş olabilir).",
                                 (long)succeeded, (long)(total - succeeded)];
            UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"İndirme Tamamlandı"
                                                                           message:message
                                                                    preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:@"Tamam" style:UIAlertActionStyleDefault handler:nil]];
            [self presentViewController:alert animated:YES completion:nil];
        }
    });
}

- (void)dealloc {
    [self.session invalidateAndCancel];
}

@end
