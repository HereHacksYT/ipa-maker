#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>

// Tek bir tarayıcı sekmesi
@interface BrowserTab : NSObject

@property (nonatomic, strong) WKWebView *webView;
@property (nonatomic, strong) WKUserContentController *contentController;
@property (nonatomic, assign) BOOL isPrivate;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, strong) UIImage *thumbnail;

// Video Picture-in-Picture'da mı? (bu sekmenin görünümü gizli de olsa canlı tutulur)
@property (nonatomic, assign) BOOL pipActive;

// Bellek tasarrufu için askıya alınan sekmenin durumu (webView == nil iken geçerli)
@property (nonatomic, strong) id savedInteractionState;
@property (nonatomic, copy) NSString *savedURLString;

@property (nonatomic, strong) NSDate *lastActive;

// Sekme kartında gösterilecek başlık
- (NSString *)displayTitle;

@end
