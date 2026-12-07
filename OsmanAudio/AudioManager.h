#import <Foundation/Foundation.h>
#import <AVFoundation/AVFoundation.h>

NS_ASSUME_NONNULL_BEGIN

// Bildirim isimleri (UI bunları dinleyerek güncellenir)
extern NSString * const OAPlaybackStateDidChangeNotification;   // oynat/duraklat/durdur her değişimde
extern NSString * const OAPlaybackDidFinishNotification;        // ses doğal olarak bitti
extern NSString * const OAPreviewDidFinishNotification;         // 5 saniyelik önizleme doldu
extern NSString * const OARecordingStateDidChangeNotification;  // kayıt başladı/bitti
extern NSString * const OALibraryDidChangeNotification;         // dosya eklendi/silindi

// Önizleme süresi (saniye)
#define OAPreviewSeconds 5.0

typedef NS_ENUM(NSInteger, OAPlaybackMode) {
    OAPlaybackModeNone = 0,     // hiçbir şey çalmıyor
    OAPlaybackModePreview,      // kütüphane önizlemesi (ilk 5 sn)
    OAPlaybackModeFull          // çalar sekmesinde tam çalma
};

@interface AudioManager : NSObject <AVAudioPlayerDelegate, AVAudioRecorderDelegate>

+ (instancetype)sharedManager;
+ (NSString *)formatTime:(NSTimeInterval)time;

// Durum bilgileri
@property (nonatomic, readonly) NSURL *documentsURL;
@property (nonatomic, readonly, nullable) NSURL *currentURL;
@property (nonatomic, readonly) OAPlaybackMode mode;
@property (nonatomic, readonly, getter=isPlaying) BOOL playing;
@property (nonatomic, readonly, getter=isRecording) BOOL recording;
@property (nonatomic, readonly) NSTimeInterval currentTime;
@property (nonatomic, readonly) NSTimeInterval duration;
@property (nonatomic, readonly) NSTimeInterval recordingTime;

// Ayarlar (NSUserDefaults'ta saklanır)
@property (nonatomic, assign) float volume;
@property (nonatomic, assign) BOOL backgroundPlaybackEnabled;

// Dosya işlemleri
- (NSArray<NSURL *> *)allAudioFiles;
- (NSTimeInterval)durationForURL:(NSURL *)url;
- (NSString *)displayNameForURL:(NSURL *)url;
- (void)importFileAtURL:(NSURL *)sourceURL completion:(void (^)(NSURL * _Nullable destination, NSError * _Nullable error))completion;
- (BOOL)deleteFileAtURL:(NSURL *)url error:(NSError * _Nullable * _Nullable)error;

// Çalma
- (BOOL)playPreviewOfURL:(NSURL *)url seconds:(NSTimeInterval)seconds error:(NSError * _Nullable * _Nullable)error;
- (BOOL)isPreviewingURL:(NSURL *)url;
- (BOOL)togglePlayPause:(NSError * _Nullable * _Nullable)error;
- (void)stop;
- (void)seekToTime:(NSTimeInterval)time;

// Kayıt
- (void)requestRecordPermission:(void (^)(BOOL granted))completion;
- (BOOL)startRecording:(NSError * _Nullable * _Nullable)error;
- (void)stopRecording;

@end

NS_ASSUME_NONNULL_END
