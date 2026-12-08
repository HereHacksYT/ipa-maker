#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>

// Konsol log kaydı modeli
@interface ConsoleLogEntry : NSObject
@property (nonatomic, copy) NSString *type;      // @"log", @"warn", @"error", @"info"
@property (nonatomic, copy) NSString *message;
@property (nonatomic, copy) NSString *timestamp;
@end

// Betik çalıştırma delegesi
@protocol ConsoleScriptExecutionDelegate <NSObject>
- (void)consoleViewControllerDidRequestExecuteScript:(NSString *)script;
@end

@interface ConsoleViewController : UIViewController <UITableViewDataSource, UITableViewDelegate>

@property (nonatomic, weak) id<ConsoleScriptExecutionDelegate> delegate;

// Dışarıdan yeni log eklemek için kullanılır
- (void)appendLogWithType:(NSString *)type message:(NSString *)message timestamp:(NSString *)timestamp;

@end
