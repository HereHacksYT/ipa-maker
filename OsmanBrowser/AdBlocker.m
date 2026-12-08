#import "AdBlocker.h"

static WKContentRuleList *sCompiledRuleList = nil;

@implementation AdBlocker

+ (NSString *)rulesJSON {
    // Bilinen reklam / izleyici alan adları
    NSArray<NSString *> *domains = @[
        @"doubleclick.net", @"googlesyndication.com", @"googleadservices.com",
        @"adservice.google.com", @"google-analytics.com", @"2mdn.net",
        @"adnxs.com", @"taboola.com", @"outbrain.com", @"criteo.com", @"criteo.net",
        @"adsrvr.org", @"pubmatic.com", @"rubiconproject.com", @"openx.net",
        @"amazon-adsystem.com", @"moatads.com", @"scorecardresearch.com",
        @"casalemedia.com", @"smartadserver.com", @"adform.net", @"yieldmo.com",
        @"popads.net", @"propellerads.com", @"exoclick.com", @"adsterra.com",
        @"mgid.com", @"revcontent.com", @"advertising.com", @"teads.tv",
        @"inmobi.com", @"applovin.com", @"adcolony.com", @"ads.yahoo.com",
        @"ads.twitter.com", @"analytics.twitter.com"
    ];

    NSMutableArray *rules = [NSMutableArray array];

    for (NSString *domain in domains) {
        NSString *escaped = [domain stringByReplacingOccurrencesOfString:@"." withString:@"\\."];
        NSString *filter = [NSString stringWithFormat:@"^https?://.*%@/", escaped];
        [rules addObject:@{
            @"trigger": @{ @"url-filter": filter },
            @"action": @{ @"type": @"block" }
        }];
    }

    // Sayfadaki boş kalan reklam alanlarını gizle
    NSString *selectors = @".adsbygoogle, ins.adsbygoogle, [id^='google_ads_iframe'], "
                          @".ad-banner, .ad-container, .ad-slot, .advert, .advertisement, "
                          @"[data-ad-slot], [data-ad-unit], iframe[src*='doubleclick'], "
                          @"iframe[src*='googlesyndication']";
    [rules addObject:@{
        @"trigger": @{ @"url-filter": @".*" },
        @"action": @{ @"type": @"css-display-none", @"selector": selectors }
    }];

    NSData *data = [NSJSONSerialization dataWithJSONObject:rules options:0 error:nil];
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
}

+ (void)setEnabled:(BOOL)enabled
     forController:(WKUserContentController *)controller
        completion:(void (^)(void))completion {
    if (!controller) {
        if (completion) completion();
        return;
    }

    [controller removeAllContentRuleLists];

    if (!enabled) {
        if (completion) completion();
        return;
    }

    // Daha önce derlenmişse tekrar derleme
    if (sCompiledRuleList) {
        [controller addContentRuleList:sCompiledRuleList];
        if (completion) completion();
        return;
    }

    NSString *json = [self rulesJSON];
    [[WKContentRuleListStore defaultStore] compileContentRuleListForIdentifier:@"OsmanBrowserAdBlock"
                                                          encodedContentRuleList:json
                                                               completionHandler:^(WKContentRuleList *list, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (list) {
                sCompiledRuleList = list;
                [controller addContentRuleList:list];
            } else {
                NSLog(@"[OsmanBrowser] Reklam engelleyici kuralları derlenemedi: %@", error);
            }
            if (completion) completion();
        });
    }];
}

@end
