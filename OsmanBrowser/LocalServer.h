#import <Foundation/Foundation.h>

extern NSString * const OsmanLocalServerDidChangeNotification;

// Documents/Sites klasörünü HTTP ile sunan küçük yerel sunucu.
// iOS uygulama arka plana geçince sunucuyu durdurur; yalnızca uygulama açıkken çalışır.
@interface LocalServer : NSObject

+ (instancetype)shared;

@property (nonatomic, readonly) BOOL running;
@property (nonatomic, readonly) uint16_t port;

// Documents/Sites (yoksa oluşturulur)
+ (NSURL *)rootDirectory;
// Wi-Fi IPv4 adresi (yoksa nil)
+ (NSString *)localIPAddress;
// Sites klasörü boşsa örnek bir index.html oluşturur
+ (void)createSampleIndexIfNeeded;

- (BOOL)startWithPort:(uint16_t)port error:(NSString **)errorMessage;
- (void)stop;

// http://192.168.x.x:8080 (Wi-Fi yoksa nil)
- (NSString *)networkAddressString;
// http://127.0.0.1:8080
- (NSString *)loopbackAddressString;

@end
