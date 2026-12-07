#import "AboutViewController.h"

@implementation AboutViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor systemBackgroundColor];
    [self buildUI];
}

#pragma mark - Yardımcı görünüm üreticiler

- (UILabel *)labelWithText:(NSString *)text font:(UIFont *)font color:(UIColor *)color {
    UILabel *label = [[UILabel alloc] init];
    label.text = text;
    label.font = font;
    label.textColor = color;
    label.numberOfLines = 0;
    return label;
}

- (UILabel *)sectionHeader:(NSString *)text {
    return [self labelWithText:text
                          font:[UIFont systemFontOfSize:22 weight:UIFontWeightBold]
                         color:[UIColor labelColor]];
}

// Numaralı adım satırı (numara simgesi tintColor'ı takip eder)
- (UIView *)stepRowWithNumber:(NSInteger)number text:(NSString *)text {
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:26 weight:UIImageSymbolWeightRegular];
    NSString *symbol = [NSString stringWithFormat:@"%ld.circle.fill", (long)number];
    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol withConfiguration:cfg]];
    icon.contentMode = UIViewContentModeScaleAspectFit;
    [icon.widthAnchor constraintEqualToConstant:30].active = YES;

    UILabel *label = [self labelWithText:text font:[UIFont systemFontOfSize:16] color:[UIColor labelColor]];

    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[icon, label]];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.alignment = UIStackViewAlignmentTop;
    row.spacing = 12;
    row.layoutMarginsRelativeArrangement = YES;
    row.layoutMargins = UIEdgeInsetsMake(14, 14, 14, 14);
    row.backgroundColor = [UIColor secondarySystemBackgroundColor];
    row.layer.cornerRadius = 12;
    row.layer.masksToBounds = YES;
    return row;
}

// Kısa not satırı
- (UIView *)noteRowWithText:(NSString *)text {
    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"info.circle"]];
    icon.contentMode = UIViewContentModeScaleAspectFit;
    [icon.widthAnchor constraintEqualToConstant:22].active = YES;
    [icon.heightAnchor constraintEqualToConstant:22].active = YES;

    UILabel *label = [self labelWithText:text font:[UIFont systemFontOfSize:15] color:[UIColor secondaryLabelColor]];

    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[icon, label]];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.alignment = UIStackViewAlignmentTop;
    row.spacing = 10;
    return row;
}

#pragma mark - Arayüz

- (void)buildUI {
    // Kaydırılabilir ekran
    UIScrollView *scrollView = [[UIScrollView alloc] init];
    scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    scrollView.alwaysBounceVertical = YES;
    [self.view addSubview:scrollView];

    UIStackView *stack = [[UIStackView alloc] init];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 12;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [scrollView addSubview:stack];

    // --- Üst kısım ---
    UIImageSymbolConfiguration *big = [UIImageSymbolConfiguration configurationWithPointSize:64 weight:UIImageSymbolWeightRegular];
    UIImageView *logo = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"waveform.circle.fill" withConfiguration:big]];
    logo.contentMode = UIViewContentModeScaleAspectFit;[logo setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *logoRow = [[UIStackView alloc] initWithArrangedSubviews:@[logo, [[UIView alloc] init]]];
    logoRow.axis = UILayoutConstraintAxisHorizontal;

    [stack addArrangedSubview:logoRow];
    [stack addArrangedSubview:[self labelWithText:@"OsmanAudio"
                                             font:[UIFont systemFontOfSize:40 weight:UIFontWeightHeavy]
                                            color:[UIColor labelColor]]];
    [stack addArrangedSubview:[self labelWithText:@"Yapan: OsmanBurda | Sürüm: 1.0.0"
                                             font:[UIFont systemFontOfSize:15 weight:UIFontWeightMedium]
                                            color:[UIColor secondaryLabelColor]]];
    [stack addArrangedSubview:[self labelWithText:@"Kendi seslerini yükle, kaydet ve dinle."
                                             font:[UIFont systemFontOfSize:18]
                                            color:[UIColor labelColor]]];

    // --- Orta kısım: Nasıl Kullanılır? ---
    UILabel *howTo = [self sectionHeader:@"Nasıl Kullanılır?"];
    [stack addArrangedSubview:howTo];
    [stack setCustomSpacing:28 afterView:stack.arrangedSubviews[3]];

    NSArray<NSString *> *steps = @[
        @"Kütüphane sekmesinden \"Ses Yükle\" ile cihazından mp3/mp4 seç veya \"Kayıt Başlat\" ile mikrofonu kullan.",
        @"Listeden bir sese tıklayıp sadece ilk 5 saniyesini önizleyebilirsin.",
        @"Çalar sekmesinden seçili sesin tamamını oynatabilir, ses seviyesini ayarlayabilirsin.",
        @"Ayarlar sekmesinden uygulama rengini değiştirebilir, arka planda çalmayı yönetebilirsin."
    ];
    for (NSUInteger i = 0; i < steps.count; i++) {
        [stack addArrangedSubview:[self stepRowWithNumber:(NSInteger)i + 1 text:steps[i]]];
    }

    // --- En alt: Kısa Notlar ---
    UILabel *notes = [self sectionHeader:@"Kısa Notlar"];
    [stack addArrangedSubview:notes];
    [stack setCustomSpacing:28 afterView:stack.arrangedSubviews.lastObject.superview ? stack.arrangedSubviews[stack.arrangedSubviews.count - 2] : notes];

    NSArray<NSString *> *noteTexts = @[
        @"Kütüphaneden çaldığınızda sadece ilk 5 saniye dinletilir.",
        @"Arka plan oynatma açıksa uygulamadan çıksanız bile ses devam eder.",
        @"Kaydedilen sesler uygulamanın kendi güvenli klasöründe saklanır."
    ];
    for (NSString *text in noteTexts) {
        [stack addArrangedSubview:[self noteRowWithText:text]];
    }

    // Kısıtlar
    [NSLayoutConstraint activateConstraints:@[
        [scrollView.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [scrollView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [scrollView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [scrollView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],

        [stack.topAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.topAnchor constant:20],
        [stack.bottomAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.bottomAnchor constant:-30],
        [stack.leadingAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.leadingAnchor constant:20],
        [stack.trailingAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.trailingAnchor constant:-20],
        [stack.widthAnchor constraintEqualToAnchor:scrollView.frameLayoutGuide.widthAnchor constant:-40]
    ]];
}

@end
