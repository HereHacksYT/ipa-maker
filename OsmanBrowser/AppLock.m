#import "AppLock.h"
#import <LocalAuthentication/LocalAuthentication.h>

NSString * const OsmanAppUnlockedNotification = @"OsmanBrowserAppUnlocked";
NSString * const OsmanAppActiveNotification = @"OsmanBrowserAppActive";

@interface AppLock ()
@property (nonatomic, assign) BOOL locked;
@property (nonatomic, assign) BOOL authenticating;
@property (nonatomic, assign) BOOL authInFlight;
@property (nonatomic, strong) UIView *overlay;
@property (nonatomic, strong) UIButton *unlockButton;
@end

@implementation AppLock

+ (instancetype)shared {
    static AppLock *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[AppLock alloc] init];
    });
    return instance;
}

+ (BOOL)canAuthenticate {
    LAContext *context = [[LAContext alloc] init];
    NSError *error = nil;
    return [context canEvaluatePolicy:LAPolicyDeviceOwnerAuthentication error:&error];
}

+ (BOOL)anyLockEnabled {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    return [defaults boolForKey:@"appLockEnabled"] || [defaults boolForKey:@"privateLockEnabled"];
}

#pragma mark - Doğrulama

- (void)authenticateWithReason:(NSString *)reason completion:(void (^)(BOOL))completion {
    if (self.authInFlight) {
        if (completion) completion(NO);
        return;
    }

    LAContext *context = [[LAContext alloc] init];
    NSError *error = nil;
    if (![context canEvaluatePolicy:LAPolicyDeviceOwnerAuthentication error:&error]) {
        if (completion) completion(NO);
        return;
    }

    self.authInFlight = YES;
    self.authenticating = YES;
    [context evaluatePolicy:LAPolicyDeviceOwnerAuthentication
            localizedReason:reason
                      reply:^(BOOL success, NSError *evalError) {
        dispatch_async(dispatch_get_main_queue(), ^{
            self.authInFlight = NO;
            if (completion) completion(success);
            // Doğrulama penceresi kapanırken gelen yaşam döngüsü olaylarını kısa süre yok say
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                self.authenticating = NO;
            });
        });
    }];
}

#pragma mark - Kilit ekranı

- (UIView *)makeOverlay {
    UIView *view = [[UIView alloc] init];
    view.backgroundColor = [UIColor colorWithWhite:0.04 alpha:1.0];
    view.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;

    UIImageView *logo = [[UIImageView alloc] init];
    NSString *path = [[NSBundle mainBundle] pathForResource:@"logo" ofType:@"png"];
    logo.image = path ? [UIImage imageWithContentsOfFile:path] : nil;
    logo.contentMode = UIViewContentModeScaleAspectFit;
    logo.layer.cornerRadius = 24.0;
    logo.clipsToBounds = YES;
    [logo.widthAnchor constraintEqualToConstant:110].active = YES;
    [logo.heightAnchor constraintEqualToConstant:110].active = YES;

    UILabel *label = [[UILabel alloc] init];
    label.text = @"OsmanBrowser kilitli";
    label.textColor = [UIColor whiteColor];
    label.font = [UIFont systemFontOfSize:20 weight:UIFontWeightSemibold];

    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:@"Kilidi Aç" forState:UIControlStateNormal];
    [button setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    button.titleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    button.backgroundColor = [UIColor colorWithWhite:0.22 alpha:1.0];
    button.layer.cornerRadius = 12.0;
    [button.widthAnchor constraintEqualToConstant:170].active = YES;
    [button.heightAnchor constraintEqualToConstant:48].active = YES;
    [button addTarget:self action:@selector(promptUnlock) forControlEvents:UIControlEventTouchUpInside];
    self.unlockButton = button;

    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[logo, label, button]];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentCenter;
    stack.spacing = 18;
    [view addSubview:stack];

    [NSLayoutConstraint activateConstraints:@[
        [stack.centerXAnchor constraintEqualToAnchor:view.centerXAnchor],
        [stack.centerYAnchor constraintEqualToAnchor:view.centerYAnchor]
    ]];
    return view;
}

- (void)attachOverlayToWindow:(UIWindow *)window {
    if (!self.overlay) {
        self.overlay = [self makeOverlay];
    }
    self.overlay.frame = window.bounds;
    self.overlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    if (self.overlay.superview != window) {
        [window addSubview:self.overlay];
    } else {
        [window bringSubviewToFront:self.overlay];
    }
}

- (void)removeOverlay {
    [self.overlay removeFromSuperview];
}

- (void)lockWindow:(UIWindow *)window {
    if (!window) return;
    self.locked = YES;
    [self attachOverlayToWindow:window];
    self.unlockButton.hidden = NO;
    [self promptUnlock];
}

- (void)promptUnlock {
    if (!self.locked || self.authInFlight) return;

    // Cihazda şifre/biyometri kalmadıysa kilidi açık bırak (kullanıcı dışarıda kalmasın)
    if (![AppLock canAuthenticate]) {
        [self finishUnlock];
        return;
    }
    [self authenticateWithReason:@"OsmanBrowser'ı açmak için kimliğini doğrula" completion:^(BOOL success) {
        if (success) [self finishUnlock];
    }];
}

- (void)finishUnlock {
    self.locked = NO;
    [self removeOverlay];
    [[NSNotificationCenter defaultCenter] postNotificationName:OsmanAppUnlockedNotification object:nil];
}

- (void)showCoverInWindow:(UIWindow *)window {
    if (!window || self.locked) return;
    [self attachOverlayToWindow:window];
    self.unlockButton.hidden = YES;
}

- (void)hideCover {
    if (!self.locked) {
        [self removeOverlay];
    }
}

@end
