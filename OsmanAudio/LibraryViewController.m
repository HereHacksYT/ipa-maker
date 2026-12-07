#import "LibraryViewController.h"
#import "AudioManager.h"

// UIDocumentPickerViewController'ın eski tür listesi API'si iOS 14'te deprecated oldu ama iOS 15+'ta çalışır.
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

static NSString * const kCellID = @"AudioCell";

@interface LibraryViewController () <UITableViewDataSource, UITableViewDelegate, UIDocumentPickerDelegate>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIButton *importButton;
@property (nonatomic, strong) UIButton *recordButton;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) UILabel *emptyLabel;
@property (nonatomic, strong) NSArray<NSURL *> *files;
@property (nonatomic, strong) NSTimer *recordTimer;
@property (nonatomic, assign) BOOL importing;
@property (nonatomic, assign) BOOL suppressReload;
@end

@implementation LibraryViewController

#pragma mark - Yaşam döngüsü

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor systemBackgroundColor];
    self.files = @[];
    [self buildUI];

    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(playbackChanged) name:OAPlaybackStateDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(playbackChanged) name:OAPreviewDidFinishNotification object:nil];
    [nc addObserver:self selector:@selector(playbackChanged) name:OAPlaybackDidFinishNotification object:nil];
    [nc addObserver:self selector:@selector(recordingChanged) name:OARecordingStateDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(libraryChanged) name:OALibraryDidChangeNotification object:nil];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadFiles];
    [self refreshRecordingUI];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    // Sekmeden çıkınca zamanlayıcıyı bırak
    [self.recordTimer invalidate];
    self.recordTimer = nil;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_recordTimer invalidate];
}

#pragma mark - Arayüz

- (UIButton *)makeFilledButtonWithTitle:(NSString *)title symbol:(NSString *)symbol action:(SEL)action {
    UIButtonConfiguration *config = [UIButtonConfiguration filledButtonConfiguration];
    config.title = title;
    config.image = [UIImage systemImageNamed:symbol];
    config.imagePadding = 6;
    config.cornerStyle = UIButtonConfigurationCornerStyleMedium;
    UIButton *button = [UIButton buttonWithConfiguration:config primaryAction:nil];
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (void)buildUI {
    // Üst butonlar
    self.importButton = [self makeFilledButtonWithTitle:@"Ses Yükle" symbol:@"square.and.arrow.down" action:@selector(importTapped)];
    self.recordButton = [self makeFilledButtonWithTitle:@"Kayıt Başlat" symbol:@"mic.fill" action:@selector(recordTapped)];

    UIStackView *buttons = [[UIStackView alloc] initWithArrangedSubviews:@[self.importButton, self.recordButton]];
    buttons.axis = UILayoutConstraintAxisHorizontal;
    buttons.distribution = UIStackViewDistributionFillEqually;
    buttons.spacing = 12;

    self.statusLabel = [[UILabel alloc] init];
    self.statusLabel.font = [UIFont monospacedDigitSystemFontOfSize:15 weight:UIFontWeightSemibold];
    self.statusLabel.textAlignment = NSTextAlignmentCenter;
    self.statusLabel.hidden = YES;

    UIStackView *header = [[UIStackView alloc] initWithArrangedSubviews:@[buttons, self.statusLabel]];
    header.axis = UILayoutConstraintAxisVertical;
    header.spacing = 10;
    header.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:header];

    // Ses listesi
    self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.rowHeight = 64;
    self.tableView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.tableView];

    // Liste boşken görünecek yazı
    self.emptyLabel = [[UILabel alloc] init];
    self.emptyLabel.text = @"Henüz ses yok.\n\"Ses Yükle\" ile dosya seç ya da \"Kayıt Başlat\" ile kayıt yap.";
    self.emptyLabel.numberOfLines = 0;
    self.emptyLabel.textAlignment = NSTextAlignmentCenter;
    self.emptyLabel.textColor = [UIColor secondaryLabelColor];
    self.emptyLabel.font = [UIFont systemFontOfSize:16];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [header.topAnchor constraintEqualToAnchor:safe.topAnchor constant:12],
        [header.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:16],
        [header.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-16],

        [self.tableView.topAnchor constraintEqualToAnchor:header.bottomAnchor constant:10],
        [self.tableView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.tableView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.tableView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]
    ]];
}

- (UIButton *)makePlayButton {
    UIButtonConfiguration *config = [UIButtonConfiguration borderedTintedButtonConfiguration];
    config.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    config.buttonSize = UIButtonConfigurationSizeSmall;
    config.imagePadding = 4;
    config.title = @"Oynat";
    config.image = [UIImage systemImageNamed:@"play.fill"];
    UIButton *button = [UIButton buttonWithConfiguration:config primaryAction:nil];
    button.frame = CGRectMake(0, 0, 100, 34);
    [button addTarget:self action:@selector(playButtonTapped:) forControlEvents:UIControlEventTouchUpInside];
    return button;
}

#pragma mark - Veri

- (void)reloadFiles {
    self.files = [[AudioManager sharedManager] allAudioFiles];
    [self.tableView reloadData];
    [self updateEmptyState];
}

- (void)updateEmptyState {
    self.tableView.backgroundView = self.files.count == 0 ? self.emptyLabel : nil;
}

- (void)libraryChanged {
    if (self.suppressReload) return;
    [self reloadFiles];
}

#pragma mark - Hücre yapılandırma

- (void)configureCell:(UITableViewCell *)cell forURL:(NSURL *)url {
    AudioManager *manager = [AudioManager sharedManager];
    BOOL previewing = [manager isPreviewingURL:url];

    cell.textLabel.text = [manager displayNameForURL:url];
    cell.detailTextLabel.text = [NSString stringWithFormat:@"Süre: %@", [AudioManager formatTime:[manager durationForURL:url]]];
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];

    UIButton *button = (UIButton *)cell.accessoryView;
    UIButtonConfiguration *config = button.configuration;
    config.title = previewing ? @"Durdur" : @"Oynat";
    config.image = [UIImage systemImageNamed:previewing ? @"stop.fill" : @"play.fill"];
    button.configuration = config;
}

// Çalma durumu değişince görünen hücrelerdeki butonları güncelle
- (void)refreshPlayButtons {
    for (UITableViewCell *cell in self.tableView.visibleCells) {
        NSIndexPath *indexPath = [self.tableView indexPathForCell:cell];
        if (!indexPath || indexPath.row >= (NSInteger)self.files.count) continue;
        [self configureCell:cell forURL:self.files[indexPath.row]];
    }
}

- (void)playbackChanged {
    [self refreshPlayButtons];
}

#pragma mark - UITableViewDataSource

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.files.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:kCellID];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:kCellID];
        cell.accessoryView = [self makePlayButton];
    }
    [self configureCell:cell forURL:self.files[indexPath.row]];
    return cell;
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return YES;
}

- (NSString *)tableView:(UITableView *)tableView titleForDeleteConfirmationButtonForRowAtIndexPath:(NSIndexPath *)indexPath {
    return @"Sil";
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle != UITableViewCellEditingStyleDelete) return;
    NSURL *url = self.files[indexPath.row];
    NSError *error = nil;

    self.suppressReload = YES;
    BOOL ok = [[AudioManager sharedManager] deleteFileAtURL:url error:&error];
    self.suppressReload = NO;

    if (ok) {
        self.files = [[AudioManager sharedManager] allAudioFiles];
        [tableView deleteRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationFade];
        [self updateEmptyState];
    } else {
        [self showAlertWithTitle:@"Silinemedi" message:error.localizedDescription ?: @"Dosya silinemedi."];
    }
}

#pragma mark - UITableViewDelegate

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [self togglePreviewForURL:self.files[indexPath.row]];
}

#pragma mark - Önizleme (sadece ilk 5 saniye)

- (void)playButtonTapped:(UIButton *)sender {
    CGPoint center = CGPointMake(CGRectGetMidX(sender.bounds), CGRectGetMidY(sender.bounds));
    CGPoint point = [sender convertPoint:center toView:self.tableView];
    NSIndexPath *indexPath = [self.tableView indexPathForRowAtPoint:point];
    if (!indexPath || indexPath.row >= (NSInteger)self.files.count) return;
    [self togglePreviewForURL:self.files[indexPath.row]];
}

- (void)togglePreviewForURL:(NSURL *)url {
    AudioManager *manager = [AudioManager sharedManager];
    // Aynı ses önizleniyorsa durdur
    if ([manager isPreviewingURL:url]) {
        [manager stop];
        return;
    }
    NSError *error = nil;
    // Listeden çalarken yalnızca ilk 5 saniye çalar
    if (![manager playPreviewOfURL:url seconds:OAPreviewSeconds error:&error]) {
        [self showAlertWithTitle:@"Çalınamadı" message:error.localizedDescription ?: @"Bu ses çalınamadı."];
    }
}

#pragma mark - Ses yükleme

- (void)importTapped {
    // mp3 ve mp4 (ve m4a) seçimi; Import modu dosyayı geçici klasöre kopyalar
    UIDocumentPickerViewController *picker =
        [[UIDocumentPickerViewController alloc] initWithDocumentTypes:@[@"public.mp3", @"public.mpeg-4", @"public.mpeg-4-audio"]
                                                               inMode:UIDocumentPickerModeImport];
    picker.delegate = self;
    picker.allowsMultipleSelection = YES;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    if (urls.count == 0) return;
    self.importing = YES;
    [self refreshRecordingUI];

    dispatch_group_t group = dispatch_group_create();
    NSMutableArray<NSString *> *errors = [NSMutableArray array];

    for (NSURL *url in urls) {
        dispatch_group_enter(group);
        [[AudioManager sharedManager] importFileAtURL:url completion:^(NSURL *destination, NSError *error) {
            if (error) {
                [errors addObject:[NSString stringWithFormat:@"%@: %@", url.lastPathComponent, error.localizedDescription]];
            }
            dispatch_group_leave(group);
        }];
    }

    __weak typeof(self) weakSelf = self;
    dispatch_group_notify(group, dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        strongSelf.importing = NO;
        [strongSelf reloadFiles];
        [strongSelf refreshRecordingUI];
        if (errors.count > 0) {
            [strongSelf showAlertWithTitle:@"İçe aktarma hatası" message:[errors componentsJoinedByString:@"\n"]];
        }
    });
}

- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller {
    // Kullanıcı vazgeçti; yapılacak bir şey yok
}

#pragma mark - Kayıt

- (void)recordTapped {
    AudioManager *manager = [AudioManager sharedManager];
    if (manager.recording) {
        [manager stopRecording];
        return;
    }
    __weak typeof(self) weakSelf = self;
    [manager requestRecordPermission:^(BOOL granted) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        if (!granted) {
            [strongSelf showPermissionDeniedAlert];
            return;
        }
        NSError *error = nil;
        if (![[AudioManager sharedManager] startRecording:&error]) {
            [strongSelf showAlertWithTitle:@"Kayıt başlatılamadı" message:error.localizedDescription ?: @"Bilinmeyen hata."];
        }
    }];
}

- (void)recordingChanged {
    [self refreshRecordingUI];
}

- (void)refreshRecordingUI {
    AudioManager *manager = [AudioManager sharedManager];
    BOOL recording = manager.recording;

    UIButtonConfiguration *config = self.recordButton.configuration;
    config.title = recording ? @"Kayıt Durdur" : @"Kayıt Başlat";
    config.image = [UIImage systemImageNamed:recording ? @"stop.circle.fill" : @"mic.fill"];
    config.baseBackgroundColor = recording ? [UIColor systemRedColor] : nil;
    self.recordButton.configuration = config;
    self.importButton.enabled = !recording && !self.importing;

    // Kayıt süresini gösteren zamanlayıcı
    if (recording && !self.recordTimer && self.isViewLoaded && self.view.window) {
        __weak typeof(self) weakSelf = self;
        self.recordTimer = [NSTimer scheduledTimerWithTimeInterval:0.5 repeats:YES block:^(NSTimer *timer) {
            [weakSelf refreshStatus];
        }];
    } else if (!recording) {
        [self.recordTimer invalidate];
        self.recordTimer = nil;
    }
    [self refreshStatus];
}

- (void)refreshStatus {
    AudioManager *manager = [AudioManager sharedManager];
    if (manager.recording) {
        self.statusLabel.text = [NSString stringWithFormat:@"● Kayıt yapılıyor  %@", [AudioManager formatTime:manager.recordingTime]];
        self.statusLabel.textColor = [UIColor systemRedColor];
        self.statusLabel.hidden = NO;
    } else if (self.importing) {
        self.statusLabel.text = @"Ses içe aktarılıyor…";
        self.statusLabel.textColor = [UIColor secondaryLabelColor];
        self.statusLabel.hidden = NO;
    } else {
        self.statusLabel.hidden = YES;
    }
}

#pragma mark - Uyarılar

- (void)showPermissionDeniedAlert {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Mikrofon izni gerekli"
                                                                   message:@"Kayıt yapabilmek için Ayarlar'dan mikrofon erişimine izin ver."
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Vazgeç" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Ayarlar'ı Aç" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSURL *settingsURL = [NSURL URLWithString:UIApplicationOpenSettingsURLString];
        [[UIApplication sharedApplication] openURL:settingsURL options:@{} completionHandler:nil];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)showAlertWithTitle:(NSString *)title message:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Tamam" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end
