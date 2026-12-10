#import "StartPage.h"
#import "UIStyle.h"
#import "SearchEngine.h"

@implementation StartPage

+ (NSString *)logoBase64 {
    static NSString *cached = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSString *path = [[NSBundle mainBundle] pathForResource:@"logo" ofType:@"png"];
        NSData *data = path ? [NSData dataWithContentsOfFile:path] : nil;
        cached = data ? [data base64EncodedStringWithOptions:0] : @"";
    });
    return cached;
}

+ (NSString *)searchAction {
    return [SearchEngine formActionForName:[SearchEngine currentName]];
}

+ (NSString *)searchParam {
    return [SearchEngine formParamForName:[SearchEngine currentName]];
}

+ (NSString *)htmlForPrivate:(BOOL)isPrivate {
    BOOL forceDark = isPrivate || [OsmanStyle usesDarkChrome];

    NSString *light = @"--bg:#ffffff;--fg:#1c1c1e;--sub:#6e6e73;--field:#f2f2f7;--border:#d1d1d6;";
    NSString *dark = isPrivate
        ? @"--bg:#1a1026;--fg:#f2f2f7;--sub:#a99bc0;--field:#2a1b3d;--border:#4a3366;"
        : @"--bg:#0b0b0d;--fg:#f2f2f7;--sub:#98989f;--field:#1c1c20;--border:#3a3a40;";

    NSString *vars = forceDark
        ? [NSString stringWithFormat:@":root{%@}", dark]
        : [NSString stringWithFormat:@":root{%@}@media (prefers-color-scheme: dark){:root{%@}}", light, dark];

    NSString *logo = @"";
    NSString *b64 = [self logoBase64];
    if (!isPrivate && b64.length > 0) {
        logo = [NSString stringWithFormat:@"<img class=\"logo\" src=\"data:image/png;base64,%@\">", b64];
    } else if (isPrivate) {
        logo = @"<div class=\"mask\">&#128373;</div>";
    }

    NSString *title = isPrivate ? @"Gizli Sekme" : @"OsmanBrowser";
    NSString *sub = isPrivate
        ? @"Bu sekmede gezdiklerin geçmişe yazılmaz ve çerezler saklanmaz. Sekmeyi kapatınca her şey silinir."
        : @"Arama yap veya adres gir";

    NSString *html =
        @"<!DOCTYPE html><html><head><meta charset=\"utf-8\">"
        @"<meta name=\"viewport\" content=\"width=device-width, initial-scale=1, viewport-fit=cover\">"
        @"<title>{{TITLE}}</title><style>"
        @"{{VARS}}"
        @"*{box-sizing:border-box;-webkit-tap-highlight-color:transparent}"
        @"html,body{margin:0;height:100%;background:var(--bg);color:var(--fg);"
        @"font-family:-apple-system,BlinkMacSystemFont,'Helvetica Neue',sans-serif}"
        @"body{display:flex;flex-direction:column;align-items:center;justify-content:center;padding:24px}"
        @".logo{width:112px;height:112px;border-radius:26px;margin-bottom:18px}"
        @".mask{font-size:72px;margin-bottom:12px}"
        @"h1{font-size:28px;margin:0 0 8px;font-weight:700;letter-spacing:.3px}"
        @"p{margin:0 0 26px;color:var(--sub);font-size:15px;line-height:1.45;text-align:center;max-width:420px}"
        @"form{width:100%;max-width:520px}"
        @"input{width:100%;padding:14px 16px;font-size:17px;border-radius:14px;"
        @"border:1px solid var(--border);background:var(--field);color:var(--fg);outline:none;-webkit-appearance:none}"
        @"input::placeholder{color:var(--sub)}"
        @"</style></head><body>"
        @"{{LOGO}}<h1>{{TITLE}}</h1><p>{{SUB}}</p>"
        @"<form id=\"f\" action=\"{{ACTION}}\" method=\"get\">"
        @"<input id=\"q\" name=\"{{PARAM}}\" type=\"search\" placeholder=\"Arama yap veya URL gir\" "
        @"autocapitalize=\"none\" autocorrect=\"off\"></form>"
        @"<script>"
        @"document.getElementById('f').addEventListener('submit',function(e){"
        @"var v=document.getElementById('q').value.trim();var l=v.toLowerCase();"
        @"if(l.indexOf('http://')===0||l.indexOf('https://')===0){e.preventDefault();location.href=v;}"
        @"else if(v.indexOf(' ')<0&&v.indexOf('.')>0){e.preventDefault();location.href='https://'+v;}"
        @"});"
        @"</script></body></html>";

    html = [html stringByReplacingOccurrencesOfString:@"{{VARS}}" withString:vars];
    html = [html stringByReplacingOccurrencesOfString:@"{{LOGO}}" withString:logo];
    html = [html stringByReplacingOccurrencesOfString:@"{{TITLE}}" withString:title];
    html = [html stringByReplacingOccurrencesOfString:@"{{SUB}}" withString:sub];
    html = [html stringByReplacingOccurrencesOfString:@"{{ACTION}}" withString:[self searchAction]];
    html = [html stringByReplacingOccurrencesOfString:@"{{PARAM}}" withString:[self searchParam]];
    return html;
}

@end
