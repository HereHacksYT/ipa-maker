#import "BrowserViewController.h"
#import "BrowserTab.h"
#import "AppDelegate.h"
#import "AppLock.h"
#import "HistoryManager.h"
#import "AdBlocker.h"
#import "DownloadManager.h"
#import "LocalServer.h"
#import "StartPage.h"
#import "UIStyle.h"
#import "SearchEngine.h"
#import "MediaDownloaderViewController.h"
#import "DataReset.h"
#import "SpeedDialManager.h"
#import "OsHereAI.h"
#import "AIFloatingView.h"
#import "AIChatViewController.h"

static void *kTabObserverContext = &kTabObserverContext;

// Aynı anda canlı tutulacak en fazla sekme sayısı (fazlası askıya alınır)
static const NSInteger kMaxLiveTabs = 8;

static NSString * const kDesktopUserAgent = @"Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Safari/605.1.15";

static NSArray<NSString *> *TabObservedKeyPaths(void) {
    return @[@"URL", @"title", @"canGoBack", @"canGoForward", @"estimatedProgress", @"loading"];
}

// Tüm sekmeler tek WebKit süreç havuzunu paylaşır (bellek ve açılış hızı için)
static WKProcessPool *SharedProcessPool(void) {
    static WKProcessPool *pool = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        pool = [[WKProcessPool alloc] init];
    });
    return pool;
}

#pragma mark - JavaScript parçaları

static NSString *ConsoleHookSource(void) {
    return @"(function() {"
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
}

// Video Picture-in-Picture durumunu native tarafa bildirir
static NSString *PiPHookSource(void) {
    return @"(function(){"
        "if(window.__osmanPiPHooked)return;window.__osmanPiPHooked=true;"
        "document.addEventListener('webkitpresentationmodechanged',function(e){"
        "var v=e.target;var active=false;"
        "try{active=(v.webkitPresentationMode==='picture-in-picture');}catch(x){}"
        "try{window.webkit.messageHandlers.pipState.postMessage(active);}catch(x){}"
        "},true);"
        "})();";
}

// Masaüstü modunda dokunmatik algısını ezer
static NSString *DesktopModeSource(void) {
    return @"(function(){"
        "try{Object.defineProperty(navigator,'maxTouchPoints',{get:function(){return 0;},configurable:true});}catch(e){}"
        "try{Object.defineProperty(navigator,'platform',{get:function(){return 'MacIntel';},configurable:true});}catch(e){}"
        "try{Object.defineProperty(navigator,'vendor',{get:function(){return 'Apple Computer, Inc.';},configurable:true});}catch(e){}"
        "var names=['ontouchstart','ontouchend','ontouchmove','ontouchcancel','TouchEvent','Touch','TouchList','createTouch','createTouchList'];"
        "var targets=[window,document];"
        "try{targets.push(Window.prototype);}catch(e){}"
        "try{targets.push(Document.prototype);}catch(e){}"
        "try{targets.push(Element.prototype);}catch(e){}"
        "try{targets.push(HTMLElement.prototype);}catch(e){}"
        "if(typeof GlobalEventHandlers!=='undefined'){try{targets.push(GlobalEventHandlers.prototype);}catch(e){}}"
        "for(var i=0;i<targets.length;i++){for(var j=0;j<names.length;j++){try{delete targets[i][names[j]];}catch(e){}}}"
        "try{"
        "var origMM=window.matchMedia.bind(window);"
        "window.matchMedia=function(q){"
        "var s=String(q).split(' ').join('').toLowerCase();var force=null;"
        "if(s.indexOf('pointer:coarse')>=0||s.indexOf('hover:none')>=0){force=false;}"
        "else if(s.indexOf('pointer:fine')>=0||s.indexOf('hover:hover')>=0){force=true;}"
        "var r=origMM(q);if(force===null){return r;}"
        "return {matches:force,media:String(q),onchange:null,addListener:function(){},removeListener:function(){},"
        "addEventListener:function(){},removeEventListener:function(){},dispatchEvent:function(){return false;}};"
        "};"
        "}catch(e){}"
        "})();";
}

static NSString *EnterPiPSource(void) {
    return @"(function(){"
        "var vids=Array.prototype.slice.call(document.querySelectorAll('video'));"
        "if(!vids.length){return 'no-video';}"
        "var v=vids.filter(function(x){return !x.paused&&!x.ended;})[0]"
        "||vids.filter(function(x){return x.readyState>0;})[0]||vids[0];"
        "try{if(v.webkitSupportsPresentationMode&&v.webkitSupportsPresentationMode('picture-in-picture')){"
        "v.webkitSetPresentationMode('picture-in-picture');return 'ok';}}catch(e){}"
        "try{if(v.requestPictureInPicture){v.requestPictureInPicture();return 'ok';}}catch(e){}"
        "return 'unsupported';"
        "})();";
}

// Sayfadaki görsel ve videoları JSON olarak toplar
static NSString *MediaScanSource(void) {
    return @"(function(){"
        "var out=[],seen={};"
        "function abs(u){try{return new URL(u,document.baseURI).href;}catch(e){return null;}}"
        "function ext(u){return u.split('#')[0].split('?')[0].split('.').pop().toLowerCase();}"
        "function add(u,type,thumb,w,h){"
        "if(!u)return;u=abs(u);if(!u||u.indexOf('http')!==0)return;"
        "var e=ext(u);if(e==='m3u8'||e==='mpd')return;"
        "if(seen[u])return;seen[u]=1;"
        "out.push({url:u,type:type,thumb:thumb?abs(thumb):null,w:w||0,h:h||0});}"
        "var imgs=document.images;"
        "for(var i=0;i<imgs.length;i++){var im=imgs[i];var w=im.naturalWidth||0,h=im.naturalHeight||0;"
        "if(w&&h&&(w<48||h<48))continue;"
        "add(im.currentSrc||im.src||im.getAttribute('data-src')||im.getAttribute('data-original'),'image',null,w,h);}"
        "var srcs=document.querySelectorAll('picture source[srcset]');"
        "for(var j=0;j<srcs.length;j++){var parts=srcs[j].getAttribute('srcset').split(',');"
        "var last=parts[parts.length-1].trim().split(' ')[0];add(last,'image');}"
        "var vids=document.querySelectorAll('video');"
        "for(var k=0;k<vids.length;k++){var v=vids[k];var poster=v.poster||null;"
        "add(v.currentSrc||v.src,'video',poster,v.videoWidth,v.videoHeight);"
        "var ss=v.querySelectorAll('source');for(var m=0;m<ss.length;m++){add(ss[m].src,'video',poster);}}"
        "var links=document.querySelectorAll('a[href]');"
        "var iex=['jpg','jpeg','png','gif','webp','bmp','avif'],vex=['mp4','webm','mov','m4v'];"
        "for(var n=0;n<links.length;n++){var href=links[n].href;var e2=ext(href);"
        "if(iex.indexOf(e2)>=0){add(href,'image');}else if(vex.indexOf(e2)>=0){add(href,'video');}}"
        "var og=document.querySelector(\"meta[property='og:image']\");"
        "if(og&&og.content){add(og.content,'image');}"
        "return JSON.stringify(out.slice(0,300));"
        "})();";
}

#pragma mark - Sınıf uzantısı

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
@property (nonatomic, strong) UIView *transitionOverlay;

// Yerleşim (araç çubuğu üstte / altta)
@property (nonatomic, strong) NSLayoutConstraint *toolbarHeightConstraint;
@property (nonatomic, strong) NSArray<NSLayoutConstraint *> *toolbarTopSet;
@property (nonatomic, strong) NSArray<NSLayoutConstraint *> *toolbarBottomSet;
@property (nonatomic, strong) NSArray<NSLayoutConstraint *> *containerTopSet;
@property (nonatomic, strong) NSArray<NSLayoutConstraint *> *containerBottomSet;
@property (nonatomic, strong) NSArray<NSLayoutConstraint *> *containerFullSet;

// Yan çevirme: yatayken tam ekran
@property (nonatomic, assign) BOOL fullscreenMode;

// OsHere Ai gezen butonu ve konuşma balonu
@property (nonatomic, strong) AIFloatingView *aiFloating;
@property (nonatomic, strong) UIView *aiBubble;
@property (nonatomic, assign) NSInteger aiBubbleToken;

// Sekmeler
@property (nonatomic, strong) NSMutableArray<BrowserTab *> *tabs;
@property (nonatomic, assign) NSInteger currentIndex;
@property (nonatomic, strong) WKWebsiteDataStore *privateStore;
@property (nonatomic, strong) WKWebsiteDataStore *ephemeralStore;
@property (nonatomic, assign) BOOL lastPersistent;

// Gizli sekme kilidi
@property (nonatomic, assign) BOOL privateUnlocked;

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
    [self setupAIFloating];

    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:self selector:@selector(speedDialDidChange:) name:OsmanSpeedDialDidChangeNotification object:nil];
    [center addObserver:self selector:@selector(aiStateDidChange:) name:OsHereAIStateDidChangeNotification object:nil];
    [center addObserver:self selector:@selector(aiDidReply:) name:OsHereAIDidReplyNotification object:nil];
    [center addObserver:self selector:@selector(settingsDidChange:) name:OsmanSettingsDidChangeNotification object:nil];
    [center addObserver:self selector:@selector(downloadFinished:) name:OsmanDownloadFinishedNotification object:nil];
    [center addObserver:self selector:@selector(downloadFailed:) name:OsmanDownloadFailedNotification object:nil];
    [center addObserver:self selector:@selector(appDidEnterBackground:) name:UIApplicationDidEnterBackgroundNotification object:nil];
    [center addObserver:self selector:@selector(appBecameActive:) name:OsmanAppActiveNotification object:nil];
    [center addObserver:self selector:@selector(appUnlocked:) name:OsmanAppUnlockedNotification object:nil];
    [center addObserver:self selector:@selector(dataDidReset:) name:OsmanDataDidResetNotification object:nil];

    [self applyFullscreenForSize:self.view.bounds.size];
    [self applyStyle];
    [self openNewTabPrivate:NO url:nil select:YES];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self layoutAIFloating];
}

// Dönüş: yan çevirme açıksa ve cihaz yataysa tarayıcı tam ekran olur
- (void)viewWillTransitionToSize:(CGSize)size withTransitionCoordinator:(id<UIViewControllerTransitionCoordinator>)coordinator {
    [super viewWillTransitionToSize:size withTransitionCoordinator:coordinator];
    [coordinator animateAlongsideTransition:^(id<UIViewControllerTransitionCoordinatorContext> context) {
        [self applyFullscreenForSize:size];
        [self.view layoutIfNeeded];
    } completion:^(id<UIViewControllerTransitionCoordinatorContext> context) {
        [self layoutAIFloating];
    }];
}

- (void)applyFullscreenForSize:(CGSize)size {
    BOOL landscape = size.width > size.height;
    BOOL locked = [[NSUserDefaults standardUserDefaults] boolForKey:@"orientationLock"];
    BOOL fullscreen = landscape && !locked;
    if (fullscreen == self.fullscreenMode) return;

    self.fullscreenMode = fullscreen;
    [self applyStyle];
    [self setNeedsUpdateOfHomeIndicatorAutoHidden];
    [self updateAIFloatingVisibility];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self rebuildMenu];
}

- (BOOL)prefersStatusBarHidden {
    return self.fullscreenMode;
}

- (BOOL)prefersHomeIndicatorAutoHidden {
    return self.fullscreenMode;
}

- (UIStatusBarStyle)preferredStatusBarStyle {
    BOOL darkChrome = self.currentTab.isPrivate || [OsmanStyle usesDarkChrome];
    if (darkChrome && ![OsmanStyle toolbarAtBottom]) {
        return UIStatusBarStyleLightContent;
    }
    return UIStatusBarStyleDefault;
}

- (void)didReceiveMemoryWarning {
    [super didReceiveMemoryWarning];
    // Bellek azalırsa arka plandaki sekmeleri askıya al
    [[NSURLCache sharedURLCache] removeAllCachedResponses];
    for (BrowserTab *tab in [self.tabs copy]) {
        if (tab != self.currentTab) {
            [self suspendTab:tab];
        }
    }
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

    // Araç çubuğunun konumu (üstte / altta)
    self.toolbarTopSet = @[
        [self.toolbarView.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [self.separatorView.bottomAnchor constraintEqualToAnchor:self.toolbarView.bottomAnchor]
    ];
    self.toolbarBottomSet = @[
        [self.toolbarView.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor],
        [self.separatorView.topAnchor constraintEqualToAnchor:self.toolbarView.topAnchor]
    ];
    // Sayfa alanının konumu: araç çubuğu üstteyken / altayken / tam ekranda
    self.containerTopSet = @[
        [self.webContainer.topAnchor constraintEqualToAnchor:self.toolbarView.bottomAnchor],
        [self.webContainer.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor]
    ];
    self.containerBottomSet = @[
        [self.webContainer.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [self.webContainer.bottomAnchor constraintEqualToAnchor:self.toolbarView.topAnchor]
    ];
    self.containerFullSet = @[
        [self.webContainer.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [self.webContainer.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]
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

#pragma mark - Stil ve konum

- (void)applyStyle {
    BrowserTab *tab = self.currentTab;
    BOOL isPrivate = tab.isPrivate;
    BOOL atBottom = [OsmanStyle toolbarAtBottom];

    // Araç çubuğu konumu ve tam ekran (yan çevirmede araç çubuğu gizlenir)
    BOOL fullscreen = self.fullscreenMode;
    [NSLayoutConstraint deactivateConstraints:self.toolbarTopSet];
    [NSLayoutConstraint deactivateConstraints:self.toolbarBottomSet];
    [NSLayoutConstraint deactivateConstraints:self.containerTopSet];
    [NSLayoutConstraint deactivateConstraints:self.containerBottomSet];
    [NSLayoutConstraint deactivateConstraints:self.containerFullSet];
    [NSLayoutConstraint activateConstraints:atBottom ? self.toolbarBottomSet : self.toolbarTopSet];
    [NSLayoutConstraint activateConstraints:fullscreen ? self.containerFullSet
                                                       : (atBottom ? self.containerBottomSet : self.containerTopSet)];
    self.toolbarHeightConstraint.constant = atBottom ? 52 : 48;
    self.toolbarView.hidden = fullscreen;

    UIColor *background = isPrivate ? [OsmanStyle privateBackgroundColor] : [OsmanStyle chromeBackgroundColor];
    UIColor *field = isPrivate ? [OsmanStyle privateFieldColor] : [OsmanStyle chromeFieldColor];
    UIColor *border = isPrivate ? [UIColor colorWithWhite:1.0 alpha:0.18] : [OsmanStyle chromeFieldBorderColor];
    UIColor *text = isPrivate ? [UIColor whiteColor] : [OsmanStyle chromeTextColor];
    UIColor *tint = isPrivate ? [UIColor colorWithWhite:0.90 alpha:1.0] : [OsmanStyle chromeButtonTint];

    self.toolbarView.backgroundColor = background;
    self.toolbarView.overrideUserInterfaceStyle = (isPrivate || [OsmanStyle usesDarkChrome])
        ? UIUserInterfaceStyleDark : UIUserInterfaceStyleUnspecified;
    self.view.backgroundColor = fullscreen ? [UIColor blackColor] : (atBottom ? [UIColor systemBackgroundColor] : background);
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

// Adres çubuğunu animasyonla alta / üste taşır
- (void)setToolbarAtBottom:(BOOL)bottom animated:(BOOL)animated {
    [[NSUserDefaults standardUserDefaults] setBool:bottom forKey:@"addressBarBottom"];
    if (!animated) {
        [self applyStyle];
        return;
    }
    [self.view layoutIfNeeded];
    [UIView animateWithDuration:0.45
                          delay:0
         usingSpringWithDamping:0.82
          initialSpringVelocity:0.3
                        options:UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
        [self applyStyle];
        [self.view layoutIfNeeded];
    } completion:nil];
    [self rebuildMenu];
}

#pragma mark - Gizli sekme kilidi

- (BOOL)privateLockActive {
    return [[NSUserDefaults standardUserDefaults] boolForKey:@"privateLockEnabled"] && [AppLock canAuthenticate];
}

// Gizli sekmeye geçmeden önce (ayar açıksa) kimlik doğrulaması ister
- (void)ensurePrivateAccess:(void (^)(void))proceed {
    if (![self privateLockActive] || self.privateUnlocked) {
        proceed();
        return;
    }
    [[AppLock shared] authenticateWithReason:@"Gizli sekmeleri açmak için kimliğini doğrula" completion:^(BOOL success) {
        if (success) {
            self.privateUnlocked = YES;
            proceed();
        }
    }];
}

- (NSInteger)nearestNormalTabIndexFrom:(NSInteger)start {
    NSInteger count = (NSInteger)self.tabs.count;
    for (NSInteger distance = 0; distance < count; distance++) {
        NSInteger after = start + distance;
        NSInteger before = start - distance;
        if (after >= 0 && after < count && !self.tabs[after].isPrivate) return after;
        if (before >= 0 && before < count && !self.tabs[before].isPrivate) return before;
    }
    return -1;
}

- (void)leavePrivateTabs {
    NSInteger index = [self nearestNormalTabIndexFrom:self.currentIndex];
    if (index >= 0) {
        [self selectTabAtIndex:index];
    } else {
        [self openNewTabPrivate:NO url:nil select:YES];
    }
}

// Arka plandan dönünce açık gizli sekmeyi yeniden kilitle
- (void)relockPrivateContent {
    self.webContainer.hidden = YES;
    self.urlTextField.text = @"";
    [[AppLock shared] authenticateWithReason:@"Gizli sekmeleri açmak için kimliğini doğrula" completion:^(BOOL success) {
        self.webContainer.hidden = NO;
        if (success) {
            self.privateUnlocked = YES;
            [self updateURLField];
        } else {
            [self leavePrivateTabs];
        }
    }];
}

- (void)appDidEnterBackground:(NSNotification *)note {
    self.privateUnlocked = NO;
}

- (void)appBecameActive:(NSNotification *)note {
    if ([AppLock shared].locked) return; // uygulama kilidi zaten soracak
    if (self.currentTab.isPrivate && [self privateLockActive] && !self.privateUnlocked) {
        [self relockPrivateContent];
    }
}

- (void)appUnlocked:(NSNotification *)note {
    if (self.currentTab.isPrivate) {
        self.privateUnlocked = YES;
    }
}

#pragma mark - Sekme yönetimi

- (BrowserTab *)currentTab {
    if (self.currentIndex >= 0 && self.currentIndex < (NSInteger)self.tabs.count) {
        return self.tabs[self.currentIndex];
    }
    return nil;
}

- (BrowserTab *)tabForWebView:(WKWebView *)webView {
    if (!webView) return nil;
    for (BrowserTab *tab in self.tabs) {
        if (tab.webView == webView) return tab;
    }
    return nil;
}

- (BrowserTab *)openNewTabPrivate:(BOOL)isPrivate url:(NSURL *)url select:(BOOL)select {
    BrowserTab *tab = [[BrowserTab alloc] init];
    tab.isPrivate = isPrivate;
    tab.lastActive = [NSDate date];
    [self.tabs addObject:tab];
    [self buildWebViewForTab:tab loadURL:url restoreState:nil];

    if (select) {
        [self selectTabAtIndex:(NSInteger)self.tabs.count - 1];
    } else {
        [self updateChromeFromCurrentTab];
    }
    [self enforceLiveTabLimit];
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
    [self enforceLiveTabLimit];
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
    } else {
        if (index < self.currentIndex) {
            self.currentIndex -= 1;
        } else if (wasCurrent) {
            self.currentIndex = MIN(index, (NSInteger)self.tabs.count - 1);
        }

        // Kilitliyken kapanan sekmenin yerine gizli sekme açılmasın
        BrowserTab *next = self.currentTab;
        if (next.isPrivate && [self privateLockActive] && !self.privateUnlocked) {
            NSInteger normal = [self nearestNormalTabIndexFrom:self.currentIndex];
            if (normal >= 0) {
                self.currentIndex = normal;
            } else {
                [self openNewTabPrivate:NO url:nil select:YES];
            }
        }
        [self displayCurrentTab];
    }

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
    if (tab && !tab.webView) {
        [self resumeTab:tab];
    }
    tab.lastActive = [NSDate date];
    if (!tab.isPrivate) {
        self.privateUnlocked = NO;
    }

    // PiP'teki videonun sekmesi gizli de olsa canlı kalır, diğerleri ayrılır
    for (UIView *sub in [self.webContainer.subviews copy]) {
        if (sub == tab.webView) continue;
        BrowserTab *owner = [self tabForWebView:(WKWebView *)sub];
        if (owner && owner.pipActive) {
            sub.hidden = YES;
        } else {
            [sub removeFromSuperview];
        }
    }
    if (tab.webView) {
        tab.webView.hidden = NO;
        if (tab.webView.superview != self.webContainer) {
            [self.webContainer addSubview:tab.webView];
            [NSLayoutConstraint activateConstraints:@[
                [tab.webView.topAnchor constraintEqualToAnchor:self.webContainer.topAnchor],
                [tab.webView.bottomAnchor constraintEqualToAnchor:self.webContainer.bottomAnchor],
                [tab.webView.leadingAnchor constraintEqualToAnchor:self.webContainer.leadingAnchor],
                [tab.webView.trailingAnchor constraintEqualToAnchor:self.webContainer.trailingAnchor]
            ]];
        }
    }
    [self applyStyle];
    [self updateChromeFromCurrentTab];
    [self rebuildMenu];
}

- (void)captureThumbnailForTab:(BrowserTab *)tab completion:(void (^)(void))completion {
    if (!tab.webView || tab.webView.superview == nil || tab.webView.hidden) {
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

#pragma mark - Bellek yönetimi (sekme askıya alma)

// Arka plandaki sekmenin WebView'unu bırakır; adres ve gezinme durumu saklanır
- (void)suspendTab:(BrowserTab *)tab {
    if (!tab.webView || tab == self.currentTab || tab.pipActive) return;

    if ([self isBlankTab:tab]) {
        tab.savedInteractionState = nil;
        tab.savedURLString = nil;
    } else {
        tab.savedInteractionState = tab.webView.interactionState;
        tab.savedURLString = tab.webView.URL.absoluteString;
    }
    [self teardownWebViewOfTab:tab];
}

- (void)resumeTab:(BrowserTab *)tab {
    if (tab.webView) return;
    NSURL *url = tab.savedURLString ? [NSURL URLWithString:tab.savedURLString] : nil;
    [self buildWebViewForTab:tab loadURL:url restoreState:tab.savedInteractionState];
    tab.savedInteractionState = nil;
}

// Canlı sekme sayısı sınırı aşılırsa en uzun süredir kullanılmayanı askıya al
- (void)enforceLiveTabLimit {
    NSMutableArray<BrowserTab *> *live = [NSMutableArray array];
    for (BrowserTab *tab in self.tabs) {
        if (tab.webView) [live addObject:tab];
    }
    if ((NSInteger)live.count <= kMaxLiveTabs) return;

    [live sortUsingComparator:^NSComparisonResult(BrowserTab *a, BrowserTab *b) {
        NSDate *da = a.lastActive ?: [NSDate distantPast];
        NSDate *db = b.lastActive ?: [NSDate distantPast];
        return [da compare:db];
    }];

    NSInteger liveCount = (NSInteger)live.count;
    for (BrowserTab *tab in live) {
        if (liveCount <= kMaxLiveTabs) break;
        if (tab == self.currentTab || tab.pipActive) continue;
        [self suspendTab:tab];
        liveCount--;
    }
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

- (WKUserScript *)userScriptWithSource:(NSString *)source {
    return [[WKUserScript alloc] initWithSource:source
                                  injectionTime:WKUserScriptInjectionTimeAtDocumentStart
                               forMainFrameOnly:NO];
}

- (void)installScriptsOnController:(WKUserContentController *)controller desktop:(BOOL)desktop {
    [controller removeAllUserScripts];
    [controller addUserScript:[self userScriptWithSource:ConsoleHookSource()]];
    [controller addUserScript:[self userScriptWithSource:PiPHookSource()]];
    if (desktop) {
        [controller addUserScript:[self userScriptWithSource:DesktopModeSource()]];
    }
}

// Sekme için yeni bir WKWebView kurar; adres, kayıtlı durum veya başlangıç sayfasını yükler
- (void)buildWebViewForTab:(BrowserTab *)tab loadURL:(NSURL *)url restoreState:(id)state {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    BOOL adBlock = [defaults boolForKey:@"adBlockEnabled"];
    BOOL desktop = [defaults boolForKey:@"desktopMode"];

    WKWebViewConfiguration *config = [[WKWebViewConfiguration alloc] init];
    WKUserContentController *contentController = [[WKUserContentController alloc] init];

    config.processPool = SharedProcessPool();
    config.websiteDataStore = [self dataStoreForTab:tab];
    // Google gibi siteler gömülü WebView'u Safari olarak tanısın
    config.applicationNameForUserAgent = @"Version/15.0 Mobile/15E148 Safari/604.1";
    config.allowsInlineMediaPlayback = YES;
    config.allowsPictureInPictureMediaPlayback = YES;
    config.defaultWebpagePreferences.preferredContentMode = desktop ? WKContentModeDesktop : WKContentModeRecommended;

    [self installScriptsOnController:contentController desktop:desktop];
    [contentController addScriptMessageHandler:self name:@"consoleLog"];
    [contentController addScriptMessageHandler:self name:@"pipState"];
    [contentController addScriptMessageHandler:self name:@"startPage"];
    config.userContentController = contentController;

    WKWebView *webView = [[WKWebView alloc] initWithFrame:CGRectZero configuration:config];
    webView.translatesAutoresizingMaskIntoConstraints = NO;
    webView.navigationDelegate = self;
    webView.UIDelegate = self;
    webView.allowsBackForwardNavigationGestures = YES;
    webView.customUserAgent = desktop ? kDesktopUserAgent : nil;

    tab.webView = webView;
    tab.contentController = contentController;
    [self addObserversForTab:tab];

    BOOL isPrivate = tab.isPrivate;

    // Reklam engelleyici kuralları hazır olduktan sonra içeriği yükle
    [AdBlocker setEnabled:adBlock forController:contentController completion:^{
        if (state) {
            webView.interactionState = state;
        } else if (url) {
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
    [tab.contentController removeScriptMessageHandlerForName:@"pipState"];
    [tab.contentController removeScriptMessageHandlerForName:@"startPage"];
    [tab.webView stopLoading];
    tab.webView.navigationDelegate = nil;
    tab.webView.UIDelegate = nil;
    [tab.webView removeFromSuperview];
    tab.webView = nil;
    tab.contentController = nil;
    tab.pipActive = NO;
}

// Veri deposu ayarı değişince sekmeyi yeni ayarla yeniden kurar
- (void)rebuildWebViewForTab:(BrowserTab *)tab {
    if (!tab.webView) return; // askıdaki sekme geri açılırken zaten yeni ayarla kurulur
    NSURL *url = tab.webView.URL;
    if (url && [url.scheme.lowercaseString isEqualToString:@"about"]) {
        url = nil;
    }
    [self teardownWebViewOfTab:tab];
    [self buildWebViewForTab:tab loadURL:url restoreState:nil];
    if (tab == self.currentTab) {
        [self displayCurrentTab];
    }
}

- (void)applyDesktopModeToTab:(BrowserTab *)tab {
    if (!tab.webView) return;
    BOOL desktop = [[NSUserDefaults standardUserDefaults] boolForKey:@"desktopMode"];
    tab.webView.customUserAgent = desktop ? kDesktopUserAgent : nil;
    [self installScriptsOnController:tab.contentController desktop:desktop];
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
    } else if ([key isEqualToString:@"desktopMode"]) {
        for (BrowserTab *tab in self.tabs) {
            [self applyDesktopModeToTab:tab];
        }
        [self.currentTab.webView reload];
        [self rebuildMenu];
    } else if ([key isEqualToString:@"uiStyle"] || [key isEqualToString:@"addressBarBottom"]) {
        [self applyStyle];
        [self.view setNeedsLayout];
        [self rebuildMenu];
    } else if ([key isEqualToString:@"searchEngine"]) {
        [self loadSearchEngineHomeWithTransition];
    } else if ([key isEqualToString:@"aiEnabled"] || [key isEqualToString:@"aiFloatingEnabled"]) {
        [self updateAIFloatingVisibility];
        [self refreshStartPages];
        [self rebuildMenu];
    } else if ([key isEqualToString:@"orientationLock"]) {
        [self applyFullscreenForSize:self.view.bounds.size];
    }
}

- (void)dataDidReset:(NSNotification *)note {
    // Tüm sekmeleri kapat ve ilk kurulumdaki gibi tek boş sekmeyle başla
    for (BrowserTab *tab in self.tabs) {
        [self teardownWebViewOfTab:tab];
    }
    [self.tabs removeAllObjects];
    self.privateStore = nil;
    self.ephemeralStore = nil;
    self.privateUnlocked = NO;
    self.currentIndex = 0;
    self.lastPersistent = [[NSUserDefaults standardUserDefaults] boolForKey:@"saveGoogleAccount"];
    [self applyStyle];
    [self openNewTabPrivate:NO url:nil select:YES];
}

#pragma mark - Arama motoru geçişi (animasyonlu)

- (void)showTransitionOverlayWithText:(NSString *)text {
    [self.transitionOverlay removeFromSuperview];

    UIVisualEffectView *blur = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial]];
    blur.translatesAutoresizingMaskIntoConstraints = NO;
    blur.alpha = 0.0;

    UIActivityIndicatorView *spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleLarge];
    [spinner startAnimating];

    UILabel *label = [[UILabel alloc] init];
    label.text = text;
    label.font = [UIFont systemFontOfSize:20 weight:UIFontWeightSemibold];
    label.textAlignment = NSTextAlignmentCenter;

    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[spinner, label]];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentCenter;
    stack.spacing = 14;
    [blur.contentView addSubview:stack];

    [self.view addSubview:blur];
    [NSLayoutConstraint activateConstraints:@[
        [blur.topAnchor constraintEqualToAnchor:self.webContainer.topAnchor],
        [blur.bottomAnchor constraintEqualToAnchor:self.webContainer.bottomAnchor],
        [blur.leadingAnchor constraintEqualToAnchor:self.webContainer.leadingAnchor],
        [blur.trailingAnchor constraintEqualToAnchor:self.webContainer.trailingAnchor],
        [stack.centerXAnchor constraintEqualToAnchor:blur.contentView.centerXAnchor],
        [stack.centerYAnchor constraintEqualToAnchor:blur.contentView.centerYAnchor]
    ]];
    self.transitionOverlay = blur;

    [UIView animateWithDuration:0.28 animations:^{
        blur.alpha = 1.0;
    }];
}

- (void)hideTransitionOverlay {
    UIView *overlay = self.transitionOverlay;
    if (!overlay) return;
    self.transitionOverlay = nil;

    [UIView animateWithDuration:0.45
                          delay:0.1
                        options:UIViewAnimationOptionCurveEaseOut
                     animations:^{
        overlay.alpha = 0.0;
        overlay.transform = CGAffineTransformMakeScale(1.06, 1.06);
    } completion:^(BOOL finished) {
        [overlay removeFromSuperview];
    }];
}

// Yeni seçilen arama motorunun ana sayfasını mevcut sekmede geçiş animasyonuyla açar
- (void)loadSearchEngineHomeWithTransition {
    BrowserTab *tab = self.currentTab;
    if (!tab.webView) return;

    NSString *name = [SearchEngine currentName];
    [self showTransitionOverlayWithText:[NSString stringWithFormat:@"%@ açılıyor…", name]];
    [self loadURL:[SearchEngine homeURLForName:name] inWebView:tab.webView];

    // Sayfa yüklenmezse takılı kalmasın
    UIView *overlay = self.transitionOverlay;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(7.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (self.transitionOverlay == overlay) [self hideTransitionOverlay];
    });
}

#pragma mark - Arayüz güncelleme

- (NSString *)displayStringForURL:(NSURL *)url {
    if (!url) return @"";
    if ([url.scheme.lowercaseString isEqualToString:@"about"]) return @"";
    return url.absoluteString;
}

- (void)updateURLField {
    if (!self.urlTextField.isFirstResponder) {
        self.urlTextField.text = [self displayStringForURL:self.currentTab.webView.URL];
    }
}

- (void)updateNavigationButtons {
    WKWebView *webView = self.currentTab.webView;
    self.backButton.enabled = webView.canGoBack;
    self.forwardButton.enabled = webView.canGoForward;
}

- (void)updateProgress {
    WKWebView *webView = self.currentTab.webView;
    self.progressView.hidden = !webView.loading || self.fullscreenMode;
    [self.progressView setProgress:(float)webView.estimatedProgress animated:NO];
}

- (void)updateLoadingState {
    WKWebView *webView = self.currentTab.webView;
    [self updateProgress];
    [self.reloadButton setImage:[UIImage systemImageNamed:webView.loading ? @"xmark" : @"arrow.clockwise"]
                       forState:UIControlStateNormal];
}

- (void)updateChromeFromCurrentTab {
    [self updateURLField];
    [self updateNavigationButtons];
    [self updateLoadingState];
    [self.tabsButton setTitle:[NSString stringWithFormat:@"%lu", (unsigned long)self.tabs.count]
                     forState:UIControlStateNormal];
    [self updateAIFloatingVisibility];
}

- (void)rebuildMenu {
    __weak typeof(self) weakSelf = self;
    BOOL desktop = [[NSUserDefaults standardUserDefaults] boolForKey:@"desktopMode"];
    BOOL atBottom = [OsmanStyle toolbarAtBottom];

    // 1) Sekmeler
    UIAction *newTab = [UIAction actionWithTitle:@"Yeni Sekme"
                                           image:[UIImage systemImageNamed:@"plus.square"]
                                      identifier:nil
                                         handler:^(UIAction *action) {
        [weakSelf openNewTabPrivate:NO url:nil select:YES];
    }];
    UIAction *newPrivate = [UIAction actionWithTitle:@"Yeni Gizli Sekme"
                                               image:[UIImage systemImageNamed:@"eye.slash"]
                                          identifier:nil
                                             handler:^(UIAction *action) {
        [weakSelf ensurePrivateAccess:^{
            [weakSelf openNewTabPrivate:YES url:nil select:YES];
        }];
    }];
    UIMenu *tabsGroup = [UIMenu menuWithTitle:@"" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:@[newTab, newPrivate]];

    // 2) Görünüm
    UIAction *desktopAction = [UIAction actionWithTitle:@"Masaüstü Sitesi"
                                                  image:[UIImage systemImageNamed:@"desktopcomputer"]
                                             identifier:nil
                                                handler:^(UIAction *action) {
        [[NSUserDefaults standardUserDefaults] setBool:!desktop forKey:@"desktopMode"];
        [weakSelf settingsDidChange:[NSNotification notificationWithName:OsmanSettingsDidChangeNotification
                                                                  object:nil
                                                                userInfo:@{@"key": @"desktopMode"}]];
    }];
    desktopAction.state = desktop ? UIMenuElementStateOn : UIMenuElementStateOff;

    UIAction *positionAction = [UIAction actionWithTitle:atBottom ? @"Adres Çubuğunu Yukarı Taşı" : @"Adres Çubuğunu Alta Taşı"
                                                   image:[UIImage systemImageNamed:atBottom ? @"arrow.up.to.line" : @"arrow.down.to.line"]
                                              identifier:nil
                                                 handler:^(UIAction *action) {
        [weakSelf setToolbarAtBottom:!atBottom animated:YES];
    }];
    UIMenu *viewGroup = [UIMenu menuWithTitle:@"" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:@[desktopAction, positionAction]];

    // 3) Sayfa araçları
    UIAction *pipAction = [UIAction actionWithTitle:@"Videoyu PiP'e Al"
                                              image:[UIImage systemImageNamed:@"pip.enter"]
                                         identifier:nil
                                            handler:^(UIAction *action) {
        [weakSelf enterPictureInPicture];
    }];
    UIAction *mediaAction = [UIAction actionWithTitle:@"Medya İndirici"
                                                image:[UIImage systemImageNamed:@"photo.on.rectangle.angled"]
                                           identifier:nil
                                              handler:^(UIAction *action) {
        [weakSelf openMediaDownloader];
    }];
    UIAction *shareAction = [UIAction actionWithTitle:@"Paylaş"
                                                image:[UIImage systemImageNamed:@"square.and.arrow.up"]
                                           identifier:nil
                                              handler:^(UIAction *action) {
        [weakSelf shareCurrentPage];
    }];
    NSURL *currentURL = self.currentTab.webView.URL;
    BOOL hasPage = currentURL && ![currentURL.scheme.lowercaseString isEqualToString:@"about"];
    if (!hasPage) {
        mediaAction.attributes = UIMenuElementAttributesDisabled;
        shareAction.attributes = UIMenuElementAttributesDisabled;
    }
    UIAction *speedDialAction = [UIAction actionWithTitle:@"Hızlı Erişime Ekle"
                                                    image:[UIImage systemImageNamed:@"star"]
                                               identifier:nil
                                                  handler:^(UIAction *action) {
        [weakSelf addCurrentPageToSpeedDial];
    }];
    if (!hasPage) {
        speedDialAction.attributes = UIMenuElementAttributesDisabled;
    }
    UIMenu *toolsGroup = [UIMenu menuWithTitle:@"" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:@[speedDialAction, pipAction, mediaAction, shareAction]];

    // 4) Diğer
    NSMutableArray<UIMenuElement *> *others = [NSMutableArray array];
    if ([LocalServer shared].running) {
        [others addObject:[UIAction actionWithTitle:@"Yerel Sunucuyu Aç"
                                              image:[UIImage systemImageNamed:@"network"]
                                         identifier:nil
                                            handler:^(UIAction *action) {
            NSURL *url = [NSURL URLWithString:[[LocalServer shared] loopbackAddressString]];
            [weakSelf openNewTabPrivate:NO url:url select:YES];
        }]];
    }
    [others addObject:[UIAction actionWithTitle:@"Konsol"
                                          image:[UIImage systemImageNamed:@"terminal"]
                                     identifier:nil
                                        handler:^(UIAction *action) {
        [weakSelf openConsoleTapped];
    }]];
    [others addObject:[UIAction actionWithTitle:@"Geçmiş"
                                          image:[UIImage systemImageNamed:@"clock"]
                                     identifier:nil
                                        handler:^(UIAction *action) {
        weakSelf.tabBarController.selectedIndex = 1;
    }]];
    [others addObject:[UIAction actionWithTitle:@"İndirilenler"
                                          image:[UIImage systemImageNamed:@"arrow.down.circle"]
                                     identifier:nil
                                        handler:^(UIAction *action) {
        weakSelf.tabBarController.selectedIndex = 2;
    }]];
    UIMenu *othersGroup = [UIMenu menuWithTitle:@"" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:others];

    NSMutableArray<UIMenuElement *> *groups = [NSMutableArray array];
    if ([OsHereAI isEnabled]) {
        UIAction *aiAction = [UIAction actionWithTitle:@"OsHere Ai ile Konuş"
                                                 image:[UIImage systemImageNamed:@"sparkles"]
                                            identifier:nil
                                               handler:^(UIAction *action) {
            [weakSelf openAIChat];
        }];
        [groups addObject:[UIMenu menuWithTitle:@"" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:@[aiAction]]];
    }
    [groups addObjectsFromArray:@[tabsGroup, viewGroup, toolsGroup, othersGroup]];
    self.menuButton.menu = [UIMenu menuWithChildren:groups];
}

#pragma mark - Hızlı erişim (yer imleri) ve başlangıç sayfası

- (void)handleStartPageMessage:(WKScriptMessage *)message {
    BrowserTab *tab = [self tabForWebView:message.webView];
    // Yalnızca kendi başlangıç sayfamızdan gelen mesajlara güven (siteler tetikleyemesin)
    if (!tab || !message.frameInfo.isMainFrame || ![self isBlankTab:tab]) return;
    if (![message.body isKindOfClass:[NSDictionary class]]) return;

    NSDictionary *body = (NSDictionary *)message.body;
    NSString *action = [body[@"action"] isKindOfClass:[NSString class]] ? body[@"action"] : @"";

    if ([action isEqualToString:@"add"]) {
        [self presentAddSpeedDialAlert];
    } else if ([action isEqualToString:@"remove"]) {
        NSInteger index = [body[@"index"] integerValue];
        if (index >= 0) [SpeedDialManager removeAtIndex:(NSUInteger)index];
    } else if ([action isEqualToString:@"ai"]) {
        [self openAIChat];
    } else if ([action isEqualToString:@"search"]) {
        NSString *query = [body[@"q"] isKindOfClass:[NSString class]] ? body[@"q"] : nil;
        if (query.length > 0 && !tab.isPrivate) {
            [[OsHereAI shared] notifySearchQuery:query];
        }
    }
}

- (void)speedDialDidChange:(NSNotification *)note {
    [self refreshStartPages];
}

// Açık boş sekmelerin başlangıç sayfasını yeniden çizer
- (void)refreshStartPages {
    for (BrowserTab *tab in self.tabs) {
        if (tab.isPrivate || !tab.webView || ![self isBlankTab:tab]) continue;
        [tab.webView loadHTMLString:[StartPage htmlForPrivate:NO] baseURL:nil];
    }
}

- (void)presentAddSpeedDialAlert {
    if (self.presentedViewController) return;
    if ([SpeedDialManager isFull]) {
        [self showToast:@"Hızlı erişim dolu (en fazla 4). Önce birini sil."];
        return;
    }

    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Hızlı Erişime Ekle"
                                                                   message:@"Sitenin adını ve adresini yaz (en fazla 4 site)."
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"Ad (örn. YouTube)";
        field.autocapitalizationType = UITextAutocapitalizationTypeWords;
    }];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"Adres (örn. youtube.com)";
        field.keyboardType = UIKeyboardTypeURL;
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"Vazgeç" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Ekle" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        NSString *title = alert.textFields[0].text;
        NSString *address = alert.textFields[1].text;
        if (![SpeedDialManager addTitle:title urlString:address]) {
            [self showToast:@"Eklenemedi: adres geçersiz veya liste dolu"];
        }
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)addCurrentPageToSpeedDial {
    NSURL *url = self.currentTab.webView.URL;
    if (!url || [url.scheme.lowercaseString isEqualToString:@"about"]) return;

    if ([SpeedDialManager isFull]) {
        [self showToast:@"Hızlı erişim dolu (en fazla 4). Önce birini sil."];
        return;
    }
    if ([SpeedDialManager addTitle:self.currentTab.webView.title urlString:url.absoluteString]) {
        [self showToast:@"Hızlı erişime eklendi"];
    } else {
        [self showToast:@"Eklenemedi"];
    }
}

#pragma mark - OsHere Ai

- (void)setupAIFloating {
    self.aiFloating = [[AIFloatingView alloc] initWithFrame:CGRectZero];
    self.aiFloating.hidden = YES;

    __weak typeof(self) weakSelf = self;
    self.aiFloating.onTap = ^{
        [weakSelf openAIChat];
    };
    self.aiFloating.onMoved = ^(CGPoint position) {
        [[NSUserDefaults standardUserDefaults] setObject:@{@"x": @(position.x), @"y": @(position.y)}
                                                  forKey:@"aiFloatPos"];
    };
    [self.view addSubview:self.aiFloating];
}

// Gezen buton sayfa alanı içinde kalır; konum oran olarak saklanır
- (void)layoutAIFloating {
    CGRect area = self.webContainer.frame;
    if (CGRectIsEmpty(area)) return;
    if (!CGRectEqualToRect(self.aiFloating.movableRect, area)) {
        self.aiFloating.movableRect = area;
        NSDictionary *saved = [[NSUserDefaults standardUserDefaults] dictionaryForKey:@"aiFloatPos"];
        CGPoint position = saved ? CGPointMake([saved[@"x"] doubleValue], [saved[@"y"] doubleValue])
                                 : CGPointMake(1.0, 0.62);
        [self.aiFloating placeAtNormalizedPosition:position];
    }
    [self.view bringSubviewToFront:self.aiFloating];
}

- (void)updateAIFloatingVisibility {
    BrowserTab *tab = self.currentTab;
    // Gizli sekmede, boş başlangıç sayfasında (orada kendi AI butonu var) ve tam ekranda gizli
    BOOL show = [OsHereAI floatingEnabled] && tab && !tab.isPrivate && ![self isBlankTab:tab] && !self.fullscreenMode;
    self.aiFloating.hidden = !show;
    self.aiFloating.sleeping = ([OsHereAI shared].state != OsHereAIStateOnline);
    if (!show) {
        [self.aiBubble removeFromSuperview];
        self.aiBubble = nil;
    }
}

- (void)aiStateDidChange:(NSNotification *)note {
    self.aiFloating.sleeping = ([OsHereAI shared].state != OsHereAIStateOnline);
}

// AI sistem mesajına (arama) yanıt verince gezen butonun yanında balon olarak göster
- (void)aiDidReply:(NSNotification *)note {
    if (![note.userInfo[@"system"] boolValue]) return;
    if (self.presentedViewController || self.aiFloating.hidden) return;
    NSString *text = note.userInfo[@"text"];
    if (text.length > 0) [self showAIBubble:text];
}

- (void)showAIBubble:(NSString *)text {
    [self.aiBubble removeFromSuperview];

    CGFloat maxWidth = MIN(250.0, self.view.bounds.size.width - 90.0);
    UILabel *label = [[UILabel alloc] init];
    label.numberOfLines = 4;
    label.font = [UIFont systemFontOfSize:14];
    label.text = text;
    CGSize textSize = [label sizeThatFits:CGSizeMake(maxWidth - 24, CGFLOAT_MAX)];
    CGSize bubbleSize = CGSizeMake(MIN(maxWidth, textSize.width + 24), MIN(textSize.height, 90) + 18);

    UIView *bubble = [[UIView alloc] init];
    bubble.backgroundColor = [UIColor secondarySystemBackgroundColor];
    bubble.layer.cornerRadius = 16.0;
    bubble.layer.shadowColor = [UIColor blackColor].CGColor;
    bubble.layer.shadowOpacity = 0.25;
    bubble.layer.shadowRadius = 8.0;
    bubble.layer.shadowOffset = CGSizeMake(0, 3);
    label.frame = CGRectMake(12, 9, bubbleSize.width - 24, bubbleSize.height - 18);
    [bubble addSubview:label];

    CGRect button = self.aiFloating.frame;
    BOOL onRight = CGRectGetMidX(button) > self.view.bounds.size.width / 2.0;
    CGFloat x = onRight ? CGRectGetMaxX(button) - bubbleSize.width : CGRectGetMinX(button);
    CGFloat y = (CGRectGetMinY(button) > bubbleSize.height + 24)
        ? CGRectGetMinY(button) - bubbleSize.height - 8
        : CGRectGetMaxY(button) + 8;
    bubble.frame = CGRectMake(x, y, bubbleSize.width, bubbleSize.height);
    bubble.alpha = 0.0;
    bubble.transform = CGAffineTransformMakeScale(0.85, 0.85);

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(aiBubbleTapped)];
    [bubble addGestureRecognizer:tap];

    [self.view addSubview:bubble];
    self.aiBubble = bubble;
    [UIView animateWithDuration:0.3 delay:0 usingSpringWithDamping:0.8 initialSpringVelocity:0.4 options:0 animations:^{
        bubble.alpha = 1.0;
        bubble.transform = CGAffineTransformIdentity;
    } completion:nil];

    self.aiBubbleToken += 1;
    NSInteger token = self.aiBubbleToken;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(8.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (token != self.aiBubbleToken || self.aiBubble != bubble) return;
        [UIView animateWithDuration:0.3 animations:^{
            bubble.alpha = 0.0;
        } completion:^(BOOL finished) {
            [bubble removeFromSuperview];
            if (self.aiBubble == bubble) self.aiBubble = nil;
        }];
    });
}

- (void)aiBubbleTapped {
    [self.aiBubble removeFromSuperview];
    self.aiBubble = nil;
    [self openAIChat];
}

- (void)openAIChat {
    if (![OsHereAI isEnabled] || self.presentedViewController) return;
    [[OsHereAI shared] wakeUpIfNeeded];

    AIChatViewController *chat = [[AIChatViewController alloc] init];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:chat];
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    UISheetPresentationController *sheet = nav.sheetPresentationController;
    if (sheet) {
        sheet.detents = @[
            [UISheetPresentationControllerDetent mediumDetent],
            [UISheetPresentationControllerDetent largeDetent]
        ];
        sheet.prefersGrabberVisible = YES;
    }
    [self presentViewController:nav animated:YES completion:nil];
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

#pragma mark - URL yükleme

- (NSURL *)searchURLForQuery:(NSString *)query {
    NSString *encoded = [query stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]];
    NSString *template = [SearchEngine queryTemplateForName:[SearchEngine currentName]];
    return [NSURL URLWithString:[NSString stringWithFormat:template, encoded ?: @""]];
}

- (void)loadInputString:(NSString *)rawInput {
    NSString *trimmed = [rawInput stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) return;

    NSString *lower = trimmed.lowercaseString;
    BOOL startsWithHTTP = [lower hasPrefix:@"http://"] || [lower hasPrefix:@"https://"];
    BOOL containsDot = [trimmed containsString:@"."];
    BOOL containsSpace = [trimmed containsString:@" "];

    NSURL *target = nil;
    BOOL isSearch = NO;
    if (containsSpace) {
        target = [self searchURLForQuery:trimmed];
        isSearch = YES;
    } else if (startsWithHTTP) {
        target = [NSURL URLWithString:trimmed];
    } else if (containsDot) {
        target = [NSURL URLWithString:[@"https://" stringByAppendingString:trimmed]];
    } else {
        target = [self searchURLForQuery:trimmed];
        isSearch = YES;
    }
    if (!target) {
        target = [self searchURLForQuery:trimmed];
        isSearch = YES;
    }

    if (target && self.currentTab.webView) {
        [self loadURL:target inWebView:self.currentTab.webView];
    }

    // OsHere Ai'ya "kullanıcı şunu arattı" sistem mesajı (gizli sekmede gönderilmez)
    if (isSearch && !self.currentTab.isPrivate) {
        [[OsHereAI shared] notifySearchQuery:trimmed];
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

#pragma mark - Picture-in-Picture

- (void)enterPictureInPicture {
    WKWebView *webView = self.currentTab.webView;
    if (!webView) return;

    [webView evaluateJavaScript:EnterPiPSource() completionHandler:^(id result, NSError *error) {
        NSString *status = [result isKindOfClass:[NSString class]] ? result : @"";
        if ([status isEqualToString:@"no-video"]) {
            [self showToast:@"Bu sayfada video bulunamadı"];
        } else if ([status isEqualToString:@"unsupported"] || error) {
            [self showToast:@"Bu video Picture-in-Picture'ı desteklemiyor"];
        }
    }];
}

#pragma mark - Medya indirici

- (void)openMediaDownloader {
    WKWebView *webView = self.currentTab.webView;
    NSURL *pageURL = webView.URL;
    if (!webView || !pageURL || [pageURL.scheme.lowercaseString isEqualToString:@"about"] || self.presentedViewController) {
        return;
    }

    [self showToast:@"Sayfa taranıyor…"];
    [webView evaluateJavaScript:MediaScanSource() completionHandler:^(id result, NSError *error) {
        NSArray<NSDictionary *> *items = @[];
        if ([result isKindOfClass:[NSString class]]) {
            NSData *data = [(NSString *)result dataUsingEncoding:NSUTF8StringEncoding];
            id parsed = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
            if ([parsed isKindOfClass:[NSArray class]]) items = parsed;
        }

        [webView.configuration.websiteDataStore.httpCookieStore getAllCookies:^(NSArray<NSHTTPCookie *> *cookies) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (self.presentedViewController) return;
                MediaDownloaderViewController *vc = [[MediaDownloaderViewController alloc] initWithItems:items
                                                                                                 pageURL:pageURL
                                                                                                 cookies:cookies];
                UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
                nav.modalPresentationStyle = UIModalPresentationPageSheet;
                [self presentViewController:nav animated:YES completion:nil];
            });
        }];
    }];
}

#pragma mark - TabSwitcherDelegate

- (NSArray<BrowserTab *> *)tabsForSwitcher {
    return [self.tabs copy];
}

- (NSInteger)selectedTabIndexForSwitcher {
    return self.currentIndex;
}

- (BOOL)tabSwitcherShouldHidePrivateContent {
    return [self privateLockActive] && !self.privateUnlocked;
}

- (void)tabSwitcherDidSelectTabAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)self.tabs.count) return;
    if (self.tabs[index].isPrivate) {
        [self ensurePrivateAccess:^{
            [self selectTabAtIndex:index];
        }];
    } else {
        [self selectTabAtIndex:index];
    }
}

- (void)tabSwitcherDidCloseTabAtIndex:(NSInteger)index {
    [self closeTabAtIndex:index];
}

- (void)tabSwitcherDidRequestNewTabPrivate:(BOOL)isPrivate {
    if (isPrivate) {
        [self ensurePrivateAccess:^{
            [self openNewTabPrivate:YES url:nil select:YES];
        }];
    } else {
        [self openNewTabPrivate:NO url:nil select:YES];
    }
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
        return;
    }
    if (tab != self.currentTab) return;

    // Her değişiklikte yalnızca ilgili parçayı güncelle (kasmayı önler)
    if ([keyPath isEqualToString:@"estimatedProgress"]) {
        [self updateProgress];
    } else if ([keyPath isEqualToString:@"loading"]) {
        [self updateLoadingState];
    } else if ([keyPath isEqualToString:@"URL"]) {
        [self updateURLField];
        [self updateNavigationButtons];
        [self rebuildMenu];
        [self updateAIFloatingVisibility];
    } else {
        [self updateNavigationButtons];
    }
}

#pragma mark - WKNavigationDelegate

- (void)webView:(WKWebView *)webView decidePolicyForNavigationAction:(WKNavigationAction *)navigationAction preferences:(WKWebpagePreferences *)preferences decisionHandler:(void (^)(WKNavigationActionPolicy, WKWebpagePreferences *))decisionHandler {
    BOOL desktop = [[NSUserDefaults standardUserDefaults] boolForKey:@"desktopMode"];
    preferences.preferredContentMode = desktop ? WKContentModeDesktop : WKContentModeRecommended;

    if (navigationAction.shouldPerformDownload) {
        decisionHandler(WKNavigationActionPolicyDownload, preferences);
        return;
    }

    NSURL *url = navigationAction.request.URL;
    NSString *scheme = url.scheme.lowercaseString;
    NSArray<NSString *> *externalSchemes = @[@"tel", @"mailto", @"sms", @"facetime", @"itms-apps", @"itms-appss"];
    if (scheme && [externalSchemes containsObject:scheme]) {
        [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
        decisionHandler(WKNavigationActionPolicyCancel, preferences);
        return;
    }
    decisionHandler(WKNavigationActionPolicyAllow, preferences);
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
        [self updateURLField];
        [self updateNavigationButtons];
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
        [self hideTransitionOverlay];
    }
}

- (void)webView:(WKWebView *)webView didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    if ([self tabForWebView:webView] == self.currentTab) {
        [self hideTransitionOverlay];
    }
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
    // ÖNEMLİ: resignFirstResponder, textFieldDidEndEditing: ile yazıyı eski adresle değiştirir.
    // Bu yüzden yazılan metin önce alınmalı (aksi halde arama çubuğu boş metin yüklerdi).
    NSString *input = [textField.text copy];
    [textField resignFirstResponder];
    [self loadInputString:input];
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
    // Başlangıç sayfasından gelen eylemler (hızlı erişim, AI, arama bildirimi)
    if ([message.name isEqualToString:@"startPage"]) {
        [self handleStartPageMessage:message];
        return;
    }

    // Video PiP durumu
    if ([message.name isEqualToString:@"pipState"]) {
        BrowserTab *tab = [self tabForWebView:message.webView];
        if (!tab) return;
        tab.pipActive = [message.body boolValue];
        if (!tab.pipActive && tab != self.currentTab) {
            [tab.webView removeFromSuperview];
        }
        return;
    }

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
