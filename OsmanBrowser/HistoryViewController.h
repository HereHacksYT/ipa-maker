#import <UIKit/UIKit.h>

@interface HistoryViewController : UITableViewController

// Bir geçmiş kaydına dokunulduğunda çağrılır
@property (nonatomic, copy) void (^onSelectURL)(NSURL *url);

@end
