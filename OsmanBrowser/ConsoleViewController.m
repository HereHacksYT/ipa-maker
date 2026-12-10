#import "ConsoleViewController.h"

@implementation ConsoleLogEntry
@end

@interface ConsoleViewController ()

@property (nonatomic, strong) NSMutableArray<ConsoleLogEntry *> *logs;
@property (nonatomic, strong) UISegmentedControl *segmentedControl;
@property (nonatomic, strong) UIButton *clearButton;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIView *scriptContainerView;
@property (nonatomic, strong) UITextView *scriptTextView;
@property (nonatomic, strong) UIButton *runButton;
@property (nonatomic, assign) BOOL reloadScheduled;

@end

@implementation ConsoleViewController

- (instancetype)init {
    self = [super init];
    if (self) {
        _logs = [NSMutableArray array];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];

    // Koyu tema zorlaması
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.view.backgroundColor = [UIColor blackColor];

    [self setupHeaderControls];
    [self setupConsoleTableView];
    [self setupScriptEditorView];
    [self updateActiveSegment];
}

- (void)setupHeaderControls {
    // Üst kontrol barı
    UIView *headerView = [[UIView alloc] init];
    headerView.translatesAutoresizingMaskIntoConstraints = NO;
    headerView.backgroundColor = [UIColor colorWithWhite:0.08 alpha:1.0];
    [self.view addSubview:headerView];

    // Konsol / Betik geçiş anahtarı
    self.segmentedControl = [[UISegmentedControl alloc] initWithItems:@[@"Konsol", @"Betik"]];
    self.segmentedControl.translatesAutoresizingMaskIntoConstraints = NO;
    self.segmentedControl.selectedSegmentIndex = 0;
    [self.segmentedControl addTarget:self
                              action:@selector(segmentChanged:)
                    forControlEvents:UIControlEventValueChanged];
    [headerView addSubview:self.segmentedControl];

    // Temizle butonu
    self.clearButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.clearButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self.clearButton setTitle:@"Temizle" forState:UIControlStateNormal];
    self.clearButton.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    [self.clearButton addTarget:self
                         action:@selector(clearLogsTapped)
               forControlEvents:UIControlEventTouchUpInside];
    [headerView addSubview:self.clearButton];

    [NSLayoutConstraint activateConstraints:@[
        [headerView.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [headerView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [headerView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [headerView.heightAnchor constraintEqualToConstant:52],

        [self.segmentedControl.centerYAnchor constraintEqualToAnchor:headerView.centerYAnchor],
        [self.segmentedControl.leadingAnchor constraintEqualToAnchor:headerView.leadingAnchor constant:16],
        [self.segmentedControl.widthAnchor constraintEqualToConstant:180],

        [self.clearButton.centerYAnchor constraintEqualToAnchor:headerView.centerYAnchor],
        [self.clearButton.trailingAnchor constraintEqualToAnchor:headerView.trailingAnchor constant:-16]
    ]];
}

- (void)setupConsoleTableView {
    self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    self.tableView.translatesAutoresizingMaskIntoConstraints = NO;
    self.tableView.backgroundColor = [UIColor blackColor];
    self.tableView.separatorColor = [UIColor colorWithWhite:0.18 alpha:1.0];
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.estimatedRowHeight = 44.0;
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    [self.view addSubview:self.tableView];

    [NSLayoutConstraint activateConstraints:@[
        [self.tableView.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:52],
        [self.tableView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.tableView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.tableView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]
    ]];
}

- (void)setupScriptEditorView {
    self.scriptContainerView = [[UIView alloc] init];
    self.scriptContainerView.translatesAutoresizingMaskIntoConstraints = NO;
    self.scriptContainerView.backgroundColor = [UIColor blackColor];
    [self.view addSubview:self.scriptContainerView];

    // JavaScript kod alanı
    self.scriptTextView = [[UITextView alloc] init];
    self.scriptTextView.translatesAutoresizingMaskIntoConstraints = NO;
    self.scriptTextView.backgroundColor = [UIColor colorWithWhite:0.10 alpha:1.0];
    self.scriptTextView.textColor = [UIColor systemGreenColor];
    self.scriptTextView.font = [UIFont monospacedSystemFontOfSize:14 weight:UIFontWeightRegular];
    self.scriptTextView.autocapitalizationType = UITextAutocapitalizationTypeNone;
    self.scriptTextView.autocorrectionType = UITextAutocorrectionTypeNo;
    self.scriptTextView.smartQuotesType = UITextSmartQuotesTypeNo;
    self.scriptTextView.layer.cornerRadius = 8.0;
    self.scriptTextView.layer.borderWidth = 1.0;
    self.scriptTextView.layer.borderColor = [UIColor colorWithWhite:0.22 alpha:1.0].CGColor;
    self.scriptTextView.text = @"document.title;";
    [self.scriptContainerView addSubview:self.scriptTextView];

    // Çalıştır butonu
    self.runButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.runButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self.runButton setTitle:@"Çalıştır" forState:UIControlStateNormal];
    [self.runButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.runButton.backgroundColor = self.view.tintColor ?: [UIColor systemBlueColor];
    self.runButton.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    self.runButton.layer.cornerRadius = 8.0;
    [self.runButton addTarget:self
                       action:@selector(runScriptTapped)
             forControlEvents:UIControlEventTouchUpInside];
    [self.scriptContainerView addSubview:self.runButton];

    [NSLayoutConstraint activateConstraints:@[
        [self.scriptContainerView.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:52],
        [self.scriptContainerView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.scriptContainerView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.scriptContainerView.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor],

        [self.scriptTextView.topAnchor constraintEqualToAnchor:self.scriptContainerView.topAnchor constant:12],
        [self.scriptTextView.leadingAnchor constraintEqualToAnchor:self.scriptContainerView.leadingAnchor constant:16],
        [self.scriptTextView.trailingAnchor constraintEqualToAnchor:self.scriptContainerView.trailingAnchor constant:-16],
        [self.scriptTextView.bottomAnchor constraintEqualToAnchor:self.runButton.topAnchor constant:-12],

        [self.runButton.leadingAnchor constraintEqualToAnchor:self.scriptContainerView.leadingAnchor constant:16],
        [self.runButton.trailingAnchor constraintEqualToAnchor:self.scriptContainerView.trailingAnchor constant:-16],
        [self.runButton.bottomAnchor constraintEqualToAnchor:self.scriptContainerView.bottomAnchor constant:-12],
        [self.runButton.heightAnchor constraintEqualToConstant:44]
    ]];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    // DÜZELTİLEN SATIR: [UIApplication sharedApplication].keyWindow yerine self.view.window kullanıldı.
    self.runButton.backgroundColor = self.view.window.tintColor ?: self.view.tintColor;
    [self.tableView reloadData];
}

#pragma mark - Eylemler

- (void)segmentChanged:(UISegmentedControl *)sender {
    [self updateActiveSegment];
}

- (void)updateActiveSegment {
    BOOL isConsole = (self.segmentedControl.selectedSegmentIndex == 0);
    self.tableView.hidden = !isConsole;
    self.clearButton.hidden = !isConsole;
    self.scriptContainerView.hidden = isConsole;

    if (isConsole) {
        [self.scriptTextView resignFirstResponder];
    }
}

- (void)clearLogsTapped {
    [self.logs removeAllObjects];
    [self.tableView reloadData];
}

- (void)runScriptTapped {
    NSString *script = [self.scriptTextView.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (script.length == 0) {
        return;
    }

    // Betiği çalıştırılmak üzere BrowserViewController'a ilet
    if ([self.delegate respondsToSelector:@selector(consoleViewControllerDidRequestExecuteScript:)]) {
        [self.delegate consoleViewControllerDidRequestExecuteScript:script];
    }

    // Sonucu görebilmek için otomatik Konsol sekmesine geç
    self.segmentedControl.selectedSegmentIndex = 0;
    [self updateActiveSegment];
}

#pragma mark - Log Yönetimi

- (void)appendLogWithType:(NSString *)type message:(NSString *)message timestamp:(NSString *)timestamp {
    ConsoleLogEntry *entry = [[ConsoleLogEntry alloc] init];
    entry.type = type ?: @"log";
    entry.message = message ?: @"";
    entry.timestamp = timestamp ?: @"";

    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;

        [strongSelf.logs addObject:entry];
        // Çok yoğun log yazan sayfalar uygulamayı yavaşlatmasın: en fazla 500 kayıt tut
        while (strongSelf.logs.count > 500) {
            [strongSelf.logs removeObjectAtIndex:0];
        }
        [strongSelf scheduleReload];
    });
}

// Her log için tabloyu yeniden çizmek yerine kısa aralıklarla tek seferde yenile
- (void)scheduleReload {
    if (self.reloadScheduled) return;
    if (!self.isViewLoaded || !self.view.window) return;
    self.reloadScheduled = YES;

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        self.reloadScheduled = NO;
        if (!self.isViewLoaded || !self.tableView) return;
        [self.tableView reloadData];
        NSInteger lastRow = (NSInteger)self.logs.count - 1;
        if (lastRow >= 0) {
            NSIndexPath *indexPath = [NSIndexPath indexPathForRow:lastRow inSection:0];
            [self.tableView scrollToRowAtIndexPath:indexPath
                                  atScrollPosition:UITableViewScrollPositionBottom
                                          animated:NO];
        }
    });
}

- (UIColor *)colorForLogType:(NSString *)type {
    if ([type isEqualToString:@"warn"]) {
        return [UIColor systemYellowColor];
    } else if ([type isEqualToString:@"error"]) {
        return [UIColor systemRedColor];
    } else if ([type isEqualToString:@"info"]) {
        return [UIColor systemBlueColor];
    }
    return [UIColor whiteColor];
}

#pragma mark - UITableViewDataSource & Delegate

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.logs.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cellID = @"ConsoleLogCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cellID];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:cellID];
        cell.backgroundColor = [UIColor blackColor];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.textLabel.numberOfLines = 0;
        cell.textLabel.font = [UIFont monospacedSystemFontOfSize:13 weight:UIFontWeightRegular];
        cell.detailTextLabel.font = [UIFont monospacedSystemFontOfSize:10 weight:UIFontWeightRegular];
        cell.detailTextLabel.textColor = [UIColor systemGrayColor];
    }

    ConsoleLogEntry *entry = self.logs[indexPath.row];
    cell.textLabel.textColor = [self colorForLogType:entry.type];
    cell.textLabel.text = [NSString stringWithFormat:@"[%@] %@", entry.type.uppercaseString, entry.message];
    cell.detailTextLabel.text = entry.timestamp;

    return cell;
}

@end
