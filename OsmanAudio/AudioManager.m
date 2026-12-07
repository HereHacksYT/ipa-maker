#import "AudioManager.h"
#import <UIKit/UIKit.h>

// iOS 17/18'de bazı API'ler "deprecated" oldu; iOS 15 hedefi için hâlâ geçerli.
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

NSString * const OAPlaybackStateDidChangeNotification  = @"OAPlaybackStateDidChangeNotification";
NSString * const OAPlaybackDidFinishNotification       = @"OAPlaybackDidFinishNotification";
NSString * const OAPreviewDidFinishNotification        = @"OAPreviewDidFinishNotification";
NSString * const OARecordingStateDidChangeNotification = @"OARecordingStateDidChangeNotification";
NSString * const OALibraryDidChangeNotification        = @"OALibraryDidChangeNotification";

static NSString * const kOAVolumeKey     = @"OAVolume";
static NSString * const kOABackgroundKey = @"OABackgroundPlayback";
static NSString * const kOALastFileKey   = @"OALastFileName";
static NSString * const kOAErrorDomain   = @"OsmanAudioErrorDomain";

// Kısa hata üretici
static NSError *OAMakeError(NSString *message) {
    return [NSError errorWithDomain:kOAErrorDomain
                               code:1
                           userInfo:@{NSLocalizedDescriptionKey: message}];
}

static void OAPost(NSString *name) {
    [[NSNotificationCenter defaultCenter] postNotificationName:name object:[AudioManager sharedManager]];
}

@interface AudioManager ()
@property (nonatomic, strong) AVAudioPlayer *player;
@property (nonatomic, strong) AVAudioRecorder *recorder;
@property (nonatomic, strong) NSTimer *monitorTimer;
@property (nonatomic, assign) NSTimeInterval previewLimit;
@property (nonatomic, strong, readwrite, nullable) NSURL *currentURL;
@property (nonatomic, assign, readwrite) OAPlaybackMode mode;
@property (nonatomic, strong) NSCache<NSString *, NSNumber *> *durationCache;
@end

@implementation AudioManager

#pragma mark - Singleton

+ (instancetype)sharedManager {
    static AudioManager *shared = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        shared = [[AudioManager alloc] init];
    });
    return shared;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _durationCache = [[NSCache alloc] init];
        _mode = OAPlaybackModeNone;

        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
        [defaults registerDefaults:@{
            kOAVolumeKey: @1.0f,
            kOABackgroundKey: @YES   // arka planda çalma varsayılan olarak AÇIK
        }];

        // Documents dizininin var olduğundan emin ol
        [[NSFileManager defaultManager] createDirectoryAtURL:self.documentsURL
                                 withIntermediateDirectories:YES
                                                  attributes:nil
                                                       error:nil];

        // En son çalınan dosyayı geri yükle (çalar sekmesinde isim görünsün)
        NSString *lastName = [defaults stringForKey:kOALastFileKey];
        if (lastName.length > 0) {
            NSURL *lastURL = [self.documentsURL URLByAppendingPathComponent:lastName];
            if ([[NSFileManager defaultManager] fileExistsAtPath:lastURL.path]) {
                _currentURL = lastURL;
            }
        }

        [self configureSessionForPlayback];

        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        [nc addObserver:self selector:@selector(handleInterruption:)
                   name:AVAudioSessionInterruptionNotification object:nil];
        [nc addObserver:self selector:@selector(appDidEnterBackground:)
                   name:UIApplicationDidEnterBackgroundNotification object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_monitorTimer invalidate];
}

#pragma mark - Yardımcılar

+ (NSString *)formatTime:(NSTimeInterval)time {
    if (!isfinite(time) || time < 0) time = 0;
    NSInteger total = (NSInteger)llround(time);
    NSInteger h = total / 3600;
    NSInteger m = (total % 3600) / 60;
    NSInteger s = total % 60;
    if (h > 0) {
        return [NSString stringWithFormat:@"%ld:%02ld:%02ld", (long)h, (long)m, (long)s];
    }
    return [NSString stringWithFormat:@"%ld:%02ld", (long)m, (long)s];
}

- (NSURL *)documentsURL {
    return [[[NSFileManager defaultManager] URLsForDirectory:NSDocumentDirectory
                                                   inDomains:NSUserDomainMask] firstObject];
}

- (NSString *)displayNameForURL:(NSURL *)url {
    return [url.lastPathComponent stringByDeletingPathExtension];
}

// Aynı isimde dosya varsa " 2", " 3" ... ekleyerek benzersiz hedef üretir
- (NSURL *)uniqueURLForBaseName:(NSString *)base extension:(NSString *)ext {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSURL *url = [[self.documentsURL URLByAppendingPathComponent:base] URLByAppendingPathExtension:ext];
    NSInteger index = 2;
    while ([fm fileExistsAtPath:url.path]) {
        NSString *name = [NSString stringWithFormat:@"%@ %ld", base, (long)index++];
        url = [[self.documentsURL URLByAppendingPathComponent:name] URLByAppendingPathExtension:ext];
    }
    return url;
}

- (void)rememberCurrentURL:(NSURL *)url {
    self.currentURL = url;
    [[NSUserDefaults standardUserDefaults] setObject:url.lastPathComponent forKey:kOALastFileKey];
}

#pragma mark - Ayarlar

- (float)volume {
    return [[NSUserDefaults standardUserDefaults] floatForKey:kOAVolumeKey];
}

- (void)setVolume:(float)volume {
    volume = MAX(0.0f, MIN(1.0f, volume));
    [[NSUserDefaults standardUserDefaults] setFloat:volume forKey:kOAVolumeKey];
    self.player.volume = volume;   // çalan player'ın sesini anında ayarla
}

- (BOOL)backgroundPlaybackEnabled {
    return [[NSUserDefaults standardUserDefaults] boolForKey:kOABackgroundKey];
}

- (void)setBackgroundPlaybackEnabled:(BOOL)enabled {
    [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:kOABackgroundKey];
}

#pragma mark - Durum özellikleri

- (BOOL)isPlaying {
    return self.player.playing;
}

- (BOOL)isRecording {
    return self.recorder.recording;
}

- (NSTimeInterval)currentTime {
    return self.player ? self.player.currentTime : 0;
}

- (NSTimeInterval)duration {
    if (self.player) return self.player.duration;
    if (self.currentURL) return [self durationForURL:self.currentURL];
    return 0;
}

- (NSTimeInterval)recordingTime {
    return self.recorder.recording ? self.recorder.currentTime : 0;
}

#pragma mark - AVAudioSession

- (void)configureSessionForPlayback {
    NSError *error = nil;
    // Arka planda çalma için Playback kategorisi
    [[AVAudioSession sharedInstance] setCategory:AVAudioSessionCategoryPlayback error:&error];
}

- (void)activateSession {
    NSError *error = nil;
    [[AVAudioSession sharedInstance] setActive:YES error:&error];
}

- (void)deactivateSession {
    // Diğer uygulamalara (Müzik vb.) sesi geri vermeleri için haber ver
    [[AVAudioSession sharedInstance] setActive:NO
                                   withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation
                                         error:nil];
}

- (void)handleInterruption:(NSNotification *)note {
    NSUInteger type = [note.userInfo[AVAudioSessionInterruptionTypeKey] unsignedIntegerValue];
    if (type != AVAudioSessionInterruptionTypeBegan) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        // Arama vb. kesinti: kaydı bitir, çalmayı duraklat
        if (self.recording) [self stopRecording];
        if (self.playing) {
            if (self.mode == OAPlaybackModePreview) [self stop];
            else [self pausePlayback];
        }
    });
}

- (void)appDidEnterBackground:(NSNotification *)note {
    // Arka planda çalma kapalıysa uygulama arka plana atılınca ses dursun
    if (!self.backgroundPlaybackEnabled && self.playing) {
        if (self.mode == OAPlaybackModePreview) [self stop];
        else [self pausePlayback];
    }
}

#pragma mark - Zamanlayıcı (önizleme sınırı)

- (void)startMonitorTimer {
    [self stopMonitorTimer];
    __weak typeof(self) weakSelf = self;
    NSTimer *timer = [NSTimer timerWithTimeInterval:0.05 repeats:YES block:^(NSTimer *t) {
        [weakSelf monitorTick];
    }];
    // Kaydırma sırasında da çalışsın diye common modes
    [[NSRunLoop mainRunLoop] addTimer:timer forMode:NSRunLoopCommonModes];
    self.monitorTimer = timer;
}

- (void)stopMonitorTimer {
    [self.monitorTimer invalidate];
    self.monitorTimer = nil;
}

- (void)monitorTick {
    if (!self.player.playing) return;
    if (self.mode == OAPlaybackModePreview && self.previewLimit > 0 &&
        self.player.currentTime >= self.previewLimit) {
        [self finishPreview];
    }
}

- (void)finishPreview {
    [self stop];
    OAPost(OAPreviewDidFinishNotification);
}

#pragma mark - Player yönetimi

- (void)teardownPlayer {
    [self stopMonitorTimer];
    self.player.delegate = nil;
    [self.player stop];
    self.player = nil;
}

- (BOOL)loadURL:(NSURL *)url forceReload:(BOOL)force error:(NSError **)error {
    if (!force && self.player && [self.currentURL.path isEqualToString:url.path]) {
        return YES;
    }
    [self teardownPlayer];

    if (![[NSFileManager defaultManager] fileExistsAtPath:url.path]) {
        if (error) *error = OAMakeError(@"Ses dosyası bulunamadı.");
        return NO;
    }
    NSError *playerError = nil;
    AVAudioPlayer *newPlayer = [[AVAudioPlayer alloc] initWithContentsOfURL:url error:&playerError];
    if (!newPlayer) {
        if (error) *error = playerError ?: OAMakeError(@"Bu ses dosyası çalınamadı.");
        return NO;
    }
    newPlayer.delegate = self;
    newPlayer.numberOfLoops = 0;       // döngü YOK
    newPlayer.volume = self.volume;
    [newPlayer prepareToPlay];
    self.player = newPlayer;
    [self rememberCurrentURL:url];
    return YES;
}

- (BOOL)startPlayback:(NSError **)error {
    [self configureSessionForPlayback];
    [self activateSession];
    self.player.volume = self.volume;
    if (![self.player play]) {
        self.mode = OAPlaybackModeNone;
        if (error) *error = OAMakeError(@"Çalma başlatılamadı.");
        OAPost(OAPlaybackStateDidChangeNotification);
        return NO;
    }
    [self startMonitorTimer];
    OAPost(OAPlaybackStateDidChangeNotification);
    return YES;
}

- (void)pausePlayback {
    [self.player pause];
    [self stopMonitorTimer];
    OAPost(OAPlaybackStateDidChangeNotification);
}

#pragma mark - Çalma API'si

- (BOOL)playPreviewOfURL:(NSURL *)url seconds:(NSTimeInterval)seconds error:(NSError **)error {
    if (self.recording) {
        if (error) *error = OAMakeError(@"Kayıt sırasında ses çalınamaz.");
        return NO;
    }
    if (![self loadURL:url forceReload:YES error:error]) {
        self.mode = OAPlaybackModeNone;
        OAPost(OAPlaybackStateDidChangeNotification);
        return NO;
    }
    self.previewLimit = seconds;
    self.mode = OAPlaybackModePreview;
    self.player.currentTime = 0;
    return [self startPlayback:error];
}

- (BOOL)isPreviewingURL:(NSURL *)url {
    return self.mode == OAPlaybackModePreview && self.playing &&
           self.currentURL != nil && [self.currentURL.path isEqualToString:url.path];
}

- (BOOL)togglePlayPause:(NSError **)error {
    if (self.recording) {
        if (error) *error = OAMakeError(@"Kayıt sırasında ses çalınamaz.");
        return NO;
    }
    if (self.playing) {
        if (self.mode == OAPlaybackModePreview) {
            [self stop];
        } else {
            [self pausePlayback];
        }
        return YES;
    }
    // Seçili ses yoksa kütüphanedeki ilk sesi seç
    if (!self.currentURL) {
        NSURL *first = [[self allAudioFiles] firstObject];
        if (!first) {
            if (error) *error = OAMakeError(@"Kütüphanede hiç ses yok. Önce bir ses yükle veya kaydet.");
            return NO;
        }
        [self rememberCurrentURL:first];
    }
    if (![self loadURL:self.currentURL forceReload:NO error:error]) return NO;
    self.previewLimit = 0;
    self.mode = OAPlaybackModeFull;
    return [self startPlayback:error];
}

- (void)stop {
    [self stopMonitorTimer];
    if (self.player) {
        [self.player stop];
        self.player.currentTime = 0;
    }
    self.mode = OAPlaybackModeNone;
    self.previewLimit = 0;
    [self deactivateSession];
    OAPost(OAPlaybackStateDidChangeNotification);
}

- (void)seekToTime:(NSTimeInterval)time {
    if (self.mode == OAPlaybackModePreview) return;   // önizlemede sarma yok
    if (!self.player && self.currentURL) {
        [self loadURL:self.currentURL forceReload:NO error:nil];
    }
    if (!self.player) return;
    self.player.currentTime = MAX(0, MIN(time, self.player.duration));
}

#pragma mark - AVAudioPlayerDelegate

- (void)audioPlayerDidFinishPlaying:(AVAudioPlayer *)player successfully:(BOOL)flag {
    if (player != self.player) return;
    [self stopMonitorTimer];
    self.mode = OAPlaybackModeNone;
    self.previewLimit = 0;
    player.currentTime = 0;
    [self deactivateSession];
    OAPost(OAPlaybackStateDidChangeNotification);
    OAPost(OAPlaybackDidFinishNotification);
}

- (void)audioPlayerDecodeErrorDidOccur:(AVAudioPlayer *)player error:(NSError *)error {
    if (player != self.player) return;
    [self stop];
}

#pragma mark - Dosya işlemleri

- (NSArray<NSURL *> *)allAudioFiles {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray<NSString *> *names = [fm contentsOfDirectoryAtPath:self.documentsURL.path error:nil] ?: @[];
    NSSet<NSString *> *allowed = [NSSet setWithObjects:@"m4a", @"mp3", @"mp4", @"wav", @"aac", @"caf", @"aif", @"aiff", nil];

    NSMutableArray<NSDictionary *> *items = [NSMutableArray array];
    for (NSString *name in names) {
        if (![allowed containsObject:name.pathExtension.lowercaseString]) continue;
        NSURL *url = [self.documentsURL URLByAppendingPathComponent:name];
        NSDictionary *attrs = [fm attributesOfItemAtPath:url.path error:nil];
        NSDate *date = attrs[NSFileCreationDate] ?: attrs[NSFileModificationDate] ?: [NSDate distantPast];
        [items addObject:@{@"url": url, @"date": date}];
    }
    // En yeni en üstte
    [items sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [b[@"date"] compare:a[@"date"]];
    }];
    return [items valueForKey:@"url"];
}

- (NSTimeInterval)durationForURL:(NSURL *)url {
    NSNumber *cached = [self.durationCache objectForKey:url.path];
    if (cached) return cached.doubleValue;
    AVAudioPlayer *tmp = [[AVAudioPlayer alloc] initWithContentsOfURL:url error:nil];
    NSTimeInterval d = tmp ? tmp.duration : 0;
    [self.durationCache setObject:@(d) forKey:url.path];
    return d;
}

- (NSURL *)copyFileAtURL:(NSURL *)source base:(NSString *)base extension:(NSString *)ext error:(NSError **)error {
    NSURL *dest = [self uniqueURLForBaseName:base extension:ext];
    if ([[NSFileManager defaultManager] copyItemAtURL:source toURL:dest error:error]) {
        return dest;
    }
    return nil;
}

- (void)importFileAtURL:(NSURL *)sourceURL
             completion:(void (^)(NSURL * _Nullable, NSError * _Nullable))completion {
    BOOL scoped = [sourceURL startAccessingSecurityScopedResource];
    NSString *ext = sourceURL.pathExtension.lowercaseString;
    if (ext.length == 0) ext = @"mp3";
    NSString *base = [sourceURL.lastPathComponent stringByDeletingPathExtension];

    // İş bitince çağrılacak ortak blok (ana thread'e döner)
    void (^finish)(NSURL *, NSError *) = ^(NSURL *dest, NSError *err) {
        if (scoped) [sourceURL stopAccessingSecurityScopedResource];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (dest) OAPost(OALibraryDidChangeNotification);
            if (completion) completion(dest, err);
        });
    };

    // Video kapsayıcılı mp4/mov dosyalarının sadece ses kısmını m4a olarak çıkar
    NSSet<NSString *> *videoExts = [NSSet setWithObjects:@"mp4", @"m4v", @"mov", nil];
    if ([videoExts containsObject:ext]) {
        NSURL *dest = [self uniqueURLForBaseName:base extension:@"m4a"];
        AVURLAsset *asset = [AVURLAsset URLAssetWithURL:sourceURL options:nil];
        AVAssetExportSession *export = [[AVAssetExportSession alloc] initWithAsset:asset
                                                                        presetName:AVAssetExportPresetAppleM4A];
        if (export) {
            export.outputURL = dest;
            export.outputFileType = AVFileTypeAppleM4A;
            [export exportAsynchronouslyWithCompletionHandler:^{
                if (export.status == AVAssetExportSessionStatusCompleted) {
                    finish(dest, nil);
                    return;
                }
                // Dönüştürme başarısızsa dosyayı olduğu gibi kopyala
                [[NSFileManager defaultManager] removeItemAtURL:dest error:nil];
                NSError *copyError = nil;
                NSURL *copied = [self copyFileAtURL:sourceURL base:base extension:ext error:&copyError];
                finish(copied, copied ? nil : (copyError ?: export.error));
            }];
            return;
        }
    }

    // Diğer formatlar (mp3, m4a vb.): doğrudan kopyala
    NSError *copyError = nil;
    NSURL *copied = [self copyFileAtURL:sourceURL base:base extension:ext error:&copyError];
    finish(copied, copied ? nil : copyError);
}

- (BOOL)deleteFileAtURL:(NSURL *)url error:(NSError **)error {
    // Silinen dosya seçili olansa çalmayı bırak
    if (self.currentURL && [self.currentURL.path isEqualToString:url.path]) {
        [self teardownPlayer];
        self.mode = OAPlaybackModeNone;
        self.currentURL = nil;
        [[NSUserDefaults standardUserDefaults] removeObjectForKey:kOALastFileKey];
        [self deactivateSession];
        OAPost(OAPlaybackStateDidChangeNotification);
    }
    [self.durationCache removeObjectForKey:url.path];
    BOOL ok = [[NSFileManager defaultManager] removeItemAtURL:url error:error];
    if (ok) OAPost(OALibraryDidChangeNotification);
    return ok;
}

#pragma mark - Kayıt

- (void)requestRecordPermission:(void (^)(BOOL))completion {
    [[AVAudioSession sharedInstance] requestRecordPermission:^(BOOL granted) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(granted);
        });
    }];
}

- (BOOL)startRecording:(NSError **)error {
    if (self.recording) return YES;
    [self stop];   // çalan ses varsa durdur

    NSError *sessionError = nil;
    AVAudioSession *session = [AVAudioSession sharedInstance];
    // Kayıt için PlayAndRecord gerekir; kayıt bitince Playback'e dönülür
    BOOL ok = [session setCategory:AVAudioSessionCategoryPlayAndRecord
                       withOptions:(AVAudioSessionCategoryOptionDefaultToSpeaker |
                                    AVAudioSessionCategoryOptionAllowBluetooth)
                             error:&sessionError];
    if (!ok || ![session setActive:YES error:&sessionError]) {
        if (error) *error = sessionError ?: OAMakeError(@"Ses oturumu başlatılamadı.");
        [self configureSessionForPlayback];
        return NO;
    }

    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    formatter.dateFormat = @"yyyyMMdd_HHmmss";
    NSString *base = [NSString stringWithFormat:@"Kayit_%@", [formatter stringFromDate:[NSDate date]]];
    NSURL *url = [self uniqueURLForBaseName:base extension:@"m4a"];

    // m4a (AAC), yüksek kalite
    NSDictionary *settings = @{
        AVFormatIDKey: @(kAudioFormatMPEG4AAC),
        AVSampleRateKey: @44100.0,
        AVNumberOfChannelsKey: @1,
        AVEncoderAudioQualityKey: @(AVAudioQualityHigh),
        AVEncoderBitRateKey: @128000
    };

    NSError *recError = nil;
    AVAudioRecorder *newRecorder = [[AVAudioRecorder alloc] initWithURL:url settings:settings error:&recError];
    if (!newRecorder || ![newRecorder prepareToRecord] || ![newRecorder record]) {
        if (error) *error = recError ?: OAMakeError(@"Kayıt başlatılamadı.");
        [self configureSessionForPlayback];
        [self deactivateSession];
        return NO;
    }
    newRecorder.delegate = self;
    self.recorder = newRecorder;
    OAPost(OARecordingStateDidChangeNotification);
    return YES;
}

- (void)stopRecording {
    if (!self.recorder) return;
    [self.recorder stop];
    // UI hemen güncellensin; dosya kapanışı delegate'te tamamlanır
    OAPost(OARecordingStateDidChangeNotification);
}

#pragma mark - AVAudioRecorderDelegate

- (void)audioRecorderDidFinishRecording:(AVAudioRecorder *)recorder successfully:(BOOL)flag {
    NSURL *url = recorder.url;
    if (recorder == self.recorder) self.recorder = nil;

    if (!flag) {
        // Başarısız kaydı sil
        [[NSFileManager defaultManager] removeItemAtURL:url error:nil];
    }
    // Yeni bir kayıt başlamadıysa oturumu çalma moduna döndür
    if (self.recorder == nil) {
        [self configureSessionForPlayback];
        [self deactivateSession];
    }
    OAPost(OARecordingStateDidChangeNotification);
    OAPost(OALibraryDidChangeNotification);
}

- (void)audioRecorderEncodeErrorDidOccur:(AVAudioRecorder *)recorder error:(NSError *)error {
    [recorder stop];
}

@end
