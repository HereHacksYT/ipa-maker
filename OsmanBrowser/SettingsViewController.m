#import "SettingsViewController.h"
#import "AppDelegate.h"
#import "HistoryManager.h"
#import <WebKit/WebKit.h>

@interface SettingsViewController () <UITextFieldDelegate>

@property (nonatomic, strong) NSArray<NSDictionary *> *presetColors;
@property (nonatomic, strong) NSArray<NSString *> *searchEngines;

// RGB ayar hücresi
@property (nonatomic, strong) UIView *rgbPreview;
@property (nonatomic, strong) UILabel *rgbValueLabel;
@property (nonatomic, strong) NSMutableArray<UISlider *> *rgbSliders;
@property (nonatomic, strong) UITextField *rgbTextField;

@end

@implementation SettingsViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Ayarlar";
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;

    // Hazır 5 tema rengi tanımı
    self.presetColors = @[
        @{@"name": @"Mavi",    @"hex": @"#007AFF"},
        @{@"name": @"Kırmızı", @"hex": @"#FF3B30"},
        @{@"name": @"Yeşil",   @"hex": @"#34C759"},
        @{@"name": @"Mor",     @"hex": @"#AF52DE"},
        @{@"name": @"Turuncu", @"hex": @"#FF9500"}
    ];

    // Desteklenen arama motorları
    self.searchEngines = @[@"Google", @"DuckDuckGo", @"Bing"];
}

- (UIColor *)currentAccentColor {
    NSString *hex = [[NSUserDefaults standardUserDefaults] stringForKey:@"accentColorHex"];
    return [AppDelegate colorFromHexString:hex];
}

- (void)loadCurrentRGBRed:(NSInteger *)r green:(NSInteger *)g blue:(NSInteger *)b {
    NSString *hex = [[NSUserDefaults standardUserDefaults] stringForKey:@"accentColorHex"];
    [AppDelegate getRed:r green:g blue:b fromHexString:hex];
}

// Seçilen RGB değerini kaydeder ve tüm uygulamaya uygular
- (void)saveAccentRed:(NSInteger)r green:(NSInteger)g blue:(NSInteger)b {
    NSString *hex = [AppDelegate hexStringFromRed:r green:g blue:b];
    [[NSUserDefaults standardUserDefaults] setObject:hex forKey:@"accentColorHex"];
    [[NSNotificationCenter defaultCenter] postNotificationName:@"OsmanBrowserAccentColorDidChange" object:nil];
}

#pragma mark - UITableViewDataSource

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 5;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    switch (section) {
        case 0: return @"Görünüm";
        case 1: return @"Arama Motoru";
        case 2: return @"Gizlilik ve Hesap";
        case 3: return @"Hakkında";
        case 4: return @"Geliştirici";
        default: return nil;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) {
        return @"Tema rengini R, G, B değerleriyle (0–255) ayarla. Örnek: 0,255,0 yeşildir. Slider'ları kaydırabilir ya da değeri yazıp Bitti'ye basabilirsin (#00FF00 da olur).";
    }
    if (section == 2) {
        return @"Google Hesabını Kaydet açıkken giriş yaptığın oturumlar uygulama kapansa da korunur. Kapalıyken gizli oturum kullanılır ve hiçbir şey saklanmaz. Şifreler uygulama tarafından okunmaz veya saklanmaz; oturum çerezleri tarayıcı motorunda tutulur.";
    }
    return nil;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    switch (section) {
        case 0: return 4; // Başlık, hazır renkler, RGB sliderları, RGB yazı alanı
        case 1: return 1; // Arama motoru UISegmentedControl satırı
        case 2: return 5; // 3 anahtar + Geçmişi Temizle + Oturum Verilerini Sil
        case 3: return 3; // Uygulama, Yapımcı, Sürüm
        case 4: return 1; // JIT Gerekmez
        default: return 0;
    }
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UIColor *accent = [self currentAccentColor];

    // BÖLÜM 0: Görünüm
    if (indexPath.section == 0) {
        if (indexPath.row == 0) {
            UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            cell.textLabel.text = @"Tema Rengi — by OsmanBurda";
            cell.textLabel.font = [UIFont boldSystemFontOfSize:16];
            cell.textLabel.textColor = accent;
            return cell;
        } else if (indexPath.row == 1) {
            return [self presetColorsCell];
        } else if (indexPath.row == 2) {
            return [self rgbSlidersCell];
        } else {
            return [self rgbTextFieldCell];
        }
    }

    // BÖLÜM 1: Arama Motoru
    if (indexPath.section == 1) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;

        UISegmentedControl *engineControl = [[UISegmentedControl alloc] initWithItems:self.searchEngines];
        engineControl.translatesAutoresizingMaskIntoConstraints = NO;

        NSString *currentEngine = [[NSUserDefaults standardUserDefaults] stringForKey:@"searchEngine"];
        NSInteger selectedIdx = [self.searchEngines indexOfObject:currentEngine];
        engineControl.selectedSegmentIndex = (selectedIdx != NSNotFound) ? selectedIdx : 0;

        [engineControl addTarget:self action:@selector(searchEngineChanged:) forControlEvents:UIControlEventValueChanged];
        [cell.contentView addSubview:engineControl];

        [NSLayoutConstraint activateConstraints:@[
            [engineControl.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:10],
            [engineControl.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-10],
            [engineControl.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:16],
            [engineControl.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor constant:-16]
        ]];

        return cell;
    }

    // BÖLÜM 2: Gizlilik ve Hesap
    if (indexPath.section == 2) {
        if (indexPath.row <= 2) {
            NSArray<NSString *> *titles = @[@"Geçmişi Kaydet", @"Google Hesabını Kaydet", @"Reklam Engelleyici"];
            NSArray<NSString *> *subtitles = @[
                @"Ziyaret edilen sayfalar Geçmiş sekmesinde listelenir",
                @"Açıkken oturumun uygulama kapansa da korunur",
                @"Bilinen reklam ve izleyici adreslerini engeller"
            ];
            NSArray<NSString *> *keys = @[@"historyEnabled", @"saveGoogleAccount", @"adBlockEnabled"];

            UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            cell.textLabel.text = titles[indexPath.row];
            cell.detailTextLabel.text = subtitles[indexPath.row];
            cell.detailTextLabel.numberOfLines = 0;
            cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];

            UISwitch *toggle = [[UISwitch alloc] init];
            toggle.tag = indexPath.row;
            toggle.on = [[NSUserDefaults standardUserDefaults] boolForKey:keys[indexPath.row]];
            toggle.onTintColor = accent;
            [toggle addTarget:self action:@selector(switchChanged:) forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = toggle;
            return cell;
        }

        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        cell.textLabel.textColor = [UIColor systemRedColor];
        cell.textLabel.text = (indexPath.row == 3) ? @"Geçmişi Temizle" : @"Oturum Verilerini Sil (Çerez, Önbellek)";
        return cell;
    }

    // BÖLÜM 3: Hakkında
    if (indexPath.section == 3) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;

        if (indexPath.row == 0) {
            cell.textLabel.text = @"Uygulama: OsmanBrowser";
        } else if (indexPath.row == 1) {
            cell.textLabel.text = @"Yapımcı: OsmanBurda";
            cell.textLabel.font = [UIFont boldSystemFontOfSize:17];
            cell.textLabel.textColor = accent;
        } else {
            cell.textLabel.text = @"Sürüm: 2.0.0";
        }
        return cell;
    }

    // BÖLÜM 4: Geliştirici
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.textLabel.text = @"JIT Gerekmez";
    cell.detailTextLabel.text = @"WKWebView kendi sürecinde çalışır";
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    return cell;
}

#pragma mark - Hücre Üreticileri (Görünüm)

- (UITableViewCell *)presetColorsCell {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;

    UIStackView *stack = [[UIStackView alloc] init];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisHorizontal;
    stack.distribution = UIStackViewDistributionEqualSpacing;
    stack.alignment = UIStackViewAlignmentCenter;
    [cell.contentView addSubview:stack];

    NSString *savedHex = [[NSUserDefaults standardUserDefaults] stringForKey:@"accentColorHex"];

    for (NSInteger i = 0; i < self.presetColors.count; i++) {
        NSDictionary *item = self.presetColors[i];
        NSString *hex = item[@"hex"];
        UIColor *btnColor = [AppDelegate colorFromHexString:hex];

        UIButton *colorBtn = [UIButton buttonWithType:UIButtonTypeCustom];
        colorBtn.translatesAutoresizingMaskIntoConstraints = NO;
        colorBtn.backgroundColor = btnColor;
        colorBtn.layer.cornerRadius = 18.0;
        colorBtn.tag = i;
        colorBtn.accessibilityLabel = item[@"name"];

        if ([savedHex.uppercaseString isEqualToString:hex.uppercaseString]) {
            colorBtn.layer.borderWidth = 3.0;
            colorBtn.layer.borderColor = [UIColor labelColor].CGColor;
        } else {
            colorBtn.layer.borderWidth = 1.0;
            colorBtn.layer.borderColor = [UIColor separatorColor].CGColor;
        }

        [colorBtn addTarget:self action:@selector(presetColorTapped:) forControlEvents:UIControlEventTouchUpInside];
        [NSLayoutConstraint activateConstraints:@[
            [colorBtn.widthAnchor constraintEqualToConstant:36],
            [colorBtn.heightAnchor constraintEqualToConstant:36]
        ]];
        [stack addArrangedSubview:colorBtn];
    }

    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:12],
        [stack.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-12],
        [stack.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:24],
        [stack.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor constant:-24]
    ]];

    return cell;
}

- (UITableViewCell *)rgbSlidersCell {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;

    NSInteger r = 0, g = 0, b = 0;
    [self loadCurrentRGBRed:&r green:&g blue:&b];

    // Önizleme kutusu + değer yazısı
    self.rgbPreview = [[UIView alloc] init];
    self.rgbPreview.translatesAutoresizingMaskIntoConstraints = NO;
    self.rgbPreview.layer.cornerRadius = 8.0;
    self.rgbPreview.layer.borderWidth = 1.0;
    self.rgbPreview.layer.borderColor = [UIColor separatorColor].CGColor;
    self.rgbPreview.backgroundColor = [AppDelegate colorFromHexString:[AppDelegate hexStringFromRed:r green:g blue:b]];
    [NSLayoutConstraint activateConstraints:@[
        [self.rgbPreview.widthAnchor constraintEqualToConstant:44],
        [self.rgbPreview.heightAnchor constraintEqualToConstant:28]
    ]];

    self.rgbValueLabel = [[UILabel alloc] init];
    self.rgbValueLabel.font = [UIFont monospacedSystemFontOfSize:15 weight:UIFontWeightMedium];
    self.rgbValueLabel.text = [NSString stringWithFormat:@"RGB: %ld, %ld, %ld", (long)r, (long)g, (long)b];

    UIStackView *header = [[UIStackView alloc] initWithArrangedSubviews:@[self.rgbPreview, self.rgbValueLabel]];
    header.axis = UILayoutConstraintAxisHorizontal;
    header.spacing = 12;
    header.alignment = UIStackViewAlignmentCenter;

    UIStackView *column = [[UIStackView alloc] init];
    column.translatesAutoresizingMaskIntoConstraints = NO;
    column.axis = UILayoutConstraintAxisVertical;
    column.spacing = 10;
    [column addArrangedSubview:header];

    // R, G, B sliderları
    self.rgbSliders = [NSMutableArray array];
    NSArray<NSString *> *letters = @[@"R", @"G", @"B"];
    NSArray<UIColor *> *tints = @[[UIColor systemRedColor], [UIColor systemGreenColor], [UIColor systemBlueColor]];
    NSInteger values[3] = { r, g, b };

    for (NSInteger i = 0; i < 3; i++) {
        UILabel *letter = [[UILabel alloc] init];
        letter.text = letters[i];
        letter.font = [UIFont systemFontOfSize:14 weight:UIFontWeightBold];
        letter.textColor = tints[i];
        [letter.widthAnchor constraintEqualToConstant:18].active = YES;

        UISlider *slider = [[UISlider alloc] init];
        slider.minimumValue = 0;
        slider.maximumValue = 255;
        slider.value = (float)values[i];
        slider.tag = i;
        slider.minimumTrackTintColor = tints[i];
        [slider addTarget:self action:@selector(rgbSliderChanged:) forControlEvents:UIControlEventValueChanged];
        [slider addTarget:self
                   action:@selector(rgbSliderReleased:)
         forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
        [self.rgbSliders addObject:slider];

        UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[letter, slider]];
        row.axis = UILayoutConstraintAxisHorizontal;
        row.spacing = 10;
        row.alignment = UIStackViewAlignmentCenter;
        [column addArrangedSubview:row];
    }

    [cell.contentView addSubview:column];
    [NSLayoutConstraint activateConstraints:@[
        [column.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:12],
        [column.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-12],
        [column.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:20],
        [column.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor constant:-20]
    ]];

    return cell;
}

- (UITableViewCell *)rgbTextFieldCell {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;

    NSInteger r = 0, g = 0, b = 0;
    [self loadCurrentRGBRed:&r green:&g blue:&b];

    UITextField *field = [[UITextField alloc] init];
    field.translatesAutoresizingMaskIntoConstraints = NO;
    field.placeholder = @"R,G,B yaz: 0,255,0 veya #00FF00";
    field.keyboardType = UIKeyboardTypeNumbersAndPunctuation;
    field.returnKeyType = UIReturnKeyDone;
    field.autocorrectionType = UITextAutocorrectionTypeNo;
    field.autocapitalizationType = UITextAutocapitalizationTypeNone;
    field.clearButtonMode = UITextFieldViewModeWhileEditing;
    field.font = [UIFont monospacedSystemFontOfSize:15 weight:UIFontWeightRegular];
    field.text = [NSString stringWithFormat:@"%ld,%ld,%ld", (long)r, (long)g, (long)b];
    field.delegate = self;
    [cell.contentView addSubview:field];
    self.rgbTextField = field;

    [NSLayoutConstraint activateConstraints:@[
        [field.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:12],
        [field.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-12],
        [field.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:20],
        [field.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor constant:-20]
    ]];

    return cell;
}

#pragma mark - RGB Girişi

// "0,255,0" veya "#00FF00" biçimini çözer
- (BOOL)parseColorInput:(NSString *)input red:(NSInteger *)r green:(NSInteger *)g blue:(NSInteger *)b {
    NSString *text = [input stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (text.length == 0) return NO;

    // Hex biçimi
    if ([text hasPrefix:@"#"]) {
        if (text.length != 7) return NO;
        NSScanner *scanner = [NSScanner scannerWithString:[text substringFromIndex:1]];
        unsigned int value = 0;
        if (![scanner scanHexInt:&value] || !scanner.isAtEnd) return NO;
        *r = (value >> 16) & 0xFF;
        *g = (value >> 8) & 0xFF;
        *b = value & 0xFF;
        return YES;
    }

    // Ondalık R,G,B biçimi (virgül, boşluk veya noktalı virgül ayırıcı)
    NSCharacterSet *separators = [NSCharacterSet characterSetWithCharactersInString:@", ;"];
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    for (NSString *piece in [text componentsSeparatedByCharactersInSet:separators]) {
        if (piece.length > 0) [parts addObject:piece];
    }
    if (parts.count != 3) return NO;

    NSInteger values[3] = {0, 0, 0};
    for (NSInteger i = 0; i < 3; i++) {
        NSScanner *scanner = [NSScanner scannerWithString:parts[i]];
        NSInteger value = 0;
        if (![scanner scanInteger:&value] || !scanner.isAtEnd || value < 0 || value > 255) {
            return NO;
        }
        values[i] = value;
    }
    *r = values[0];
    *g = values[1];
    *b = values[2];
    return YES;
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];

    NSInteger r = 0, g = 0, b = 0;
    if ([self parseColorInput:textField.text red:&r green:&g blue:&b]) {
        [self saveAccentRed:r green:g blue:b];
        [self.tableView reloadData];
    } else {
        [self.tableView reloadData];
        [self showMessage:@"Geçersiz Değer" text:@"0 ile 255 arasında üç sayı gir. Örnek: 0,255,0 ya da #00FF00"];
    }
    return YES;
}

- (void)rgbSliderChanged:(UISlider *)sender {
    NSInteger r = (NSInteger)lround(self.rgbSliders[0].value);
    NSInteger g = (NSInteger)lround(self.rgbSliders[1].value);
    NSInteger b = (NSInteger)lround(self.rgbSliders[2].value);

    self.rgbValueLabel.text = [NSString stringWithFormat:@"RGB: %ld, %ld, %ld", (long)r, (long)g, (long)b];
    self.rgbPreview.backgroundColor = [AppDelegate colorFromHexString:[AppDelegate hexStringFromRed:r green:g blue:b]];
    self.rgbTextField.text = [NSString stringWithFormat:@"%ld,%ld,%ld", (long)r, (long)g, (long)b];

    [self saveAccentRed:r green:g blue:b];
}

- (void)rgbSliderReleased:(UISlider *)sender {
    // Parmak kalkınca tabloyu yenile (başlık / hazır renk çerçevesi güncellensin)
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.tableView reloadData];
    });
}

#pragma mark - Ayar Eylemleri

- (void)presetColorTapped:(UIButton *)sender {
    if (sender.tag < 0 || sender.tag >= self.presetColors.count) return;
    NSString *selectedHex = self.presetColors[sender.tag][@"hex"];

    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setObject:selectedHex forKey:@"accentColorHex"];
    [defaults synchronize];

    // Tüm uygulama genelinde vurgu rengini güncelle
    [[NSNotificationCenter defaultCenter] postNotificationName:@"OsmanBrowserAccentColorDidChange" object:nil];
    [self.tableView reloadData];
}

- (void)searchEngineChanged:(UISegmentedControl *)sender {
    NSInteger idx = sender.selectedSegmentIndex;
    if (idx >= 0 && idx < self.searchEngines.count) {
        NSString *selectedEngine = self.searchEngines[idx];
        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
        [defaults setObject:selectedEngine forKey:@"searchEngine"];
        [defaults synchronize];
    }
}

- (void)switchChanged:(UISwitch *)sender {
    NSArray<NSString *> *keys = @[@"historyEnabled", @"saveGoogleAccount", @"adBlockEnabled"];
    if (sender.tag < 0 || sender.tag >= keys.count) return;

    NSString *key = keys[sender.tag];
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setBool:sender.isOn forKey:key];
    [defaults synchronize];

    // Tarayıcı bu bildirimle web görünümünü / reklam kurallarını günceller
    [[NSNotificationCenter defaultCenter] postNotificationName:OsmanSettingsDidChangeNotification
                                                        object:nil
                                                      userInfo:@{@"key": key}];
}

#pragma mark - UITableViewDelegate

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section != 2) return;

    if (indexPath.row == 3) {
        [self confirmWithTitle:@"Geçmişi Temizle"
                       message:@"Tüm geçmiş kayıtları silinecek."
                  actionTitle:@"Sil"
                       action:^{
            [[HistoryManager shared] clearAll];
            [self showMessage:@"Tamam" text:@"Geçmiş silindi."];
        }];
    } else if (indexPath.row == 4) {
        [self confirmWithTitle:@"Oturum Verilerini Sil"
                       message:@"Çerezler ve önbellek silinecek. Google dahil tüm sitelerdeki oturumların kapanır."
                  actionTitle:@"Sil"
                       action:^{
            NSSet *types = [WKWebsiteDataStore allWebsiteDataTypes];
            NSDate *since = [NSDate dateWithTimeIntervalSince1970:0];
            [[WKWebsiteDataStore defaultDataStore] removeDataOfTypes:types
                                                       modifiedSince:since
                                                   completionHandler:^{
                dispatch_async(dispatch_get_main_queue(), ^{
                    [self showMessage:@"Tamam" text:@"Oturum verileri silindi. Açık sayfayı yenilediğinde çıkış yapmış olursun."];
                });
            }];
        }];
    }
}

#pragma mark - Yardımcılar

- (void)confirmWithTitle:(NSString *)title message:(NSString *)message actionTitle:(NSString *)actionTitle action:(void (^)(void))action {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Vazgeç" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:actionTitle style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
        if (action) action();
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)showMessage:(NSString *)title text:(NSString *)text {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                   message:text
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Tamam" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end
