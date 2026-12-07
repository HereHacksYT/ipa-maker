#import "PlayerViewController.h"
#import "AudioManager.h"

@interface PlayerViewController ()
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) UILabel *elapsedLabel;
@property (nonatomic, strong) UILabel *durationLabel;
@property (nonatomic, strong) UISlider *progressSlider;
@property (nonatomic, strong) UISlider *volumeSlider;
@property (nonatomic, strong) UIButton *playButton;
@property (nonatomic, strong) NSTimer *progressTimer;
@property (nonatomic, assign) BOOL scrubbing;
@end

@implementation PlayerViewController

#pragma mark - Yaşam döngüsü

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor systemBackgroundColor];
    [self buildUI];

    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(refreshUI) name:OAPlaybackStateDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(refreshUI) name:OAPlaybackDidFinishNotification object:nil];
    [nc addObserver:self selector:@selector(refreshUI) name:OAPreviewDidFinishNotification object:nil];
    [nc addObserver:self selector:@selector(refreshUI) name:OARecordingStateDidChangeNotification object:nil];

    [self refreshUI];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    self.volumeSlider.value = [AudioManager sharedManager].volume;
    [self refreshUI];
    [self startProgressTimer];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self stopProgressTimer];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_progressTimer invalidate];
}

#pragma mark - Arayüz

- (void)buildUI {
    // Üstte büyük ikon
    UIImageSymbolConfiguration *big = [UIImageSymbolConfiguration configurationWithPointSize:110
                                                                                      weight:UIImageSymbolWeightLight];
    UIImageView *art = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"waveform.circle.fill"
                                                                   withConfiguration:big]];
    art.contentMode = UIViewContentModeScaleAspectFit;

    // Büyük başlık (ses adı)
    self.titleLabel = [[UILabel alloc] init];
    self.titleLabel.font = [UIFont systemFontOfSize:32 weight:UIFontWeightBold];
    self.titleLabel.textAlignment = NSTextAlignmentCenter;
    self.titleLabel.numberOfLines = 3;
    self.titleLabel.adjustsFontSizeToFitWidth = YES;
    self.titleLabel.minimumScaleFactor = 0.6;

    // Durum yazısı
    self.statusLabel = [[UILabel alloc] init];
    self.statusLabel.font = [UIFont systemFontOfSize:15];
    self.statusLabel.textColor = [UIColor secondaryLabelColor];
    self.statusLabel.textAlignment = NSTextAlignmentCenter;
    self.statusLabel.numberOfLines = 2;

    // İlerleme çubuğu
    self.progressSlider = [[UISlider alloc] init];
    self.progressSlider.minimumValue = 0;
    self.progressSlider.maximumValue = 1;
    [self.progressSlider addTarget:self action:@selector(scrubBegan) forControlEvents:UIControlEventTouchDown];
    [self.progressSlider addTarget:self action:@selector(scrubChanged) forControlEvents:UIControlEventValueChanged];
    [self.progressSlider addTarget:self action:@selector(scrubEnded)
                  forControlEvents:(UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel)];

    self.elapsedLabel = [self timeLabelWithAlignment:NSTextAlignmentLeft];
    self.durationLabel = [self timeLabelWithAlignment:NSTextAlignmentRight];
    UIStackView *timeRow = [[UIStackView alloc] initWithArrangedSubviews:@[self.elapsedLabel, self.durationLabel]];
    timeRow.axis = UILayoutConstraintAxisHorizontal;
    timeRow.distribution = UIStackViewDistributionFillEqually;

    UIStackView *progressBlock = [[UIStackView alloc] initWithArrangedSubviews:@[self.progressSlider, timeRow]];
    progressBlock.axis = UILayoutConstraintAxisVertical;
    progressBlock.spacing = 4;

    // Büyük Oynat / Durdur butonu
    UIButtonConfiguration *config = [UIButtonConfiguration filledButtonConfiguration];
    config.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    config.imagePadding = 12;
    config.contentInsets = NSDirectionalEdgeInsetsMake(18, 40, 18, 40);
    config.preferredSymbolConfigurationForImage = [UIImageSymbolConfiguration configurationWithPointSize:26
                                                                                                   weight:UIImageSymbolWeightBold];
    config.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id> *(NSDictionary<NSAttributedStringKey, id> *incoming) {
        NSMutableDictionary *attrs = [incoming mutableCopy];
        attrs[NSFontAttributeName] = [UIFont systemFontOfSize:24 weight:UIFontWeightBold];
        return attrs;
    };
    config.title = @"Oynat";
    config.image = [UIImage systemImageNamed:@"play.fill"];
    self.playButton = [UIButton buttonWithConfiguration:config primaryAction:nil];
    [self.playButton addTarget:self action:@selector(playTapped) forControlEvents:UIControlEventTouchUpInside];

    // Ses seviyesi kaydırıcısı
    UIImageView *lowIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"speaker.fill"]];
    UIImageView *highIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"speaker.wave.3.fill"]];
    lowIcon.tintColor = [UIColor secondaryLabelColor];
    highIcon.tintColor = [UIColor secondaryLabelColor];
    lowIcon.contentMode = UIViewContentModeScaleAspectFit;
    highIcon.contentMode = UIViewContentModeScaleAspectFit;
    [lowIcon.widthAnchor constraintEqualToConstant:24].active = YES;
    [highIcon.widthAnchor constraintEqualToConstant:28].active = YES;

    self.volumeSlider = [[UISlider alloc] init];
    self.volumeSlider.minimumValue = 0;
    self.volumeSlider.maximumValue = 1;
    self.volumeSlider.value = [AudioManager sharedManager].volume;
    [self.volumeSlider addTarget:self action:@selector(volumeChanged:) forControlEvents:UIControlEventValueChanged];

    UIStackView *volumeRow = [[UIStackView alloc] initWithArrangedSubviews:@[lowIcon, self.volumeSlider, highIcon]];
    volumeRow.axis = UILayoutConstraintAxisHorizontal;
    volumeRow.spacing = 12;
    volumeRow.alignment = UIStackViewAlignmentCenter;

    // Hepsini dikey bir yığında topla
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[art, self.titleLabel, self.statusLabel,
                                                                         progressBlock, self.playButton, volumeRow]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 22;
    stack.alignment = UIStackViewAlignmentFill;
    [stack setCustomSpacing:8 afterView:self.titleLabel];
    [stack setCustomSpacing:30 afterView:progressBlock];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:stack];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:24],
        [stack.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-24],
        [stack.centerYAnchor constraintEqualToAnchor:safe.centerYAnchor]
    ]];
}

- (UILabel *)timeLabelWithAlignment:(NSTextAlignment)alignment {
    UILabel *label = [[UILabel alloc] init];
    label.font = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightRegular];
    label.textColor = [UIColor secondaryLabelColor];
    label.textAlignment = alignment;
    label.text = @"0:00";
    return label;
}

#pragma mark - UI güncelleme

- (void)refreshUI {
    AudioManager *manager = [AudioManager sharedManager];
    NSURL *url = manager.currentURL;
    BOOL playing = manager.playing;

    self.titleLabel.text = url ? [manager displayNameForURL:url] : @"Henüz ses seçilmedi";

    // Oynat / Durdur butonunu güncelle
    UIButtonConfiguration *config = self.playButton.configuration;
    config.title = playing ? @"Durdur" : @"Oynat";
    config.image = [UIImage systemImageNamed:playing ? @"pause.fill" : @"play.fill"];
    self.playButton.configuration = config;

    // Durum yazısı
    if (manager.recording) {
        self.statusLabel.text = @"Kayıt sürerken çalma devre dışı.";
    } else if (playing && manager.mode == OAPlaybackModePreview) {
        self.statusLabel.text = @"Önizleme çalıyor (ilk 5 saniye)";
    } else if (playing) {
        self.statusLabel.text = @"Çalıyor";
    } else if (manager.mode == OAPlaybackModeFull) {
        self.statusLabel.text = @"Duraklatıldı";
    } else if (url) {
        self.statusLabel.text = @"Hazır";
    } else {
        self.statusLabel.text = @"Kütüphane sekmesinden bir ses seç ya da Oynat'a bas.";
    }

    self.playButton.enabled = !manager.recording;
    self.progressSlider.enabled = (url != nil) && manager.mode != OAPlaybackModePreview;
    [self updateProgress];
}

- (void)updateProgress {
    AudioManager *manager = [AudioManager sharedManager];
    NSTimeInterval total = manager.duration;
    self.progressSlider.maximumValue = total > 0 ? (float)total : 1.0f;
    if (!self.scrubbing) {
        self.progressSlider.value = MIN((float)manager.currentTime, self.progressSlider.maximumValue);
    }
    NSTimeInterval shown = self.scrubbing ? self.progressSlider.value : manager.currentTime;
    self.elapsedLabel.text = [AudioManager formatTime:shown];
    self.durationLabel.text = [AudioManager formatTime:total];
}

#pragma mark - Zamanlayıcı

- (void)startProgressTimer {
    [self stopProgressTimer];
    __weak typeof(self) weakSelf = self;
    self.progressTimer = [NSTimer scheduledTimerWithTimeInterval:0.1 repeats:YES block:^(NSTimer *timer) {
        [weakSelf updateProgress];
    }];
}

- (void)stopProgressTimer {
    [self.progressTimer invalidate];
    self.progressTimer = nil;
}

#pragma mark - Eylemler

- (void)playTapped {
    NSError *error = nil;
    if (![[AudioManager sharedManager] togglePlayPause:&error]) {
        [self showAlertWithTitle:@"Çalınamadı" message:error.localizedDescription ?: @"Bilinmeyen hata."];
    }
}

- (void)volumeChanged:(UISlider *)slider {
    // Ses seviyesi AudioManager üzerinden player'a uygulanır
    [AudioManager sharedManager].volume = slider.value;
}

- (void)scrubBegan {
    self.scrubbing = YES;
}

- (void)scrubChanged {
    self.elapsedLabel.text = [AudioManager formatTime:self.progressSlider.value];
}

- (void)scrubEnded {
    [[AudioManager sharedManager] seekToTime:self.progressSlider.value];
    self.scrubbing = NO;
    [self updateProgress];
}

- (void)showAlertWithTitle:(NSString *)title message:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Tamam" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end
