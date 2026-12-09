#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>
#import "ConsoleViewController.h"
#import "TabSwitcherViewController.h"

@interface BrowserViewController : UIViewController <WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler, UITextFieldDelegate, ConsoleScriptExecutionDelegate, TabSwitcherDelegate>

// Adresi mevcut sekmede açar (örn. Geçmiş sekmesinden)
- (void)loadURL:(NSURL *)url;

// Dışarıdan gelen bağlantıyı yeni sekmede açar (varsayılan tarayıcı, osmanbrowser://, Dosyalar)
- (void)openURLInNewTab:(NSURL *)url;

@end
