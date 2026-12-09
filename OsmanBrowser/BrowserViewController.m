#import "BrowserViewController.h"
#import "BrowserTab.h"
#import "AppDelegate.h"
#import "HistoryManager.h"
#import "AdBlocker.h"
#import "DownloadManager.h"
#import "LocalServer.h"
#import "StartPage.h"
#import "UIStyle.h"

static void *kTabObserverContext = &kTabObserverContext;

static NSArray<NSString *> *TabObservedKeyPaths(void) {
    return @[@"URL", @"title", @"canGoBack", @"canGoForward", @"estimatedProgress", @"loading"];
}

@interface BrowserViewController ()

// Araç çubuğu
@property (nonatomic, strong) UIView *toolbarView;
@property (nonatomic, strong) UIView *separatorView;
@property (nonatomic, strong) UIButton *backButton;
@property (nonatomic, strong) UIButton *forwardButton;
@property (nonatomic, strong) UITextField *urlTextField;
@property (nonatomic, strong) UIButton *reloadButton;
@property (nonatomic, strong) UIButton *tabsButton;
@property (nonatomic, strong) UIButton *menuButton;

// Sayfa alanı
@property (nonatomic, strong) UIView *webContainer;
@property (nonatomic, strong) UIProgressView *progressView;
@property (nonatomic, strong) UILabel *toastLabel;
@property (nonatomic, assign) NSInteger toastToken;

// Yerleşim (araç çubuğu üstte / altta)
@property (nonatomic, strong) NSLayoutConstraint *toolbarHeightConstraint;
@property (nonatomic, strong) NSArray<NSLayoutConstraint *> *topConstraints;
@property (nonatomic, strong) NSArray<NSLayoutConstraint *> *bottomConstraints;

// Sekmeler
@property (nonatomic, strong) NSMutableArray<BrowserTab *> *tabs;
@property (nonatomic, assign) NSInteger currentIndex;
@property (nonatomic, strong) WKWebsiteDataStore *privateStore;
@property (nonatomic, strong) WKWebsiteDataStore *ephemeralStore;
@property (nonatomic, assign) BOOL lastPersistent;

@property (nonatomic, strong) ConsoleViewController *consoleVC;

@end

@implementation BrowserViewController

#pragma mark - Yaşam döngüsü

- (void)viewDidLoad {
    [super viewDidLoad];

    self.tabs = [NSMutableArray array];
    self.currentIndex = 0;
    self.lastPersistent = [[NSUserDefaults standardUserDefaults] boolForKey:@"saveGoogleAccount"];

    // Kalıcı konsol denetleyicisini oluştur
    self.consoleVC = [[ConsoleViewController alloc] init];
    self.consoleVC.delegate = self;

    [self setupViews];
    [self setupToolbar];
    [self setupToast];

    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:self selector:@selector(settingsDidChange:) name:OsmanSettingsDidChangeNotification object:nil];
    [center addObserver:self selector:@selector(downloadFinished:) name:OsmanDownloadFinishedNotification object:nil];
    [center addObserver:self selector:@selector(downloadFailed:) name:OsmanDownloadFailedNotification object:nil];

    [self applyStyle];
    [self openNewTabPrivate:NO url:nil select:YES];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self rebuildMenu];
}

- (UIStatusBarStyle)preferredStatusBarStyle {
    BOOL darkChrome = self.currentTab.isPrivate || [OsmanStyle usesDarkChrome];
    if (darkChrome && ![OsmanStyle toolbarAtBottom]) {
        return UIStatusBarStyleLightContent;
    }
    return UIStatusBarStyleDefault;
}

#pragma mark - Arayüz kurulumu

- (void)setupViews {
    self.webContainer = [[UIView alloc] init];
    self.webContainer.translatesAutoresizingMaskIntoConstraints = NO;
    self.webContainer.backgroundColor = [UIColor systemBackgroundColor];
    self.webContainer.clipsToBounds = YES;
    [self.view addSubview:self.webContainer];

    self.progressView = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleBar];
    self.progressView.translatesAutoresizingMaskIntoConstraints = NO;
    self.progressView.trackTintColor = [UIColor clearColor];
    self.progressView.hidden = YES;
    [self.view addSubview:self.progressView];

    [NSLayoutConstraint activateConstraints:@[
        [self.webContainer.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.webContainer.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],

        [self.progressView.topAnchor constraintEqualToAnchor:self.webContainer.topAnchor],
        [self.progressView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.progressView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor]
    ]];
}

- (UIButton *)toolbarButtonWithSymbol:(NSString *)symbol action:(SEL)action {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    [button setImage:[UIImage systemImageNamed:symbol] forState:UIControlStateNormal];
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (void)setupToolbar {
    self.toolbarView = [[UIView alloc] init];
    self.toolbarView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.toolbarView];

    self.separatorView = [[UIView alloc] init];
    self.separatorView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.toolbarView addSubview:self.separatorView];

    // Geri / İleri
    self.backButton = [self toolbarButtonWithSymbol:@"chevron.left" action:@selector(goBackTapped)];
    self.backButton.enabled = NO;
    [self.toolbarView addSubview:self.backButton];

    self.forwardButton = [self toolbarButtonWithSymbol:@"chevron.right" action:@selector(goForwardTapped)];
    self.forwardButton.enabled = NO;
    [self.toolbarView addSubview:self.forwardButton];

    // Adres çubuğu
    self.urlTextField = [[UITextField alloc] init];
    self.urlTextField.translatesAutoresizingMaskIntoConstraints = NO;
    self.urlTextField.keyboardType = UIKeyboardTypeURL;
    self.urlTextField.returnKeyType = UIReturnKeyGo;
    self.urlTextField.autocapitalizationType = UITextAutocapitalizationTypeNone;
    self.urlTextField.autocorrectionType = UITextAutocorrectionTypeNo;
    self.urlTextField.clearButtonMode = UITextFieldViewModeNever;
    self.urlTextField.font = [UIFont systemFontOfSize:14];
    self.urlTextField.layer.cornerRadius = 10.0;
    self.urlTextField.delegate = self;

    UIView *leftPadding = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 10, 34)];
    self.urlTextField.leftView = leftPadding;
    self.urlTextField.leftViewMode = UITextFieldViewModeAlways;

    // Yenile / durdur butonu adres çubuğunun içinde
    self.reloadButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.reloadButton.frame = CGRectMake(0, 0, 34, 34);
    [self.reloadButton setImage:[UIImage systemImageNamed:@"arrow.clockwise"] forState:UIControlStateNormal];
    [self.reloadButton addTarget:self action:@selector(reloadTapped) forControlEvents:UIControlEventTouchUpInside];
    self.urlTextField.rightView = self.reloadButton;
    self.urlTextField.rightViewMode = UITextFieldViewModeAlways;
    [self.toolbarView addSubview:self.urlTextField];

    // Sekmeler butonu (sayıyı gösterir)
    self.tabsButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.tabsButton.translatesAutoresizingMaskIntoConstraints = NO;
    self.tabsButton.titleLabel.font = [UIFont monospacedSystemFontOfSize:13 weight:UIFontWeightBold];
    self.tabsButton.layer.cornerRadius = 6.0;
    self.tabsButton.layer.borderWidth = 1.5;
    [self.tabsButton setTitle:@"1" forState:UIControlStateNormal];
    [self.tabsButton addTarget:self action:@selector(tabsButtonTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.toolbarView addSubview:self.tabsButton];

    // Menü butonu
    self.menuButton = [self toolbarButtonWithSymbol:@"ellipsis.circle" action:@selector(menuFallbackTapped)];
    self.menuButton.showsMenuAsPrimaryAction = YES;
    [self.toolbarView addSubview:self.menuButton];

    self.toolbarHeightConstraint = [self.toolbarView.heightAnchor constraintEqualToConstant:48];

    [NSLayoutConstraint activateConstraints:@[
        [self.toolbarView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.toolbarView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        self.toolbarHeightConstraint,

        [self.separatorView.leadingAnchor constraintEqualToAnchor:self.toolbarView.leadingAnchor],
        [self.separatorView.trailingAnchor constraintEqualToAnchor:self.toolbarView.trailingAnchor],
        [self.separatorView.heightAnchor constraintEqualToConstant:0.5],

        [self.backButton.leadingAnchor constraintEqualToAnchor:self.toolbarView.leadingAnchor constant:6],
        [self.backButton.centerYAnchor constraintEqualToAnchor:self.toolbarView.centerYAnchor],
        [self.backButton.widthAnchor constraintEqualToConstant:32],
        [self.backButton.heightAnchor constraintEqualToConstant:34],

        [self.forwardButton.leadingAnchor constraintEqualToAnchor:self.backButton.trailingAnchor constant:2],
        [self.forwardButton.centerYAnchor constraintEqualToAnchor:self.toolbarView.centerYAnchor],
        [self.forwardButton.widthAnchor constraintEqualToConstant:32],
        [self.forwardButton.heightAnchor constraintEqualToConstant:34],

        [self.urlTextField.leadingAnchor constraintEqualToAnchor:self.forwardButton.trailingAnchor constant:6],
        [self.urlTextField.trailingAnchor constraintEqualToAnchor:self.tabsButton.leadingAnchor constant:-8],
        [self.urlTextField.centerYAnchor constraintEqualToAnchor:self.toolbarView.centerYAnchor],
        [self.urlTextField.heightAnchor constraintEqualToConstant:34],

        [self.tabsButton.trailingAnchor constraintEqualToAnchor:self.menuButton.leadingAnchor constant:-4],
        [self.tabsButton.centerYAnchor constraintEqualToAnchor:self.toolbarView.centerYAnchor],
        [self.tabsButton.widthAnchor constraintEqualToConstant:28],
        [self.tabsButton.heightAnchor constraintEqualToConstant:24],

        [self.menuButton.trailingAnchor constraintEqualToAnchor:self.toolbarView.trailingAnchor constant:-6],
        [self.menuButton.centerYAnchor constraintEqualToAnchor:self.toolbarView.centerYAnchor],
        [self.menuButton.widthAnchor constraintEqualToConstant:34],
        [self.menuButton.heightAnchor constraintEqualToConstant:34]
    ]];

    // Araç çubuğu üstteyken
    self.topConstraints = @[
        [self.toolbarView.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [self.webContainer.topAnchor constraintEqualToAnchor:self.toolbarView.bottomAnchor],
        [self.webContainer.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor],
        [self.separatorView.bottomAnchor constraintEqualToAnchor:self.toolbarView.bottomAnchor]
    ];
    // Araç çubuğu alttayken (Safari stili)
    self.bottomConstraints = @[
        [self.webContainer.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [self.webContainer.bottomAnchor constraintEqualToAnchor:self.toolbarView.topAnchor],
        [self.toolbarView.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor],
        [self.separatorView.topAnchor constraintEqualToAnchor:self.toolbarView.topAnchor]
    ];
}

- (void)setupToast {
    self.toastLabel = [[UILabel alloc] init];
    self.toastLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.toastLabel.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.82];
    self.toastLabel.textColor = [UIColor whiteColor];
    self.toastLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    self.toastLabel.textAlignment = NSTextAlignmentCenter;
    self.toastLabel.numberOfLines = 2;
    self.toastLabel.layer.cornerRadius = 14.0;
    self.toastLabel.clipsToBounds = YES;
    self.toastLabel.alpha = 0.0;
    [self.view addSubview:self.toastLabel];

    [NSLayoutConstraint activateConstraints:@[
        [self.toastLabel.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [self.toastLabel.bottomAnchor constraintEqualToAnchor:self.webContainer.bottomAnchor constant:-18],
        [self.toastLabel.widthAnchor constraintLessThanOrEqualToAnchor:self.view.widthAnchor constant:-40]
    ]];
}

- (void)showToast:(NSString *)text {
    self.toastLabel.text = [NSString stringWithFormat:@"   %@   ", text];
    self.toastToken += 1;
    NSInteger token = self.toastToken;

    [UIView animateWithDuration:0.2 animations:^{
        self.toastLabel.alpha = 1.0;
    }];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (token != self.toastToken) return;
        [UIView animateWithDuration:0.3 animations:^{
            self.toastLabel.alpha = 0.0;
        }];
    });
}

#pragma mark - Stil

- (void)applyStyle {
    BrowserTab *tab = self.currentTab;
    BOOL isPrivate = tab.isPrivate;
    BOOL atBottom = [OsmanStyle toolbarAtBottom];

    // Araç çubuğu konumu
    [NSLayoutConstraint deactivateConstraints:atBottom ? self.topConstraints : self.bottomConstraints];
    [NSLayoutConstraint activateConstraints:atBottom ? self.bottomConstraints : self.topConstraints];
    self.toolbarHeightConstraint.constant = atBottom ? 52 : 48;

    UIColor *background = isPrivate ? [OsmanStyle privateBackgroundColor] : [OsmanStyle chromeBackgroundColor];
    UIColor *field = isPrivate ? [OsmanStyle privateFieldColor] : [OsmanStyle chromeFieldColor];
    UIColor *border = isPrivate ? [UIColor colorWithWhite:1.0 alpha:0.18] : [OsmanStyle chromeFieldBorderColor];
    UIColor *text = isPrivate ? [UIColor whiteColor] : [OsmanStyle chromeTextColor];
    UIColor *tint = isPrivate ? [UIColor colorWithWhite:0.90 alpha:1.0] : [OsmanStyle chromeButtonTint];

    self.toolbarView.backgroundColor = background;
    self.toolbarView.overrideUserInterfaceStyle = (isPrivate || [OsmanStyle usesDarkChrome])
        ? UIUserInterfaceStyleDark : UIUserInterfaceStyleUnspecified;
    self.view.backgroundColor = atBottom ? [UIColor systemBackgroundColor] : background;
    self.separatorView.backgroundColor = [UIColor separatorColor];

    self.urlTextField.backgroundColor = field;
    self.urlTextField.textColor = text;
    self.urlTextField.layer.borderColor = border.CGColor;
    self.urlTextField.layer.borderWidth = (isPrivate || [OsmanStyle usesDarkChrome]) ? 1.0 : 0.0;

    NSString *placeholder = isPrivate ? @"Gizli sekme — ara veya URL gir" : @"Arama yap veya URL gir";
    self.urlTextField.attributedPlaceholder = [[NSAttributedString alloc]
        initWithString:placeholder
            attributes:@{ NSForegroundColorAttributeName: [text colorWithAlphaComponent:0.5] }];

    NSArray<UIButton *> *buttons = @[self.backButton, self.forwardButton, self.reloadButton, self.menuButton];
    for (UIButton *button in buttons) {
        button.tintColor = tint;   // nil olursa uygulamanın tema rengi kullanılır
    }
    UIColor *tabsColor = tint ?: self.view.tintColor;
    [self.tabsButton setTitleColor:tabsColor forState:UIControlStateNormal];
    self.tabsButton.layer.borderColor = tabsColor.CGColor;
    self.progressView.progressTintColor = tint ?: self.view.tintColor;

    [self setNeedsStatusBarAppearanceUpdate];
}

#pragma mark - Sekme yönetimi

- (BrowserTab *)currentTab {
    if (self.currentIndex >= 0 && self.currentIndex < (NSInteger)self.tabs.count) {
        return self.tabs[self.currentIndex];
    }
    return nil;
}

- (BrowserTab *)tabForWebView:(WKWebView *)webView {
    for (BrowserTab *tab in self.tabs) {
        if (tab.webView == webView) return tab;
    }
    return nil;
}

- (BrowserTab *)openNewTabPrivate:(BOOL)isPrivate url:(NSURL *)url select:(BOOL)select {
    BrowserTab *tab = [[BrowserTab alloc] init];
    tab.isPrivate = isPrivate;
    [self.tabs addObject:tab];
    [self buildWebViewForTab:tab loadURL:url];

    if (select) {
        [self selectTabAtIndex:(NSInteger)self.tabs.count - 1];
    } else {
        [self updateChromeFromCurrentTab];
    }
    return tab;
}

- (void)selectTabAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)self.tabs.count) return;

    BrowserTab *old = self.currentTab;
    if (old && old != self.tabs[index]) {
        [self captureThumbnailForTab:old completion:nil];
    }
    self.currentIndex = index;
    [self displayCurrentTab];
}

- (void)closeTabAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)self.tabs.count) return;

    BrowserTab *tab = self.tabs[index];
    BOOL wasCurrent = (index == self.currentIndex);

    [self teardownWebViewOfTab:tab];
    [self.tabs removeObjectAtIndex:index];

    if (self.tabs.count == 0) {
        self.currentIndex = 0;
        [self openNewTabPrivate:NO url:nil select:YES];
    } else if (index < self.currentIndex) {
        self.currentIndex -= 1;
        [self updateChromeFromCurrentTab];
    } else if (wasCurrent) {
        self.currentIndex = MIN(index, (NSInteger)self.tabs.count - 1);
        [self displayCurrentTab];
    } else {
        [self updateChromeFromCurrentTab];
    }

    [self updateChromeFromCurrentTab];

    // Gizli sekme kalmadıysa gizli oturum verisini at
    BOOL hasPrivate = NO;
    for (BrowserTab *t in self.tabs) {
        if (t.isPrivate) { hasPrivate = YES; break; }
    }
    if (!hasPrivate) {
        self.privateStore = nil;
    }
}

- (void)displayCurrentTab {
    BrowserTab *tab = self.currentTab;

    for (UIView *sub in [self.webContainer.subviews copy]) {
        [sub removeFromSuperview];
    }
    if (tab.webView) {
        [self.webContainer addSubview:tab.webView];
        [NSLayoutConstraint activateConstraints:@[
            [tab.webView.topAnchor constraintEqualToAnchor:self.webContainer.topAnchor],
            [tab.webView.bottomAnchor constraintEqualToAnchor:self.webContainer.bottomAnchor],
            [tab.webView.leadingAnchor constraintEqualToAnchor:self.webContainer.leadingAnchor],
            [tab.webView.trailingAnchor constraintEqualToAnchor:self.webContainer.trailingAnchor]
        ]];
    }
    [self applyStyle];
    [self updateChromeFromCurrentTab];
    [self rebuildMenu];
}

- (void)captureThumbnailForTab:(BrowserTab *)tab completion:(void (^)(void))completion {
    if (!tab.webView || tab.webView.superview == nil) {
        if (completion) completion();
        return;
    }
    WKSnapshotConfiguration *config = [[WKSnapshotConfiguration alloc] init];
    config.snapshotWidth = @(360);
    [tab.webView takeSnapshotWithConfiguration:config completionHandler:^(UIImage *image, NSError *error) {
        if (image) tab.thumbnail = image;
        if (completion) completion();
    }];
}

- (BOOL)isBlankTab:(BrowserTab *)tab {
    NSURL *url = tab.webView.URL;
    return (!url || [url.scheme.lowercaseString isEqualToString:@"about"]);
}

#pragma mark - WKWebView oluşturma

- (WKWebsiteDataStore *)dataStoreForTab:(BrowserTab *)tab {
    if (tab.isPrivate) {
        // Tüm gizli sekmeler aynı geçici oturumu paylaşır; hiçbiri diske yazılmaz
        if (!self.privateStore) {
            self.privateStore = [WKWebsiteDataStore nonPersistentDataStore];
        }
        return self.privateStore;
    }
    if ([[NSUserDefaults standardUserDefaults] boolForKey:@"saveGoogleAccount"]) {
        return [WKWebsiteDataStore defaultDataStore];
    }
    if (!self.ephemeralStore) {
        self.ephemeralStore = [WKWebsiteDataStore nonPersistentDataStore];
    }
    return self.ephemeralStore;
}

- (WKUserScript *)consoleHookScript {
    NSString *consoleHookJS =
        @"(function() {"
        "  if (window.__osmanConsoleHooked) return;"
        "  window.__osmanConsoleHooked = true;"
        "  function formatArg(arg) {"
        "    if (arg === null) return 'null';"
        "    if (arg === undefined) return 'undefined';"
        "    if (typeof arg === 'object') {"
        "      try { return JSON.stringify(arg); } catch (e) { return String(arg); }"
        "    }"
        "    return String(arg);"
        "  }"
        "  ['log', 'warn', 'error', 'info'].forEach(function(level) {"
        "    var orig = console[level];"
        "    console[level] = function() {"
        "      var args = Array.prototype.slice.call(arguments);"
        "      var msg = args.map(formatArg).join(' ');"
        "      var ts = new Date().toLocaleTimeString();"
        "      try {"
        "        window.webkit.messageHandlers.consoleLog.postMessage({"
        "          type: level,"
        "          message: msg,"
        "          timestamp: ts"
        "        });"
        "      } catch (err) {}"
        "      if (orig) { orig.apply(console, arguments); }"
        "    };"
        "  });"
        "  window.addEventListener('error', function(e) {"
        "    try {"
        "      window.webkit.messageHandlers.consoleLog.postMessage({"
        "        type: 'error',"
        "        message: e.message + ' (' + e.filename + ':' + e.lineno + ')',"
        "        timestamp: new Date().toLocaleTimeString()"
        "      });"
        "    } catch (err) {}"
        "  });"
        "})();";

    return [[WKUserScript alloc] initWithSource:consoleHookJS
                                  injectionTime:WKUserScriptInjectionTimeAtDocumentStart
                               forMainFrameOnly:NO];
}

// Sekme için yeni bir WKWebView kurar ve verilen adresi (yoksa başlangıç sayfasını) yükler
- (void)buildWebViewForTab:(BrowserTab *)tab loadURL:(NSURL *)url {
    BOOL adBlock = [[NSUserDefaults standardUserDefaults] boolForKey:@"adBlockEnabled"];

    WKWebViewConfiguration *config = [[WKWebViewConfiguration alloc] init];
    WKUserContentController *contentController = [[WKUserContentController alloc] init];

    config.websiteDataStore = [self dataStoreForTab:tab];
    // Google gibi siteler gömülü WebView'u Safari olarak tanısın
    config.applicationNameForUserAgent = @"Version/15.0 Mobile/15E148 Safari/604.1";

    [contentController addUserScript:[self consoleHookScript]];
    [contentController addScriptMessageHandler:self name:@"consoleLog"];
    config.userContentController = contentController;
    config.allowsInlineMediaPlayback = YES;

    WKWebView *webView = [[WKWebView alloc] initWithFrame:CGRectZero configuration:config];
    webView.translatesAutoresizingMaskIntoConstraints = NO;
    webView.navigationDelegate = self;
    webView.UIDelegate = self;
    webView.allowsBackForwardNavigationGestures = YES;

    tab.webView = webView;
    tab.contentController = contentController;
    [self addObserversForTab:tab];

    BOOL isPrivate = tab.isPrivate;

    // Reklam engelleyici kuralları hazır olduktan sonra içeriği yükle
    [AdBlocker setEnabled:adBlock forController:contentController completion:^{
        if (url) {
            [self loadURL:url inWebView:webView];
        } else {
            [webView loadHTMLString:[StartPage htmlForPrivate:isPrivate] baseURL:nil];
        }
    }];
}

- (void)loadURL:(NSURL *)url inWebView:(WKWebView *)webView {
    if (url.isFileURL) {
        [webView loadFileURL:url allowingReadAccessToURL:[url URLByDeletingLastPathComponent]];
    } else {
        [webView loadRequest:[NSURLRequest requestWithURL:url]];
    }
}

- (void)addObserversForTab:(BrowserTab *)tab {
    for (NSString *keyPath in TabObservedKeyPaths()) {
        [tab.webView addObserver:self forKeyPath:keyPath options:NSKeyValueObservingOptionNew context:kTabObserverContext];
    }
}

- (void)removeObserversForTab:(BrowserTab *)tab {
    if (!tab.webView) return;
    for (NSString *keyPath in TabObservedKeyPaths()) {
        [tab.webView removeObserver:self forKeyPath:keyPath context:kTabObserverContext];
    }
}

- (void)teardownWebViewOfTab:(BrowserTab *)tab {
    if (!tab.webView) return;
    [self removeObserversForTab:tab];
    [tab.contentController removeScriptMessageHandlerForName:@"consoleLog"];
    [tab.webView stopLoading];
    tab.webView.navigationDelegate = nil;
    tab.webView.UIDelegate = nil;
    [tab.webView removeFromSuperview];
    tab.webView = nil;
    tab.contentController = nil;
}

// Veri deposu ayarı değişince sekmeyi yeni ayarla yeniden kurar
- (void)rebuildWebViewForTab:(BrowserTab *)tab {
    NSURL *url = tab.webView.URL;
    if (url && [url.scheme.lowercaseString isEqualToString:@"about"]) {
        url = nil;
    }
    [self teardownWebViewOfTab:tab];
    [self buildWebViewForTab:tab loadURL:url];
    if (tab == self.currentTab) {
        [self displayCurrentTab];
    }
}

#pragma mark - Ayar değişiklikleri

- (void)settingsDidChange:(NSNotification *)note {
    NSString *key = note.userInfo[@"key"];
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];

    if ([key isEqualToString:@"saveGoogleAccount"]) {
        BOOL persistent = [defaults boolForKey:@"saveGoogleAccount"];
        if (persistent != self.lastPersistent) {
            self.lastPersistent = persistent;
            self.ephemeralStore = nil;
            for (BrowserTab *tab in [self.tabs copy]) {
                if (!tab.isPrivate) {
                    [self rebuildWebViewForTab:tab];
                }
            }
        }
    } else if ([key isEqualToString:@"adBlockEnabled"]) {
        BOOL adBlock = [defaults boolForKey:@"adBlockEnabled"];
        for (BrowserTab *tab in self.tabs) {
            [AdBlocker setEnabled:adBlock forController:tab.contentController completion:^{
                if (tab == self.currentTab) {
                    [tab.webView reload];
                }
            }];
        }
    } else if ([key isEqualToString:@"uiStyle"]) {
        [self applyStyle];
        [self.view setNeedsLayout];
    }
}

#pragma mark - Arayüz güncelleme

- (NSString *)displayStringForURL:(NSURL *)url {
    if (!url) return @"";
    if ([url.scheme.lowercaseString isEqualToString:@"about"]) return @"";
    return url.absoluteString;
}

- (void)updateChromeFromCurrentTab {
    BrowserTab *tab = self.currentTab;
    WKWebView *webView = tab.webView;

    if (!self.urlTextField.isFirstResponder) {
        self.urlTextField.text = [self displayStringForURL:webView.URL];
    }
    self.backButton.enabled = webView.canGoBack;
    self.forwardButton.enabled = webView.canGoForward;

    BOOL loading = webView.loading;
    self.progressView.hidden = !loading;
    [self.progressView setProgress:(float)webView.estimatedProgress animated:NO];
    [self.reloadButton setImage:[UIImage systemImageNamed:loading ? @"xmark" : @"arrow.clockwise"]
                       forState:UIControlStateNormal];

    [self.tabsButton setTitle:[NSString stringWithFormat:@"%lu", (unsigned long)self.tabs.count]
                     forState:UIControlStateNormal];
}

- (void)rebuildMenu {
    __weak typeof(self) weakSelf = self;
    NSMutableArray<UIMenuElement *> *items = [NSMutableArray array];

    [items addObject:[UIAction actionWithTitle:@"Yeni Sekme"
                                         image:[UIImage systemImageNamed:@"plus.square"]
                                    identifier:nil
                                       handler:^(UIAction *action) {
        [weakSelf openNewTabPrivate:NO url:nil select:YES];
    }]];

    [items addObject:[UIAction actionWithTitle:@"Yeni Gizli Sekme"
                                         image:[UIImage systemImageNamed:@"eye.slash"]
                                    identifier:nil
                                       handler:^(UIAction *action) {
        [weakSelf openNewTabPrivate:YES url:nil select:YES];
    }]];

    UIAction *share = [UIAction actionWithTitle:@"Paylaş"
                                          image:[UIImage systemImageNamed:@"square.and.arrow.up"]
                                     identifier:nil
                                        handler:^(UIAction *action) {
        [weakSelf shareCurrentPage];
    }];
    NSURL *currentURL = self.currentTab.webView.URL;
    BOOL canShare = currentURL && ![currentURL.scheme.lowercaseString isEqualToString:@"about"];
    if (!canShare) share.attributes = UIMenuElementAttributesDisabled;
    [items addObject:share];

    if ([LocalServer shared].running) {
        [items addObject:[UIAction actionWithTitle:@"Yerel Sunucuyu Aç"
                                             image:[UIImage systemImageNamed:@"network"]
                                        identifier:nil
                                           handler:^(UIAction *action) {
            NSURL *url = [NSURL URLWithString:[[LocalServer shared] loopbackAddressString]];
            [weakSelf openNewTabPrivate:NO url:url select:YES];
        }]];
    }

    [items addObject:[UIAction actionWithTitle:@"Konsol"
                                         image:[UIImage systemImageNamed:@"terminal"]
                                    identifier:nil
                                       handler:^(UIAction *action) {
        [weakSelf openConsoleTapped];
    }]];

    [items addObject:[UIAction actionWithTitle:@"Geçmiş"
                                         image:[UIImage systemImageNamed:@"clock"]
                                    identifier:nil
                                       handler:^(UIAction *action) {
        weakSelf.tabBarController.selectedIndex = 1;
    }]];

    [items addObject:[UIAction actionWithTitle:@"İndirilenler"
                                         image:[UIImage systemImageNamed:@"arrow.down.circle"]
                                    identifier:nil
                                       handler:^(UIAction *action) {
        weakSelf.tabBarController.selectedIndex = 2;
    }]];

    self.menuButton.menu = [UIMenu menuWithChildren:items];
}

#pragma mark - Dışarıdan adres açma

- (void)loadURL:(NSURL *)url {
    if (!url) return;
    (void)self.view; // görünümün yüklendiğinden emin ol
    BrowserTab *tab = self.currentTab;
    if (!tab.webView) return;
    [self loadURL:url inWebView:tab.webView];
}

- (void)openURLInNewTab:(NSURL *)url {
    if (!url) return;
    (void)self.view;

    if (self.presentedViewController) {
        [self dismissViewControllerAnimated:NO completion:nil];
    }

    BrowserTab *current = self.currentTab;
    if (self.tabs.count == 1 && current && !current.isPrivate && [self isBlankTab:current]) {
        [self loadURL:url inWebView:current.webView];
    } else {
        [self openNewTabPrivate:NO url:url select:YES];
    }
}

#pragma mark - Arama motoru ve URL yükleme

- (NSString *)searchQueryTemplate {
    NSString *engine = [[NSUserDefaults standardUserDefaults] stringForKey:@"searchEngine"];
    if ([engine isEqualToString:@"DuckDuckGo"]) {
        return @"https://duckduckgo.com/?q=%@";
    } else if ([engine isEqualToString:@"Bing"]) {
        return @"https://www.bing.com/search?q=%@";
    }
    return @"https://www.google.com/search?q=%@";
}

- (NSURL *)searchURLForQuery:(NSString *)query {
    NSString *encoded = [query stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]];
    NSString *urlString = [NSString stringWithFormat:[self searchQueryTemplate], encoded ?: @""];
    return [NSURL URLWithString:urlString];
}

- (void)loadInputString:(NSString *)rawInput {
    NSString *trimmed = [rawInput stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) return;

    NSString *lower = trimmed.lowercaseString;
    BOOL startsWithHTTP = [lower hasPrefix:@"http://"] || [lower hasPrefix:@"https://"];
    BOOL containsDot = [trimmed containsString:@"."];
    BOOL containsSpace = [trimmed containsString:@" "];

    NSURL *target = nil;
    if (containsSpace) {
        target = [self searchURLForQuery:trimmed];
    } else if (startsWithHTTP) {
        target = [NSURL URLWithString:trimmed];
    } else if (containsDot) {
        target = [NSURL URLWithString:[@"https://" stringByAppendingString:trimmed]];
    } else {
        target = [self searchURLForQuery:trimmed];
    }
    if (!target) {
        target = [self searchURLForQuery:trimmed];
    }
    if (target && self.currentTab.webView) {
        [self loadURL:target inWebView:self.currentTab.webView];
    }
}

#pragma mark - Buton aksiyonları

- (void)goBackTapped {
    WKWebView *webView = self.currentTab.webView;
    if (webView.canGoBack) [webView goBack];
}

- (void)goForwardTapped {
    WKWebView *webView = self.currentTab.webView;
    if (webView.canGoForward) [webView goForward];
}

- (void)reloadTapped {
    BrowserTab *tab = self.currentTab;
    WKWebView *webView = tab.webView;
    if (!webView) return;

    if (webView.loading) {
        [webView stopLoading];
    } else if ([self isBlankTab:tab]) {
        // Başlangıç sayfası HTML ile yüklendiği için yeniden oluştur
        [webView loadHTMLString:[StartPage htmlForPrivate:tab.isPrivate] baseURL:nil];
    } else {
        [webView reload];
    }
}

- (void)menuFallbackTapped {
    // Menü showsMenuAsPrimaryAction ile açılır; bu metot yalnızca hedef-aksiyon yedeğidir
}

- (void)tabsButtonTapped {
    [self.urlTextField resignFirstResponder];
    if (self.presentedViewController) return;

    __weak typeof(self) weakSelf = self;
    [self captureThumbnailForTab:self.currentTab completion:^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || strongSelf.presentedViewController) return;
        TabSwitcherViewController *switcher = [[TabSwitcherViewController alloc] init];
        switcher.delegate = strongSelf;
        switcher.modalPresentationStyle = UIModalPresentationFullScreen;
        [strongSelf presentViewController:switcher animated:YES completion:nil];
    }];
}

- (void)shareCurrentPage {
    NSURL *url = self.currentTab.webView.URL;
    if (!url) return;
    UIActivityViewController *vc = [[UIActivityViewController alloc] initWithActivityItems:@[url] applicationActivities:nil];
    vc.popoverPresentationController.sourceView = self.menuButton;
    [self presentViewController:vc animated:YES completion:nil];
}

- (void)openConsoleTapped {
    if (self.presentedViewController) return;
    self.consoleVC.modalPresentationStyle = UIModalPresentationPageSheet;
    UISheetPresentationController *sheet = self.consoleVC.sheetPresentationController;
    if (sheet) {
        sheet.detents = @[
            [UISheetPresentationControllerDetent mediumDetent],
            [UISheetPresentationControllerDetent largeDetent]
        ];
        sheet.prefersGrabberVisible = YES;
        sheet.selectedDetentIdentifier = UISheetPresentationControllerDetentIdentifierMedium;
    }
    [self presentViewController:self.consoleVC animated:YES completion:nil];
}

#pragma mark - TabSwitcherDelegate

- (NSArray<BrowserTab *> *)tabsForSwitcher {
    return [self.tabs copy];
}

- (NSInteger)selectedTabIndexForSwitcher {
    return self.currentIndex;
}

- (void)tabSwitcherDidSelectTabAtIndex:(NSInteger)index {
    [self selectTabAtIndex:index];
}

- (void)tabSwitcherDidCloseTabAtIndex:(NSInteger)index {
    [self closeTabAtIndex:index];
}

- (void)tabSwitcherDidRequestNewTabPrivate:(BOOL)isPrivate {
    [self openNewTabPrivate:isPrivate url:nil select:YES];
}

#pragma mark - İndirme bildirimleri

- (void)downloadFinished:(NSNotification *)note {
    NSString *name = note.userInfo[@"filename"] ?: @"dosya";
    [self showToast:[NSString stringWithFormat:@"İndirildi: %@", name]];
}

- (void)downloadFailed:(NSNotification *)note {
    NSString *message = note.userInfo[@"message"] ?: @"İndirme başarısız.";
    [self showToast:message];
}

#pragma mark - KVO

- (void)observeValueForKeyPath:(NSString *)keyPath
                      ofObject:(id)object
                        change:(NSDictionary<NSKeyValueChangeKey,id> *)change
                       context:(void *)context {
    if (context != kTabObserverContext) {
        [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
        return;
    }

    BrowserTab *tab = [self tabForWebView:(WKWebView *)object];
    if (!tab) return;

    if ([keyPath isEqualToString:@"title"]) {
        tab.title = tab.webView.title;
    }
    if (tab == self.currentTab) {
        [self updateChromeFromCurrentTab];
        if ([keyPath isEqualToString:@"URL"]) {
            [self rebuildMenu];
        }
    }
}

#pragma mark - WKNavigationDelegate

- (void)webView:(WKWebView *)webView decidePolicyForNavigationAction:(WKNavigationAction *)navigationAction decisionHandler:(void (^)(WKNavigationActionPolicy))decisionHandler {
    if (navigationAction.shouldPerformDownload) {
        decisionHandler(WKNavigationActionPolicyDownload);
        return;
    }

    NSURL *url = navigationAction.request.URL;
    NSString *scheme = url.scheme.lowercaseString;
    NSArray<NSString *> *externalSchemes = @[@"tel", @"mailto", @"sms", @"facetime", @"itms-apps", @"itms-appss"];
    if (scheme && [externalSchemes containsObject:scheme]) {
        [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
        decisionHandler(WKNavigationActionPolicyCancel);
        return;
    }
    decisionHandler(WKNavigationActionPolicyAllow);
}

- (void)webView:(WKWebView *)webView decidePolicyForNavigationResponse:(WKNavigationResponse *)navigationResponse decisionHandler:(void (^)(WKNavigationResponsePolicy))decisionHandler {
    BOOL attachment = NO;
    NSURLResponse *response = navigationResponse.response;
    if ([response isKindOfClass:[NSHTTPURLResponse class]]) {
        NSString *disposition = ((NSHTTPURLResponse *)response).allHeaderFields[@"Content-Disposition"];
        if ([disposition.lowercaseString hasPrefix:@"attachment"]) {
            attachment = YES;
        }
    }

    // Gösterilemeyen dosyalar ve "attachment" yanıtları indirilir
    if (navigationResponse.forMainFrame && (!navigationResponse.canShowMIMEType || attachment)) {
        decisionHandler(WKNavigationResponsePolicyDownload);
    } else {
        decisionHandler(WKNavigationResponsePolicyAllow);
    }
}

- (void)webView:(WKWebView *)webView navigationAction:(WKNavigationAction *)navigationAction didBecomeDownload:(WKDownload *)download {
    [[DownloadManager shared] registerDownload:download];
    [self showToast:@"İndirme başladı"];
}

- (void)webView:(WKWebView *)webView navigationResponse:(WKNavigationResponse *)navigationResponse didBecomeDownload:(WKDownload *)download {
    [[DownloadManager shared] registerDownload:download];
    [self showToast:@"İndirme başladı"];
}

- (void)webView:(WKWebView *)webView didCommitNavigation:(WKNavigation *)navigation {
    BrowserTab *tab = [self tabForWebView:webView];
    if (tab == self.currentTab) {
        [self updateChromeFromCurrentTab];
    }
}

- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation {
    BrowserTab *tab = [self tabForWebView:webView];
    if (!tab) return;

    tab.title = webView.title;

    // Gizli sekmelerde geçmişe hiçbir şey yazılmaz
    if (!tab.isPrivate) {
        [[HistoryManager shared] addURL:webView.URL title:webView.title];
    }
    if (tab == self.currentTab) {
        [self updateChromeFromCurrentTab];
    }
}

- (void)webView:(WKWebView *)webView didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    if (error.code == NSURLErrorCancelled) return;
    // "Download'a dönüştü" gibi WebKit iç hatalarını yok say
    if ([error.domain isEqualToString:@"WebKitErrorDomain"] && error.code == 102) return;

    [self.consoleVC appendLogWithType:@"error"
                              message:[NSString stringWithFormat:@"Sayfa yükleme hatası: %@", error.localizedDescription]
                            timestamp:[self currentTimestamp]];
}

- (void)webViewWebContentProcessDidTerminate:(WKWebView *)webView {
    [webView reload];
}

#pragma mark - WKUIDelegate

// target="_blank" ve window.open bağlantılarını yeni sekmede aç
- (WKWebView *)webView:(WKWebView *)webView createWebViewWithConfiguration:(WKWebViewConfiguration *)configuration forNavigationAction:(WKNavigationAction *)navigationAction windowFeatures:(WKWindowFeatures *)windowFeatures {
    NSURL *url = navigationAction.request.URL;
    BrowserTab *source = [self tabForWebView:webView];
    if (url) {
        [self openNewTabPrivate:source.isPrivate url:url select:YES];
    }
    return nil;
}

- (void)webView:(WKWebView *)webView runJavaScriptAlertPanelWithMessage:(NSString *)message initiatedByFrame:(WKFrameInfo *)frame completionHandler:(void (^)(void))completionHandler {
    if (!self.view.window || self.presentedViewController) {
        completionHandler();
        return;
    }
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:frame.request.URL.host
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Tamam" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        completionHandler();
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)webView:(WKWebView *)webView runJavaScriptConfirmPanelWithMessage:(NSString *)message initiatedByFrame:(WKFrameInfo *)frame completionHandler:(void (^)(BOOL))completionHandler {
    if (!self.view.window || self.presentedViewController) {
        completionHandler(NO);
        return;
    }
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:frame.request.URL.host
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"İptal" style:UIAlertActionStyleCancel handler:^(UIAlertAction *a) {
        completionHandler(NO);
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Tamam" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        completionHandler(YES);
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)webView:(WKWebView *)webView runJavaScriptTextInputPanelWithPrompt:(NSString *)prompt defaultText:(NSString *)defaultText initiatedByFrame:(WKFrameInfo *)frame completionHandler:(void (^)(NSString *))completionHandler {
    if (!self.view.window || self.presentedViewController) {
        completionHandler(nil);
        return;
    }
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:frame.request.URL.host
                                                                   message:prompt
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *textField) {
        textField.text = defaultText;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"İptal" style:UIAlertActionStyleCancel handler:^(UIAlertAction *a) {
        completionHandler(nil);
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Tamam" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        completionHandler(alert.textFields.firstObject.text);
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

#pragma mark - UITextFieldDelegate

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    [self loadInputString:textField.text];
    return YES;
}

- (void)textFieldDidBeginEditing:(UITextField *)textField {
    // Düzenleme başladığında tüm URL'yi seç
    dispatch_async(dispatch_get_main_queue(), ^{
        [textField selectAll:nil];
    });
}

- (void)textFieldDidEndEditing:(UITextField *)textField {
    // Düzenleme bitince gerçek adresi geri yaz
    textField.text = [self displayStringForURL:self.currentTab.webView.URL];
}

#pragma mark - WKScriptMessageHandler

- (void)userContentController:(WKUserContentController *)userContentController
      didReceiveScriptMessage:(WKScriptMessage *)message {
    // Konsola yalnızca açık sekmenin logları yazılır
    if (message.webView != self.currentTab.webView) return;

    if ([message.name isEqualToString:@"consoleLog"] && [message.body isKindOfClass:[NSDictionary class]]) {
        NSDictionary *payload = (NSDictionary *)message.body;
        NSString *type = [payload[@"type"] isKindOfClass:[NSString class]] ? payload[@"type"] : @"log";
        NSString *msg = [payload[@"message"] isKindOfClass:[NSString class]] ? payload[@"message"] : @"";
        NSString *ts = [payload[@"timestamp"] isKindOfClass:[NSString class]] ? payload[@"timestamp"] : [self currentTimestamp];

        [self.consoleVC appendLogWithType:type message:msg timestamp:ts];
    }
}

#pragma mark - ConsoleScriptExecutionDelegate

- (void)consoleViewControllerDidRequestExecuteScript:(NSString *)script {
    __weak typeof(self) weakSelf = self;
    [self.currentTab.webView evaluateJavaScript:script completionHandler:^(id result, NSError *error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;

        NSString *ts = [strongSelf currentTimestamp];
        if (error) {
            [strongSelf.consoleVC appendLogWithType:@"error"
                                            message:[NSString stringWithFormat:@"Betik Hatası: %@", error.localizedDescription]
                                          timestamp:ts];
        } else {
            NSString *output = result ? [NSString stringWithFormat:@"%@", result] : @"undefined";
            [strongSelf.consoleVC appendLogWithType:@"info"
                                            message:[NSString stringWithFormat:@"Sonuç: %@", output]
                                          timestamp:ts];
        }
    }];
}

#pragma mark - Yardımcılar

- (NSString *)currentTimestamp {
    static NSDateFormatter *formatter = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        formatter = [[NSDateFormatter alloc] init];
        formatter.dateFormat = @"HH:mm:ss";
    });
    return [formatter stringFromDate:[NSDate date]];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    for (BrowserTab *tab in self.tabs) {
        [self teardownWebViewOfTab:tab];
    }
}

@end
