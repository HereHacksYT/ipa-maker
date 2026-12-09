#import "SettingsViewController.h"
#import "AppDelegate.h"
#import "HistoryManager.h"
#import "LocalServer.h"
#import "RootTabBarController.h"
#import "UIStyle.h"
#import <WebKit/WebKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

// Bölüm numaraları
typedef NS_ENUM(NSInteger, SettingsSection) {
    SettingsSectionAppearance = 0,
    SettingsSectionSearch,
    SettingsSectionBrowser,
    SettingsSectionPrivacy,
    SettingsSectionServer,
    SettingsSectionAbout,
    SettingsSectionDeveloper,
    SettingsSectionCount
};

static const NSInteger kPortFieldTag = 99;

@interface SettingsViewController () <UITextFieldDelegate, UIDocumentPickerDelegate>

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

    // Hazır tema renkleri
    self.presetColors = @[
        @{@"name": @"Mavi",    @"hex": @"#007AFF"},
        @{@"name": @"Kırmızı", @"hex": @"#FF3B30"},
        @{@"name": @"Yeşil",   @"hex": @"#34C759"},
        @{@"name": @"Mor",     @"hex": @"#AF52DE"},
        @{@"name": @"Turuncu", @"hex": @"#FF9500"},
        @{@"name": @"Gümüş",   @"hex": @"#C7C7CC"}
    ];

    // Desteklenen arama motorları
    self.searchEngines = @[@"Google", @"DuckDuckGo", @"Bing"];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    // Sunucu durumu / IP adresi değişmiş olabilir
    [self.tableView reloadData];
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

- (void)postSettingsChangeForKey:(NSString *)key {
    [[NSNotificationCenter defaultCenter] postNotificationName:OsmanSettingsDidChangeNotification
                                                        object:nil
                                                      userInfo:@{@"key": key}];
}

#pragma mark - Tablo yapısı

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return SettingsSectionCount;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    switch (section) {
        case SettingsSectionAppearance: return @"Görünüm";
        case SettingsSectionSearch:     return @"Arama Motoru";
        case SettingsSectionBrowser:    return @"Tarayıcı";
        case SettingsSectionPrivacy:    return @"Gizlilik ve Hesap";
        case SettingsSectionServer:     return @"Yerel Sunucu";
        case SettingsSectionAbout:      return @"Hakkında";
        case SettingsSectionDeveloper:  return @"Geliştirici";
        default: return nil;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    switch (section) {
        case SettingsSectionAppearance:
            return @"Arayüz stilini seç. OsmanBrowser logoya uygun siyah/gümüş görünümdür. Tema rengini R, G, B değerleriyle (0–255) ayarla; örnek: 0,255,0 yeşildir (#00FF00 da olur).";
        case SettingsSectionBrowser:
            return @"Ekranı Açık Tut açıkken uygulama öndeyken telefon kendiliğinden kararmaz. Varsayılan tarayıcı seçeneği Ayarlar'da görünmüyorsa kurulum yöntemin bu yetkiye izin vermiyordur (TrollStore veya jailbreak gerekir).";
        case SettingsSectionPrivacy:
            return @"Google Hesabını Kaydet açıkken giriş yaptığın oturumlar uygulama kapansa da korunur. Kapalıyken gizli oturum kullanılır. Şifreler uygulama tarafından okunmaz veya saklanmaz. Gizli sekmeler her zaman geçmişe yazılmaz.";
        case SettingsSectionServer:
            return @"Dosyalar Dosyalar › OsmanBrowser › Sites klasöründen sunulur; index.html varsa otomatik açılır. iOS uygulama arka plandayken sunucuyu durdurur, yani yalnızca uygulama açıkken çalışır.";
        default:
            return nil;
    }
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    switch (section) {
        case SettingsSectionAppearance: return 5; // başlık, hazır renkler, RGB sliderları, RGB yazı alanı, arayüz stili
        case SettingsSectionSearch:     return 1;
        case SettingsSectionBrowser:    return 2; // ekranı açık tut, varsayılan tarayıcı
        case SettingsSectionPrivacy:    return 5; // 3 anahtar + geçmişi temizle + oturum verilerini sil
        case SettingsSectionServer:     return 5; // anahtar, adres, port, dosya ekle, klasörü aç
        case SettingsSectionAbout:      return 3;
        case SettingsSectionDeveloper:  return 1;
        default: return 0;
    }
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UIColor *accent = [self currentAccentColor];

    switch (indexPath.section) {
        case SettingsSectionAppearance:
            switch (indexPath.row) {
                case 0: {
                    UITableViewCell *cell = [self plainCell];
                    cell.textLabel.text = @"Tema Rengi — by OsmanBurda";
                    cell.textLabel.font = [UIFont boldSystemFontOfSize:16];
                    cell.textLabel.textColor = accent;
                    return cell;
                }
                case 1: return [self presetColorsCell];
                case 2: return [self rgbSlidersCell];
                case 3: return [self rgbTextFieldCell];
                default: return [self uiStyleCell];
            }

        case SettingsSectionSearch:
            return [self searchEngineCell];

        case SettingsSectionBrowser:
            if (indexPath.row == 0) {
                return [self switchCellWithTitle:@"Ekranı Açık Tut"
                                        subtitle:@"Açıkken telefon kendiliğinden kararmaz"
                                             key:@"keepScreenOn"
                                             tag:3
                                          accent:accent];
            } else {
                UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
                cell.textLabel.text = @"Varsayılan Tarayıcı Yap";
                cell.textLabel.textColor = accent;
                cell.detailTextLabel.text = @"Ayarlar › OsmanBrowser › Varsayılan Tarayıcı Uygulaması";
                cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
                cell.detailTextLabel.numberOfLines = 0;
                return cell;
            }

        case SettingsSectionPrivacy:
            if (indexPath.row == 0) {
                return [self switchCellWithTitle:@"Geçmişi Kaydet"
                                        subtitle:@"Ziyaret edilen sayfalar Geçmiş sekmesinde listelenir"
                                             key:@"historyEnabled" tag:0 accent:accent];
            } else if (indexPath.row == 1) {
                return [self switchCellWithTitle:@"Google Hesabını Kaydet"
                                        subtitle:@"Açıkken oturumun uygulama kapansa da korunur"
                                             key:@"saveGoogleAccount" tag:1 accent:accent];
            } else if (indexPath.row == 2) {
                return [self switchCellWithTitle:@"Reklam Engelleyici"
                                        subtitle:@"Bilinen reklam ve izleyici adreslerini engeller"
                                             key:@"adBlockEnabled" tag:2 accent:accent];
            } else {
                UITableViewCell *cell = [self plainCell];
                cell.selectionStyle = UITableViewCellSelectionStyleDefault;
                cell.textLabel.textColor = [UIColor systemRedColor];
                cell.textLabel.text = (indexPath.row == 3) ? @"Geçmişi Temizle" : @"Oturum Verilerini Sil (Çerez, Önbellek)";
                return cell;
            }

        case SettingsSectionServer:
            return [self serverCellForRow:indexPath.row accent:accent];

        case SettingsSectionAbout: {
            UITableViewCell *cell = [self plainCell];
            if (indexPath.row == 0) {
                cell.textLabel.text = @"Uygulama: OsmanBrowser";
            } else if (indexPath.row == 1) {
                cell.textLabel.text = @"Yapımcı: OsmanBurda";
                cell.textLabel.font = [UIFont boldSystemFontOfSize:17];
                cell.textLabel.textColor = accent;
            } else {
                cell.textLabel.text = @"Sürüm: 3.0.0";
            }
            return cell;
        }

        default: {
            UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            cell.textLabel.text = @"JIT Gerekmez";
            cell.detailTextLabel.text = @"WKWebView kendi sürecinde çalışır";
            cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
            return cell;
        }
    }
}

#pragma mark - Hücre üreticileri

- (UITableViewCell *)plainCell {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    return cell;
}

- (UITableViewCell *)switchCellWithTitle:(NSString *)title
                                subtitle:(NSString *)subtitle
                                     key:(NSString *)key
                                     tag:(NSInteger)tag
                                  accent:(UIColor *)accent {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.textLabel.text = title;
    cell.detailTextLabel.text = subtitle;
    cell.detailTextLabel.numberOfLines = 0;
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];

    UISwitch *toggle = [[UISwitch alloc] init];
    toggle.tag = tag;
    toggle.on = [[NSUserDefaults standardUserDefaults] boolForKey:key];
    toggle.onTintColor = accent;
    [toggle addTarget:self action:@selector(switchChanged:) forControlEvents:UIControlEventValueChanged];
    cell.accessoryView = toggle;
    return cell;
}

- (UITableViewCell *)searchEngineCell {
    UITableViewCell *cell = [self plainCell];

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

- (UITableViewCell *)uiStyleCell {
    UITableViewCell *cell = [self plainCell];

    UILabel *label = [[UILabel alloc] init];
    label.translatesAutoresizingMaskIntoConstraints = NO;
    label.text = @"Arayüz Stili";
    label.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
    label.textColor = [UIColor secondaryLabelColor];
    [cell.contentView addSubview:label];

    UISegmentedControl *control = [[UISegmentedControl alloc] initWithItems:@[@"OsmanBrowser", @"Klasik", @"Safari"]];
    control.translatesAutoresizingMaskIntoConstraints = NO;
    control.selectedSegmentIndex = (NSInteger)[OsmanStyle current];
    [control addTarget:self action:@selector(uiStyleChanged:) forControlEvents:UIControlEventValueChanged];
    [cell.contentView addSubview:control];

    [NSLayoutConstraint activateConstraints:@[
        [label.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:10],
        [label.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:16],
        [control.topAnchor constraintEqualToAnchor:label.bottomAnchor constant:8],
        [control.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-10],
        [control.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:16],
        [control.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor constant:-16]
    ]];
    return cell;
}

- (UITableViewCell *)presetColorsCell {
    UITableViewCell *cell = [self plainCell];

    UIStackView *stack = [[UIStackView alloc] init];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisHorizontal;
    stack.distribution = UIStackViewDistributionEqualSpacing;
    stack.alignment = UIStackViewAlignmentCenter;
    [cell.contentView addSubview:stack];

    NSString *savedHex = [[NSUserDefaults standardUserDefaults] stringForKey:@"accentColorHex"];

    for (NSInteger i = 0; i < (NSInteger)self.presetColors.count; i++) {
        NSDictionary *item = self.presetColors[i];
        NSString *hex = item[@"hex"];

        UIButton *colorBtn = [UIButton buttonWithType:UIButtonTypeCustom];
        colorBtn.translatesAutoresizingMaskIntoConstraints = NO;
        colorBtn.backgroundColor = [AppDelegate colorFromHexString:hex];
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
        [stack.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:20],
        [stack.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor constant:-20]
    ]];
    return cell;
}

- (UITableViewCell *)rgbSlidersCell {
    UITableViewCell *cell = [self plainCell];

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
    UITableViewCell *cell = [self plainCell];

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

- (UITableViewCell *)serverCellForRow:(NSInteger)row accent:(UIColor *)accent {
    LocalServer *server = [LocalServer shared];

    if (row == 0) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.textLabel.text = @"Sunucuyu Çalıştır";
        cell.detailTextLabel.text = @"index.html gibi dosyaları yerel ağda sun";
        cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
        cell.detailTextLabel.numberOfLines = 0;

        UISwitch *toggle = [[UISwitch alloc] init];
        toggle.on = server.running;
        toggle.onTintColor = accent;
        [toggle addTarget:self action:@selector(serverSwitchChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = toggle;
        return cell;
    }

    if (row == 1) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
        cell.textLabel.text = @"Adres";
        cell.detailTextLabel.textColor = accent;
        cell.detailTextLabel.numberOfLines = 0;
        if (server.running) {
            NSString *network = [server networkAddressString];
            cell.detailTextLabel.text = network
                ? [NSString stringWithFormat:@"%@\n(Bu cihazda: %@)", network, [server loopbackAddressString]]
                : [NSString stringWithFormat:@"Wi-Fi bağlantısı yok\n(Bu cihazda: %@)", [server loopbackAddressString]];
            cell.selectionStyle = UITableViewCellSelectionStyleDefault;
        } else {
            cell.detailTextLabel.text = @"Sunucu kapalı";
            cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
        }
        return cell;
    }

    if (row == 2) {
        UITableViewCell *cell = [self plainCell];
        cell.textLabel.text = @"Port";

        NSInteger port = [[NSUserDefaults standardUserDefaults] integerForKey:@"localServerPort"];
        UITextField *field = [[UITextField alloc] initWithFrame:CGRectMake(0, 0, 90, 30)];
        field.tag = kPortFieldTag;
        field.text = [NSString stringWithFormat:@"%ld", (long)port];
        field.textAlignment = NSTextAlignmentRight;
        field.keyboardType = UIKeyboardTypeNumbersAndPunctuation;
        field.returnKeyType = UIReturnKeyDone;
        field.font = [UIFont monospacedSystemFontOfSize:16 weight:UIFontWeightRegular];
        field.delegate = self;
        cell.accessoryView = field;
        return cell;
    }

    UITableViewCell *cell = [self plainCell];
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    cell.textLabel.textColor = accent;
    cell.textLabel.text = (row == 3) ? @"Dosya / Klasör Ekle" : @"Dosyalar'da Aç (Sites, Downloads)";
    return cell;
}

#pragma mark - Metin alanları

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

    // Port alanı: textFieldDidEndEditing: devralır
    if (textField.tag == kPortFieldTag) {
        return YES;
    }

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

- (void)textFieldDidEndEditing:(UITextField *)textField {
    if (textField.tag != kPortFieldTag) return;

    NSInteger port = [textField.text integerValue];
    if (port < 1024 || port > 65535) {
        [self showMessage:@"Geçersiz Port" text:@"Port 1024 ile 65535 arasında olmalı."];
        [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:SettingsSectionServer]
                      withRowAnimation:UITableViewRowAnimationNone];
        return;
    }

    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setInteger:port forKey:@"localServerPort"];

    LocalServer *server = [LocalServer shared];
    if (server.running && server.port != port) {
        NSString *error = nil;
        if (![server startWithPort:(uint16_t)port error:&error]) {
            [self showMessage:@"Sunucu Başlatılamadı" text:error ?: @"Bilinmeyen hata."];
        }
    }
    [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:SettingsSectionServer]
                  withRowAnimation:UITableViewRowAnimationNone];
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

#pragma mark - Ayar eylemleri

- (void)presetColorTapped:(UIButton *)sender {
    if (sender.tag < 0 || sender.tag >= (NSInteger)self.presetColors.count) return;
    NSString *selectedHex = self.presetColors[sender.tag][@"hex"];

    [[NSUserDefaults standardUserDefaults] setObject:selectedHex forKey:@"accentColorHex"];

    // Tüm uygulama genelinde vurgu rengini güncelle
    [[NSNotificationCenter defaultCenter] postNotificationName:@"OsmanBrowserAccentColorDidChange" object:nil];
    [self.tableView reloadData];
}

- (void)searchEngineChanged:(UISegmentedControl *)sender {
    NSInteger idx = sender.selectedSegmentIndex;
    if (idx >= 0 && idx < (NSInteger)self.searchEngines.count) {
        [[NSUserDefaults standardUserDefaults] setObject:self.searchEngines[idx] forKey:@"searchEngine"];
    }
}

- (void)uiStyleChanged:(UISegmentedControl *)sender {
    OsmanUIStyle style = (OsmanUIStyle)sender.selectedSegmentIndex;
    [[NSUserDefaults standardUserDefaults] setObject:[OsmanStyle keyForStyle:style] forKey:@"uiStyle"];
    [self postSettingsChangeForKey:@"uiStyle"];
}

- (void)switchChanged:(UISwitch *)sender {
    // tag -> ayar anahtarı
    NSArray<NSString *> *keys = @[@"historyEnabled", @"saveGoogleAccount", @"adBlockEnabled", @"keepScreenOn"];
    if (sender.tag < 0 || sender.tag >= (NSInteger)keys.count) return;

    NSString *key = keys[sender.tag];
    [[NSUserDefaults standardUserDefaults] setBool:sender.isOn forKey:key];

    // Tarayıcı / uygulama bu bildirimle gerekli güncellemeyi yapar
    [self postSettingsChangeForKey:key];
}

- (void)serverSwitchChanged:(UISwitch *)sender {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    LocalServer *server = [LocalServer shared];

    if (sender.isOn) {
        NSInteger port = [defaults integerForKey:@"localServerPort"];
        NSString *error = nil;
        if ([server startWithPort:(uint16_t)port error:&error]) {
            [defaults setBool:YES forKey:@"localServerEnabled"];
        } else {
            [sender setOn:NO animated:YES];
            [defaults setBool:NO forKey:@"localServerEnabled"];
            [self showMessage:@"Sunucu Başlatılamadı" text:error ?: @"Bilinmeyen hata."];
        }
    } else {
        [server stop];
        [defaults setBool:NO forKey:@"localServerEnabled"];
    }
    [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:SettingsSectionServer]
                  withRowAnimation:UITableViewRowAnimationNone];
}

#pragma mark - UITableViewDelegate

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];

    if (indexPath.section == SettingsSectionBrowser && indexPath.row == 1) {
        NSURL *url = [NSURL URLWithString:UIApplicationOpenSettingsURLString];
        [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
        return;
    }

    if (indexPath.section == SettingsSectionPrivacy) {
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
        return;
    }

    if (indexPath.section == SettingsSectionServer) {
        if (indexPath.row == 1) {
            [self showAddressActions];
        } else if (indexPath.row == 3) {
            [self presentDocumentPicker];
        } else if (indexPath.row == 4) {
            [self openDocumentsInFiles];
        }
    }
}

#pragma mark - Yerel sunucu işlemleri

- (void)showAddressActions {
    LocalServer *server = [LocalServer shared];
    if (!server.running) return;

    NSString *network = [server networkAddressString];
    NSString *address = network ?: [server loopbackAddressString];

    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:address
                                                                   message:nil
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Tarayıcıda Aç" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        NSURL *url = [NSURL URLWithString:[server loopbackAddressString]];
        RootTabBarController *root = (RootTabBarController *)self.tabBarController;
        if ([root isKindOfClass:[RootTabBarController class]]) {
            [root openExternalURL:url];
        }
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Adresi Kopyala" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        [UIPasteboard generalPasteboard].string = address;
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Vazgeç" style:UIAlertActionStyleCancel handler:nil]];

    NSIndexPath *path = [NSIndexPath indexPathForRow:1 inSection:SettingsSectionServer];
    sheet.popoverPresentationController.sourceView = [self.tableView cellForRowAtIndexPath:path] ?: self.view;
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)presentDocumentPicker {
    UIDocumentPickerViewController *picker =
        [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeItem, UTTypeFolder] asCopy:NO];
    picker.delegate = self;
    picker.allowsMultipleSelection = YES;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSURL *root = [LocalServer rootDirectory];
    NSInteger copied = 0;

    for (NSURL *url in urls) {
        BOOL accessing = [url startAccessingSecurityScopedResource];
        NSURL *destination = [root URLByAppendingPathComponent:url.lastPathComponent];
        [fm removeItemAtURL:destination error:nil];
        if ([fm copyItemAtURL:url toURL:destination error:nil]) {
            copied++;
        }
        if (accessing) [url stopAccessingSecurityScopedResource];
    }

    NSString *message = copied > 0
        ? [NSString stringWithFormat:@"%ld öğe Sites klasörüne eklendi. Klasör eklediysen adres şöyle olur: http://…/klasör-adı/", (long)copied]
        : @"Dosya kopyalanamadı.";
    [self showMessage:@"Sunucu Dosyaları" text:message];
}

// Dosyalar uygulamasında OsmanBrowser'ın klasörünü aç
- (void)openDocumentsInFiles {
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSString *encoded = [docs stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLPathAllowedCharacterSet]];
    NSURL *url = [NSURL URLWithString:[@"shareddocuments://" stringByAppendingString:encoded ?: docs]];
    if (url) {
        [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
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
