// SettingsViewController.m
// "Arayüz Rengi" (5 renk butonu) + "Kamera Ayarları" (ızgara anahtarı, varsayılan mod seçici).

#import "SettingsViewController.h"
#import "CameraManager.h"
#import "OsmanCameraShared.h"

@interface SettingsViewController ()
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UITableViewCell *colorCell;
@property (nonatomic, strong) UITableViewCell *gridCell;
@property (nonatomic, strong) UITableViewCell *pickerCell;
@property (nonatomic, strong) NSMutableArray<UIButton *> *colorButtons;
@property (nonatomic, strong) UISwitch *gridSwitch;
@property (nonatomic, strong) UIPickerView *modePicker;
@end

@implementation SettingsViewController

#pragma mark - Yaşam döngüsü

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Ayarlar";
    self.view.backgroundColor = [UIColor systemGroupedBackgroundColor];

    self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStyleInsetGrouped];
    self.tableView.translatesAutoresizingMaskIntoConstraints = NO;
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.allowsSelection = NO;
    [self.view addSubview:self.tableView];
    [NSLayoutConstraint activateConstraints:@[
        [self.tableView.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [self.tableView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [self.tableView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.tableView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor]
    ]];

    [self buildColorCell];
    [self buildGridCell];
    [self buildPickerCell];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    // Kayıtlı değerleri arayüze yansıt
    self.gridSwitch.on = OCSavedShowGrid();
    [self.modePicker selectRow:OCSavedDefaultMode() inComponent:0 animated:NO];
    [self refreshColorButtons];
    [self refreshTintDependentViews];
}

#pragma mark - Hücreleri kur

// 5 renk butonu (daire + altında isim)
- (void)buildColorCell {
    self.colorCell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    self.colorCell.selectionStyle = UITableViewCellSelectionStyleNone;
    self.colorButtons = [NSMutableArray array];

    UIStackView *row = [[UIStackView alloc] init];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.distribution = UIStackViewDistributionFillEqually;
    row.translatesAutoresizingMaskIntoConstraints = NO;

    NSArray<NSString *> *names = OCTintColorNames();
    for (NSInteger i = 0; i < (NSInteger)names.count; i++) {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
        button.tag = i;
        button.backgroundColor = OCTintColorForIndex(i);
        button.layer.cornerRadius = 22.0;
        button.tintColor = [UIColor whiteColor];          // onay işareti rengi
        button.accessibilityLabel = names[i];
        button.translatesAutoresizingMaskIntoConstraints = NO;
        [button.widthAnchor constraintEqualToConstant:44.0].active = YES;
        [button.heightAnchor constraintEqualToConstant:44.0].active = YES;
        [button addTarget:self action:@selector(colorButtonTapped:) forControlEvents:UIControlEventTouchUpInside];
        [self.colorButtons addObject:button];

        UILabel *label = [[UILabel alloc] init];
        label.text = names[i];
        label.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
        label.textColor = [UIColor secondaryLabelColor];
        label.textAlignment = NSTextAlignmentCenter;

        UIStackView *item = [[UIStackView alloc] initWithArrangedSubviews:@[button, label]];
        item.axis = UILayoutConstraintAxisVertical;
        item.alignment = UIStackViewAlignmentCenter;
        item.spacing = 6.0;
        [row addArrangedSubview:item];
    }

    UIView *content = self.colorCell.contentView;
    [content addSubview:row];
    [NSLayoutConstraint activateConstraints:@[
        [row.topAnchor constraintEqualToAnchor:content.topAnchor constant:14.0],
        [row.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-14.0],
        [row.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:8.0],
        [row.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-8.0]
    ]];
}

// Izgara Çizgileri (UISwitch)
- (void)buildGridCell {
    self.gridCell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    self.gridCell.selectionStyle = UITableViewCellSelectionStyleNone;
    self.gridCell.textLabel.text = @"Izgara Çizgileri";
    self.gridCell.imageView.image = [UIImage systemImageNamed:@"grid"];

    self.gridSwitch = [[UISwitch alloc] init];
    [self.gridSwitch addTarget:self action:@selector(gridSwitchChanged:) forControlEvents:UIControlEventValueChanged];
    self.gridCell.accessoryView = self.gridSwitch;
}

// Varsayılan Mod (UIPickerView)
- (void)buildPickerCell {
    self.pickerCell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    self.pickerCell.selectionStyle = UITableViewCellSelectionStyleNone;

    UILabel *title = [[UILabel alloc] init];
    title.text = @"Varsayılan Mod";
    title.font = [UIFont systemFontOfSize:17];
    title.translatesAutoresizingMaskIntoConstraints = NO;

    self.modePicker = [[UIPickerView alloc] init];
    self.modePicker.dataSource = self;
    self.modePicker.delegate = self;
    self.modePicker.translatesAutoresizingMaskIntoConstraints = NO;

    UIView *content = self.pickerCell.contentView;
    [content addSubview:title];
    [content addSubview:self.modePicker];
    [NSLayoutConstraint activateConstraints:@[
        [title.topAnchor constraintEqualToAnchor:content.topAnchor constant:12.0],
        [title.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:20.0],
        [title.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-20.0],
        [self.modePicker.topAnchor constraintEqualToAnchor:title.bottomAnchor],
        [self.modePicker.leadingAnchor constraintEqualToAnchor:content.leadingAnchor],
        [self.modePicker.trailingAnchor constraintEqualToAnchor:content.trailingAnchor],
        [self.modePicker.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-4.0]
    ]];
}

#pragma mark - Eylemler

- (void)colorButtonTapped:(UIButton *)sender {
    [[NSUserDefaults standardUserDefaults] setInteger:sender.tag forKey:kOCDefaultsTintIndex];
    OCApplyTintColorIndex(sender.tag);                    // uygulamanın tintColor'ı değişir
    [UIView animateWithDuration:0.2 animations:^{ [self refreshColorButtons]; }];
    [self refreshTintDependentViews];
    [[[UISelectionFeedbackGenerator alloc] init] selectionChanged];
}

- (void)gridSwitchChanged:(UISwitch *)sender {
    [[NSUserDefaults standardUserDefaults] setBool:sender.isOn forKey:kOCDefaultsShowGrid];
}

// Seçili rengin üstünde onay işareti göster
- (void)refreshColorButtons {
    NSInteger selected = OCSavedTintIndex();
    UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:18 weight:UIImageSymbolWeightBold];
    UIImage *check = [UIImage systemImageNamed:@"checkmark" withConfiguration:config];
    for (UIButton *button in self.colorButtons) {
        BOOL isSelected = (button.tag == selected);
        [button setImage:(isSelected ? check : nil) forState:UIControlStateNormal];
        button.transform = isSelected ? CGAffineTransformMakeScale(1.12, 1.12) : CGAffineTransformIdentity;
    }
}

- (void)refreshTintDependentViews {
    self.gridSwitch.onTintColor = OCTintColorForIndex(OCSavedTintIndex());
}

#pragma mark - UITableViewDataSource

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 2;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? 1 : 2;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) return self.colorCell;
    return indexPath.row == 0 ? self.gridCell : self.pickerCell;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? @"Arayüz Rengi" : @"Kamera Ayarları";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return section == 0 ? @"Seçtiğin renk uygulamanın vurgu rengini (tintColor) değiştirir."
                        : @"Varsayılan mod, uygulama her açıldığında seçili gelir.";
}

#pragma mark - UITableViewDelegate

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) return 100.0;
    return indexPath.row == 0 ? 52.0 : 200.0;
}

#pragma mark - UIPickerViewDataSource / Delegate

- (NSInteger)numberOfComponentsInPickerView:(UIPickerView *)pickerView {
    return 1;
}

- (NSInteger)pickerView:(UIPickerView *)pickerView numberOfRowsInComponent:(NSInteger)component {
    return OCCameraModeCount;
}

- (NSString *)pickerView:(UIPickerView *)pickerView titleForRow:(NSInteger)row forComponent:(NSInteger)component {
    return [CameraManager modeNames][row];
}

- (void)pickerView:(UIPickerView *)pickerView didSelectRow:(NSInteger)row inComponent:(NSInteger)component {
    [[NSUserDefaults standardUserDefaults] setInteger:row forKey:kOCDefaultsDefaultMode];
}

@end
