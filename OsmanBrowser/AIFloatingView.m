#import "AIFloatingView.h"
#import "AILogoView.h"

static const CGFloat kFloatSize = 54.0;
static const CGFloat kFloatMargin = 8.0;

@interface AIFloatingView ()
@property (nonatomic, strong) AILogoView *logoView;
@property (nonatomic, strong) UILabel *sleepBadge;
@end

@implementation AIFloatingView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:CGRectMake(0, 0, kFloatSize, kFloatSize)];
    if (self) {
        self.accessibilityLabel = @"OsHere Ai";

        _logoView = [[AILogoView alloc] initWithFrame:self.bounds];
        _logoView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _logoView.layer.shadowColor = [UIColor blackColor].CGColor;
        _logoView.layer.shadowOpacity = 0.35;
        _logoView.layer.shadowRadius = 8.0;
        _logoView.layer.shadowOffset = CGSizeMake(0, 3);
        [self addSubview:_logoView];

        _sleepBadge = [[UILabel alloc] initWithFrame:CGRectMake(kFloatSize - 22, -4, 24, 18)];
        _sleepBadge.text = @"zZ";
        _sleepBadge.font = [UIFont systemFontOfSize:11 weight:UIFontWeightHeavy];
        _sleepBadge.textColor = [UIColor whiteColor];
        _sleepBadge.textAlignment = NSTextAlignmentCenter;
        _sleepBadge.backgroundColor = [UIColor colorWithWhite:0.15 alpha:0.9];
        _sleepBadge.layer.cornerRadius = 9.0;
        _sleepBadge.clipsToBounds = YES;
        _sleepBadge.hidden = YES;
        [self addSubview:_sleepBadge];

        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped)];
        [self addGestureRecognizer:tap];

        UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(panned:)];
        [self addGestureRecognizer:pan];
    }
    return self;
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self updateAnimation];
}

#pragma mark - Uyku durumu ve animasyon

- (void)setSleeping:(BOOL)sleeping {
    _sleeping = sleeping;
    self.sleepBadge.hidden = !sleeping;
    [UIView animateWithDuration:0.25 animations:^{
        self.logoView.alpha = sleeping ? 0.55 : 1.0;
    }];
    [self updateAnimation];
}

// Uyanıkken yavaşça süzülür ("gezen" AI), uyurken durur
- (void)updateAnimation {
    [self.logoView.layer removeAnimationForKey:@"float"];
    if (self.sleeping || !self.window) return;

    CABasicAnimation *bob = [CABasicAnimation animationWithKeyPath:@"transform.translation.y"];
    bob.fromValue = @(-3.0);
    bob.toValue = @(3.0);
    bob.duration = 1.8;
    bob.autoreverses = YES;
    bob.repeatCount = HUGE_VALF;
    bob.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    [self.logoView.layer addAnimation:bob forKey:@"float"];
}

#pragma mark - Dokunma ve sürükleme

- (void)tapped {
    if (self.onTap) self.onTap();
}

- (CGRect)centerBounds {
    CGRect rect = self.movableRect;
    CGFloat half = kFloatSize / 2.0;
    return CGRectInset(rect, kFloatMargin + half, kFloatMargin + half);
}

- (void)panned:(UIPanGestureRecognizer *)gesture {
    UIView *parent = self.superview;
    if (!parent) return;

    if (gesture.state == UIGestureRecognizerStateChanged) {
        CGPoint translation = [gesture translationInView:parent];
        CGRect limit = [self centerBounds];
        CGPoint center = CGPointMake(self.center.x + translation.x, self.center.y + translation.y);
        center.x = MAX(CGRectGetMinX(limit), MIN(CGRectGetMaxX(limit), center.x));
        center.y = MAX(CGRectGetMinY(limit), MIN(CGRectGetMaxY(limit), center.y));
        self.center = center;
        [gesture setTranslation:CGPointZero inView:parent];
    } else if (gesture.state == UIGestureRecognizerStateEnded || gesture.state == UIGestureRecognizerStateCancelled) {
        CGRect limit = [self centerBounds];
        BOOL right = self.center.x > CGRectGetMidX(self.movableRect);
        CGFloat targetX = right ? CGRectGetMaxX(limit) : CGRectGetMinX(limit);

        [UIView animateWithDuration:0.35
                              delay:0
             usingSpringWithDamping:0.75
              initialSpringVelocity:0.5
                            options:0
                         animations:^{
            self.center = CGPointMake(targetX, self.center.y);
        } completion:nil];

        CGFloat height = MAX(limit.size.height, 1.0);
        CGFloat y = (self.center.y - CGRectGetMinY(limit)) / height;
        if (self.onMoved) {
            self.onMoved(CGPointMake(right ? 1.0 : 0.0, MAX(0.0, MIN(1.0, y))));
        }
    }
}

- (void)placeAtNormalizedPosition:(CGPoint)position {
    CGRect limit = [self centerBounds];
    if (CGRectIsEmpty(limit) && limit.size.width <= 0) return;
    CGFloat x = position.x >= 0.5 ? CGRectGetMaxX(limit) : CGRectGetMinX(limit);
    CGFloat y = CGRectGetMinY(limit) + MAX(0.0, MIN(1.0, position.y)) * limit.size.height;
    self.center = CGPointMake(x, y);
}

@end
