#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger, OsHereAIState) {
    OsHereAIStateSleeping = 0,  // sunucu uyuyor / ulaşılamıyor
    OsHereAIStateWaking,        // uyandırılıyor
    OsHereAIStateOnline         // hazır
};

extern NSString * const OsHereAIStateDidChangeNotification;
extern NSString * const OsHereAIMessagesDidChangeNotification;
// AI bir yanıt verdi. userInfo: @"text" (NSString), @"system" (NSNumber BOOL: sistem mesajına verilen yanıt mı)
extern NSString * const OsHereAIDidReplyNotification;

// Sohbet satırı. role: "user", "ai", "system" (uygulamanın gönderdiği), "error"
@interface AIMessage : NSObject
@property (nonatomic, copy) NSString *role;
@property (nonatomic, copy) NSString *text;
@property (nonatomic, strong) NSDate *date;
@end

// OsHere Ai sunucusuyla (Render) konuşan servis
@interface OsHereAI : NSObject

+ (instancetype)shared;

// Ayarlardan: AI tamamen açık mı / gezen buton açık mı
+ (BOOL)isEnabled;
+ (BOOL)floatingEnabled;

@property (nonatomic, readonly) OsHereAIState state;
@property (nonatomic, readonly) BOOL thinking;
@property (nonatomic, readonly) NSArray<AIMessage *> *messages;
// Son hatanın kısa teknik özeti (Ayarlar'da gösterilir)
@property (nonatomic, readonly, copy) NSString *lastErrorDetail;

// Uygulama açılırken / öne gelirken: sunucu uyuyorsa arka planda uyandırır
- (void)wakeUpIfNeeded;
- (void)wakeUpWithCompletion:(void (^)(BOOL awake))completion;

// Kullanıcının yazdığı mesaj
- (void)sendUserMessage:(NSString *)text;
// Kullanıcı arama yapınca: AI'a "sistem mesajı" olarak iletilir (kullanıcı yazmadı)
- (void)notifySearchQuery:(NSString *)query;

- (void)clearConversation;
- (NSString *)stateDescription;

@end
