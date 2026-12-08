#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>
#import "ConsoleViewController.h"

@interface BrowserViewController : UIViewController <WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler, UITextFieldDelegate, ConsoleScriptExecutionDelegate>

// Verilen adresi tarayıcıda açar (örn. Geçmiş sekmesinden)
- (void)loadURL:(NSURL *)url;

@end
