#import "BrowserViewController.h"

@interface BrowserViewController ()

@property (nonatomic, strong) UIView *toolbarView;
@property (nonatomic, strong) UIButton *backButton;
@property (nonatomic, strong) UIButton *forwardButton;
@property (nonatomic, strong) UITextField *urlTextField;
@property (nonatomic, strong) UIButton *reloadButton;
@property (nonatomic, strong) UIButton *consoleButton;
@property (nonatomic, strong) WKWebView *webView;
@property (nonatomic, strong) ConsoleViewController *consoleVC;

@end

@implementation BrowserViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor systemBackgroundColor];

    // Kalıcı konsol denetleyicisini oluştur
    self.consoleVC = [[ConsoleViewController alloc] init];
    self.consoleVC.delegate = self;

    [self setupToolbar];
    [self setupWebView];
    [self loadInitialHomePage];
}

- (void)setupToolbar {
    // Üst gezinme çubuğu
    self.toolbarView = [[UIView alloc] init];
    self.toolbarView.translatesAutoresizingMaskIntoConstraints = NO;
    self.toolbarView.backgroundColor = [UIColor secondarySystemBackgroundColor];
    [self.view addSubview:self.toolbarView];

    // Alt ayırıcı çizgi
    UIView *separator = [[UIView alloc] init];
    separator.translatesAutoresizingMaskIntoConstraints = NO;
    separator.backgroundColor = [UIColor separatorColor];
    [self.toolbarView addSubview:separator];

    // Geri butonu
    self.backButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.backButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self.backButton setImage:[UIImage systemImageNamed:@"chevron.left"] forState:UIControlStateNormal];
    self.backButton.enabled = NO;
    [self.backButton addTarget:self action:@selector(goBackTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.toolbarView addSubview:self.backButton];

    // İleri butonu
    self.forwardButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.forwardButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self.forwardButton setImage:[UIImage systemImageNamed:@"chevron.right"] forState:UIControlStateNormal];
    self.forwardButton.enabled = NO;
    [self.forwardButton addTarget:self action:@selector(goForwardTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.toolbarView addSubview:self.forwardButton];

    // URL ve Arama metin kutusu
    self.urlTextField = [[UITextField alloc] init];
    self.urlTextField.translatesAutoresizingMaskIntoConstraints = NO;
    self.urlTextField.placeholder = @"Arama yap veya URL gir";
    self.urlTextField.keyboardType = UIKeyboardTypeURL;
    self.urlTextField.returnKeyType = UIReturnKeyGo;
    self.urlTextField.autocapitalizationType = UITextAutocapitalizationTypeNone;
    self.urlTextField.autocorrectionType = UITextAutocorrectionTypeNo;
    self.urlTextField.clearButtonMode = UITextFieldViewModeWhileEditing;
    self.urlTextField.backgroundColor = [UIColor tertiarySystemBackgroundColor];
    self.urlTextField.font = [UIFont systemFontOfSize:14];
    self.urlTextField.layer.cornerRadius = 8.0;
    self.urlTextField.delegate = self;

    // URL çubuğu sol iç boşluk
    UIView *leftPadding = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 10, 34)];
    self.urlTextField.leftView = leftPadding;
    self.urlTextField.leftViewMode = UITextFieldViewModeAlways;
    [self.toolbarView addSubview:self.urlTextField];

    // Yenile butonu
    self.reloadButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.reloadButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self.reloadButton setImage:[UIImage systemImageNamed:@"arrow.clockwise"] forState:UIControlStateNormal];
    [self.reloadButton addTarget:self action:@selector(reloadTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.toolbarView addSubview:self.reloadButton];

    // Konsol açma butonu (>_)
    self.consoleButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.consoleButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self.consoleButton setTitle:@">_" forState:UIControlStateNormal];
    self.consoleButton.titleLabel.font = [UIFont monospacedSystemFontOfSize:14 weight:UIFontWeightBold];
    [self.consoleButton addTarget:self action:@selector(openConsoleTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.toolbarView addSubview:self.consoleButton];

    [NSLayoutConstraint activateConstraints:@[
        [self.toolbarView.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [self.toolbarView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.toolbarView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.toolbarView.heightAnchor constraintEqualToConstant:48],

        [separator.leadingAnchor constraintEqualToAnchor:self.toolbarView.leadingAnchor],
        [separator.trailingAnchor constraintEqualToAnchor:self.toolbarView.trailingAnchor],
        [separator.bottomAnchor constraintEqualToAnchor:self.toolbarView.bottomAnchor],
        [separator.heightAnchor constraintEqualToConstant:0.5],

        [self.backButton.leadingAnchor constraintEqualToAnchor:self.toolbarView.leadingAnchor constant:6],
        [self.backButton.centerYAnchor constraintEqualToAnchor:self.toolbarView.centerYAnchor],
        [self.backButton.widthAnchor constraintEqualToConstant:32],
        [self.backButton.heightAnchor constraintEqualToConstant:34],

        [self.forwardButton.leadingAnchor constraintEqualToAnchor:self.backButton.trailingAnchor constant:2],
        [self.forwardButton.centerYAnchor constraintEqualToAnchor:self.toolbarView.centerYAnchor],
        [self.forwardButton.widthAnchor constraintEqualToConstant:32],
        [self.forwardButton.heightAnchor constraintEqualToConstant:34],

        [self.urlTextField.leadingAnchor constraintEqualToAnchor:self.forwardButton.trailingAnchor constant:6],
        [self.urlTextField.centerYAnchor constraintEqualToAnchor:self.toolbarView.centerYAnchor],
        [self.urlTextField.heightAnchor constraintEqualToConstant:34],

        [self.reloadButton.leadingAnchor constraintEqualToAnchor:self.urlTextField.trailingAnchor constant:6],
        [self.reloadButton.centerYAnchor constraintEqualToAnchor:self.toolbarView.centerYAnchor],
        [self.reloadButton.widthAnchor constraintEqualToConstant:32],
        [self.reloadButton.heightAnchor constraintEqualToConstant:34],

        [self.consoleButton.leadingAnchor constraintEqualToAnchor:self.reloadButton.trailingAnchor constant:2],
        [self.consoleButton.trailingAnchor constraintEqualToAnchor:self.toolbarView.trailingAnchor constant:-6],
        [self.consoleButton.centerYAnchor constraintEqualToAnchor:self.toolbarView.centerYAnchor],
        [self.consoleButton.widthAnchor constraintEqualToConstant:34],
        [self.consoleButton.heightAnchor constraintEqualToConstant:34]
    ]];
}

- (void)setupWebView {
    WKWebViewConfiguration *config = [[WKWebViewConfiguration alloc] init];
    WKUserContentController *contentController = [[WKUserContentController alloc] init];

    // Sayfa başlangıcında console metotlarını kancalayan JavaScript kodu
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

    WKUserScript *userScript = [[WKUserScript alloc] initWithSource:consoleHookJS
                                                      injectionTime:WKUserScriptInjectionTimeAtDocumentStart
                                                   forMainFrameOnly:NO];
    [contentController addUserScript:userScript];
    [contentController addScriptMessageHandler:self name:@"consoleLog"];

    config.userContentController = contentController;
    config.allowsInlineMediaPlayback = YES;

    self.webView = [[WKWebView alloc] initWithFrame:CGRectZero configuration:config];
    self.webView.translatesAutoresizingMaskIntoConstraints = NO;
    self.webView.navigationDelegate = self;
    self.webView.UIDelegate = self;
    self.webView.allowsBackForwardNavigationGestures = YES;
    [self.view addSubview:self.webView];

    [NSLayoutConstraint activateConstraints:@[
        [self.webView.topAnchor constraintEqualToAnchor:self.toolbarView.bottomAnchor],
        [self.webView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.webView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.webView.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor]
    ]];

    // URL ve gezinme durumunu KVO ile dinle
    [self.webView addObserver:self forKeyPath:@"URL" options:NSKeyValueObservingOptionNew context:nil];
    [self.webView addObserver:self forKeyPath:@"canGoBack" options:NSKeyValueObservingOptionNew context:nil];
    [self.webView addObserver:self forKeyPath:@"canGoForward" options:NSKeyValueObservingOptionNew context:nil];
}

- (void)loadInitialHomePage {
    NSString *homeURLString = [self searchBaseURLString];
    NSURL *url = [NSURL URLWithString:homeURLString];
    if (url) {
        [self.webView loadRequest:[NSURLRequest requestWithURL:url]];
    }
}

#pragma mark - Arama Motoru ve URL Yükleme

- (NSString *)searchBaseURLString {
    NSString *engine = [[NSUserDefaults standardUserDefaults] stringForKey:@"searchEngine"];
    if ([engine isEqualToString:@"DuckDuckGo"]) {
        return @"https://duckduckgo.com";
    } else if ([engine isEqualToString:@"Bing"]) {
        return @"https://www.bing.com";
    }
    return @"https://www.google.com";
}

- (NSString *)searchQueryTemplate {
    NSString *engine = [[NSUserDefaults standardUserDefaults] stringForKey:@"searchEngine"];
    if ([engine isEqualToString:@"DuckDuckGo"]) {
        return @"https://duckduckgo.com/?q=%@";
    } else if ([engine isEqualToString:@"Bing"]) {
        return @"https://www.bing.com/search?q=%@";
    }
    return @"https://www.google.com/search?q=%@";
}

- (void)loadInputString:(NSString *)rawInput {
    NSString *trimmed = [rawInput stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) {
        return;
    }

    NSURL *targetURL = nil;
    BOOL startsWithHTTP = [trimmed.lowercaseString hasPrefix:@"http://"] || [trimmed.lowercaseString hasPrefix:@"https://"];
    BOOL containsDot = [trimmed containsString:@"."];
    BOOL containsSpace = [trimmed containsString:@" "];

    if (!startsWithHTTP || !containsDot || containsSpace) {
        // Arama motorunda arat
        NSString *encodedQuery = [trimmed stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]];
        NSString *searchURLStr = [NSString stringWithFormat:[self searchQueryTemplate], encodedQuery ?: @""];
        targetURL = [NSURL URLWithString:searchURLStr];
    } else {
        // Doğrudan URL olarak yükle
        targetURL = [NSURL URLWithString:trimmed];
    }

    if (targetURL) {
        [self.webView loadRequest:[NSURLRequest requestWithURL:targetURL]];
    }
}

#pragma mark - Toolbar Buton Aksiyonları

- (void)goBackTapped {
    if (self.webView.canGoBack) {
        [self.webView goBack];
    }
}

- (void)goForwardTapped {
    if (self.webView.canGoForward) {
        [self.webView goForward];
    }
}

- (void)reloadTapped {
    [self.webView reload];
}

- (void)openConsoleTapped {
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

#pragma mark - KVO ve Navigation Delegate

- (void)observeValueForKeyPath:(NSString *)keyPath
                      ofObject:(id)object
                        change:(NSDictionary<NSKeyValueChangeKey,id> *)change
                       context:(void *)context {
    if (object == self.webView) {
        if ([keyPath isEqualToString:@"URL"]) {
            if (!self.urlTextField.isFirstResponder && self.webView.URL) {
                self.urlTextField.text = self.webView.URL.absoluteString;
            }
        } else if ([keyPath isEqualToString:@"canGoBack"]) {
            self.backButton.enabled = self.webView.canGoBack;
        } else if ([keyPath isEqualToString:@"canGoForward"]) {
            self.forwardButton.enabled = self.webView.canGoForward;
        }
    } else {
        [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
    }
}

- (void)webView:(WKWebView *)webView didCommitNavigation:(WKNavigation *)navigation {
    if (webView.URL && !self.urlTextField.isFirstResponder) {
        self.urlTextField.text = webView.URL.absoluteString;
    }
    self.backButton.enabled = webView.canGoBack;
    self.forwardButton.enabled = webView.canGoForward;
}

- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation {
    if (webView.URL && !self.urlTextField.isFirstResponder) {
        self.urlTextField.text = webView.URL.absoluteString;
    }
    self.backButton.enabled = webView.canGoBack;
    self.forwardButton.enabled = webView.canGoForward;
}

- (void)webView:(WKWebView *)webView didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    if (error.code == NSURLErrorCancelled) return;
    NSString *ts = [self currentTimestamp];
    [self.consoleVC appendLogWithType:@"error"
                              message:[NSString stringWithFormat:@"Sayfa yükleme hatası: %@", error.localizedDescription]
                            timestamp:ts];
}

// target="_blank" linklerini aynı pencerede aç
- (WKWebView *)webView:(WKWebView *)webView createWebViewWithConfiguration:(WKWebViewConfiguration *)configuration forNavigationAction:(WKNavigationAction *)navigationAction windowFeatures:(WKWindowFeatures *)windowFeatures {
    if (!navigationAction.targetFrame.isMainFrame) {
        [webView loadRequest:navigationAction.request];
    }
    return nil;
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

#pragma mark - WKScriptMessageHandler

- (void)userContentController:(WKUserContentController *)userContentController
      didReceiveScriptMessage:(WKScriptMessage *)message {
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
    [self.webView evaluateJavaScript:script completionHandler:^(id result, NSError *error) {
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
    [self.webView removeObserver:self forKeyPath:@"URL"];
    [self.webView removeObserver:self forKeyPath:@"canGoBack"];
    [self.webView removeObserver:self forKeyPath:@"canGoForward"];
    [self.webView.configuration.userContentController removeScriptMessageHandlerForName:@"consoleLog"];
}

@end
