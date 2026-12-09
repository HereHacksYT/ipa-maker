#import "LocalServer.h"
#import <sys/socket.h>
#import <netinet/in.h>
#import <arpa/inet.h>
#import <ifaddrs.h>
#import <net/if.h>
#import <unistd.h>
#import <fcntl.h>
#import <string.h>

NSString * const OsmanLocalServerDidChangeNotification = @"OsmanBrowserLocalServerDidChange";

#pragma mark - Yardımcı C fonksiyonları

static NSString *MimeTypeForPath(NSString *path) {
    static NSDictionary<NSString *, NSString *> *types = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        types = @{
            @"html": @"text/html; charset=utf-8", @"htm": @"text/html; charset=utf-8",
            @"css": @"text/css; charset=utf-8", @"js": @"application/javascript; charset=utf-8",
            @"mjs": @"application/javascript; charset=utf-8", @"json": @"application/json; charset=utf-8",
            @"txt": @"text/plain; charset=utf-8", @"xml": @"application/xml; charset=utf-8",
            @"md": @"text/plain; charset=utf-8", @"csv": @"text/csv; charset=utf-8",
            @"png": @"image/png", @"jpg": @"image/jpeg", @"jpeg": @"image/jpeg",
            @"gif": @"image/gif", @"svg": @"image/svg+xml", @"webp": @"image/webp",
            @"ico": @"image/x-icon", @"bmp": @"image/bmp",
            @"pdf": @"application/pdf", @"wasm": @"application/wasm",
            @"mp3": @"audio/mpeg", @"wav": @"audio/wav", @"ogg": @"audio/ogg", @"m4a": @"audio/mp4",
            @"mp4": @"video/mp4", @"webm": @"video/webm", @"mov": @"video/quicktime",
            @"woff": @"font/woff", @"woff2": @"font/woff2", @"ttf": @"font/ttf", @"otf": @"font/otf",
            @"glb": @"model/gltf-binary", @"gltf": @"model/gltf+json",
            @"zip": @"application/zip"
        };
    });
    NSString *type = types[path.pathExtension.lowercaseString];
    return type ?: @"application/octet-stream";
}

static BOOL SendAll(int fd, const void *bytes, size_t length) {
    const char *ptr = (const char *)bytes;
    while (length > 0) {
        ssize_t sent = send(fd, ptr, length, 0);
        if (sent <= 0) return NO;
        ptr += sent;
        length -= (size_t)sent;
    }
    return YES;
}

static NSString *HTMLEscape(NSString *s) {
    NSString *r = [s stringByReplacingOccurrencesOfString:@"&" withString:@"&amp;"];
    r = [r stringByReplacingOccurrencesOfString:@"<" withString:@"&lt;"];
    r = [r stringByReplacingOccurrencesOfString:@">" withString:@"&gt;"];
    r = [r stringByReplacingOccurrencesOfString:@"\"" withString:@"&quot;"];
    return r;
}

// Başlık + (varsa) gövde gönderir
static void SendResponse(int fd, int code, NSString *status, NSDictionary<NSString *, NSString *> *headers, NSData *body, BOOL headOnly) {
    NSMutableString *head = [NSMutableString stringWithFormat:@"HTTP/1.1 %d %@\r\n", code, status];
    for (NSString *key in headers) {
        [head appendFormat:@"%@: %@\r\n", key, headers[key]];
    }
    if (body && !headers[@"Content-Length"]) {
        [head appendFormat:@"Content-Length: %lu\r\n", (unsigned long)body.length];
    }
    [head appendString:@"Connection: close\r\nAccess-Control-Allow-Origin: *\r\nCache-Control: no-store\r\n\r\n"];

    NSData *headData = [head dataUsingEncoding:NSUTF8StringEncoding];
    if (!SendAll(fd, headData.bytes, headData.length)) return;
    if (!headOnly && body.length > 0) {
        SendAll(fd, body.bytes, body.length);
    }
}

static void SendHTML(int fd, int code, NSString *status, NSString *html, BOOL headOnly) {
    NSData *body = [html dataUsingEncoding:NSUTF8StringEncoding];
    SendResponse(fd, code, status, @{ @"Content-Type": @"text/html; charset=utf-8" }, body, headOnly);
}

static NSString *DirectoryListingHTML(NSString *dirPath, NSString *urlPath) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray<NSString *> *names = [[fm contentsOfDirectoryAtPath:dirPath error:nil]
                                  sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];

    NSMutableArray<NSString *> *dirs = [NSMutableArray array];
    NSMutableArray<NSString *> *files = [NSMutableArray array];
    for (NSString *name in names) {
        if ([name hasPrefix:@"."]) continue;
        BOOL isDir = NO;
        [fm fileExistsAtPath:[dirPath stringByAppendingPathComponent:name] isDirectory:&isDir];
        [(isDir ? dirs : files) addObject:name];
    }

    NSMutableString *html = [NSMutableString string];
    [html appendString:@"<!DOCTYPE html><html><head><meta charset=\"utf-8\">"
                       @"<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">"
                       @"<title>Dizin</title><style>"
                       @"body{font-family:-apple-system,sans-serif;max-width:720px;margin:24px auto;padding:0 16px}"
                       @"a{display:block;padding:10px 4px;border-bottom:1px solid #8884;text-decoration:none;color:#0a84ff}"
                       @"h2{word-break:break-all}</style></head><body>"];
    [html appendFormat:@"<h2>%@</h2>", HTMLEscape(urlPath)];
    if (![urlPath isEqualToString:@"/"]) {
        [html appendString:@"<a href=\"../\">&larr; Üst klasör</a>"];
    }
    for (NSString *name in dirs) {
        NSString *href = [name stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLPathAllowedCharacterSet]];
        [html appendFormat:@"<a href=\"%@/\">&#128193; %@/</a>", href ?: name, HTMLEscape(name)];
    }
    for (NSString *name in files) {
        NSString *href = [name stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLPathAllowedCharacterSet]];
        [html appendFormat:@"<a href=\"%@\">&#128196; %@</a>", href ?: name, HTMLEscape(name)];
    }
    if (dirs.count + files.count == 0) {
        [html appendString:@"<p>Bu klasör boş.</p>"];
    }
    [html appendString:@"</body></html>"];
    return html;
}

static void ServeFile(int fd, NSString *path, BOOL headOnly, NSString *rangeHeader) {
    NSDictionary *attrs = [[NSFileManager defaultManager] attributesOfItemAtPath:path error:nil];
    unsigned long long size = [attrs fileSize];
    NSString *mime = MimeTypeForPath(path);

    if (size == 0) {
        SendResponse(fd, 200, @"OK", @{ @"Content-Type": mime, @"Content-Length": @"0" }, nil, headOnly);
        return;
    }

    unsigned long long start = 0;
    unsigned long long end = size - 1;
    BOOL partial = NO;

    if (rangeHeader.length > 0 && [rangeHeader.lowercaseString hasPrefix:@"bytes="]) {
        NSString *spec = [rangeHeader substringFromIndex:6];
        NSArray<NSString *> *parts = [spec componentsSeparatedByString:@"-"];
        if (parts.count == 2) {
            NSString *a = parts[0];
            NSString *b = parts[1];
            if (a.length == 0 && b.length > 0) {
                unsigned long long n = strtoull(b.UTF8String, NULL, 10);
                if (n > size) n = size;
                start = size - n;
                end = size - 1;
                partial = YES;
            } else if (a.length > 0) {
                start = strtoull(a.UTF8String, NULL, 10);
                if (b.length > 0) {
                    unsigned long long e = strtoull(b.UTF8String, NULL, 10);
                    end = (e < size - 1) ? e : (size - 1);
                }
                partial = YES;
            }
            if (partial && (start >= size || start > end)) {
                SendResponse(fd, 416, @"Range Not Satisfiable",
                             @{ @"Content-Range": [NSString stringWithFormat:@"bytes */%llu", size],
                                @"Content-Length": @"0" }, nil, YES);
                return;
            }
        }
    }

    unsigned long long length = end - start + 1;
    NSMutableDictionary *headers = [NSMutableDictionary dictionaryWithDictionary:@{
        @"Content-Type": mime,
        @"Content-Length": [NSString stringWithFormat:@"%llu", length],
        @"Accept-Ranges": @"bytes"
    }];
    if (partial) {
        headers[@"Content-Range"] = [NSString stringWithFormat:@"bytes %llu-%llu/%llu", start, end, size];
    }
    SendResponse(fd, partial ? 206 : 200, partial ? @"Partial Content" : @"OK", headers, nil, YES);
    if (headOnly) return;

    NSFileHandle *handle = [NSFileHandle fileHandleForReadingAtPath:path];
    if (!handle) return;
    [handle seekToOffset:start error:nil];

    unsigned long long remaining = length;
    BOOL failed = NO;
    while (remaining > 0 && !failed) {
        @autoreleasepool {
            NSUInteger chunk = (NSUInteger)MIN((unsigned long long)65536, remaining);
            NSData *data = [handle readDataUpToLength:chunk error:nil];
            if (data.length == 0 || !SendAll(fd, data.bytes, data.length)) {
                failed = YES;
            } else {
                remaining -= data.length;
            }
        }
    }
    [handle closeAndReturnError:nil];
}

static void HandleClient(int fd, NSString *rootPath) {
    @autoreleasepool {
        NSMutableData *buffer = [NSMutableData data];
        NSData *separator = [@"\r\n\r\n" dataUsingEncoding:NSUTF8StringEncoding];
        char chunk[4096];

        while (buffer.length < 32768) {
            ssize_t n = recv(fd, chunk, sizeof(chunk), 0);
            if (n <= 0) break;
            [buffer appendBytes:chunk length:(NSUInteger)n];
            if ([buffer rangeOfData:separator options:0 range:NSMakeRange(0, buffer.length)].location != NSNotFound) break;
        }

        NSString *request = [[NSString alloc] initWithData:buffer encoding:NSUTF8StringEncoding];
        if (!request) request = [[NSString alloc] initWithData:buffer encoding:NSISOLatin1StringEncoding];
        if (request.length == 0) { close(fd); return; }

        NSArray<NSString *> *lines = [request componentsSeparatedByString:@"\r\n"];
        NSArray<NSString *> *first = [lines[0] componentsSeparatedByString:@" "];
        if (first.count < 2) {
            SendHTML(fd, 400, @"Bad Request", @"<h1>400 Bad Request</h1>", NO);
            close(fd);
            return;
        }

        NSString *method = first[0].uppercaseString;
        NSString *target = first[1];
        BOOL headOnly = [method isEqualToString:@"HEAD"];
        if (!headOnly && ![method isEqualToString:@"GET"]) {
            SendHTML(fd, 405, @"Method Not Allowed", @"<h1>405 Method Not Allowed</h1>", NO);
            close(fd);
            return;
        }

        NSString *rangeHeader = nil;
        for (NSUInteger i = 1; i < lines.count; i++) {
            NSString *line = lines[i];
            if (line.length == 0) break;
            NSRange colon = [line rangeOfString:@":"];
            if (colon.location == NSNotFound) continue;
            NSString *key = [[line substringToIndex:colon.location] lowercaseString];
            if ([key isEqualToString:@"range"]) {
                rangeHeader = [[line substringFromIndex:colon.location + 1]
                               stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            }
        }

        // Sorgu ve parça kısmını at, yüzde kodlamasını çöz
        NSString *path = target;
        NSRange mark = [path rangeOfString:@"?"];
        if (mark.location != NSNotFound) path = [path substringToIndex:mark.location];
        mark = [path rangeOfString:@"#"];
        if (mark.location != NSNotFound) path = [path substringToIndex:mark.location];

        NSString *decoded = [path stringByRemovingPercentEncoding] ?: path;
        if (![decoded hasPrefix:@"/"]) decoded = [@"/" stringByAppendingString:decoded];

        for (NSString *component in [decoded componentsSeparatedByString:@"/"]) {
            if ([component isEqualToString:@".."]) {
                SendHTML(fd, 403, @"Forbidden", @"<h1>403 Forbidden</h1>", headOnly);
                close(fd);
                return;
            }
        }

        NSString *rootStd = [rootPath stringByStandardizingPath];
        NSString *fullStd = [[rootPath stringByAppendingString:decoded] stringByStandardizingPath];
        if (![fullStd hasPrefix:rootStd]) {
            SendHTML(fd, 403, @"Forbidden", @"<h1>403 Forbidden</h1>", headOnly);
            close(fd);
            return;
        }

        NSFileManager *fm = [NSFileManager defaultManager];
        BOOL isDir = NO;
        if (![fm fileExistsAtPath:fullStd isDirectory:&isDir]) {
            SendHTML(fd, 404, @"Not Found",
                     [NSString stringWithFormat:@"<h1>404 Bulunamadı</h1><p>%@</p>", HTMLEscape(decoded)], headOnly);
            close(fd);
            return;
        }

        if (isDir) {
            if (![decoded hasSuffix:@"/"]) {
                NSString *location = [path stringByAppendingString:@"/"];
                SendResponse(fd, 301, @"Moved Permanently", @{ @"Location": location, @"Content-Length": @"0" }, nil, YES);
                close(fd);
                return;
            }
            NSString *indexPath = nil;
            for (NSString *name in @[@"index.html", @"index.htm"]) {
                NSString *candidate = [fullStd stringByAppendingPathComponent:name];
                if ([fm fileExistsAtPath:candidate]) { indexPath = candidate; break; }
            }
            if (indexPath) {
                ServeFile(fd, indexPath, headOnly, rangeHeader);
            } else {
                SendHTML(fd, 200, @"OK", DirectoryListingHTML(fullStd, decoded), headOnly);
            }
        } else {
            ServeFile(fd, fullStd, headOnly, rangeHeader);
        }

        close(fd);
    }
}

#pragma mark - LocalServer

@interface LocalServer ()
@property (nonatomic, assign) BOOL running;
@property (nonatomic, assign) uint16_t port;
@property (nonatomic, strong) dispatch_source_t acceptSource;
@property (nonatomic, strong) dispatch_queue_t acceptQueue;
@property (nonatomic, strong) dispatch_queue_t clientQueue;
@end

@implementation LocalServer

+ (instancetype)shared {
    static LocalServer *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[LocalServer alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _acceptQueue = dispatch_queue_create("com.osmanburda.osmanbrowser.server.accept", DISPATCH_QUEUE_SERIAL);
        _clientQueue = dispatch_queue_create("com.osmanburda.osmanbrowser.server.clients", DISPATCH_QUEUE_CONCURRENT);
    }
    return self;
}

+ (NSURL *)rootDirectory {
    NSURL *docs = [[[NSFileManager defaultManager] URLsForDirectory:NSDocumentDirectory
                                                          inDomains:NSUserDomainMask] firstObject];
    NSURL *dir = [docs URLByAppendingPathComponent:@"Sites" isDirectory:YES];
    [[NSFileManager defaultManager] createDirectoryAtURL:dir
                             withIntermediateDirectories:YES
                                              attributes:nil
                                                   error:nil];
    return dir;
}

+ (void)createSampleIndexIfNeeded {
    NSURL *root = [self rootDirectory];
    NSArray *contents = [[NSFileManager defaultManager] contentsOfDirectoryAtURL:root
                                                      includingPropertiesForKeys:nil
                                                                         options:NSDirectoryEnumerationSkipsHiddenFiles
                                                                           error:nil];
    if (contents.count > 0) return;

    NSString *html =
        @"<!DOCTYPE html><html><head><meta charset=\"utf-8\">"
        @"<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">"
        @"<title>OsmanBrowser Yerel Sunucu</title>"
        @"<style>body{font-family:-apple-system,sans-serif;background:#0b0b0d;color:#f2f2f7;"
        @"display:flex;align-items:center;justify-content:center;height:100vh;margin:0;text-align:center}"
        @"h1{font-size:26px}p{color:#98989f}</style></head>"
        @"<body><div><h1>&#9989; Yerel sunucu çalışıyor</h1>"
        @"<p>Kendi <b>index.html</b> dosyanı Dosyalar &rsaquo; OsmanBrowser &rsaquo; Sites klasörüne at.</p></div></body></html>";
    [html writeToURL:[root URLByAppendingPathComponent:@"index.html"]
          atomically:YES
            encoding:NSUTF8StringEncoding
               error:nil];
}

+ (NSString *)localIPAddress {
    struct ifaddrs *interfaces = NULL;
    NSString *wifi = nil;
    NSString *other = nil;

    if (getifaddrs(&interfaces) == 0) {
        for (struct ifaddrs *p = interfaces; p != NULL; p = p->ifa_next) {
            if (!p->ifa_addr || p->ifa_addr->sa_family != AF_INET) continue;
            if (!(p->ifa_flags & IFF_UP) || (p->ifa_flags & IFF_LOOPBACK)) continue;

            char buf[INET_ADDRSTRLEN];
            struct sockaddr_in *sin = (struct sockaddr_in *)p->ifa_addr;
            if (!inet_ntop(AF_INET, &sin->sin_addr, buf, sizeof(buf))) continue;

            NSString *name = [NSString stringWithUTF8String:p->ifa_name];
            NSString *ip = [NSString stringWithUTF8String:buf];
            if ([name isEqualToString:@"en0"]) {
                wifi = ip;
            } else if (!other && ([name hasPrefix:@"en"] || [name hasPrefix:@"bridge"])) {
                other = ip;
            }
        }
        freeifaddrs(interfaces);
    }
    return wifi ?: other;
}

- (void)postChange {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:OsmanLocalServerDidChangeNotification object:nil];
    });
}

- (BOOL)startWithPort:(uint16_t)port error:(NSString **)errorMessage {
    if (self.running) {
        [self stop];
    }
    [LocalServer createSampleIndexIfNeeded];

    int listenFD = socket(AF_INET, SOCK_STREAM, 0);
    if (listenFD < 0) {
        if (errorMessage) *errorMessage = @"Soket oluşturulamadı.";
        return NO;
    }

    int yes = 1;
    setsockopt(listenFD, SOL_SOCKET, SO_REUSEADDR, &yes, sizeof(yes));
    setsockopt(listenFD, SOL_SOCKET, SO_NOSIGPIPE, &yes, sizeof(yes));

    struct sockaddr_in addr;
    memset(&addr, 0, sizeof(addr));
    addr.sin_len = sizeof(addr);
    addr.sin_family = AF_INET;
    addr.sin_port = htons(port);
    addr.sin_addr.s_addr = htonl(INADDR_ANY);

    if (bind(listenFD, (struct sockaddr *)&addr, sizeof(addr)) < 0) {
        close(listenFD);
        if (errorMessage) *errorMessage = [NSString stringWithFormat:@"%u numaralı port kullanılıyor olabilir. Başka bir port dene.", port];
        return NO;
    }
    if (listen(listenFD, 32) < 0) {
        close(listenFD);
        if (errorMessage) *errorMessage = @"Dinleme başlatılamadı.";
        return NO;
    }
    fcntl(listenFD, F_SETFL, fcntl(listenFD, F_GETFL, 0) | O_NONBLOCK);

    dispatch_source_t source = dispatch_source_create(DISPATCH_SOURCE_TYPE_READ, (uintptr_t)listenFD, 0, self.acceptQueue);
    dispatch_queue_t clients = self.clientQueue;

    dispatch_source_set_event_handler(source, ^{
        while (1) {
            struct sockaddr_in clientAddr;
            socklen_t clientLen = sizeof(clientAddr);
            int clientFD = accept(listenFD, (struct sockaddr *)&clientAddr, &clientLen);
            if (clientFD < 0) break;

            // Kabul edilen soket dinleyiciden O_NONBLOCK devralabilir; bloklayıcı yap
            fcntl(clientFD, F_SETFL, fcntl(clientFD, F_GETFL, 0) & ~O_NONBLOCK);
            int one = 1;
            setsockopt(clientFD, SOL_SOCKET, SO_NOSIGPIPE, &one, sizeof(one));
            struct timeval timeout = { 10, 0 };
            setsockopt(clientFD, SOL_SOCKET, SO_RCVTIMEO, &timeout, sizeof(timeout));
            setsockopt(clientFD, SOL_SOCKET, SO_SNDTIMEO, &timeout, sizeof(timeout));

            dispatch_async(clients, ^{
                HandleClient(clientFD, [LocalServer rootDirectory].path);
            });
        }
    });
    dispatch_source_set_cancel_handler(source, ^{
        close(listenFD);
    });
    dispatch_resume(source);

    self.acceptSource = source;
    self.port = port;
    self.running = YES;
    [self postChange];
    return YES;
}

- (void)stop {
    if (self.acceptSource) {
        dispatch_source_cancel(self.acceptSource);
        self.acceptSource = nil;
    }
    self.running = NO;
    [self postChange];
}

- (NSString *)networkAddressString {
    NSString *ip = [LocalServer localIPAddress];
    if (!ip) return nil;
    return [NSString stringWithFormat:@"http://%@:%u", ip, self.port];
}

- (NSString *)loopbackAddressString {
    return [NSString stringWithFormat:@"http://127.0.0.1:%u", self.port];
}

@end
