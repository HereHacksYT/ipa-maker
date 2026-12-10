#import "SearchEngine.h"

static NSArray<NSDictionary *> *EngineList(void) {
    static NSArray<NSDictionary *> *list = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        list = @[
            @{@"name": @"Google",     @"home": @"https://www.google.com",
              @"query": @"https://www.google.com/search?q=%@",
              @"action": @"https://www.google.com/search", @"param": @"q"},
            @{@"name": @"DuckDuckGo", @"home": @"https://duckduckgo.com",
              @"query": @"https://duckduckgo.com/?q=%@",
              @"action": @"https://duckduckgo.com/", @"param": @"q"},
            @{@"name": @"Bing",       @"home": @"https://www.bing.com",
              @"query": @"https://www.bing.com/search?q=%@",
              @"action": @"https://www.bing.com/search", @"param": @"q"},
            @{@"name": @"Yandex",     @"home": @"https://yandex.com.tr",
              @"query": @"https://yandex.com.tr/search/?text=%@",
              @"action": @"https://yandex.com.tr/search/", @"param": @"text"},
            @{@"name": @"Brave",      @"home": @"https://search.brave.com",
              @"query": @"https://search.brave.com/search?q=%@",
              @"action": @"https://search.brave.com/search", @"param": @"q"},
            @{@"name": @"Yahoo",      @"home": @"https://search.yahoo.com",
              @"query": @"https://search.yahoo.com/search?p=%@",
              @"action": @"https://search.yahoo.com/search", @"param": @"p"},
            @{@"name": @"Ecosia",     @"home": @"https://www.ecosia.org",
              @"query": @"https://www.ecosia.org/search?q=%@",
              @"action": @"https://www.ecosia.org/search", @"param": @"q"},
            @{@"name": @"Startpage",  @"home": @"https://www.startpage.com",
              @"query": @"https://www.startpage.com/sp/search?query=%@",
              @"action": @"https://www.startpage.com/sp/search", @"param": @"query"}
        ];
    });
    return list;
}

@implementation SearchEngine

+ (NSArray<NSString *> *)allNames {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (NSDictionary *engine in EngineList()) {
        [names addObject:engine[@"name"]];
    }
    return names;
}

+ (NSString *)currentName {
    NSString *name = [[NSUserDefaults standardUserDefaults] stringForKey:@"searchEngine"];
    return [[self allNames] containsObject:name] ? name : @"Google";
}

+ (NSDictionary *)engineNamed:(NSString *)name {
    for (NSDictionary *engine in EngineList()) {
        if ([engine[@"name"] isEqualToString:name]) return engine;
    }
    return EngineList().firstObject;
}

+ (NSURL *)homeURLForName:(NSString *)name {
    return [NSURL URLWithString:[self engineNamed:name][@"home"]];
}

+ (NSString *)queryTemplateForName:(NSString *)name {
    return [self engineNamed:name][@"query"];
}

+ (NSString *)formActionForName:(NSString *)name {
    return [self engineNamed:name][@"action"];
}

+ (NSString *)formParamForName:(NSString *)name {
    return [self engineNamed:name][@"param"];
}

@end
