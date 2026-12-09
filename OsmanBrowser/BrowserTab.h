#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>

// Tek bir tarayıcı sekmesi
@interface BrowserTab : NSObject

@property (nonatomic, strong) WKWebView *webView;
@property (nonatomic, strong) WKUserContentController *contentController;
@property (nonatomic, assign) BOOL isPrivate;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, strong) UIImage *thumbnail;

// Sekme kartında gösterilecek başlık
- (NSString *)displayTitle;

@end
