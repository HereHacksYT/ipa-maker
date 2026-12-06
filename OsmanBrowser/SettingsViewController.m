#import "SettingsViewController.h"
#import "AppDelegate.h"

@interface SettingsViewController ()

@property (nonatomic, strong) NSArray<NSDictionary *> *presetColors;
@property (nonatomic, strong) NSArray<NSString *> *searchEngines;

@end

@implementation SettingsViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Ayarlar";

    // Hazır 5 tema rengi tanımı
    self.presetColors = @[
        @{@"name": @"Mavi",    @"hex": @"#007AFF"},
        @{@"name": @"Kırmızı", @"hex": @"#FF3B30"},
        @{@"name": @"Yeşil",   @"hex": @"#34C759"},
        @{@"name": @"Mor",     @"hex": @"#AF52DE"},
        @{@"name": @"Turuncu", @"hex": @"#FF9500"}
    ];

    // Desteklenen arama motorları
    self.searchEngines = @[@"Google", @"DuckDuckGo", @"Bing"];
}

- (UIColor *)currentAccentColor {
    NSString *hex = [[NSUserDefaults standardUserDefaults] stringForKey:@"accentColorHex"];
    return [AppDelegate colorFromHexString:hex];
}

#pragma mark - UITableViewDataSource

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 4;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    switch (section) {
        case 0: return @"Görünüm";
        case 1: return @"Arama Motoru";
        case 2: return @"Hakkında";
        case 3: return @"Geliştirici";
        default: return nil;
    }
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    switch (section) {
        case 0: return 2; // Başlık satırı + 5 renk seçici satırı
        case 1: return 1; // Arama motoru UISegmentedControl satırı
        case 2: return 3; // Uygulama, Yapımcı, Sürüm
        case 3: return 1; // JIT Gerekmez
        default: return 0;
    }
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UIColor *accent = [self currentAccentColor];

    // BÖLÜM 0: Görünüm
    if (indexPath.section == 0) {
        if (indexPath.row == 0) {
            UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            cell.textLabel.text = @"Tema Rengi — by OsmanBurda";
            cell.textLabel.font = [UIFont boldSystemFontOfSize:16];
            cell.textLabel.textColor = accent;
            return cell;
        } else {
            UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;

            UIStackView *stack = [[UIStackView alloc] init];
            stack.translatesAutoresizingMaskIntoConstraints = NO;
            stack.axis = UILayoutConstraintAxisHorizontal;
            stack.distribution = UIStackViewDistributionEqualSpacing;
            stack.alignment = UIStackViewAlignmentCenter;
            [cell.contentView addSubview:stack];

            NSString *savedHex = [[NSUserDefaults standardUserDefaults] stringForKey:@"accentColorHex"];

            for (NSInteger i = 0; i < self.presetColors.count; i++) {
                NSDictionary *item = self.presetColors[i];
                NSString *hex = item[@"hex"];
                UIColor *btnColor = [AppDelegate colorFromHexString:hex];

                UIButton *colorBtn = [UIButton buttonWithType:UIButtonTypeCustom];
                colorBtn.translatesAutoresizingMaskIntoConstraints = NO;
                colorBtn.backgroundColor = btnColor;
                colorBtn.layer.cornerRadius = 18.0;
                colorBtn.tag = i;
                colorBtn.accessibilityLabel = item[@"name"];

                if ([savedHex.uppercaseString isEqualToString:hex.uppercaseString]) {
                    colorBtn.layer.borderWidth = 3.0;
                    colorBtn.layer.borderColor = [UIColor labelColor].CGColor;
                } else {
                    colorBtn.layer.borderWidth = 1.0;
                    colorBtn.layer.borderColor = [UIColor separatorColor].CGColor;
                }

                [colorBtn addTarget:self action:@selector(presetColorTapped:) forControlEvents:UIControlEventTouchUpInside];
                [NSLayoutConstraint activateConstraints:@[
                    [colorBtn.widthAnchor constraintEqualToConstant:36],
                    [colorBtn.heightAnchor constraintEqualToConstant:36]
                ]];
                [stack addArrangedSubview:colorBtn];
            }

            [NSLayoutConstraint activateConstraints:@[
                [stack.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:12],
                [stack.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-12],
                [stack.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:24],
                [stack.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor constant:-24]
            ]];

            return cell;
        }
    }

    // BÖLÜM 1: Arama Motoru
    if (indexPath.section == 1) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;

        UISegmentedControl *engineControl = [[UISegmentedControl alloc] initWithItems:self.searchEngines];
        engineControl.translatesAutoresizingMaskIntoConstraints = NO;

        NSString *currentEngine = [[NSUserDefaults standardUserDefaults] stringForKey:@"searchEngine"];
        NSInteger selectedIdx = [self.searchEngines indexOfObject:currentEngine];
        engineControl.selectedSegmentIndex = (selectedIdx != NSNotFound) ? selectedIdx : 0;

        [engineControl addTarget:self action:@selector(searchEngineChanged:) forControlEvents:UIControlEventValueChanged];
        [cell.contentView addSubview:engineControl];

        [NSLayoutConstraint activateConstraints:@[
            [engineControl.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:10],
            [engineControl.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-10],
            [engineControl.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:16],
            [engineControl.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor constant:-16]
        ]];

        return cell;
    }

    // BÖLÜM 2: Hakkında
    if (indexPath.section == 2) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;

        if (indexPath.row == 0) {
            cell.textLabel.text = @"Uygulama: OsmanBrowser";
        } else if (indexPath.row == 1) {
            cell.textLabel.text = @"Yapımcı: OsmanBurda";
            cell.textLabel.font = [UIFont boldSystemFontOfSize:17];
            cell.textLabel.textColor = accent;
        } else {
            cell.textLabel.text = @"Sürüm: 1.0.0";
        }
        return cell;
    }

    // BÖLÜM 3: Geliştirici
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.textLabel.text = @"JIT Gerekmez";
    cell.detailTextLabel.text = @"WKWebView kendi sürecinde çalışır";
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    return cell;
}

#pragma mark - Ayar Eylemleri

- (void)presetColorTapped:(UIButton *)sender {
    if (sender.tag < 0 || sender.tag >= self.presetColors.count) return;
    NSString *selectedHex = self.presetColors[sender.tag][@"hex"];

    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setObject:selectedHex forKey:@"accentColorHex"];
    [defaults synchronize];

    // Tüm uygulama genelinde vurgu rengini güncelle
    [[NSNotificationCenter defaultCenter] postNotificationName:@"OsmanBrowserAccentColorDidChange" object:nil];
    [self.tableView reloadData];
}

- (void)searchEngineChanged:(UISegmentedControl *)sender {
    NSInteger idx = sender.selectedSegmentIndex;
    if (idx >= 0 && idx < self.searchEngines.count) {
        NSString *selectedEngine = self.searchEngines[idx];
        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
        [defaults setObject:selectedEngine forKey:@"searchEngine"];
        [defaults synchronize];
    }
}

@end
