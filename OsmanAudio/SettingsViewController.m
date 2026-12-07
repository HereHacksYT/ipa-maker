#import "SettingsViewController.h"
#import "AppDelegate.h"
#import "AudioManager.h"

@interface SettingsViewController ()
@property (nonatomic, strong) NSArray<UIButton *> *colorButtons;
@property (nonatomic, strong) UISwitch *backgroundSwitch;
@end

@implementation SettingsViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor systemGroupedBackgroundColor];
    [self buildUI];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self updateColorSelection];
    self.backgroundSwitch.on = [AudioManager sharedManager].backgroundPlaybackEnabled;
}

#pragma mark - Arayüz

- (UILabel *)sectionTitle:(NSString *)text {
    UILabel *label = [[UILabel alloc] init];
    label.text = text;
    label.font = [UIFont systemFontOfSize:20 weight:UIFontWeightBold];
    return label;
}

- (UILabel *)captionLabel:(NSString *)text {
    UILabel *label = [[UILabel alloc] init];
    label.text = text;
    label.font = [UIFont systemFontOfSize:13];
    label.textColor = [UIColor secondaryLabelColor];
    label.numberOfLines = 0;
    return label;
}

- (void)buildUI {
    // --- Arayüz Rengi bölümü ---
    NSArray<NSString *> *names = [AppDelegate themeColorNames];
    NSMutableArray<UIButton *> *buttons = [NSMutableArray array];
    UIStackView *colorRow = [[UIStackView alloc] init];
    colorRow.axis = UILayoutConstraintAxisHorizontal;
    colorRow.distribution = UIStackViewDistributionFillEqually;
    colorRow.alignment = UIStackViewAlignmentTop;

    for (NSInteger i = 0; i < (NSInteger)names.count; i++) {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
        button.tag = i;
        button.backgroundColor = [AppDelegate themeColorAtIndex:i];
        button.layer.cornerRadius = 24;
        button.tintColor = [UIColor whiteColor];   // seçili işaretin rengi
        [button setImage:[UIImage systemImageNamed:@"checkmark"] forState:UIControlStateSelected];
        button.accessibilityLabel = names[i];
        [button addTarget:self action:@selector(colorTapped:) forControlEvents:UIControlEventTouchUpInside];
        [button.widthAnchor constraintEqualToConstant:48].active = YES;
        [button.heightAnchor constraintEqualToConstant:48].active = YES;

        UILabel *name = [[UILabel alloc] init];
        name.text = names[i];
        name.font = [UIFont systemFontOfSize:12];
        name.textAlignment = NSTextAlignmentCenter;

        UIStackView *column = [[UIStackView alloc] initWithArrangedSubviews:@[button, name]];
        column.axis = UILayoutConstraintAxisVertical;
        column.alignment = UIStackViewAlignmentCenter;
        column.spacing = 6;
        [colorRow addArrangedSubview:column];
        [buttons addObject:button];
    }
    self.colorButtons = buttons;

    UIStackView *colorCard = [self cardWithViews:@[colorRow]];

    // --- Arka Planda Çalma bölümü ---
    UILabel *switchLabel = [[UILabel alloc] init];
    switchLabel.text = @"Arka planda çal";
    switchLabel.font = [UIFont systemFontOfSize:17];

    self.backgroundSwitch = [[UISwitch alloc] init];
    [self.backgroundSwitch addTarget:self action:@selector(backgroundSwitchChanged:) forControlEvents:UIControlEventValueChanged];

    UIStackView *switchRow = [[UIStackView alloc] initWithArrangedSubviews:@[switchLabel, self.backgroundSwitch]];
    switchRow.axis = UILayoutConstraintAxisHorizontal;
    switchRow.alignment = UIStackViewAlignmentCenter;
    UIStackView *switchCard = [self cardWithViews:@[switchRow]];

    // Hepsini ana yığına koy
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[
        [self sectionTitle:@"Arayüz Rengi"],
        colorCard,
        [self captionLabel:@"Seçtiğin renk uygulamanın genel vurgu rengi olur ve kaydedilir."],
        [self sectionTitle:@"Arka Planda Çalma"],
        switchCard,
        [self captionLabel:@"Kapalıysa uygulama arka plana atıldığında ses durur."]
    ]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 12;
    [stack setCustomSpacing:28 afterView:stack.arrangedSubviews[2]];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:stack];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:safe.topAnchor constant:20],
        [stack.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:20],
        [stack.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-20]
    ]];
}

// İçeriği yuvarlak köşeli bir kartın içine koyan yardımcı
- (UIStackView *)cardWithViews:(NSArray<UIView *> *)views {
    UIStackView *card = [[UIStackView alloc] initWithArrangedSubviews:views];
    card.axis = UILayoutConstraintAxisVertical;
    card.layoutMarginsRelativeArrangement = YES;
    card.layoutMargins = UIEdgeInsetsMake(16, 16, 16, 16);
    card.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    card.layer.cornerRadius = 14;
    card.layer.masksToBounds = YES;
    return card;
}

#pragma mark - Eylemler

- (void)colorTapped:(UIButton *)sender {
    // Seçimi kaydet ve tüm uygulamanın tintColor'ını değiştir
    [AppDelegate applyThemeIndex:sender.tag];
    [self updateColorSelection];
}

- (void)updateColorSelection {
    NSInteger current = [AppDelegate currentThemeIndex];
    for (UIButton *button in self.colorButtons) {
        button.selected = (button.tag == current);
    }
}

- (void)backgroundSwitchChanged:(UISwitch *)sender {
    [AudioManager sharedManager].backgroundPlaybackEnabled = sender.on;
}

@end
