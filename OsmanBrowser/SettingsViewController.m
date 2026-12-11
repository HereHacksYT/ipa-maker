#import "SettingsViewController.h"
#import "AppDelegate.h"
#import "AppLock.h"
#import "OsHereAI.h"
#import "DataReset.h"
#import "HistoryManager.h"
#import "LocalServer.h"
#import "RootTabBarController.h"
#import "SearchEngine.h"
#import "UIStyle.h"
#import <WebKit/WebKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

// Bölüm numaraları
typedef NS_ENUM(NSInteger, SettingsSection) {
    SettingsSectionAppearance = 0,
    SettingsSectionSearch,
    SettingsSectionAI,
    SettingsSectionBrowser,
    SettingsSectionPrivacy,
    SettingsSectionSecurity,
    SettingsSectionServer,
    SettingsSectionAbout,
    SettingsSectionDeveloper,
    SettingsSectionDanger,
    SettingsSectionCount
};

static const NSInteger kPortFieldTag = 99;
static const NSInteger kAIBaseURLFieldTag = 98;
static const NSInteger kAIPathFieldTag = 97;

// Anahtar (UISwitch) etiketi -> ayar anahtarı
static NSDictionary<NSNumber *, NSString *> *SwitchKeys(void) {
    return @{
        @0: @"historyEnabled",
        @1: @"saveGoogleAccount",
        @2: @"adBlockEnabled",
        @3: @"keepScreenOn",
        @5: @"desktopMode",
        @6: @"backgroundAudio",
        @7: @"addressBarBottom",
        @8: @"orientationLock",
        @20: @"aiEnabled",
        @21: @"aiFloatingEnabled",
        @10: @"appLockEnabled",
        @11: @"appLockOnReturn",
        @12: @"privateLockEnabled"
    };
}

@interface SettingsViewController () <UITextFieldDelegate, UIDocumentPickerDelegate>

@property (nonatomic, strong) NSArray<NSDictionary *> *presetColors;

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

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(aiStateDidChange)
                                                 name:OsHereAIStateDidChangeNotification
                                               object:nil];

    // Hazır tema renkleri
    self.presetColors = @[
        @{@"name": @"Mavi",    @"hex": @"#007AFF"},
        @{@"name": @"Kırmızı", @"hex": @"#FF3B30"},
        @{@"name": @"Yeşil",   @"hex": @"#34C759"},
        @{@"name": @"Mor",     @"hex": @"#AF52DE"},
        @{@"name": @"Turuncu", @"hex": @"#FF9500"},
        @{@"name": @"Gümüş",   @"hex": @"#C7C7CC"}
    ];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    // Menüden değişmiş olabilecek bölümleri yenile (tüm tabloyu çizmek yerine)
    NSMutableIndexSet *sections = [NSMutableIndexSet indexSet];
    [sections addIndex:SettingsSectionSearch];
    [sections addIndex:SettingsSectionAI];
    [sections addIndex:SettingsSectionBrowser];
    [sections addIndex:SettingsSectionSecurity];
    [sections addIndex:SettingsSectionServer];
    [self.tableView reloadSections:sections withRowAnimation:UITableViewRowAnimationNone];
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
        case SettingsSectionAI:         return @"OsHere Ai";
        case SettingsSectionBrowser:    return @"Tarayıcı";
        case SettingsSectionPrivacy:    return @"Gizlilik ve Hesap";
        case SettingsSectionSecurity:   return @"Güvenlik ve Kilit";
        case SettingsSectionServer:     return @"Yerel Sunucu";
        case SettingsSectionAbout:      return @"Hakkında";
        case SettingsSectionDeveloper:  return @"Geliştirici";
        case SettingsSectionDanger:     return @"Tehlikeli Bölge";
        default: return nil;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    switch (section) {
        case SettingsSectionAppearance:
            return @"Arayüz stilini seç. OsmanBrowser logoya uygun siyah/gümüş görünümdür. Tema rengini R, G, B değerleriyle (0–255) ayarla; örnek: 0,255,0 yeşildir (#00FF00 da olur).";
        case SettingsSectionSearch:
            return @"Arama motorunu değiştirince tarayıcı o motorun ana sayfasını açar.";
        case SettingsSectionAI:
            return @"OsHere Ai, yaptığın aramaları (gizli sekmeler hariç) sistem mesajı olarak sunucusuna gönderir ve sana yorum yapar. Sunucu uyurken AI da uyur; uygulama açılınca uyandırılır. API yolu varsayılan olarak /api/ai/request; boş bırakırsan yaygın yollar otomatik denenir. Sunucu boş yanıt (answer: null) dönerse otomatik 3 kez yeniden denenir.";
        case SettingsSectionBrowser:
            return @"Ekranı Dikey Kilitle açıkken uygulama yalnızca dikey çalışır; kapatınca yan çevirebilirsin ve yatayken tarayıcı tam ekran olur (oyunlar için). Masaüstü Modu siteye kendini Mac olarak tanıtır ve dokunmatik algısını kapatır. Arka Planda Ses açıkken müzik, başka uygulamaya geçsen veya ekranı kilitlesen de devam eder (YouTube gibi bazı siteler masaüstü modunda daha iyi çalışır). Varsayılan tarayıcı seçeneği Ayarlar'da görünmüyorsa kurulum yöntemin bu yetkiye izin vermiyordur (TrollStore veya jailbreak gerekir).";
        case SettingsSectionPrivacy:
            return @"Google Hesabını Kaydet açıkken giriş yaptığın oturumlar uygulama kapansa da korunur. Kapalıyken gizli oturum kullanılır. Şifreler uygulama tarafından okunmaz veya saklanmaz. Gizli sekmeler her zaman geçmişe yazılmaz.";
        case SettingsSectionSecurity:
            return @"Kilitler Face ID, Touch ID veya cihaz şifreni kullanır. Kilidi açmak ya da kapatmak için kimliğini doğrulaman gerekir.";
        case SettingsSectionServer:
            return @"Dosyalar Dosyalar › OsmanBrowser › Sites klasöründen sunulur; index.html varsa otomatik açılır. iOS uygulama arka plandayken sunucuyu durdurur, yani yalnızca uygulama açıkken çalışır.";
        case SettingsSectionDanger:
            return @"Geçmiş, çerezler (hesapların), indirilenler, önbellek ve tüm ayarlar silinir. Yerel sunucu dosyaların (Sites klasörü) silinmez.";
        default:
            return nil;
    }
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    switch (section) {
        case SettingsSectionAppearance: return 5; // başlık, hazır renkler, RGB sliderları, RGB yazı alanı, arayüz stili
        case SettingsSectionSearch:     return 1;
        case SettingsSectionAI:         return 5; // AI, gezen buton, durum, sunucu adresi, API yolu
        case SettingsSectionBrowser:    return 6; // ekranı açık tut, masaüstü, arka plan sesi, adres çubuğu altta, dikey kilit, varsayılan tarayıcı
        case SettingsSectionPrivacy:    return 5; // 3 anahtar + geçmişi temizle + oturum verilerini sil
        case SettingsSectionSecurity:   return 3; // uygulama kilidi, arka plandan dönünce, gizli sekme kilidi
        case SettingsSectionServer:     return 5; // anahtar, adres, port, dosya ekle, klasörü aç
        case SettingsSectionAbout:      return 3;
        case SettingsSectionDeveloper:  return 1;
        case SettingsSectionDanger:     return 1;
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

        case SettingsSectionAI:
            return [self aiCellForRow:indexPath.row accent:accent];

        case SettingsSectionBrowser:
            switch (indexPath.row) {
                case 0:
                    return [self switchCellWithTitle:@"Ekranı Açık Tut"
                                            subtitle:@"Açıkken telefon kendiliğinden kararmaz"
                                                 tag:3 accent:accent];
                case 1:
                    return [self switchCellWithTitle:@"Masaüstü Modu"
                                            subtitle:@"Siteye Mac bilgisayar olarak tanıtır"
                                                 tag:5 accent:accent];
                case 2:
                    return [self switchCellWithTitle:@"Arka Planda Ses"
                                            subtitle:@"Başka uygulamaya geçsen de ses kesilmez"
                                                 tag:6 accent:accent];
                case 3:
                    return [self switchCellWithTitle:@"Adres Çubuğu Altta"
                                            subtitle:@"Tek elle kullanım için araç çubuğunu aşağı alır"
                                                 tag:7 accent:accent];
                case 4:
                    return [self switchCellWithTitle:@"Ekranı Dikey Kilitle"
                                            subtitle:@"Kapatınca yan çevirme açılır; yatayken tarayıcı tam ekran olur"
                                                 tag:8 accent:accent];
                default: {
                    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
                    cell.textLabel.text = @"Varsayılan Tarayıcı Yap";
                    cell.textLabel.textColor = accent;
                    cell.detailTextLabel.text = @"Ayarlar › OsmanBrowser › Varsayılan Tarayıcı Uygulaması";
                    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
                    cell.detailTextLabel.numberOfLines = 0;
                    return cell;
                }
            }

        case SettingsSectionPrivacy:
            if (indexPath.row == 0) {
                return [self switchCellWithTitle:@"Geçmişi Kaydet"
                                        subtitle:@"Ziyaret edilen sayfalar Geçmiş sekmesinde listelenir"
                                             tag:0 accent:accent];
            } else if (indexPath.row == 1) {
                return [self switchCellWithTitle:@"Google Hesabını Kaydet"
                                        subtitle:@"Açıkken oturumun uygulama kapansa da korunur"
                                             tag:1 accent:accent];
            } else if (indexPath.row == 2) {
                return [self switchCellWithTitle:@"Reklam Engelleyici"
                                        subtitle:@"Bilinen reklam ve izleyici adreslerini engeller"
                                             tag:2 accent:accent];
            } else {
                UITableViewCell *cell = [self plainCell];
                cell.selectionStyle = UITableViewCellSelectionStyleDefault;
                cell.textLabel.textColor = [UIColor systemRedColor];
                cell.textLabel.text = (indexPath.row == 3) ? @"Geçmişi Temizle" : @"Oturum Verilerini Sil (Çerez, Önbellek)";
                return cell;
            }

        case SettingsSectionSecurity:
            if (indexPath.row == 0) {
                return [self switchCellWithTitle:@"Uygulama Kilidi"
                                        subtitle:@"Açılışta Face ID / Touch ID / şifre ister"
                                             tag:10 accent:accent];
            } else if (indexPath.row == 1) {
                return [self switchCellWithTitle:@"Arka Plandan Dönünce Kilitle"
                                        subtitle:@"Uygulamaya geri dönünce yeniden doğrulama ister"
                                             tag:11 accent:accent];
            } else {
                return [self switchCellWithTitle:@"Gizli Sekmeleri Kilitle"
                                        subtitle:@"Gizli sekmeye geçerken kimlik doğrulaması ister"
                                             tag:12 accent:accent];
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
                cell.textLabel.text = @"Sürüm: 5.0.1";
            }
            return cell;
        }

        case SettingsSectionDanger: {
            UITableViewCell *cell = [self plainCell];
            cell.selectionStyle = UITableViewCellSelectionStyleDefault;
            cell.textLabel.text = @"Tüm Verileri Sil";
            cell.textLabel.textColor = [UIColor systemRedColor];
            cell.textLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
            cell.textLabel.textAlignment = NSTextAlignmentCenter;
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

#pragma mark - OsHere Ai ayarları

- (void)aiStateDidChange {
    if (!self.isViewLoaded || !self.view.window) return;
    [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:SettingsSectionAI]
                  withRowAnimation:UITableViewRowAnimationNone];
}

- (UITableViewCell *)aiCellForRow:(NSInteger)row accent:(UIColor *)accent {
    if (row == 0) {
        return [self switchCellWithTitle:@"OsHere Ai"
                                subtitle:@"Başlangıç sayfasında AI butonu ve arama yorumları"
                                     tag:20 accent:accent];
    }
    if (row == 1) {
        return [self switchCellWithTitle:@"Gezen AI Butonu"
                                subtitle:@"Sayfaların üstünde sürüklenebilen AI butonu"
                                     tag:21 accent:accent];
    }

    OsHereAI *ai = [OsHereAI shared];
    if (row == 2) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
        cell.textLabel.text = @"Durum";
        NSString *status = [ai stateDescription];
        if (ai.lastErrorDetail.length > 0) {
            status = [status stringByAppendingFormat:@"\n%@", ai.lastErrorDetail];
        }
        cell.detailTextLabel.text = status;
        cell.detailTextLabel.numberOfLines = 0;
        cell.detailTextLabel.font = [UIFont systemFontOfSize:12];
        cell.detailTextLabel.textColor = (ai.state == OsHereAIStateOnline) ? [UIColor systemGreenColor] : [UIColor secondaryLabelColor];
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
        return cell;
    }

    UITableViewCell *cell = [self plainCell];
    BOOL isBase = (row == 3);
    cell.textLabel.text = isBase ? @"Sunucu Adresi" : @"API Yolu";

    UITextField *field = [[UITextField alloc] initWithFrame:CGRectMake(0, 0, 210, 30)];
    field.tag = isBase ? kAIBaseURLFieldTag : kAIPathFieldTag;
    field.textAlignment = NSTextAlignmentRight;
    field.keyboardType = UIKeyboardTypeURL;
    field.autocapitalizationType = UITextAutocapitalizationTypeNone;
    field.autocorrectionType = UITextAutocorrectionTypeNo;
    field.returnKeyType = UIReturnKeyDone;
    field.font = [UIFont systemFontOfSize:13];
    field.textColor = [UIColor secondaryLabelColor];
    field.delegate = self;
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if (isBase) {
        field.text = [defaults stringForKey:@"aiBaseURL"];
        field.placeholder = @"https://oshere-ai.onrender.com";
    } else {
        field.text = [defaults stringForKey:@"aiApiPath"];
        field.placeholder = @"/api/ai/request";
    }
    cell.accessoryView = field;
    return cell;
}

#pragma mark - Hücre üreticileri

- (UITableViewCell *)plainCell {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    return cell;
}

- (UITableViewCell *)switchCellWithTitle:(NSString *)title
                                subtitle:(NSString *)subtitle
                                     tag:(NSInteger)tag
                                  accent:(UIColor *)accent {
    NSString *key = SwitchKeys()[@(tag)];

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

// Arama motoru: menü ile seçim
- (UITableViewCell *)searchEngineCell {
    UITableViewCell *cell = [self plainCell];
    cell.textLabel.text = @"Arama Motoru";

    NSString *current = [SearchEngine currentName];
    __weak typeof(self) weakSelf = self;
    NSMutableArray<UIAction *> *actions = [NSMutableArray array];
    for (NSString *name in [SearchEngine allNames]) {
        UIAction *action = [UIAction actionWithTitle:name image:nil identifier:nil handler:^(UIAction *a) {
            [weakSelf searchEngineSelected:name];
        }];
        action.state = [name isEqualToString:current] ? UIMenuElementStateOn : UIMenuElementStateOff;
        [actions addObject:action];
    }

    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.frame = CGRectMake(0, 0, 150, 32);
    button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentRight;
    [button setTitle:[NSString stringWithFormat:@"%@  ⌄", current] forState:UIControlStateNormal];
    button.titleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightMedium];
    button.menu = [UIMenu menuWithChildren:actions];
    button.showsMenuAsPrimaryAction = YES;
    cell.accessoryView = button;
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

    // Port ve AI alanları: textFieldDidEndEditing: devralır
    if (textField.tag == kPortFieldTag || textField.tag == kAIBaseURLFieldTag || textField.tag == kAIPathFieldTag) {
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
    // OsHere Ai sunucu ayarları
    if (textField.tag == kAIBaseURLFieldTag || textField.tag == kAIPathFieldTag) {
        NSString *value = [textField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
        if (textField.tag == kAIBaseURLFieldTag) {
            [defaults setObject:(value.length > 0 ? value : @"https://oshere-ai.onrender.com") forKey:@"aiBaseURL"];
        } else {
            [defaults setObject:value forKey:@"aiApiPath"];
        }
        [defaults removeObjectForKey:@"aiWorkingPath"];
        if (textField.tag == kAIBaseURLFieldTag) {
            [[OsHereAI shared] wakeUpWithCompletion:nil];
        }
        return;
    }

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

- (void)searchEngineSelected:(NSString *)name {
    if ([name isEqualToString:[SearchEngine currentName]]) return;

    [[NSUserDefaults standardUserDefaults] setObject:name forKey:@"searchEngine"];
    [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:SettingsSectionSearch]
                  withRowAnimation:UITableViewRowAnimationNone];
    // Kök denetleyici animasyonla Tarayıcı sekmesine geçer, tarayıcı yeni motorun sayfasını açar
    [self postSettingsChangeForKey:@"searchEngine"];
}

- (void)uiStyleChanged:(UISegmentedControl *)sender {
    OsmanUIStyle style = (OsmanUIStyle)sender.selectedSegmentIndex;
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setObject:[OsmanStyle keyForStyle:style] forKey:@"uiStyle"];

    // Safari stili adres çubuğunu aşağı alır (menüden yine değiştirilebilir)
    if (style == OsmanUIStyleSafari) {
        [defaults setBool:YES forKey:@"addressBarBottom"];
    }
    [self postSettingsChangeForKey:@"uiStyle"];
}

- (void)switchChanged:(UISwitch *)sender {
    NSString *key = SwitchKeys()[@(sender.tag)];
    if (!key) return;

    // Kilit ayarları kimlik doğrulaması gerektirir
    if ([@[@"appLockEnabled", @"appLockOnReturn", @"privateLockEnabled"] containsObject:key]) {
        [self handleLockSwitch:sender key:key];
        return;
    }

    [[NSUserDefaults standardUserDefaults] setBool:sender.isOn forKey:key];
    [self postSettingsChangeForKey:key];
}

- (void)handleLockSwitch:(UISwitch *)sender key:(NSString *)key {
    BOOL newValue = sender.isOn;

    if (![AppLock canAuthenticate]) {
        [sender setOn:!newValue animated:YES];
        [self showMessage:@"Kilit Kullanılamıyor"
                     text:@"Bu cihazda Face ID / Touch ID veya şifre ayarlı değil. Önce iPhone Ayarları'ndan bir şifre belirle."];
        return;
    }

    NSString *reason = newValue ? @"Kilidi etkinleştirmek için kimliğini doğrula"
                                : @"Kilidi kapatmak için kimliğini doğrula";
    [[AppLock shared] authenticateWithReason:reason completion:^(BOOL success) {
        if (success) {
            [[NSUserDefaults standardUserDefaults] setBool:newValue forKey:key];
            [self postSettingsChangeForKey:key];
        } else {
            [sender setOn:!newValue animated:YES];
        }
    }];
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

    if (indexPath.section == SettingsSectionAI) {
        if (indexPath.row == 2) {
            [[OsHereAI shared] wakeUpWithCompletion:nil];
        }
        return;
    }

    if (indexPath.section == SettingsSectionBrowser && indexPath.row == 5) {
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
        return;
    }

    if (indexPath.section == SettingsSectionDanger) {
        [self startWipeFlow];
    }
}

#pragma mark - Tüm verileri sil (çift onay)

- (void)startWipeFlow {
    UIAlertController *first = [UIAlertController alertControllerWithTitle:@"Tüm Veriler Silinsin mi?"
                                                                   message:@"Geçmiş, çerezler (hesapların), indirilenler, önbellek ve tüm ayarlar silinecek. Bu işlem geri alınamaz."
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [first addAction:[UIAlertAction actionWithTitle:@"Vazgeç" style:UIAlertActionStyleCancel handler:nil]];
    [first addAction:[UIAlertAction actionWithTitle:@"Devam Et" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
        [self presentSecondWipeConfirmation];
    }]];
    [self presentViewController:first animated:YES completion:nil];
}

- (void)presentSecondWipeConfirmation {
    UIAlertController *second = [UIAlertController alertControllerWithTitle:@"Son Uyarı"
                                                                    message:@"Emin misin? OsmanBrowser ilk kurulduğu haline dönecek ve silinenler geri getirilemeyecek. (Yerel sunucu dosyaların silinmez.)"
                                                             preferredStyle:UIAlertControllerStyleAlert];
    [second addAction:[UIAlertAction actionWithTitle:@"Vazgeç" style:UIAlertActionStyleCancel handler:nil]];
    [second addAction:[UIAlertAction actionWithTitle:@"Her Şeyi Sil" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
        [self performWipe];
    }]];
    [self presentViewController:second animated:YES completion:nil];
}

- (void)performWipe {
    void (^run)(void) = ^{
        [DataReset resetEverythingWithCompletion:^{
            [self.tableView reloadData];
            [self showMessage:@"Sıfırlandı" text:@"Tüm veriler silindi ve ayarlar ilk kurulumdaki haline döndü."];
        }];
    };

    // Kilit açıksa silmeden önce kimlik doğrula
    if ([AppLock anyLockEnabled] && [AppLock canAuthenticate]) {
        [[AppLock shared] authenticateWithReason:@"Tüm verileri silmek için kimliğini doğrula" completion:^(BOOL success) {
            if (success) run();
        }];
    } else {
        run();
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
