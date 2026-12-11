#import "AILogoView.h"

@interface AILogoView ()
@property (nonatomic, strong) CAGradientLayer *gradientLayer;
@property (nonatomic, strong) CAShapeLayer *starLayer;
@property (nonatomic, strong) CAShapeLayer *dotLayer;
@end

@implementation AILogoView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.userInteractionEnabled = NO;
        self.clipsToBounds = NO;

        _gradientLayer = [CAGradientLayer layer];
        _gradientLayer.colors = @[
            (id)[UIColor colorWithRed:0.49 green:0.36 blue:1.0 alpha:1.0].CGColor,
            (id)[UIColor colorWithRed:0.10 green:0.78 blue:1.0 alpha:1.0].CGColor
        ];
        _gradientLayer.startPoint = CGPointMake(0.0, 0.0);
        _gradientLayer.endPoint = CGPointMake(1.0, 1.0);
        _gradientLayer.masksToBounds = YES;
        [self.layer addSublayer:_gradientLayer];

        _starLayer = [CAShapeLayer layer];
        _starLayer.fillColor = [UIColor whiteColor].CGColor;
        [self.layer addSublayer:_starLayer];

        _dotLayer = [CAShapeLayer layer];
        _dotLayer.fillColor = [UIColor colorWithWhite:1.0 alpha:0.85].CGColor;
        [self.layer addSublayer:_dotLayer];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];

    CGFloat size = MIN(self.bounds.size.width, self.bounds.size.height);
    CGRect square = CGRectMake((self.bounds.size.width - size) / 2.0,
                               (self.bounds.size.height - size) / 2.0,
                               size, size);
    self.gradientLayer.frame = square;
    self.gradientLayer.cornerRadius = size / 2.0;

    // 48x48'lik birim alanda tasarlanmış yıldız
    CGFloat s = size / 48.0;
    UIBezierPath *star = [UIBezierPath bezierPath];
    [star moveToPoint:CGPointMake(24, 9)];
    [star addCurveToPoint:CGPointMake(39, 24) controlPoint1:CGPointMake(25.5, 18) controlPoint2:CGPointMake(30, 22.5)];
    [star addCurveToPoint:CGPointMake(24, 39) controlPoint1:CGPointMake(30, 25.5) controlPoint2:CGPointMake(25.5, 30)];
    [star addCurveToPoint:CGPointMake(9, 24)  controlPoint1:CGPointMake(22.5, 30) controlPoint2:CGPointMake(18, 25.5)];
    [star addCurveToPoint:CGPointMake(24, 9)  controlPoint1:CGPointMake(18, 22.5) controlPoint2:CGPointMake(22.5, 18)];
    [star closePath];

    CGAffineTransform transform = CGAffineTransformConcat(CGAffineTransformMakeScale(s, s),
                                                          CGAffineTransformMakeTranslation(square.origin.x, square.origin.y));
    [star applyTransform:transform];
    self.starLayer.path = star.CGPath;

    UIBezierPath *dot = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(33.8, 9.8, 4.4, 4.4)];
    [dot applyTransform:transform];
    self.dotLayer.path = dot.CGPath;
}

@end
