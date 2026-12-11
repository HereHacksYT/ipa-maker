#import "StartPage.h"
#import "UIStyle.h"
#import "SearchEngine.h"
#import "SpeedDialManager.h"
#import "OsHereAI.h"

static NSString *HTMLEscape(NSString *input) {
    NSString *r = [input stringByReplacingOccurrencesOfString:@"&" withString:@"&amp;"];
    r = [r stringByReplacingOccurrencesOfString:@"<" withString:@"&lt;"];
    r = [r stringByReplacingOccurrencesOfString:@">" withString:@"&gt;"];
    r = [r stringByReplacingOccurrencesOfString:@"\"" withString:@"&quot;"];
    r = [r stringByReplacingOccurrencesOfString:@"'" withString:@"&#39;"];
    return r;
}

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

// OsHere Ai logosu (SVG, emoji değil)
+ (NSString *)aiLogoSVG {
    return @"<svg viewBox='0 0 48 48' xmlns='http://www.w3.org/2000/svg'>"
           @"<defs><linearGradient id='aig' x1='0' y1='0' x2='1' y2='1'>"
           @"<stop offset='0' stop-color='#7d5cff'/><stop offset='1' stop-color='#19c7ff'/></linearGradient></defs>"
           @"<circle cx='24' cy='24' r='23.5' fill='url(#aig)'/>"
           @"<path d='M24 9C25.5 18 30 22.5 39 24C30 25.5 25.5 30 24 39C22.5 30 18 25.5 9 24C18 22.5 22.5 18 24 9Z' fill='#fff'/>"
           @"<circle cx='36' cy='12' r='2.2' fill='#fff' fill-opacity='.85'/></svg>";
}

// Hızlı erişim kutuları
+ (NSString *)speedDialHTML {
    NSArray<NSDictionary *> *items = [SpeedDialManager items];
    BOOL canAdd = items.count < [SpeedDialManager maxCount];
    if (items.count == 0 && !canAdd) return @"";

    NSMutableString *tiles = [NSMutableString string];
    for (NSUInteger i = 0; i < items.count; i++) {
        NSString *title = items[i][@"title"];
        NSString *urlString = items[i][@"url"];
        NSURL *url = [NSURL URLWithString:urlString];
        NSString *host = url.host ?: @"";

        NSString *letter = @"?";
        if (title.length > 0) {
            NSRange range = [title rangeOfComposedCharacterSequenceAtIndex:0];
            letter = [[title substringWithRange:range] uppercaseString];
        }

        [tiles appendFormat:
            @"<a class=\"tile\" href=\"%@\">"
            @"<div class=\"icon\"><span>%@</span>"
            @"<img src=\"https://www.google.com/s2/favicons?domain=%@&amp;sz=128\" alt=\"\" onerror=\"this.style.display='none'\"></div>"
            @"<div class=\"name\">%@</div>"
            @"<button type=\"button\" class=\"del\" data-i=\"%lu\" aria-label=\"Sil\">&times;</button></a>",
            HTMLEscape(urlString), HTMLEscape(letter), HTMLEscape(host), HTMLEscape(title), (unsigned long)i];
    }
    if (canAdd) {
        [tiles appendString:
            @"<a class=\"tile add\" href=\"#\" id=\"addTile\">"
            @"<div class=\"icon\"><span class=\"plus\">+</span></div><div class=\"name\">Ekle</div></a>"];
    }

    NSMutableString *html = [NSMutableString stringWithFormat:@"<div class=\"dial\" id=\"dial\">%@</div>", tiles];
    if (items.count > 0) {
        [html appendString:@"<div class=\"edit\"><button type=\"button\" id=\"editBtn\">Düzenle</button></div>"];
    }
    return html;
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

    // OsHere Ai butonu (gizli sekmede yok)
    NSString *aiButton = @"";
    if (!isPrivate && [OsHereAI isEnabled]) {
        BOOL asleep = ([OsHereAI shared].state != OsHereAIStateOnline);
        aiButton = [NSString stringWithFormat:@"<button type=\"button\" id=\"aiBtn\" class=\"ai%@\" aria-label=\"OsHere Ai\">%@</button>",
                    asleep ? @" sleep" : @"", [self aiLogoSVG]];
    }

    // Hızlı erişim (gizli sekmede yok)
    NSString *dial = isPrivate ? @"" : [self speedDialHTML];

    NSString *html =
        @"<!DOCTYPE html><html><head><meta charset=\"utf-8\">"
        @"<meta name=\"viewport\" content=\"width=device-width, initial-scale=1, viewport-fit=cover\">"
        @"<title>{{TITLE}}</title><style>"
        @"{{VARS}}"
        @"*{box-sizing:border-box;-webkit-tap-highlight-color:transparent}"
        @"html,body{margin:0;min-height:100%;background:var(--bg);color:var(--fg);"
        @"font-family:-apple-system,BlinkMacSystemFont,'Helvetica Neue',sans-serif}"
        @"body{display:flex;flex-direction:column;align-items:center;justify-content:center;padding:28px 22px;min-height:100vh}"
        @".logo{width:104px;height:104px;border-radius:24px;margin-bottom:16px}"
        @".mask{font-size:72px;margin-bottom:12px}"
        @"h1{font-size:28px;margin:0 0 8px;font-weight:700;letter-spacing:.3px}"
        @"p{margin:0 0 24px;color:var(--sub);font-size:15px;line-height:1.45;text-align:center;max-width:420px}"
        @"form{width:100%;max-width:520px}"
        @".row{display:flex;gap:10px;align-items:center;width:100%}"
        @".row input{flex:1;min-width:0}"
        @"input{width:100%;padding:14px 16px;font-size:17px;border-radius:14px;"
        @"border:1px solid var(--border);background:var(--field);color:var(--fg);outline:none;-webkit-appearance:none}"
        @"input::placeholder{color:var(--sub)}"
        @".ai{flex:0 0 48px;width:48px;height:48px;border:0;padding:0;background:none;border-radius:50%;position:relative}"
        @".ai svg{width:48px;height:48px;display:block}"
        @".ai.sleep{opacity:.55}"
        @".ai.sleep::after{content:'zZ';position:absolute;right:-6px;top:-6px;font-size:10px;font-weight:800;"
        @"color:#fff;background:#222;border-radius:9px;padding:1px 4px}"
        @".dial{display:flex;flex-wrap:wrap;gap:18px;justify-content:center;margin-top:32px;max-width:420px}"
        @".tile{position:relative;display:flex;flex-direction:column;align-items:center;width:74px;"
        @"text-decoration:none;color:var(--fg)}"
        @".icon{position:relative;width:64px;height:64px;border-radius:16px;background:var(--field);"
        @"border:1px solid var(--border);display:flex;align-items:center;justify-content:center;overflow:hidden}"
        @".icon span{font-size:26px;font-weight:700;color:var(--sub)}"
        @".icon img{position:absolute;left:0;top:0;width:100%;height:100%;object-fit:contain;padding:14px;"
        @"background:var(--field)}"
        @".name{margin-top:7px;font-size:12px;color:var(--sub);max-width:74px;overflow:hidden;"
        @"text-overflow:ellipsis;white-space:nowrap}"
        @".add .icon{border-style:dashed}.plus{font-size:32px!important;font-weight:300!important}"
        @".del{display:none;position:absolute;top:-6px;right:0;width:22px;height:22px;border-radius:50%;"
        @"border:0;background:#ff3b30;color:#fff;font-size:15px;line-height:22px;padding:0}"
        @".editing .del{display:block}"
        @".edit{margin-top:18px}.edit button{background:none;border:0;color:var(--sub);font-size:14px;padding:6px 12px}"
        @"</style></head><body>"
        @"{{LOGO}}<h1>{{TITLE}}</h1><p>{{SUB}}</p>"
        @"<form id=\"f\" action=\"{{ACTION}}\" method=\"get\"><div class=\"row\">"
        @"<input id=\"q\" name=\"{{PARAM}}\" type=\"search\" placeholder=\"Arama yap veya URL gir\" "
        @"autocapitalize=\"none\" autocorrect=\"off\">{{AIBTN}}</div></form>"
        @"{{DIAL}}"
        @"<script>"
        @"function post(o){try{window.webkit.messageHandlers.startPage.postMessage(o);}catch(e){}}"
        @"document.getElementById('f').addEventListener('submit',function(e){"
        @"var v=document.getElementById('q').value.trim();var l=v.toLowerCase();"
        @"if(l.indexOf('http://')===0||l.indexOf('https://')===0){e.preventDefault();location.href=v;}"
        @"else if(v.indexOf(' ')<0&&v.indexOf('.')>0){e.preventDefault();location.href='https://'+v;}"
        @"else if(v.length>0){post({action:'search',q:v});}"
        @"});"
        @"var ai=document.getElementById('aiBtn');"
        @"if(ai){ai.addEventListener('click',function(){post({action:'ai'});});}"
        @"var dial=document.getElementById('dial');"
        @"var editBtn=document.getElementById('editBtn');"
        @"if(editBtn&&dial){editBtn.addEventListener('click',function(){"
        @"dial.classList.toggle('editing');"
        @"editBtn.textContent=dial.classList.contains('editing')?'Bitti':'Düzenle';});}"
        @"var add=document.getElementById('addTile');"
        @"if(add){add.addEventListener('click',function(e){e.preventDefault();post({action:'add'});});}"
        @"var tiles=document.querySelectorAll('.tile');"
        @"for(var i=0;i<tiles.length;i++){tiles[i].addEventListener('click',function(e){"
        @"if(dial&&dial.classList.contains('editing')){e.preventDefault();}});}"
        @"var dels=document.querySelectorAll('.del');"
        @"for(var j=0;j<dels.length;j++){dels[j].addEventListener('click',function(e){"
        @"e.preventDefault();e.stopPropagation();"
        @"post({action:'remove',index:parseInt(this.getAttribute('data-i'),10)});});}"
        @"</script></body></html>";

    html = [html stringByReplacingOccurrencesOfString:@"{{VARS}}" withString:vars];
    html = [html stringByReplacingOccurrencesOfString:@"{{LOGO}}" withString:logo];
    html = [html stringByReplacingOccurrencesOfString:@"{{TITLE}}" withString:title];
    html = [html stringByReplacingOccurrencesOfString:@"{{SUB}}" withString:sub];
    html = [html stringByReplacingOccurrencesOfString:@"{{ACTION}}" withString:[self searchAction]];
    html = [html stringByReplacingOccurrencesOfString:@"{{PARAM}}" withString:[self searchParam]];
    html = [html stringByReplacingOccurrencesOfString:@"{{AIBTN}}" withString:aiButton];
    html = [html stringByReplacingOccurrencesOfString:@"{{DIAL}}" withString:dial];
    return html;
}

@end
