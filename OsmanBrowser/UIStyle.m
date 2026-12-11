#import "UIStyle.h"

@implementation OsmanStyle

+ (OsmanUIStyle)current {
    NSString *key = [[NSUserDefaults standardUserDefaults] stringForKey:@"uiStyle"];
    if ([key isEqualToString:@"classic"]) return OsmanUIStyleClassic;
    if ([key isEqualToString:@"safari"]) return OsmanUIStyleSafari;
    return OsmanUIStyleOsman;
}

+ (NSString *)keyForStyle:(OsmanUIStyle)style {
    switch (style) {
        case OsmanUIStyleClassic: return @"classic";
        case OsmanUIStyleSafari:  return @"safari";
        case OsmanUIStyleOsman:   return @"osman";
    }
    return @"osman";
}

+ (BOOL)usesDarkChrome {
    return [self current] == OsmanUIStyleOsman;
}

+ (BOOL)toolbarAtBottom {
    // Stilden bağımsız: menüden veya Ayarlar'dan değiştirilir
    return [[NSUserDefaults standardUserDefaults] boolForKey:@"addressBarBottom"];
}

+ (UIInterfaceOrientationMask)orientationMask {
    BOOL locked = [[NSUserDefaults standardUserDefaults] boolForKey:@"orientationLock"];
    return locked ? UIInterfaceOrientationMaskPortrait : UIInterfaceOrientationMaskAllButUpsideDown;
}

+ (UIColor *)chromeBackgroundColor {
    switch ([self current]) {
        case OsmanUIStyleOsman:   return [UIColor colorWithWhite:0.06 alpha:1.0];
        case OsmanUIStyleClassic: return [UIColor secondarySystemBackgroundColor];
        case OsmanUIStyleSafari:  return [UIColor systemGray6Color];
    }
    return [UIColor secondarySystemBackgroundColor];
}

+ (UIColor *)chromeFieldColor {
    switch ([self current]) {
        case OsmanUIStyleOsman:   return [UIColor colorWithWhite:0.14 alpha:1.0];
        case OsmanUIStyleClassic: return [UIColor tertiarySystemBackgroundColor];
        case OsmanUIStyleSafari:  return [UIColor tertiarySystemBackgroundColor];
    }
    return [UIColor tertiarySystemBackgroundColor];
}

+ (UIColor *)chromeFieldBorderColor {
    if ([self current] == OsmanUIStyleOsman) {
        return [UIColor colorWithWhite:0.32 alpha:1.0];
    }
    return [UIColor clearColor];
}

+ (UIColor *)chromeTextColor {
    if ([self current] == OsmanUIStyleOsman) {
        return [UIColor colorWithWhite:0.96 alpha:1.0];
    }
    return [UIColor labelColor];
}

+ (UIColor *)chromeButtonTint {
    if ([self current] == OsmanUIStyleOsman) {
        return [UIColor colorWithWhite:0.80 alpha:1.0]; // gümüş
    }
    return nil;
}

+ (UIColor *)privateBackgroundColor {
    return [UIColor colorWithRed:0.14 green:0.08 blue:0.22 alpha:1.0];
}

+ (UIColor *)privateFieldColor {
    return [UIColor colorWithRed:0.23 green:0.15 blue:0.33 alpha:1.0];
}

@end
