#import <UIKit/UIKit.h>

// Uygulama kilidi açıldığında gönderilir
extern NSString * const OsmanAppUnlockedNotification;
// AppDelegate kilit durumunu işledikten sonra, uygulama aktif olunca gönderilir
extern NSString * const OsmanAppActiveNotification;

// Face ID / Touch ID / cihaz şifresi ile kimlik doğrulama ve kilit ekranı
@interface AppLock : NSObject

+ (instancetype)shared;

// Kilit ekranı şu an görünüyor mu?
@property (nonatomic, readonly) BOOL locked;
// Doğrulama penceresi açık / yeni kapandı (bu sırada yaşam döngüsü olaylarını yok say)
@property (nonatomic, readonly) BOOL authenticating;

// Cihazda biyometri veya şifre var mı?
+ (BOOL)canAuthenticate;
// Ayarlardan herhangi bir kilit açık mı?
+ (BOOL)anyLockEnabled;

- (void)authenticateWithReason:(NSString *)reason completion:(void (^)(BOOL success))completion;

// Kilit ekranını gösterir ve doğrulama ister
- (void)lockWindow:(UIWindow *)window;
// Uygulama değiştiricide içeriği gizler / geri açar
- (void)showCoverInWindow:(UIWindow *)window;
- (void)hideCover;

@end
