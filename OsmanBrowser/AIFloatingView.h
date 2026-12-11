#import <UIKit/UIKit.h>

// Sayfaların üstünde gezen, sürüklenebilir OsHere Ai butonu
@interface AIFloatingView : UIView

@property (nonatomic, copy) void (^onTap)(void);
// Bırakılınca konum (x: 0 sol / 1 sağ, y: 0...1 oran) bildirilir
@property (nonatomic, copy) void (^onMoved)(CGPoint normalizedPosition);
// Hareket edebileceği alan (üst görünüm koordinatlarında)
@property (nonatomic, assign) CGRect movableRect;
// Sunucu uyurken AI da uyur: soluk görünür ve "z" rozeti çıkar
@property (nonatomic, assign) BOOL sleeping;

- (void)placeAtNormalizedPosition:(CGPoint)position;

@end
