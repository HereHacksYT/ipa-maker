// OsmanTransfer - ViewController.m
// Objective-C + UIKit + Network.framework (ARC)
// Yerel Wi-Fi dosya paylaşımı, QR kod, ayarlar (OsmanBurda)

#import "ViewController.h"
#import <Network/Network.h>
#import <CoreImage/CoreImage.h>
#import <CoreGraphics/CoreGraphics.h>
#import <ifaddrs.h>
#import <arpa/inet.h>
#import <net/if.h>
#import <sys/socket.h>
#import <netinet/in.h>

#define OT_PORT_STR "8080"

static NSString *const kOTHue       = @"OTAccentHue";
static NSString *const kOTSat       = @"OTAccentSat";
static NSString *const kOTBri       = @"OTAccentBri";
static NSString *const kOTBg        = @"OTBackgroundIndex";
static NSString *const kOTKeepAwake = @"OTKeepAwake";

// Hazır vurgu renkleri
static const uint32_t kOTPresets[8] = {
    0x34D399, 0x0A84FF, 0xBF5AF2, 0xFF375F,
    0xFF9F0A, 0xFFD60A, 0x64D2FF, 0xF2F2F7
};
// Arka plan temaları: Siyah, Gece Mavisi, Antrasit
static const uint32_t kOTBgColors[3]   = { 0x0B0B0F, 0x0A1020, 0x1A1A1C };
static const uint32_t kOTCardColors[3] = { 0x1C1C22, 0x18233D, 0x2B2B30 };

#pragma mark - Yardımcı fonksiyonlar

static UIColor *OTColorFromHex(uint32_t hex) {
    return [UIColor colorWithRed:((hex >> 16) & 0xFF) / 255.0
                           green:((hex >> 8) & 0xFF) / 255.0
                            blue:(hex & 0xFF) / 255.0
                           alpha:1.0];
}

static NSString *OTHexFromColor(UIColor *color) {
    CGFloat r = 0, g = 0, b = 0, a = 0;
    [color getRed:&r green:&g blue:&b alpha:&a];
    return [NSString stringWithFormat:@"#%02X%02X%02X", (int)lround(r * 255), (int)lround(g * 255), (int)lround(b * 255)];
}

static BOOL OTColorIsLight(UIColor *color) {
    CGFloat r = 0, g = 0, b = 0, a = 0;
    [color getRed:&r green:&g blue:&b alpha:&a];
    return (0.299 * r + 0.587 * g + 0.114 * b) > 0.6;
}

static NSString *OTHTMLEscape(NSString *s) {
    NSString *r = [s stringByReplacingOccurrencesOfString:@"&" withString:@"&amp;"];
    r = [r stringByReplacingOccurrencesOfString:@"<" withString:@"&lt;"];
    r = [r stringByReplacingOccurrencesOfString:@">" withString:@"&gt;"];
    r = [r stringByReplacingOccurrencesOfString:@"\"" withString:@"&quot;"];
    r = [r stringByReplacingOccurrencesOfString:@"'" withString:@"&#39;"];
    return r;
}

static NSString *OTSizeString(unsigned long long bytes) {
    return [NSByteCountFormatter stringFromByteCount:(long long)bytes countStyle:NSByteCountFormatterCountStyleFile];
}

#pragma mark - Model

@interface OTSharedFile : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *path;
@property (nonatomic, assign) unsigned long long size;
@end

@implementation OTSharedFile
@end

#pragma mark - Gradient view (Ton çubuğu için)

@interface OTGradientView : UIView
@end

@implementation OTGradientView
+ (Class)layerClass { return [CAGradientLayer class]; }
@end

#pragma mark - Web sayfası şablonu

static NSString *const kOTIndexTemplate =
@"<!DOCTYPE html><html lang=\"tr\"><head><meta charset=\"utf-8\">"
@"<meta name=\"viewport\" content=\"width=device-width,initial-scale=1\">"
@"<meta name=\"color-scheme\" content=\"dark\">"
@"<title>OsmanTransfer</title><style>"
@":root{--accent:__ACCENT__;--on:__ONACCENT__;--bg:__BG__;--card:__CARD__}"
@"*{box-sizing:border-box}"
@"body{margin:0;background:var(--bg);color:#f2f2f7;font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Helvetica,Arial,sans-serif;padding:28px 16px}"
@".wrap{max-width:720px;margin:0 auto}"
@"h1{color:var(--accent);font-size:36px;font-weight:800;margin:0 0 4px;letter-spacing:-.5px}"
@".sub{color:#8e8e93;margin:0 0 22px;font-size:15px}"
@".card{background:var(--card);border-radius:18px;overflow:hidden;box-shadow:0 8px 30px rgba(0,0,0,.35)}"
@".row{display:flex;align-items:center;gap:14px;padding:14px 18px;border-bottom:1px solid rgba(255,255,255,.07)}"
@".row:last-child{border-bottom:none}"
@".info{flex:1;min-width:0}"
@".name{font-weight:600;font-size:16px;word-break:break-all}"
@".size{color:#8e8e93;font-size:13px;margin-top:3px}"
@"a.btn{background:var(--accent);color:var(--on);text-decoration:none;font-weight:700;padding:10px 18px;border-radius:12px;white-space:nowrap}"
@"a.btn:active{opacity:.7}"
@".empty{padding:36px 16px;text-align:center;color:#8e8e93}"
@"footer{text-align:center;color:#636366;font-size:12px;margin-top:26px}"
@"</style></head><body><div class=\"wrap\">"
@"<h1>OsmanTransfer</h1><p class=\"sub\">__COUNT__</p>"
@"<div class=\"card\">__ROWS__</div>"
@"<footer>OsmanTransfer &middot; OsmanBurda</footer>"
@"</div></body></html>";

#pragma mark - Class extension

@interface ViewController () <UITableViewDataSource, UITableViewDelegate, UIDocumentPickerDelegate>

// Durum
@property (nonatomic, strong) NSMutableArray<OTSharedFile *> *files;
@property (nonatomic, assign) BOOL running;
@property (nonatomic, assign) BOOL starting;
@property (nonatomic, copy) NSString *serverURL;
@property (nonatomic, copy) NSString *qrRenderedFor;
@property (nonatomic, assign) BOOL wasBackgrounded;
@property (nonatomic, assign) NSInteger flashToken;

// Ayarlar
@property (nonatomic, assign) CGFloat hue;
@property (nonatomic, assign) CGFloat sat;
@property (nonatomic, assign) CGFloat bri;
@property (nonatomic, assign) NSInteger bgIndex;
@property (nonatomic, assign) BOOL keepAwake;

// Tema renkleri
@property (nonatomic, strong) UIColor *accent;
@property (nonatomic, strong) UIColor *onAccent;
@property (nonatomic, strong) UIColor *bgColor;
@property (nonatomic, strong) UIColor *cardColor;
@property (atomic, copy) NSString *webAccentHex;
@property (atomic, copy) NSString *webOnAccentHex;
@property (atomic, copy) NSString *webBgHex;
@property (atomic, copy) NSString *webCardHex;

// Sunucu
@property (nonatomic, strong) nw_listener_t listener;
@property (nonatomic, strong) dispatch_queue_t serverQueue;
@property (nonatomic, strong) NSMutableSet *connections;
@property (nonatomic, assign) NSUInteger listenerGeneration;

// Arayüz - ortak
@property (nonatomic, strong) UIButton *linkButton;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UIView *pagesContainer;
@property (nonatomic, strong) UIView *tabBar;
@property (nonatomic, strong) NSMutableArray<UIButton *> *tabButtons;
@property (nonatomic, assign) NSInteger selectedTab;
@property (nonatomic, strong) NSMutableArray<UIView *> *themedCards;
@property (nonatomic, strong) NSMutableArray<UILabel *> *accentLabels;

// Transfer sayfası
@property (nonatomic, strong) UIView *transferPage;
@property (nonatomic, strong) UIButton *startButton;
@property (nonatomic, strong) UIView *qrContainer;
@property (nonatomic, strong) UIImageView *qrImageView;
@property (nonatomic, strong) UILabel *qrPlaceholder;
@property (nonatomic, strong) UIButton *addButton;
@property (nonatomic, strong) UILabel *filesHeader;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UILabel *emptyLabel;

// Ayarlar sayfası
@property (nonatomic, strong) UIScrollView *settingsPage;
@property (nonatomic, strong) UIView *previewView;
@property (nonatomic, strong) UILabel *previewLabel;
@property (nonatomic, strong) UISlider *hueSlider;
@property (nonatomic, strong) UISlider *satSlider;
@property (nonatomic, strong) UISlider *briSlider;
@property (nonatomic, strong) UISegmentedControl *bgSegment;
@property (nonatomic, strong) UISwitch *awakeSwitch;
@property (nonatomic, strong) UIButton *resetButton;
@property (nonatomic, strong) NSMutableArray<UIButton *> *swatchButtons;

// Hakkında sayfası
@property (nonatomic, strong) UIScrollView *aboutPage;

@end

@implementation ViewController

#pragma mark - Yaşam döngüsü

- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;

    self.serverQueue = dispatch_queue_create("com.osmanburda.osmantransfer.server", DISPATCH_QUEUE_SERIAL);
    self.connections = [NSMutableSet set];
    self.files = [NSMutableArray array];
    self.themedCards = [NSMutableArray array];
    self.accentLabels = [NSMutableArray array];
    self.tabButtons = [NSMutableArray array];
    self.swatchButtons = [NSMutableArray array];

    [self loadSettings];
    [self buildUI];
    [self loadExistingFiles];
    [self syncControls];
    [self applyTheme];
    [self selectTab:0];
    [self refreshFileList];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(appDidEnterBackground)
                                                 name:UIApplicationDidEnterBackgroundNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(appDidBecomeActive)
                                                 name:UIApplicationDidBecomeActiveNotification object:nil];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (UIStatusBarStyle)preferredStatusBarStyle {
    return UIStatusBarStyleLightContent;
}

- (void)appDidEnterBackground {
    self.wasBackgrounded = YES;
}

- (void)appDidBecomeActive {
    if (!self.wasBackgrounded) return;
    self.wasBackgrounded = NO;
    if (!self.running) return;
    // iOS arka planda soketleri askıya alabilir; geri dönünce sunucuyu tazele.
    [self stopServer];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (!self.running && !self.starting) [self startServer];
    });
}

#pragma mark - Ayarları yükle / kaydet

- (void)loadSettings {
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    CGFloat h = 0, s = 0, v = 0, a = 0;
    [OTColorFromHex(kOTPresets[0]) getHue:&h saturation:&s brightness:&v alpha:&a];
    self.hue = [d objectForKey:kOTHue] ? [d floatForKey:kOTHue] : h;
    self.sat = [d objectForKey:kOTSat] ? [d floatForKey:kOTSat] : s;
    self.bri = [d objectForKey:kOTBri] ? [d floatForKey:kOTBri] : v;
    self.bgIndex = MAX(0, MIN(2, [d integerForKey:kOTBg]));
    self.keepAwake = [d objectForKey:kOTKeepAwake] ? [d boolForKey:kOTKeepAwake] : YES;
}

- (void)saveSettings {
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    [d setFloat:(float)self.hue forKey:kOTHue];
    [d setFloat:(float)self.sat forKey:kOTSat];
    [d setFloat:(float)self.bri forKey:kOTBri];
    [d setInteger:self.bgIndex forKey:kOTBg];
    [d setBool:self.keepAwake forKey:kOTKeepAwake];
}

- (void)syncControls {
    self.hueSlider.value = (float)self.hue;
    self.satSlider.value = (float)self.sat;
    self.briSlider.value = (float)self.bri;
    self.bgSegment.selectedSegmentIndex = self.bgIndex;
    self.awakeSwitch.on = self.keepAwake;
}

#pragma mark - UI kurulumu

- (void)pin:(UIView *)v to:(UIView *)p {
    [NSLayoutConstraint activateConstraints:@[
        [v.topAnchor constraintEqualToAnchor:p.topAnchor],
        [v.bottomAnchor constraintEqualToAnchor:p.bottomAnchor],
        [v.leadingAnchor constraintEqualToAnchor:p.leadingAnchor],
        [v.trailingAnchor constraintEqualToAnchor:p.trailingAnchor],
    ]];
}

- (void)buildUI {
    UIView *root = self.view;
    UILayoutGuide *safe = root.safeAreaLayoutGuide;

    // --- En üstte link çubuğu ---
    self.linkButton = [UIButton buttonWithType:UIButtonTypeCustom];
    self.linkButton.translatesAutoresizingMaskIntoConstraints = NO;
    self.linkButton.layer.cornerRadius = 12;
    self.linkButton.titleLabel.font = [UIFont monospacedSystemFontOfSize:15 weight:UIFontWeightSemibold];
    self.linkButton.titleLabel.adjustsFontSizeToFitWidth = YES;
    self.linkButton.titleLabel.minimumScaleFactor = 0.6;
    [self.linkButton addTarget:self action:@selector(copyLinkTapped) forControlEvents:UIControlEventTouchUpInside];
    [root addSubview:self.linkButton];

    // --- Başlık ---
    self.titleLabel = [[UILabel alloc] init];
    self.titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.titleLabel.text = @"OsmanTransfer";
    self.titleLabel.textAlignment = NSTextAlignmentCenter;
    self.titleLabel.font = [UIFont systemFontOfSize:40 weight:UIFontWeightHeavy];
    self.titleLabel.adjustsFontSizeToFitWidth = YES;
    self.titleLabel.minimumScaleFactor = 0.6;
    [root addSubview:self.titleLabel];

    // --- Alt sekme çubuğu ---
    [self buildTabBar];

    // --- Sayfa alanı ---
    self.pagesContainer = [[UIView alloc] init];
    self.pagesContainer.translatesAutoresizingMaskIntoConstraints = NO;
    [root addSubview:self.pagesContainer];

    [NSLayoutConstraint activateConstraints:@[
        [self.linkButton.topAnchor constraintEqualToAnchor:safe.topAnchor constant:8],
        [self.linkButton.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:16],
        [self.linkButton.trailingAnchor constraintEqualToAnchor:root.trailingAnchor constant:-16],
        [self.linkButton.heightAnchor constraintEqualToConstant:42],

        [self.titleLabel.topAnchor constraintEqualToAnchor:self.linkButton.bottomAnchor constant:8],
        [self.titleLabel.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:16],
        [self.titleLabel.trailingAnchor constraintEqualToAnchor:root.trailingAnchor constant:-16],

        [self.pagesContainer.topAnchor constraintEqualToAnchor:self.titleLabel.bottomAnchor constant:6],
        [self.pagesContainer.leadingAnchor constraintEqualToAnchor:root.leadingAnchor],
        [self.pagesContainer.trailingAnchor constraintEqualToAnchor:root.trailingAnchor],
        [self.pagesContainer.bottomAnchor constraintEqualToAnchor:self.tabBar.topAnchor],
    ]];

    [self buildTransferPage];
    [self buildSettingsPage];
    [self buildAboutPage];
}

- (void)buildTabBar {
    self.tabBar = [[UIView alloc] init];
    self.tabBar.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.tabBar];

    UIView *hair = [[UIView alloc] init];
    hair.translatesAutoresizingMaskIntoConstraints = NO;
    hair.backgroundColor = [UIColor colorWithWhite:1 alpha:0.12];
    [self.tabBar addSubview:hair];

    UIStackView *stack = [[UIStackView alloc] init];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisHorizontal;
    stack.distribution = UIStackViewDistributionFillEqually;
    [self.tabBar addSubview:stack];

    for (NSInteger i = 0; i < 3; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.tag = i;
        [b addTarget:self action:@selector(tabTapped:) forControlEvents:UIControlEventTouchUpInside];
        [stack addArrangedSubview:b];
        [self.tabButtons addObject:b];
    }

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [self.tabBar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.tabBar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.tabBar.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],

        [hair.topAnchor constraintEqualToAnchor:self.tabBar.topAnchor],
        [hair.leadingAnchor constraintEqualToAnchor:self.tabBar.leadingAnchor],
        [hair.trailingAnchor constraintEqualToAnchor:self.tabBar.trailingAnchor],
        [hair.heightAnchor constraintEqualToConstant:0.5],

        [stack.topAnchor constraintEqualToAnchor:self.tabBar.topAnchor],
        [stack.leadingAnchor constraintEqualToAnchor:self.tabBar.leadingAnchor],
        [stack.trailingAnchor constraintEqualToAnchor:self.tabBar.trailingAnchor],
        [stack.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],
        [stack.heightAnchor constraintEqualToConstant:56],
    ]];
}

- (void)buildTransferPage {
    self.transferPage = [[UIView alloc] init];
    self.transferPage.translatesAutoresizingMaskIntoConstraints = NO;
    [self.pagesContainer addSubview:self.transferPage];
    [self pin:self.transferPage to:self.pagesContainer];
    UIView *p = self.transferPage;

    // Sunucu butonu
    self.startButton = [UIButton buttonWithType:UIButtonTypeCustom];
    self.startButton.translatesAutoresizingMaskIntoConstraints = NO;
    self.startButton.titleLabel.font = [UIFont systemFontOfSize:18 weight:UIFontWeightBold];
    self.startButton.layer.cornerRadius = 14;
    [self.startButton addTarget:self action:@selector(startStopTapped) forControlEvents:UIControlEventTouchUpInside];
    [p addSubview:self.startButton];

    // QR kapsayıcı (her zaman beyaz zemin, siyah kod)
    self.qrContainer = [[UIView alloc] init];
    self.qrContainer.translatesAutoresizingMaskIntoConstraints = NO;
    self.qrContainer.backgroundColor = [UIColor whiteColor];
    self.qrContainer.layer.cornerRadius = 20;
    self.qrContainer.clipsToBounds = YES;
    [p addSubview:self.qrContainer];

    self.qrImageView = [[UIImageView alloc] init];
    self.qrImageView.translatesAutoresizingMaskIntoConstraints = NO;
    self.qrImageView.contentMode = UIViewContentModeScaleAspectFit;
    self.qrImageView.layer.magnificationFilter = kCAFilterNearest;
    [self.qrContainer addSubview:self.qrImageView];

    self.qrPlaceholder = [[UILabel alloc] init];
    self.qrPlaceholder.translatesAutoresizingMaskIntoConstraints = NO;
    self.qrPlaceholder.text = @"QR kod\nsunucu başlayınca\nburada görünür";
    self.qrPlaceholder.numberOfLines = 0;
    self.qrPlaceholder.textAlignment = NSTextAlignmentCenter;
    self.qrPlaceholder.textColor = [UIColor colorWithWhite:0.45 alpha:1];
    self.qrPlaceholder.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    [self.qrContainer addSubview:self.qrPlaceholder];

    // Dosya Ekle
    self.addButton = [UIButton buttonWithType:UIButtonTypeCustom];
    self.addButton.translatesAutoresizingMaskIntoConstraints = NO;
    self.addButton.layer.cornerRadius = 14;
    self.addButton.layer.borderWidth = 1.5;
    [self.addButton addTarget:self action:@selector(addFileTapped) forControlEvents:UIControlEventTouchUpInside];
    [p addSubview:self.addButton];

    // Liste başlığı
    self.filesHeader = [[UILabel alloc] init];
    self.filesHeader.translatesAutoresizingMaskIntoConstraints = NO;
    self.filesHeader.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    self.filesHeader.textColor = [UIColor colorWithWhite:0.6 alpha:1];
    [p addSubview:self.filesHeader];

    // Dosya listesi
    self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    self.tableView.translatesAutoresizingMaskIntoConstraints = NO;
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.rowHeight = 58;
    self.tableView.layer.cornerRadius = 14;
    self.tableView.clipsToBounds = YES;
    self.tableView.separatorColor = [UIColor colorWithWhite:1 alpha:0.1];
    [p addSubview:self.tableView];

    self.emptyLabel = [[UILabel alloc] init];
    self.emptyLabel.text = @"Henüz dosya yok\n“Dosya Ekle” ile başla";
    self.emptyLabel.numberOfLines = 0;
    self.emptyLabel.textAlignment = NSTextAlignmentCenter;
    self.emptyLabel.textColor = [UIColor colorWithWhite:0.55 alpha:1];
    self.emptyLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];

    NSLayoutConstraint *qrW = [self.qrContainer.widthAnchor constraintEqualToAnchor:p.widthAnchor multiplier:0.62];
    qrW.priority = 800;
    NSLayoutConstraint *tableMin = [self.tableView.heightAnchor constraintGreaterThanOrEqualToConstant:110];
    tableMin.priority = 900;

    [NSLayoutConstraint activateConstraints:@[
        [self.startButton.topAnchor constraintEqualToAnchor:p.topAnchor constant:6],
        [self.startButton.leadingAnchor constraintEqualToAnchor:p.leadingAnchor constant:24],
        [self.startButton.trailingAnchor constraintEqualToAnchor:p.trailingAnchor constant:-24],
        [self.startButton.heightAnchor constraintEqualToConstant:50],

        [self.qrContainer.topAnchor constraintEqualToAnchor:self.startButton.bottomAnchor constant:14],
        [self.qrContainer.centerXAnchor constraintEqualToAnchor:p.centerXAnchor],
        [self.qrContainer.heightAnchor constraintEqualToAnchor:self.qrContainer.widthAnchor],
        [self.qrContainer.widthAnchor constraintLessThanOrEqualToConstant:300],
        [self.qrContainer.widthAnchor constraintGreaterThanOrEqualToConstant:100],
        qrW,

        [self.qrImageView.topAnchor constraintEqualToAnchor:self.qrContainer.topAnchor constant:12],
        [self.qrImageView.bottomAnchor constraintEqualToAnchor:self.qrContainer.bottomAnchor constant:-12],
        [self.qrImageView.leadingAnchor constraintEqualToAnchor:self.qrContainer.leadingAnchor constant:12],
        [self.qrImageView.trailingAnchor constraintEqualToAnchor:self.qrContainer.trailingAnchor constant:-12],

        [self.qrPlaceholder.centerXAnchor constraintEqualToAnchor:self.qrContainer.centerXAnchor],
        [self.qrPlaceholder.centerYAnchor constraintEqualToAnchor:self.qrContainer.centerYAnchor],
        [self.qrPlaceholder.leadingAnchor constraintGreaterThanOrEqualToAnchor:self.qrContainer.leadingAnchor constant:12],

        [self.addButton.topAnchor constraintEqualToAnchor:self.qrContainer.bottomAnchor constant:14],
        [self.addButton.leadingAnchor constraintEqualToAnchor:p.leadingAnchor constant:24],
        [self.addButton.trailingAnchor constraintEqualToAnchor:p.trailingAnchor constant:-24],
        [self.addButton.heightAnchor constraintEqualToConstant:46],

        [self.filesHeader.topAnchor constraintEqualToAnchor:self.addButton.bottomAnchor constant:14],
        [self.filesHeader.leadingAnchor constraintEqualToAnchor:p.leadingAnchor constant:22],
        [self.filesHeader.trailingAnchor constraintEqualToAnchor:p.trailingAnchor constant:-22],

        [self.tableView.topAnchor constraintEqualToAnchor:self.filesHeader.bottomAnchor constant:6],
        [self.tableView.leadingAnchor constraintEqualToAnchor:p.leadingAnchor constant:16],
        [self.tableView.trailingAnchor constraintEqualToAnchor:p.trailingAnchor constant:-16],
        [self.tableView.bottomAnchor constraintEqualToAnchor:p.bottomAnchor constant:-10],
        tableMin,
    ]];
}

#pragma mark Kart / slider yardımcıları

- (UIStackView *)newVerticalStackInScroll:(UIScrollView *)scroll {
    UIStackView *stack = [[UIStackView alloc] init];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 14;
    [scroll addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor constant:6],
        [stack.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-20],
        [stack.leadingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor constant:16],
        [stack.trailingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.trailingAnchor constant:-16],
        [stack.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor constant:-32],
    ]];
    return stack;
}

- (UIView *)makeCardWithTitle:(NSString *)title views:(NSArray<UIView *> *)views {
    UIView *card = [[UIView alloc] init];
    card.layer.cornerRadius = 16;

    UIStackView *inner = [[UIStackView alloc] init];
    inner.translatesAutoresizingMaskIntoConstraints = NO;
    inner.axis = UILayoutConstraintAxisVertical;
    inner.spacing = 12;

    UILabel *t = [[UILabel alloc] init];
    t.text = title;
    t.font = [UIFont systemFontOfSize:16 weight:UIFontWeightBold];
    [self.accentLabels addObject:t];
    [inner addArrangedSubview:t];
    for (UIView *v in views) [inner addArrangedSubview:v];

    [card addSubview:inner];
    [NSLayoutConstraint activateConstraints:@[
        [inner.topAnchor constraintEqualToAnchor:card.topAnchor constant:16],
        [inner.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-16],
        [inner.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16],
        [inner.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16],
    ]];
    [self.themedCards addObject:card];
    return card;
}

- (UILabel *)makeBodyLabel:(NSString *)text {
    UILabel *l = [[UILabel alloc] init];
    l.text = text;
    l.numberOfLines = 0;
    l.font = [UIFont systemFontOfSize:15];
    l.textColor = [UIColor colorWithWhite:0.85 alpha:1];
    return l;
}

- (UISlider *)newSlider {
    UISlider *s = [[UISlider alloc] init];
    s.minimumValue = 0;
    s.maximumValue = 1;
    [s addTarget:self action:@selector(sliderChanged:) forControlEvents:UIControlEventValueChanged];
    return s;
}

- (UIView *)sliderRowWithTitle:(NSString *)title control:(UIView *)control {
    UIStackView *row = [[UIStackView alloc] init];
    row.axis = UILayoutConstraintAxisVertical;
    row.spacing = 4;
    UILabel *l = [[UILabel alloc] init];
    l.text = title;
    l.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
    l.textColor = [UIColor colorWithWhite:0.6 alpha:1];
    [row addArrangedSubview:l];
    [row addArrangedSubview:control];
    return row;
}

- (UIView *)hueControl {
    UIView *wrap = [[UIView alloc] init];
    wrap.translatesAutoresizingMaskIntoConstraints = NO;
    [wrap.heightAnchor constraintEqualToConstant:31].active = YES;

    OTGradientView *track = [[OTGradientView alloc] init];
    track.translatesAutoresizingMaskIntoConstraints = NO;
    track.layer.cornerRadius = 6;
    track.clipsToBounds = YES;
    CAGradientLayer *g = (CAGradientLayer *)track.layer;
    NSMutableArray *cols = [NSMutableArray array];
    for (int i = 0; i <= 6; i++) {
        [cols addObject:(id)[UIColor colorWithHue:i / 6.0 saturation:1 brightness:1 alpha:1].CGColor];
    }
    g.colors = cols;
    g.startPoint = CGPointMake(0, 0.5);
    g.endPoint = CGPointMake(1, 0.5);
    [wrap addSubview:track];

    self.hueSlider = [self newSlider];
    self.hueSlider.translatesAutoresizingMaskIntoConstraints = NO;
    self.hueSlider.minimumTrackTintColor = [UIColor clearColor];
    self.hueSlider.maximumTrackTintColor = [UIColor clearColor];
    [wrap addSubview:self.hueSlider];

    [NSLayoutConstraint activateConstraints:@[
        [track.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor],
        [track.trailingAnchor constraintEqualToAnchor:wrap.trailingAnchor],
        [track.centerYAnchor constraintEqualToAnchor:wrap.centerYAnchor],
        [track.heightAnchor constraintEqualToConstant:12],
    ]];
    [self pin:self.hueSlider to:wrap];
    return wrap;
}

- (UIStackView *)swatchRowWithRange:(NSRange)range {
    UIStackView *row = [[UIStackView alloc] init];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.distribution = UIStackViewDistributionEqualSpacing;
    row.alignment = UIStackViewAlignmentCenter;
    for (NSUInteger i = range.location; i < NSMaxRange(range); i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.tag = (NSInteger)i;
        b.translatesAutoresizingMaskIntoConstraints = NO;
        b.backgroundColor = OTColorFromHex(kOTPresets[i]);
        b.layer.cornerRadius = 22;
        b.layer.borderWidth = 2;
        b.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.25].CGColor;
        [b.widthAnchor constraintEqualToConstant:44].active = YES;
        [b.heightAnchor constraintEqualToConstant:44].active = YES;
        [b addTarget:self action:@selector(presetTapped:) forControlEvents:UIControlEventTouchUpInside];
        [row addArrangedSubview:b];
        [self.swatchButtons addObject:b];
    }
    return row;
}

#pragma mark Ayarlar sayfası

- (void)buildSettingsPage {
    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.alwaysBounceVertical = YES;
    [self.pagesContainer addSubview:scroll];
    [self pin:scroll to:self.pagesContainer];
    self.settingsPage = scroll;
    UIStackView *stack = [self newVerticalStackInScroll:scroll];

    // Önizleme
    self.previewView = [[UIView alloc] init];
    self.previewView.layer.cornerRadius = 12;
    self.previewView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.previewView.heightAnchor constraintEqualToConstant:46].active = YES;
    self.previewLabel = [[UILabel alloc] init];
    self.previewLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.previewLabel.text = @"OsmanTransfer — örnek renk";
    self.previewLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightBold];
    [self.previewView addSubview:self.previewLabel];
    [NSLayoutConstraint activateConstraints:@[
        [self.previewLabel.centerXAnchor constraintEqualToAnchor:self.previewView.centerXAnchor],
        [self.previewLabel.centerYAnchor constraintEqualToAnchor:self.previewView.centerYAnchor],
    ]];

    UIStackView *row1 = [self swatchRowWithRange:NSMakeRange(0, 4)];
    UIStackView *row2 = [self swatchRowWithRange:NSMakeRange(4, 4)];

    UIView *hueRow = [self sliderRowWithTitle:@"Ton" control:[self hueControl]];
    self.satSlider = [self newSlider];
    self.briSlider = [self newSlider];
    UIView *satRow = [self sliderRowWithTitle:@"Doygunluk" control:self.satSlider];
    UIView *briRow = [self sliderRowWithTitle:@"Parlaklık" control:self.briSlider];

    UIView *accentCard = [self makeCardWithTitle:@"Vurgu Rengi"
                                           views:@[self.previewView, row1, row2, hueRow, satRow, briRow]];
    [stack addArrangedSubview:accentCard];

    // Arka plan
    self.bgSegment = [[UISegmentedControl alloc] initWithItems:@[@"Siyah", @"Gece Mavisi", @"Antrasit"]];
    [self.bgSegment addTarget:self action:@selector(bgChanged:) forControlEvents:UIControlEventValueChanged];
    UIView *bgCard = [self makeCardWithTitle:@"Arka Plan" views:@[self.bgSegment]];
    [stack addArrangedSubview:bgCard];

    // Sunucu
    UILabel *awakeLabel = [self makeBodyLabel:@"Sunucu çalışırken ekran kapanmasın"];
    self.awakeSwitch = [[UISwitch alloc] init];
    [self.awakeSwitch addTarget:self action:@selector(awakeChanged:) forControlEvents:UIControlEventValueChanged];
    UIStackView *awakeRow = [[UIStackView alloc] initWithArrangedSubviews:@[awakeLabel, self.awakeSwitch]];
    awakeRow.axis = UILayoutConstraintAxisHorizontal;
    awakeRow.spacing = 12;
    awakeRow.alignment = UIStackViewAlignmentCenter;
    [awakeLabel setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    UILabel *portLabel = [self makeBodyLabel:@"Port: " OT_PORT_STR " (sabit)"];
    portLabel.textColor = [UIColor colorWithWhite:0.6 alpha:1];
    UIView *serverCard = [self makeCardWithTitle:@"Sunucu" views:@[awakeRow, portLabel]];
    [stack addArrangedSubview:serverCard];

    // Sıfırla
    self.resetButton = [UIButton buttonWithType:UIButtonTypeCustom];
    self.resetButton.translatesAutoresizingMaskIntoConstraints = NO;
    self.resetButton.layer.cornerRadius = 14;
    self.resetButton.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    [self.resetButton setTitle:@"Varsayılana Sıfırla" forState:UIControlStateNormal];
    [self.resetButton setTitleColor:[UIColor systemRedColor] forState:UIControlStateNormal];
    [self.resetButton addTarget:self action:@selector(resetTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.resetButton.heightAnchor constraintEqualToConstant:48].active = YES;
    [stack addArrangedSubview:self.resetButton];
}

#pragma mark Hakkında sayfası

- (void)buildAboutPage {
    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.alwaysBounceVertical = YES;
    [self.pagesContainer addSubview:scroll];
    [self pin:scroll to:self.pagesContainer];
    self.aboutPage = scroll;
    UIStackView *stack = [self newVerticalStackInScroll:scroll];

    UIView *c1 = [self makeCardWithTitle:@"Hakkında" views:@[
        [self makeBodyLabel:@"OsmanTransfer 1.0.0\nYerel Wi-Fi dosya transferi ve QR kod\nGeliştirici: OsmanBurda"]
    ]];
    UIView *c2 = [self makeCardWithTitle:@"Nasıl Kullanılır?" views:@[
        [self makeBodyLabel:@"1. “Sunucuyu Başlat” butonuna bas.\n2. “Dosya Ekle” ile paylaşmak istediğin dosyaları seç.\n3. Aynı Wi-Fi ağındaki cihazdan QR kodu okut ya da üstteki linki tarayıcıda aç.\n4. Açılan sayfadan dosyaları indir."]
    ]];
    UIView *c3 = [self makeCardWithTitle:@"İpuçları" views:@[
        [self makeBodyLabel:@"• Üstteki link çubuğuna dokunursan link kopyalanır.\n• Listede bir dosyaya dokunursan o dosyanın indirme linki kopyalanır.\n• Dosyayı sola kaydırarak listeden silebilirsin.\n• Transfer sürerken uygulamayı açık tut; arka plana alırsan iOS bağlantıyı durdurabilir."]
    ]];
    [stack addArrangedSubview:c1];
    [stack addArrangedSubview:c2];
    [stack addArrangedSubview:c3];
}

#pragma mark - Tema

- (void)applyTheme {
    self.accent = [UIColor colorWithHue:self.hue saturation:self.sat brightness:self.bri alpha:1];
    self.onAccent = OTColorIsLight(self.accent) ? [UIColor blackColor] : [UIColor whiteColor];
    NSInteger bi = MAX(0, MIN(2, self.bgIndex));
    self.bgColor = OTColorFromHex(kOTBgColors[bi]);
    self.cardColor = OTColorFromHex(kOTCardColors[bi]);

    self.webAccentHex = OTHexFromColor(self.accent);
    self.webOnAccentHex = OTHexFromColor(self.onAccent);
    self.webBgHex = OTHexFromColor(self.bgColor);
    self.webCardHex = OTHexFromColor(self.cardColor);

    self.view.backgroundColor = self.bgColor;
    self.view.window.backgroundColor = self.bgColor;
    self.titleLabel.textColor = self.accent;
    self.linkButton.backgroundColor = self.cardColor;
    self.tabBar.backgroundColor = self.cardColor;
    for (UIView *c in self.themedCards) c.backgroundColor = self.cardColor;
    for (UILabel *l in self.accentLabels) l.textColor = self.accent;

    self.previewView.backgroundColor = self.accent;
    self.previewLabel.textColor = self.onAccent;
    self.satSlider.minimumTrackTintColor = self.accent;
    self.briSlider.minimumTrackTintColor = self.accent;
    self.awakeSwitch.onTintColor = self.accent;
    self.bgSegment.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
    self.bgSegment.selectedSegmentTintColor = self.accent;
    [self.bgSegment setTitleTextAttributes:@{NSForegroundColorAttributeName: self.onAccent} forState:UIControlStateSelected];
    [self.bgSegment setTitleTextAttributes:@{NSForegroundColorAttributeName: [UIColor whiteColor]} forState:UIControlStateNormal];
    self.resetButton.backgroundColor = self.cardColor;

    // "Dosya Ekle" butonu
    UIButtonConfiguration *cfg = [UIButtonConfiguration plainButtonConfiguration];
    cfg.image = [UIImage systemImageNamed:@"plus.circle.fill"];
    cfg.imagePadding = 8;
    cfg.baseForegroundColor = self.accent;
    cfg.attributedTitle = [[NSAttributedString alloc] initWithString:@"Dosya Ekle" attributes:@{
        NSFontAttributeName: [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold],
        NSForegroundColorAttributeName: self.accent }];
    self.addButton.configuration = cfg;
    self.addButton.backgroundColor = self.cardColor;
    self.addButton.layer.borderColor = self.accent.CGColor;

    self.tableView.backgroundColor = self.cardColor;
    [self.tableView reloadData];

    [self refreshTabButtons];
    [self updateRunningUI];
}

- (void)refreshTabButtons {
    NSArray *titles = @[@"Transfer", @"Ayarlar", @"Hakkında"];
    NSArray *icons = @[@"wifi", @"slider.horizontal.3", @"info.circle"];
    for (NSUInteger i = 0; i < self.tabButtons.count; i++) {
        BOOL sel = ((NSInteger)i == self.selectedTab);
        UIColor *col = sel ? (self.accent ?: [UIColor whiteColor]) : [UIColor colorWithWhite:0.6 alpha:1];
        UIButtonConfiguration *c = [UIButtonConfiguration plainButtonConfiguration];
        c.image = [UIImage systemImageNamed:icons[i]];
        c.imagePlacement = NSDirectionalRectEdgeTop;
        c.imagePadding = 3;
        c.baseForegroundColor = col;
        c.attributedTitle = [[NSAttributedString alloc] initWithString:titles[i] attributes:@{
            NSFontAttributeName: [UIFont systemFontOfSize:11 weight:sel ? UIFontWeightBold : UIFontWeightMedium],
            NSForegroundColorAttributeName: col }];
        self.tabButtons[i].configuration = c;
    }
}

- (void)selectTab:(NSInteger)index {
    self.selectedTab = index;
    self.transferPage.hidden = (index != 0);
    self.settingsPage.hidden = (index != 1);
    self.aboutPage.hidden = (index != 2);
    [self refreshTabButtons];
}

- (void)tabTapped:(UIButton *)sender {
    [self selectTab:sender.tag];
}

#pragma mark - Ayar aksiyonları

- (void)sliderChanged:(UISlider *)sender {
    self.hue = self.hueSlider.value;
    self.sat = self.satSlider.value;
    self.bri = self.briSlider.value;
    [self saveSettings];
    [self applyTheme];
}

- (void)presetTapped:(UIButton *)sender {
    UIColor *c = OTColorFromHex(kOTPresets[sender.tag]);
    CGFloat h = 0, s = 0, v = 0, a = 0;
    [c getHue:&h saturation:&s brightness:&v alpha:&a];
    self.hue = h; self.sat = s; self.bri = v;
    [self syncControls];
    [self saveSettings];
    [self applyTheme];
}

- (void)bgChanged:(UISegmentedControl *)sender {
    self.bgIndex = sender.selectedSegmentIndex;
    [self saveSettings];
    [self applyTheme];
}

- (void)awakeChanged:(UISwitch *)sender {
    self.keepAwake = sender.isOn;
    [self saveSettings];
    [self updateIdleTimer];
}

- (void)resetTapped {
    CGFloat h = 0, s = 0, v = 0, a = 0;
    [OTColorFromHex(kOTPresets[0]) getHue:&h saturation:&s brightness:&v alpha:&a];
    self.hue = h; self.sat = s; self.bri = v;
    self.bgIndex = 0;
    self.keepAwake = YES;
    [self syncControls];
    [self saveSettings];
    [self applyTheme];
    [self updateIdleTimer];
}

#pragma mark - Sunucu UI

- (void)updateIdleTimer {
    [UIApplication sharedApplication].idleTimerDisabled = (self.running && self.keepAwake);
}

- (void)updateLinkBar {
    if (self.running && self.serverURL) {
        [self.linkButton setTitle:self.serverURL forState:UIControlStateNormal];
        [self.linkButton setTitleColor:(self.accent ?: [UIColor whiteColor]) forState:UIControlStateNormal];
    } else {
        [self.linkButton setTitle:(self.starting ? @"Sunucu başlatılıyor…" : @"Sunucu kapalı") forState:UIControlStateNormal];
        [self.linkButton setTitleColor:[UIColor colorWithWhite:0.6 alpha:1] forState:UIControlStateNormal];
    }
}

- (void)flashLinkBarMessage:(NSString *)message {
    self.flashToken++;
    NSInteger token = self.flashToken;
    [self.linkButton setTitle:message forState:UIControlStateNormal];
    [self.linkButton setTitleColor:(self.accent ?: [UIColor whiteColor]) forState:UIControlStateNormal];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (token == self.flashToken) [self updateLinkBar];
    });
}

- (void)copyLinkTapped {
    if (self.running && self.serverURL) {
        [UIPasteboard generalPasteboard].string = self.serverURL;
        [self flashLinkBarMessage:@"Link kopyalandı ✓"];
    } else {
        [self flashLinkBarMessage:@"Önce sunucuyu başlat"];
    }
}

- (void)updateRunningUI {
    BOOL r = self.running;
    NSString *title = self.starting ? @"Başlatılıyor…" : (r ? @"Sunucuyu Durdur" : @"Sunucuyu Başlat");
    [self.startButton setTitle:title forState:UIControlStateNormal];
    UIColor *bg = r ? [UIColor systemRedColor] : (self.accent ?: [UIColor systemBlueColor]);
    UIColor *fg = r ? [UIColor whiteColor] : (self.onAccent ?: [UIColor whiteColor]);
    self.startButton.backgroundColor = bg;
    [self.startButton setTitleColor:fg forState:UIControlStateNormal];

    [self updateLinkBar];

    if (r && self.serverURL) {
        if (![self.qrRenderedFor isEqualToString:self.serverURL]) {
            self.qrImageView.image = [self qrImageForString:self.serverURL side:720];
            self.qrRenderedFor = self.serverURL;
        }
        self.qrPlaceholder.hidden = YES;
    } else {
        self.qrImageView.image = nil;
        self.qrRenderedFor = nil;
        self.qrPlaceholder.hidden = NO;
    }
    [self updateIdleTimer];
}

- (void)startStopTapped {
    if (self.running || self.starting) {
        [self stopServer];
    } else {
        [self startServer];
    }
}

#pragma mark - QR kod (CoreImage)

- (UIImage *)qrImageForString:(NSString *)string side:(CGFloat)side {
    if (string.length == 0) return nil;
    static CIContext *ciContext;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ ciContext = [CIContext contextWithOptions:nil]; });

    NSData *data = [string dataUsingEncoding:NSUTF8StringEncoding];
    CIFilter *qr = [CIFilter filterWithName:@"CIQRCodeGenerator"];
    [qr setValue:data forKey:@"inputMessage"];
    [qr setValue:@"M" forKey:@"inputCorrectionLevel"];
    CIImage *raw = qr.outputImage;
    if (!raw) return nil;

    // Ön plan siyah, arka plan beyaz
    CIFilter *fc = [CIFilter filterWithName:@"CIFalseColor"];
    [fc setValue:raw forKey:kCIInputImageKey];
    [fc setValue:[CIColor colorWithRed:0 green:0 blue:0 alpha:1] forKey:@"inputColor0"];
    [fc setValue:[CIColor colorWithRed:1 green:1 blue:1 alpha:1] forKey:@"inputColor1"];
    CIImage *colored = fc.outputImage;
    if (!colored) return nil;

    CGImageRef cg = [ciContext createCGImage:colored fromRect:colored.extent];
    if (!cg) return nil;

    CGFloat w = (CGFloat)CGImageGetWidth(cg);
    CGFloat scale = MAX(1.0, floor(side / w));
    CGFloat d = w * scale;
    CGRect target = CGRectMake((side - d) / 2.0, (side - d) / 2.0, d, d);

    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.scale = 1;
    fmt.opaque = YES;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(side, side) format:fmt];
    UIImage *img = [renderer imageWithActions:^(UIGraphicsImageRendererContext *rc) {
        CGContextRef c = rc.CGContext;
        CGContextSetInterpolationQuality(c, kCGInterpolationNone);
        [[UIColor whiteColor] setFill];
        CGContextFillRect(c, CGRectMake(0, 0, side, side));
        UIImage *small = [UIImage imageWithCGImage:cg];
        [small drawInRect:target];
    }];
    CGImageRelease(cg);
    return img;
}

#pragma mark - Yerel IP

- (NSString *)localIPAddress {
    NSString *wifi = nil;
    NSString *other = nil;
    struct ifaddrs *list = NULL;
    if (getifaddrs(&list) != 0) return nil;
    for (struct ifaddrs *ifa = list; ifa != NULL; ifa = ifa->ifa_next) {
        if (!ifa->ifa_addr || ifa->ifa_addr->sa_family != AF_INET) continue;
        if (!(ifa->ifa_flags & IFF_UP) || (ifa->ifa_flags & IFF_LOOPBACK)) continue;
        char buf[INET_ADDRSTRLEN] = {0};
        struct sockaddr_in *sin = (struct sockaddr_in *)ifa->ifa_addr;
        inet_ntop(AF_INET, &sin->sin_addr, buf, sizeof(buf));
        NSString *ip = [NSString stringWithUTF8String:buf];
        if (ip.length == 0 || [ip hasPrefix:@"169.254."]) continue;
        NSString *name = [NSString stringWithUTF8String:ifa->ifa_name];
        if ([name isEqualToString:@"en0"]) {
            wifi = ip;
        } else if (!other && ([name hasPrefix:@"en"] || [name hasPrefix:@"bridge"])) {
            other = ip; // örn. Kişisel Erişim Noktası (bridge100)
        }
    }
    freeifaddrs(list);
    return wifi ?: other;
}

#pragma mark - HTTP sunucusu (Network.framework)

- (void)startServer {
    NSString *ip = [self localIPAddress];
    if (!ip) {
        [self showAlertWithTitle:@"Ağ Bulunamadı"
                         message:@"Wi-Fi ağına bağlı görünmüyorsun. Önce Wi-Fi'a bağlanıp tekrar dene."];
        return;
    }

    nw_parameters_t params = nw_parameters_create_secure_tcp(NW_PARAMETERS_DISABLE_PROTOCOL,
                                                             NW_PARAMETERS_DEFAULT_CONFIGURATION);
    nw_parameters_set_reuse_local_address(params, true);
    nw_listener_t l = nw_listener_create_with_port(OT_PORT_STR, params);
    if (!l) {
        [self showAlertWithTitle:@"Hata" message:@"Dinleyici oluşturulamadı."];
        return;
    }

    self.listenerGeneration++;
    NSUInteger gen = self.listenerGeneration;
    self.serverURL = [NSString stringWithFormat:@"http://%@:%s", ip, OT_PORT_STR];
    self.starting = YES;
    self.running = NO;

    __weak typeof(self) weakSelf = self;
    nw_listener_set_queue(l, self.serverQueue);
    nw_listener_set_new_connection_handler(l, ^(nw_connection_t connection) {
        ViewController *s = weakSelf;
        if (!s || gen != s.listenerGeneration) {
            nw_connection_cancel(connection);
            return;
        }
        [s handleConnection:connection];
    });
    nw_listener_set_state_changed_handler(l, ^(nw_listener_state_t state, nw_error_t error) {
        int code = error ? nw_error_get_error_code(error) : 0;
        dispatch_async(dispatch_get_main_queue(), ^{
            ViewController *s = weakSelf;
            if (!s || gen != s.listenerGeneration) return;
            switch (state) {
                case nw_listener_state_ready:
                    s.starting = NO;
                    s.running = YES;
                    [s updateRunningUI];   // Sunucu başladı → arayüzü güncelle
                    break;
                case nw_listener_state_failed: {
                    [s stopServer];
                    [s showAlertWithTitle:@"Sunucu Başlatılamadı"
                                  message:[NSString stringWithFormat:@"Hata kodu: %d\n%@ portu başka bir uygulama tarafından kullanılıyor olabilir veya Yerel Ağ izni kapalı olabilir (Ayarlar > OsmanTransfer > Yerel Ağ).", code, @OT_PORT_STR]];
                    break;
                }
                default:
                    break;
            }
        });
    });

    self.listener = l;
    nw_listener_start(l);
    [self updateRunningUI];
}

- (void)stopServer {
    self.listenerGeneration++;
    if (self.listener) {
        nw_listener_cancel(self.listener);
        self.listener = nil;
    }
    dispatch_async(self.serverQueue, ^{
        for (nw_connection_t c in self.connections) nw_connection_cancel(c);
        [self.connections removeAllObjects];
    });
    self.running = NO;
    self.starting = NO;
    self.serverURL = nil;
    [self updateRunningUI];                // Sunucu durdu → arayüzü güncelle
}

- (void)handleConnection:(nw_connection_t)connection {
    // serverQueue üzerinde çalışır
    [self.connections addObject:connection];
    __weak typeof(self) weakSelf = self;
    nw_connection_set_queue(connection, self.serverQueue);
    nw_connection_set_state_changed_handler(connection, ^(nw_connection_state_t state, nw_error_t error) {
        if (state == nw_connection_state_failed || state == nw_connection_state_cancelled) {
            [weakSelf.connections removeObject:connection];
        }
    });
    nw_connection_start(connection);
    [self receiveRequestOn:connection buffer:[NSMutableData data]];
}

- (void)receiveRequestOn:(nw_connection_t)connection buffer:(NSMutableData *)buffer {
    __weak typeof(self) weakSelf = self;
    nw_connection_receive(connection, 1, 16384, ^(dispatch_data_t content, nw_content_context_t context, bool is_complete, nw_error_t error) {
        ViewController *s = weakSelf;
        if (!s) { nw_connection_cancel(connection); return; }

        if (content) {
            dispatch_data_apply(content, ^bool(dispatch_data_t region, size_t offset, const void *bytes, size_t size) {
                [buffer appendBytes:bytes length:size];
                return true;
            });
        }
        NSData *crlf2 = [@"\r\n\r\n" dataUsingEncoding:NSUTF8StringEncoding];
        BOOL gotHeaders = [buffer rangeOfData:crlf2 options:0 range:NSMakeRange(0, buffer.length)].location != NSNotFound;
        if (gotHeaders) {
            [s processRequest:buffer connection:connection];
            return;
        }
        if (error || is_complete || buffer.length > 65536) {
            nw_connection_cancel(connection);
            return;
        }
        [s receiveRequestOn:connection buffer:buffer];
    });
}

- (void)processRequest:(NSData *)data connection:(nw_connection_t)connection {
    NSString *req = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    if (!req) req = [[NSString alloc] initWithData:data encoding:NSISOLatin1StringEncoding];
    NSString *firstLine = [[req componentsSeparatedByString:@"\r\n"] firstObject];
    NSArray<NSString *> *parts = [firstLine componentsSeparatedByString:@" "];
    if (parts.count < 2) {
        [self sendStatus:@"400 Bad Request" contentType:@"text/plain; charset=utf-8"
                    body:[@"Bad Request" dataUsingEncoding:NSUTF8StringEncoding] connection:connection];
        return;
    }
    NSString *method = parts[0];
    NSString *target = parts[1];
    if (![method isEqualToString:@"GET"]) {
        [self sendStatus:@"405 Method Not Allowed" contentType:@"text/plain; charset=utf-8"
                    body:[@"Sadece GET desteklenir." dataUsingEncoding:NSUTF8StringEncoding] connection:connection];
        return;
    }

    NSString *path = target;
    NSRange q = [path rangeOfString:@"?"];
    if (q.location != NSNotFound) path = [path substringToIndex:q.location];
    NSString *decoded = [path stringByRemovingPercentEncoding] ?: path;

    if ([decoded isEqualToString:@"/"] || [decoded isEqualToString:@"/index.html"]) {
        NSData *body = [[self buildIndexHTML] dataUsingEncoding:NSUTF8StringEncoding];
        [self sendStatus:@"200 OK" contentType:@"text/html; charset=utf-8" body:body connection:connection];
    } else if ([decoded hasPrefix:@"/indir/"]) {
        NSString *name = [decoded substringFromIndex:7];
        OTSharedFile *f = [self fileNamed:name];
        if (f) {
            [self sendFile:f connection:connection];
        } else {
            [self sendStatus:@"404 Not Found" contentType:@"text/html; charset=utf-8"
                        body:[@"<h2>404 - Dosya bulunamadı</h2>" dataUsingEncoding:NSUTF8StringEncoding] connection:connection];
        }
    } else {
        [self sendStatus:@"404 Not Found" contentType:@"text/html; charset=utf-8"
                    body:[@"<h2>404</h2>" dataUsingEncoding:NSUTF8StringEncoding] connection:connection];
    }
}

- (NSString *)buildIndexHTML {
    NSArray<OTSharedFile *> *list = [self filesSnapshot];
    NSMutableString *rows = [NSMutableString string];
    if (list.count == 0) {
        [rows appendString:@"<div class=\"empty\">Henüz paylaşılan dosya yok.</div>"];
    }
    for (OTSharedFile *f in list) {
        NSString *enc = [f.name stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLPathAllowedCharacterSet]] ?: @"";
        [rows appendFormat:@"<div class=\"row\"><div class=\"info\"><div class=\"name\">%@</div><div class=\"size\">%@</div></div><a class=\"btn\" href=\"/indir/%@\">İndir</a></div>",
         OTHTMLEscape(f.name), OTSizeString(f.size), OTHTMLEscape(enc)];
    }
    NSString *count = [NSString stringWithFormat:@"%lu dosya paylaşılıyor", (unsigned long)list.count];
    NSString *html = kOTIndexTemplate;
    html = [html stringByReplacingOccurrencesOfString:@"__ACCENT__" withString:self.webAccentHex ?: @"#34D399"];
    html = [html stringByReplacingOccurrencesOfString:@"__ONACCENT__" withString:self.webOnAccentHex ?: @"#000000"];
    html = [html stringByReplacingOccurrencesOfString:@"__BG__" withString:self.webBgHex ?: @"#0B0B0F"];
    html = [html stringByReplacingOccurrencesOfString:@"__CARD__" withString:self.webCardHex ?: @"#1C1C22"];
    html = [html stringByReplacingOccurrencesOfString:@"__COUNT__" withString:count];
    // Dosya adları en son yerleştirilir (şablon etiketleriyle karışmasın)
    html = [html stringByReplacingOccurrencesOfString:@"__ROWS__" withString:rows];
    return html;
}

- (void)sendStatus:(NSString *)status contentType:(NSString *)contentType body:(NSData *)body connection:(nw_connection_t)connection {
    NSString *header = [NSString stringWithFormat:
        @"HTTP/1.1 %@\r\nContent-Type: %@\r\nContent-Length: %lu\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n",
        status, contentType, (unsigned long)body.length];
    NSMutableData *all = [[header dataUsingEncoding:NSUTF8StringEncoding] mutableCopy];
    [all appendData:body];
    dispatch_data_t dd = dispatch_data_create(all.bytes, all.length, self.serverQueue, DISPATCH_DATA_DESTRUCTOR_DEFAULT);
    nw_connection_send(connection, dd, NW_CONNECTION_FINAL_MESSAGE_CONTEXT, true, ^(nw_error_t error) {
        nw_connection_cancel(connection);
    });
}

- (void)sendFile:(OTSharedFile *)file connection:(nw_connection_t)connection {
    NSFileHandle *fh = [NSFileHandle fileHandleForReadingAtPath:file.path];
    NSDictionary *attrs = [[NSFileManager defaultManager] attributesOfItemAtPath:file.path error:nil];
    if (!fh || !attrs) {
        [self sendStatus:@"404 Not Found" contentType:@"text/html; charset=utf-8"
                    body:[@"<h2>404 - Dosya okunamadı</h2>" dataUsingEncoding:NSUTF8StringEncoding] connection:connection];
        return;
    }
    unsigned long long size = [attrs fileSize];

    // Content-Disposition: ASCII yedek + UTF-8 (RFC 5987) dosya adı
    NSMutableString *ascii = [NSMutableString string];
    for (NSUInteger i = 0; i < file.name.length; i++) {
        unichar ch = [file.name characterAtIndex:i];
        if (ch < 0x20 || ch > 0x7E || ch == '"' || ch == '\\') [ascii appendString:@"_"];
        else [ascii appendFormat:@"%C", ch];
    }
    NSMutableCharacterSet *attr = [NSMutableCharacterSet alphanumericCharacterSet];
    [attr addCharactersInString:@"-._~"];
    NSString *utf8Name = [file.name stringByAddingPercentEncodingWithAllowedCharacters:attr] ?: ascii;

    NSString *header = [NSString stringWithFormat:
        @"HTTP/1.1 200 OK\r\nContent-Type: application/octet-stream\r\nContent-Disposition: attachment; filename=\"%@\"; filename*=UTF-8''%@\r\nContent-Length: %llu\r\nConnection: close\r\n\r\n",
        ascii, utf8Name, size];
    NSData *headerData = [header dataUsingEncoding:NSUTF8StringEncoding];
    dispatch_data_t hd = dispatch_data_create(headerData.bytes, headerData.length, self.serverQueue, DISPATCH_DATA_DESTRUCTOR_DEFAULT);

    __weak typeof(self) weakSelf = self;
    nw_connection_send(connection, hd, NW_CONNECTION_DEFAULT_MESSAGE_CONTEXT, false, ^(nw_error_t error) {
        if (error) {
            [fh closeAndReturnError:nil];
            nw_connection_cancel(connection);
            return;
        }
        [weakSelf pumpFile:fh connection:connection];
    });
}

// Dosyayı parça parça gönderir (büyük dosyalar belleği doldurmasın)
- (void)pumpFile:(NSFileHandle *)fh connection:(nw_connection_t)connection {
    NSError *err = nil;
    NSData *chunk = [fh readDataUpToLength:262144 error:&err];
    if (!chunk || chunk.length == 0) {
        [fh closeAndReturnError:nil];
        nw_connection_send(connection, NULL, NW_CONNECTION_FINAL_MESSAGE_CONTEXT, true, ^(nw_error_t error) {
            nw_connection_cancel(connection);
        });
        return;
    }
    dispatch_data_t dd = dispatch_data_create(chunk.bytes, chunk.length, self.serverQueue, DISPATCH_DATA_DESTRUCTOR_DEFAULT);
    __weak typeof(self) weakSelf = self;
    nw_connection_send(connection, dd, NW_CONNECTION_DEFAULT_MESSAGE_CONTEXT, false, ^(nw_error_t error) {
        if (error) {
            [fh closeAndReturnError:nil];
            nw_connection_cancel(connection);
            return;
        }
        [weakSelf pumpFile:fh connection:connection];
    });
}

#pragma mark - Dosya yönetimi

- (NSArray<OTSharedFile *> *)filesSnapshot {
    @synchronized (self.files) {
        return [self.files copy];
    }
}

- (OTSharedFile *)fileNamed:(NSString *)name {
    for (OTSharedFile *f in [self filesSnapshot]) {
        if ([f.name isEqualToString:name]) return f;
    }
    return nil;
}

- (NSString *)sharedDirectory {
    static NSString *dir;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
        NSString *p = [docs stringByAppendingPathComponent:@"Paylasilan"];
        NSFileManager *fm = [NSFileManager defaultManager];
        if (![fm createDirectoryAtPath:p withIntermediateDirectories:YES attributes:nil error:nil]) {
            p = [NSTemporaryDirectory() stringByAppendingPathComponent:@"Paylasilan"];
            [fm createDirectoryAtPath:p withIntermediateDirectories:YES attributes:nil error:nil];
        }
        dir = p;
    });
    return dir;
}

- (void)loadExistingFiles {
    NSString *dir = [self sharedDirectory];
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray *names = [[fm contentsOfDirectoryAtPath:dir error:nil] sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
    for (NSString *n in names) {
        if ([n hasPrefix:@"."]) continue;
        NSString *full = [dir stringByAppendingPathComponent:n];
        NSDictionary *a = [fm attributesOfItemAtPath:full error:nil];
        if (!a || [a[NSFileType] isEqualToString:NSFileTypeDirectory]) continue;
        OTSharedFile *f = [[OTSharedFile alloc] init];
        f.name = n;
        f.path = full;
        f.size = [a fileSize];
        [self.files addObject:f];
    }
}

- (NSString *)uniquePathForName:(NSString *)name inDirectory:(NSString *)dir {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *base = [name stringByDeletingPathExtension];
    NSString *ext = [name pathExtension];
    NSString *candidate = name;
    int i = 1;
    while ([fm fileExistsAtPath:[dir stringByAppendingPathComponent:candidate]]) {
        candidate = ext.length ? [NSString stringWithFormat:@"%@ (%d).%@", base, i, ext]
                               : [NSString stringWithFormat:@"%@ (%d)", base, i];
        i++;
    }
    return [dir stringByAppendingPathComponent:candidate];
}

- (BOOL)importFileAtURL:(NSURL *)url {
    BOOL scoped = [url startAccessingSecurityScopedResource];
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *dest = [self uniquePathForName:url.lastPathComponent inDirectory:[self sharedDirectory]];
    NSError *err = nil;
    BOOL ok = [fm moveItemAtPath:url.path toPath:dest error:&err];
    if (!ok) {
        err = nil;
        ok = [fm copyItemAtPath:url.path toPath:dest error:&err];
    }
    if (scoped) [url stopAccessingSecurityScopedResource];
    if (!ok) return NO;

    NSDictionary *a = [fm attributesOfItemAtPath:dest error:nil];
    OTSharedFile *f = [[OTSharedFile alloc] init];
    f.name = [dest lastPathComponent];
    f.path = dest;
    f.size = [a fileSize];
    @synchronized (self.files) {
        [self.files addObject:f];
    }
    return YES;
}

- (void)refreshFileList {
    [self.tableView reloadData];
    [self updateFilesHeader];
}

- (void)updateFilesHeader {
    NSUInteger n = [self filesSnapshot].count;
    unsigned long long total = 0;
    for (OTSharedFile *f in [self filesSnapshot]) total += f.size;
    self.filesHeader.text = n ? [NSString stringWithFormat:@"PAYLAŞILAN DOSYALAR · %lu · %@", (unsigned long)n, OTSizeString(total)]
                              : @"PAYLAŞILAN DOSYALAR";
    self.tableView.backgroundView = (n == 0) ? self.emptyLabel : nil;
}

- (void)removeFileAtIndex:(NSInteger)idx {
    OTSharedFile *f = nil;
    @synchronized (self.files) {
        if (idx < 0 || idx >= (NSInteger)self.files.count) return;
        f = self.files[idx];
        [self.files removeObjectAtIndex:idx];
    }
    [[NSFileManager defaultManager] removeItemAtPath:f.path error:nil];
    [self.tableView deleteRowsAtIndexPaths:@[[NSIndexPath indexPathForRow:idx inSection:0]]
                          withRowAnimation:UITableViewRowAnimationAutomatic];
    [self updateFilesHeader];
}

#pragma mark - Dosya seçici

- (void)addFileTapped {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    UIDocumentPickerViewController *picker =
        [[UIDocumentPickerViewController alloc] initWithDocumentTypes:@[@"public.item"]
                                                               inMode:UIDocumentPickerModeImport];
#pragma clang diagnostic pop
    picker.delegate = self;
    picker.allowsMultipleSelection = YES;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSInteger failed = 0;
    for (NSURL *url in urls) {
        if (![self importFileAtURL:url]) failed++;
    }
    [self refreshFileList];
    if (failed > 0) {
        [self showAlertWithTitle:@"Uyarı"
                         message:[NSString stringWithFormat:@"%ld dosya eklenemedi.", (long)failed]];
    }
}

#pragma mark - UITableView

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)[self filesSnapshot].count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"fileCell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"fileCell"];
    }
    NSArray<OTSharedFile *> *list = [self filesSnapshot];
    if (indexPath.row < (NSInteger)list.count) {
        OTSharedFile *f = list[indexPath.row];
        cell.textLabel.text = f.name;
        cell.detailTextLabel.text = OTSizeString(f.size);
    }
    cell.backgroundColor = [UIColor clearColor];
    cell.textLabel.textColor = [UIColor whiteColor];
    cell.textLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    cell.textLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
    cell.detailTextLabel.textColor = [UIColor colorWithWhite:0.6 alpha:1];
    cell.detailTextLabel.font = [UIFont systemFontOfSize:13];
    cell.imageView.image = [UIImage systemImageNamed:@"doc.fill"];
    cell.imageView.tintColor = self.accent;
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSArray<OTSharedFile *> *list = [self filesSnapshot];
    if (indexPath.row >= (NSInteger)list.count) return;
    if (self.running && self.serverURL) {
        NSString *enc = [list[indexPath.row].name stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLPathAllowedCharacterSet]];
        [UIPasteboard generalPasteboard].string = [NSString stringWithFormat:@"%@/indir/%@", self.serverURL, enc];
        [self flashLinkBarMessage:@"Dosya linki kopyalandı ✓"];
    } else {
        [self flashLinkBarMessage:@"Önce sunucuyu başlat"];
    }
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath {
    __weak typeof(self) weakSelf = self;
    UIContextualAction *del = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive
                                                                      title:@"Sil"
                                                                    handler:^(UIContextualAction *action, UIView *sourceView, void (^completion)(BOOL)) {
        [weakSelf removeFileAtIndex:indexPath.row];
        completion(YES);
    }];
    return [UISwipeActionsConfiguration configurationWithActions:@[del]];
}

#pragma mark - Uyarılar

- (void)showAlertWithTitle:(NSString *)title message:(NSString *)message {
    if (self.presentedViewController) return;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title
                                                               message:message
                                                        preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"Tamam" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

@end
