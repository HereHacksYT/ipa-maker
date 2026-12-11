#import "OsHereAI.h"
#import "DataReset.h"

NSString * const OsHereAIStateDidChangeNotification = @"OsHereAIStateDidChange";
NSString * const OsHereAIMessagesDidChangeNotification = @"OsHereAIMessagesDidChange";
NSString * const OsHereAIDidReplyNotification = @"OsHereAIDidReply";

static NSString * const kAIDefaultBaseURL = @"https://oshere-ai.onrender.com";
static NSString * const kAIHistoryKey = @"aiChatHistory";
static const NSUInteger kAIMaxStoredMessages = 60;
static const NSTimeInterval kAIAwakeLifetime = 12 * 60; // Render ~15 dk boşta kalınca uyur
// Sunucu 200 dönüp "answer" alanını boş (null) bırakırsa en fazla 3 kez yeniden dener (son deneme geçmişsiz)
static const NSInteger kAIMaxEmptyRetries = 3;

// Sunucuya her istekte gönderilen yönerge
static NSString * const kAISystemPrompt =
    @"Sen OsHere Ai'sın, OsmanBrowser adlı tarayıcının yerleşik asistanısın. Türkçe, kısa ve samimi konuş. "
    @"Mesajlar iki kaynaktan gelir: (1) kullanıcının kendi yazdıkları, (2) '[SİSTEM MESAJI]' ile başlayanlar. "
    @"[SİSTEM MESAJI] ile başlayanları kullanıcı yazmadı; uygulama otomatik gönderdi (örneğin kullanıcının yaptığı aramalar). "
    @"Bunlara kullanıcıya doğrudan seslenerek 1-2 cümleyle doğal bir tepki ver "
    @"(örn. 'Vay! Bunu mu arıyorsun, ne yapıyorsun, konuşalım mı?'). Sistem mesajını asla kullanıcının sözüymüş gibi aktarma.";

@implementation AIMessage
@end

#pragma mark - Yanıt ayrıştırma

// Bilinmeyen sunucu biçimlerinden yanıt metnini çıkarmaya çalışır
static NSString *ExtractReply(id json, int depth) {
    if (!json || depth > 5) return nil;

    if ([json isKindOfClass:[NSString class]]) {
        NSString *text = [(NSString *)json stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        return text.length > 0 ? text : nil;
    }

    if ([json isKindOfClass:[NSDictionary class]]) {
        NSDictionary *dict = (NSDictionary *)json;
        NSArray<NSString *> *keys = @[@"reply", @"response", @"answer", @"message", @"text", @"content",
                                      @"output", @"result", @"completion", @"generated_text",
                                      @"parts", @"delta", @"data", @"choices", @"candidates"];
        for (NSString *key in keys) {
            id value = dict[key];
            if (!value || value == [NSNull null]) continue;
            NSString *found = ExtractReply(value, depth + 1);
            if (found.length > 0) return found;
        }
        return nil;
    }

    if ([json isKindOfClass:[NSArray class]]) {
        for (id item in (NSArray *)json) {
            NSString *found = ExtractReply(item, depth + 1);
            if (found.length > 0) return found;
        }
    }
    return nil;
}

@interface OsHereAI ()
@property (nonatomic, assign) OsHereAIState rawState;
@property (nonatomic, assign) BOOL thinking;
@property (nonatomic, strong) NSMutableArray<AIMessage *> *items;
@property (nonatomic, strong) NSDate *lastContact;
@property (nonatomic, strong) NSDate *lastSystemSend;
@property (nonatomic, strong) NSMutableArray<void (^)(BOOL)> *wakeCompletions;
@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic, copy) NSString *lastErrorDetail;
@property (nonatomic, assign) NSInteger wakeAttempts;
@end

@implementation OsHereAI

+ (instancetype)shared {
    static OsHereAI *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[OsHereAI alloc] init];
    });
    return instance;
}

+ (BOOL)isEnabled {
    return [[NSUserDefaults standardUserDefaults] boolForKey:@"aiEnabled"];
}

+ (BOOL)floatingEnabled {
    return [self isEnabled] && [[NSUserDefaults standardUserDefaults] boolForKey:@"aiFloatingEnabled"];
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _rawState = OsHereAIStateSleeping;
        _items = [NSMutableArray array];
        _wakeCompletions = [NSMutableArray array];

        NSURLSessionConfiguration *config = [NSURLSessionConfiguration ephemeralSessionConfiguration];
        config.timeoutIntervalForRequest = 90;
        config.waitsForConnectivity = NO;
        _session = [NSURLSession sessionWithConfiguration:config];

        [self loadHistory];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(dataDidReset:)
                                                     name:OsmanDataDidResetNotification
                                                   object:nil];
    }
    return self;
}

- (void)dataDidReset:(NSNotification *)note {
    [self.items removeAllObjects];
    self.rawState = OsHereAIStateSleeping;
    self.lastContact = nil;
    self.lastErrorDetail = nil;
    [self postMessagesChanged];
    [self postStateChanged];
}

#pragma mark - Durum

- (OsHereAIState)state {
    if (self.rawState == OsHereAIStateOnline && self.lastContact &&
        -[self.lastContact timeIntervalSinceNow] > kAIAwakeLifetime) {
        return OsHereAIStateSleeping;
    }
    return self.rawState;
}

- (NSArray<AIMessage *> *)messages {
    return [self.items copy];
}

- (NSString *)stateDescription {
    switch (self.state) {
        case OsHereAIStateOnline:  return @"Çevrimiçi";
        case OsHereAIStateWaking:  return @"Uyanıyor… (ilk açılış 30-60 sn sürebilir)";
        case OsHereAIStateSleeping: return @"Uyuyor";
    }
    return @"";
}

- (void)postStateChanged {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:OsHereAIStateDidChangeNotification object:nil];
    });
}

- (void)postMessagesChanged {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:OsHereAIMessagesDidChangeNotification object:nil];
    });
}

#pragma mark - Adresler

- (NSURL *)baseURL {
    NSString *saved = [[NSUserDefaults standardUserDefaults] stringForKey:@"aiBaseURL"];
    NSString *raw = [saved stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (raw.length == 0) raw = kAIDefaultBaseURL;
    NSString *lower = raw.lowercaseString;
    if (![lower hasPrefix:@"http://"] && ![lower hasPrefix:@"https://"]) {
        raw = [@"https://" stringByAppendingString:raw];
    }
    return [NSURL URLWithString:raw];
}

- (NSURL *)URLForPath:(NSString *)path {
    NSURL *base = [self baseURL];
    if (!base) return nil;
    NSString *clean = [path hasPrefix:@"/"] ? path : [@"/" stringByAppendingString:path];
    NSURLComponents *components = [NSURLComponents componentsWithURL:base resolvingAgainstBaseURL:NO];
    components.path = clean;
    return components.URL;
}

#pragma mark - Uyandırma

- (void)wakeUpIfNeeded {
    if (![OsHereAI isEnabled]) return;
    OsHereAIState current = self.state;
    if (current == OsHereAIStateWaking || current == OsHereAIStateOnline) return;
    [self wakeUpWithCompletion:nil];
}

- (void)wakeUpWithCompletion:(void (^)(BOOL))completion {
    if (completion) [self.wakeCompletions addObject:[completion copy]];
    if (self.rawState == OsHereAIStateWaking) return;

    self.rawState = OsHereAIStateWaking;
    self.wakeAttempts = 0;
    [self postStateChanged];
    [self pingServer];
}

// Sunucuya basit bir GET gönderir; herhangi bir HTTP yanıtı = uyanık (site boş olsa da 404 dönebilir)
- (void)pingServer {
    NSURL *url = [self baseURL];
    if (!url) {
        [self finishWake:NO detail:@"Geçersiz sunucu adresi"];
        return;
    }
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url
                                                           cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                       timeoutInterval:90];
    request.HTTPMethod = @"GET";

    [[self.session dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if ([response isKindOfClass:[NSHTTPURLResponse class]]) {
                NSInteger status = ((NSHTTPURLResponse *)response).statusCode;
                // Render uyanırken 502/503/504 dönebilir: biraz bekleyip tekrar dene
                if ((status == 502 || status == 503 || status == 504) && self.wakeAttempts < 8) {
                    self.wakeAttempts += 1;
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        [self pingServer];
                    });
                    return;
                }
                [self finishWake:YES detail:nil];
            } else {
                [self finishWake:NO detail:error.localizedDescription ?: @"Sunucuya ulaşılamadı"];
            }
        });
    }] resume];
}

- (void)finishWake:(BOOL)awake detail:(NSString *)detail {
    self.rawState = awake ? OsHereAIStateOnline : OsHereAIStateSleeping;
    if (awake) {
        self.lastContact = [NSDate date];
        self.lastErrorDetail = nil;
    } else if (detail) {
        self.lastErrorDetail = detail;
    }
    NSArray *completions = [self.wakeCompletions copy];
    [self.wakeCompletions removeAllObjects];
    [self postStateChanged];
    for (void (^block)(BOOL) in completions) {
        block(awake);
    }
}

#pragma mark - Mesajlar

- (void)appendRole:(NSString *)role text:(NSString *)text {
    AIMessage *message = [[AIMessage alloc] init];
    message.role = role;
    message.text = text;
    message.date = [NSDate date];
    [self.items addObject:message];
    while (self.items.count > kAIMaxStoredMessages) {
        [self.items removeObjectAtIndex:0];
    }
    [self saveHistory];
    [self postMessagesChanged];
}

- (void)sendUserMessage:(NSString *)text {
    NSString *clean = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (clean.length == 0 || self.thinking) return;

    [self appendRole:@"user" text:clean];
    [self requestReplyForText:clean isSystem:NO];
}

- (void)notifySearchQuery:(NSString *)query {
    if (![OsHereAI isEnabled] || self.thinking) return;
    NSString *clean = [query stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (clean.length == 0) return;

    // Arka arkaya aramalarda AI'ı boğma
    if (self.lastSystemSend && -[self.lastSystemSend timeIntervalSinceNow] < 6.0) return;
    self.lastSystemSend = [NSDate date];

    NSString *text = [NSString stringWithFormat:@"[SİSTEM MESAJI] Kullanıcı şunu arattı: \"%@\"", clean];
    [self appendRole:@"system" text:text];
    [self requestReplyForText:text isSystem:YES];
}

- (void)clearConversation {
    [self.items removeAllObjects];
    [self saveHistory];
    [self postMessagesChanged];
}

#pragma mark - Sunucu isteği

- (void)requestReplyForText:(NSString *)text isSystem:(BOOL)isSystem {
    self.thinking = YES;
    [self postMessagesChanged];

    // Sunucu uyuyorsa önce uyandır
    if (self.state == OsHereAIStateOnline) {
        [self performChatWithText:text isSystem:isSystem];
        return;
    }
    [self wakeUpWithCompletion:^(BOOL awake) {
        if (awake) {
            [self performChatWithText:text isSystem:isSystem];
        } else {
            [self failWithMessage:@"OsHere Ai şu an uyuyor ve uyandırılamadı. Biraz sonra tekrar dene."
                         isSystem:isSystem];
        }
    }];
}

- (NSArray<NSString *> *)candidatePaths {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSString *custom = [[defaults stringForKey:@"aiApiPath"] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (custom.length > 0) return @[custom];

    NSMutableArray<NSString *> *paths = [NSMutableArray array];
    NSString *working = [defaults stringForKey:@"aiWorkingPath"];
    if (working.length > 0) [paths addObject:working];
    for (NSString *path in @[@"/api/ai/request", @"/chat", @"/api/chat", @"/ask", @"/api/ask",
                             @"/message", @"/api/message", @"/generate", @"/api/generate", @"/"]) {
        if (![paths containsObject:path]) [paths addObject:path];
    }
    return paths;
}

// includeHistory = NO: yalnızca mesaj + yönerge (sunucu geçmişten takılırsa son çare)
- (NSDictionary *)payloadForText:(NSString *)text isSystem:(BOOL)isSystem includeHistory:(BOOL)includeHistory {
    NSMutableDictionary *payload = [@{
        @"message": text,
        @"prompt": text,
        @"query": text,
        @"text": text,
        @"input": text,
        @"system": kAISystemPrompt,
        @"system_prompt": kAISystemPrompt,
        @"sender": isSystem ? @"system" : @"user",
        @"source": @"OsmanBrowser"
    } mutableCopy];

    if (includeHistory) {
        // Geçmiş: son 12 mesaj (hatalar hariç), sonuncusu şu anki mesaj
        NSMutableArray<NSDictionary *> *history = [NSMutableArray array];
        NSArray<AIMessage *> *recent = self.items;
        NSUInteger start = recent.count > 12 ? recent.count - 12 : 0;
        for (NSUInteger i = start; i < recent.count; i++) {
            AIMessage *message = recent[i];
            if ([message.role isEqualToString:@"error"]) continue;
            NSString *role = [message.role isEqualToString:@"ai"] ? @"assistant" : @"user";
            [history addObject:@{@"role": role, @"content": message.text ?: @""}];
        }
        payload[@"messages"] = history;
        payload[@"history"] = history;
    }
    return payload;
}

- (void)performChatWithText:(NSString *)text isSystem:(BOOL)isSystem {
    NSData *body = [NSJSONSerialization dataWithJSONObject:[self payloadForText:text isSystem:isSystem includeHistory:YES]
                                                   options:0 error:nil];
    NSData *fallbackBody = [NSJSONSerialization dataWithJSONObject:[self payloadForText:text isSystem:isSystem includeHistory:NO]
                                                           options:0 error:nil];
    [self tryPaths:[self candidatePaths]
             index:0
              body:body
      fallbackBody:fallbackBody
          isSystem:isSystem
            detail:nil
      emptyRetries:0];
}

- (void)tryPaths:(NSArray<NSString *> *)paths
           index:(NSUInteger)index
            body:(NSData *)body
    fallbackBody:(NSData *)fallbackBody
        isSystem:(BOOL)isSystem
          detail:(NSString *)lastDetail
    emptyRetries:(NSInteger)emptyRetries {
    if (index >= paths.count) {
        NSString *message = @"OsHere Ai sunucusuna ulaştım ama uygun bir API yolu bulamadım. Ayarlar › OsHere Ai bölümünden API yolunu yazabilirsin.";
        self.lastErrorDetail = lastDetail;
        [self failWithMessage:message isSystem:isSystem];
        return;
    }

    NSString *path = paths[index];
    NSURL *url = [self URLForPath:path];
    if (!url) {
        [self tryPaths:paths index:index + 1 body:body fallbackBody:fallbackBody isSystem:isSystem detail:lastDetail emptyRetries:0];
        return;
    }

    // Son denemede geçmişsiz, sade istek gönder
    NSData *requestBody = (emptyRetries >= kAIMaxEmptyRetries && fallbackBody) ? fallbackBody : body;

    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url
                                                           cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                       timeoutInterval:75];
    request.HTTPMethod = @"POST";
    request.HTTPBody = requestBody;
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [request setValue:@"application/json, text/plain" forHTTPHeaderField:@"Accept"];

    [[self.session dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (![response isKindOfClass:[NSHTTPURLResponse class]]) {
                self.rawState = OsHereAIStateSleeping;
                self.lastErrorDetail = error.localizedDescription;
                [self postStateChanged];
                [self failWithMessage:@"OsHere Ai'ya ulaşılamadı. İnternet bağlantını kontrol et."
                             isSystem:isSystem];
                return;
            }

            NSInteger status = ((NSHTTPURLResponse *)response).statusCode;
            NSString *bodyText = data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : @"";
            NSString *snippet = bodyText.length > 160 ? [bodyText substringToIndex:160] : bodyText;
            NSString *detail = [NSString stringWithFormat:@"POST %@ → %ld %@", path, (long)status, snippet ?: @""];

            if (status >= 200 && status < 300) {
                NSString *reply = nil;
                id json = data.length ? [NSJSONSerialization JSONObjectWithData:data options:NSJSONReadingAllowFragments error:nil] : nil;
                if (json) {
                    reply = ExtractReply(json, 0);
                } else if (bodyText.length > 0 && ![bodyText hasPrefix:@"<"]) {
                    reply = [bodyText stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
                }

                if (reply.length > 0) {
                    [[NSUserDefaults standardUserDefaults] setObject:path forKey:@"aiWorkingPath"];
                    [self succeedWithReply:reply isSystem:isSystem];
                    return;
                }

                // {"success":true,"answer":null} gibi: yol doğru ama yanıt boş / sunucu hata bildirdi
                NSString *serverError = nil;
                BOOL emptyAnswer = NO;
                if ([json isKindOfClass:[NSDictionary class]]) {
                    NSDictionary *dict = (NSDictionary *)json;
                    id success = dict[@"success"];
                    if ([success isKindOfClass:[NSNumber class]] && ![success boolValue]) {
                        id err = dict[@"error"] ?: dict[@"message"];
                        serverError = [err isKindOfClass:[NSString class]] ? err : @"bilinmeyen hata";
                    } else {
                        for (NSString *key in @[@"answer", @"reply", @"response", @"result", @"message", @"text"]) {
                            id value = dict[key];
                            BOOL isNull = (value == [NSNull null]);
                            BOOL isEmptyString = [value isKindOfClass:[NSString class]] && ![(NSString *)value length];
                            if (isNull || isEmptyString) { emptyAnswer = YES; break; }
                        }
                    }
                }

                if (serverError || emptyAnswer) {
                    if (emptyRetries < kAIMaxEmptyRetries) {
                        // Soğuk başlangıç / geçici boş yanıt olabilir: kısa beklemeyle aynı yolu tekrar dene
                        NSTimeInterval delay = 1.5 * (emptyRetries + 1);
                        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                            [self tryPaths:paths index:index body:body fallbackBody:fallbackBody
                                  isSystem:isSystem detail:detail emptyRetries:emptyRetries + 1];
                        });
                        return;
                    }
                    self.lastErrorDetail = [detail stringByAppendingFormat:@" (%ld deneme)", (long)(emptyRetries + 1)];
                    NSString *message = serverError
                        ? [NSString stringWithFormat:@"OsHere Ai hata bildirdi: %@", serverError]
                        : @"OsHere Ai şu an boş yanıt döndürdü. Birazdan tekrar dene.";
                    [self failWithMessage:message isSystem:isSystem];
                    return;
                }

                // Yanıt geldi ama metin çıkarılamadı: sıradaki yolu dene
                [self tryPaths:paths index:index + 1 body:body fallbackBody:fallbackBody isSystem:isSystem detail:detail emptyRetries:0];
                return;
            }

            // Yol yok / yöntem desteklenmiyor / şema uyuşmuyor: sıradakini dene
            if (status == 404 || status == 405 || status == 410 || status == 422) {
                [self tryPaths:paths index:index + 1 body:body fallbackBody:fallbackBody isSystem:isSystem detail:detail emptyRetries:0];
                return;
            }

            // 401, 403, 5xx vb.: yol doğru ama sunucu hata verdi
            self.lastErrorDetail = detail;
            [self failWithMessage:[NSString stringWithFormat:@"OsHere Ai sunucusu hata verdi (%ld).", (long)status]
                         isSystem:isSystem];
        });
    }] resume];
}

- (void)succeedWithReply:(NSString *)reply isSystem:(BOOL)isSystem {
    self.thinking = NO;
    self.rawState = OsHereAIStateOnline;
    self.lastContact = [NSDate date];
    self.lastErrorDetail = nil;

    [self appendRole:@"ai" text:reply];
    [self postStateChanged];
    [[NSNotificationCenter defaultCenter] postNotificationName:OsHereAIDidReplyNotification
                                                        object:nil
                                                      userInfo:@{@"text": reply, @"system": @(isSystem)}];
}

- (void)failWithMessage:(NSString *)message isSystem:(BOOL)isSystem {
    self.thinking = NO;
    // Sistem mesajlarındaki hatalar sohbeti kirletmesin; ayrıntı Ayarlar'da görünür
    if (!isSystem) {
        [self appendRole:@"error" text:message];
    } else {
        [self postMessagesChanged];
    }
    [self postStateChanged];
}

#pragma mark - Kalıcılık

- (void)loadHistory {
    NSArray *saved = [[NSUserDefaults standardUserDefaults] arrayForKey:kAIHistoryKey];
    for (NSDictionary *entry in saved) {
        if (![entry isKindOfClass:[NSDictionary class]]) continue;
        AIMessage *message = [[AIMessage alloc] init];
        message.role = entry[@"role"];
        message.text = entry[@"text"];
        message.date = [NSDate dateWithTimeIntervalSince1970:[entry[@"date"] doubleValue]];
        if (message.role && message.text) [_items addObject:message];
    }
}

- (void)saveHistory {
    NSMutableArray<NSDictionary *> *saved = [NSMutableArray array];
    for (AIMessage *message in self.items) {
        [saved addObject:@{@"role": message.role ?: @"ai",
                           @"text": message.text ?: @"",
                           @"date": @([message.date timeIntervalSince1970])}];
    }
    [[NSUserDefaults standardUserDefaults] setObject:saved forKey:kAIHistoryKey];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

@end
