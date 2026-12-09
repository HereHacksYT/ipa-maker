#import <UIKit/UIKit.h>
#import "BrowserTab.h"

@protocol TabSwitcherDelegate <NSObject>
- (NSArray<BrowserTab *> *)tabsForSwitcher;
- (NSInteger)selectedTabIndexForSwitcher;
- (void)tabSwitcherDidSelectTabAtIndex:(NSInteger)index;
- (void)tabSwitcherDidCloseTabAtIndex:(NSInteger)index;
- (void)tabSwitcherDidRequestNewTabPrivate:(BOOL)isPrivate;
@end

// Sekmeleri kart ızgarası olarak gösteren ekran
@interface TabSwitcherViewController : UIViewController

@property (nonatomic, weak) id<TabSwitcherDelegate> delegate;

@end
