#import <Foundation/Foundation.h>

// Desteklenen arama motorları (adres çubuğu, başlangıç sayfası ve ayarlar bunu kullanır)
@interface SearchEngine : NSObject

+ (NSArray<NSString *> *)allNames;
+ (NSString *)currentName;
+ (NSURL *)homeURLForName:(NSString *)name;
// "%@" yerine yüzde-kodlanmış sorgu konur
+ (NSString *)queryTemplateForName:(NSString *)name;
// Başlangıç sayfasındaki arama formu için
+ (NSString *)formActionForName:(NSString *)name;
+ (NSString *)formParamForName:(NSString *)name;

@end
