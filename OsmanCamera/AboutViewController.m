// AboutViewController.m
// Hakkında ekranı: başlık, sürüm, açıklama, nasıl kullanılır, kısa notlar (UIScrollView).

#import "AboutViewController.h"
#import "OsmanCameraShared.h"

@interface AboutViewController ()
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) NSMutableArray<UILabel *> *badgeLabels;   // arka planı tema rengi olanlar
@property (nonatomic, strong) NSMutableArray<UILabel *> *bulletLabels;  // yazı rengi tema rengi olanlar
@end

@implementation AboutViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Hakkında";
    self.view.backgroundColor = [UIColor systemGroupedBackgroundColor];
    self.badgeLabels = [NSMutableArray array];
    self.bulletLabels = [NSMutableArray array];

    UIScrollView *scrollView = [[UIScrollView alloc] init];
    scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    scrollView.alwaysBounceVertical = YES;
    [self.view addSubview:scrollView];

    UIStackView *stack = [[UIStackView alloc] init];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 14.0;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [scrollView addSubview:stack];

    [NSLayoutConstraint activateConstraints:@[
        [scrollView.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [scrollView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [scrollView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [scrollView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        // İçerik yalnızca dikey kayar; genişlik ekran genişliğine eşit
        [stack.topAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.topAnchor constant:20.0],
        [stack.bottomAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.bottomAnchor constant:-30.0],
        [stack.leadingAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.leadingAnchor constant:20.0],
        [stack.trailingAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.trailingAnchor constant:-20.0],
        [stack.widthAnchor constraintEqualToAnchor:scrollView.frameLayoutGuide.widthAnchor constant:-40.0]
    ]];

    // --- Üst bölüm: büyük başlık, imza, kısa açıklama ---
    self.titleLabel = [[UILabel alloc] init];
    self.titleLabel.text = @"OsmanCamera";
    self.titleLabel.font = [UIFont systemFontOfSize:40 weight:UIFontWeightHeavy];
    self.titleLabel.textAlignment = NSTextAlignmentCenter;
    self.titleLabel.adjustsFontSizeToFitWidth = YES;
    [stack addArrangedSubview:self.titleLabel];

    [stack addArrangedSubview:[self labelWithText:@"Yapan: OsmanBurda | Sürüm: 1.0.0"
                                             font:[UIFont systemFontOfSize:15 weight:UIFontWeightMedium]
                                            color:[UIColor secondaryLabelColor]
                                         centered:YES]];

    UILabel *summary = [self labelWithText:@"14 farklı yazılımsal filtre ve çok modlu kamera deneyimi."
                                      font:[UIFont systemFontOfSize:17]
                                     color:[UIColor labelColor]
                                  centered:YES];
    [stack addArrangedSubview:summary];
    [stack setCustomSpacing:26.0 afterView:summary];

    // --- Nasıl Kullanılır? ---
    [stack addArrangedSubview:[self sectionHeaderWithText:@"Nasıl Kullanılır?"]];
    NSArray<NSString *> *steps = @[
        @"Alttaki mod çubuğunu kaydırarak 14 farklı efekt arasından seçim yap.",
        @"Ekranı kullanarak kadrajı ayarla.",
        @"Büyük yuvarlak butona basarak fotoğraf çek.",
        @"Ayarlar sekmesinden ızgarayı açıp kapatabilir, tema rengini değiştirebilirsin."
    ];
    NSMutableArray<UIView *> *stepRows = [NSMutableArray array];
    for (NSUInteger i = 0; i < steps.count; i++) {
        [stepRows addObject:[self stepRowWithNumber:(NSInteger)i + 1 text:steps[i]]];
    }
    [stack addArrangedSubview:[self cardWithRows:stepRows]];

    // --- Kısa Notlar ---
    [stack addArrangedSubview:[self sectionHeaderWithText:@"Kısa Notlar"]];
    NSArray<NSString *> *notes = @[
        @"Termal ve Gece Görüşü modları yazılımsal filtrelerdir, gerçek ısı ölçümü yapmaz.",
        @"Çekilen fotoğraflar cihazın Fotoğraflar uygulamasına kaydedilir."
    ];
    NSMutableArray<UIView *> *noteRows = [NSMutableArray array];
    for (NSString *note in notes) {
        [noteRows addObject:[self noteRowWithText:note]];
    }
    [stack addArrangedSubview:[self cardWithRows:noteRows]];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    // Ayarlar'da tema rengi değişmiş olabilir
    UIColor *accent = OCTintColorForIndex(OCSavedTintIndex());
    self.titleLabel.textColor = accent;
    for (UILabel *badge in self.badgeLabels) badge.backgroundColor = accent;
    for (UILabel *bullet in self.bulletLabels) bullet.textColor = accent;
}

#pragma mark - Görünüm yardımcıları

- (UILabel *)labelWithText:(NSString *)text font:(UIFont *)font color:(UIColor *)color centered:(BOOL)centered {
    UILabel *label = [[UILabel alloc] init];
    label.text = text;
    label.font = font;
    label.textColor = color;
    label.numberOfLines = 0;
    label.textAlignment = centered ? NSTextAlignmentCenter : NSTextAlignmentNatural;
    return label;
}

- (UILabel *)sectionHeaderWithText:(NSString *)text {
    return [self labelWithText:text
                          font:[UIFont systemFontOfSize:22 weight:UIFontWeightBold]
                         color:[UIColor labelColor]
                      centered:NO];
}

// Numaralı adım satırı: renkli yuvarlak rozet + metin
- (UIView *)stepRowWithNumber:(NSInteger)number text:(NSString *)text {
    UILabel *badge = [[UILabel alloc] init];
    badge.text = [NSString stringWithFormat:@"%ld", (long)number];
    badge.textColor = [UIColor whiteColor];
    badge.textAlignment = NSTextAlignmentCenter;
    badge.font = [UIFont boldSystemFontOfSize:15];
    badge.layer.cornerRadius = 14.0;
    badge.layer.masksToBounds = YES;
    badge.translatesAutoresizingMaskIntoConstraints = NO;
    [badge.widthAnchor constraintEqualToConstant:28.0].active = YES;
    [badge.heightAnchor constraintEqualToConstant:28.0].active = YES;
    [self.badgeLabels addObject:badge];

    UILabel *label = [self labelWithText:text font:[UIFont systemFontOfSize:16] color:[UIColor labelColor] centered:NO];

    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[badge, label]];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.spacing = 12.0;
    row.alignment = UIStackViewAlignmentTop;
    return row;
}

// Madde işaretli not satırı
- (UIView *)noteRowWithText:(NSString *)text {
    UILabel *bullet = [self labelWithText:@"•" font:[UIFont boldSystemFontOfSize:22] color:[UIColor labelColor] centered:NO];
    bullet.translatesAutoresizingMaskIntoConstraints = NO;
    [bullet.widthAnchor constraintEqualToConstant:14.0].active = YES;
    [self.bulletLabels addObject:bullet];

    UILabel *label = [self labelWithText:text font:[UIFont systemFontOfSize:15]
                                   color:[UIColor secondaryLabelColor] centered:NO];

    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[bullet, label]];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.spacing = 8.0;
    row.alignment = UIStackViewAlignmentFirstBaseline;
    return row;
}

// Satırları yuvarlak köşeli bir kart içine alır
- (UIView *)cardWithRows:(NSArray<UIView *> *)rows {
    UIView *card = [[UIView alloc] init];
    card.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    card.layer.cornerRadius = 14.0;

    UIStackView *inner = [[UIStackView alloc] initWithArrangedSubviews:rows];
    inner.axis = UILayoutConstraintAxisVertical;
    inner.spacing = 14.0;
    inner.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:inner];
    [NSLayoutConstraint activateConstraints:@[
        [inner.topAnchor constraintEqualToAnchor:card.topAnchor constant:16.0],
        [inner.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-16.0],
        [inner.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16.0],
        [inner.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16.0]
    ]];
    return card;
}

@end
