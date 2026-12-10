#import "HistoryViewController.h"
#import "HistoryManager.h"

@interface HistoryViewController ()

@property (nonatomic, strong) NSArray<NSDictionary *> *entries;
@property (nonatomic, strong) NSDateFormatter *dateFormatter;
@property (nonatomic, strong) UILabel *emptyLabel;

@end

@implementation HistoryViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Geçmiş";

    self.dateFormatter = [[NSDateFormatter alloc] init];
    self.dateFormatter.dateStyle = NSDateFormatterShortStyle;
    self.dateFormatter.timeStyle = NSDateFormatterShortStyle;

    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Temizle"
                                                                              style:UIBarButtonItemStylePlain
                                                                             target:self
                                                                             action:@selector(clearTapped)];

    self.emptyLabel = [[UILabel alloc] init];
    self.emptyLabel.textAlignment = NSTextAlignmentCenter;
    self.emptyLabel.numberOfLines = 0;
    self.emptyLabel.textColor = [UIColor secondaryLabelColor];
    self.emptyLabel.font = [UIFont systemFontOfSize:15];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(reloadHistory)
                                                 name:OsmanHistoryDidChangeNotification
                                               object:nil];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadHistory];
}

- (void)reloadHistory {
    // Görünür değilken yeniden çizme; viewWillAppear zaten yeniler
    if (self.isViewLoaded && self.view.window == nil && self.entries) {
        return;
    }
    self.entries = [[HistoryManager shared] entries];

    if (self.entries.count == 0) {
        self.emptyLabel.text = [HistoryManager isEnabled]
            ? @"Henüz geçmiş yok"
            : @"Geçmiş kaydı kapalı.\nAyarlar › Gizlilik ve Hesap bölümünden açabilirsin.";
        self.tableView.backgroundView = self.emptyLabel;
    } else {
        self.tableView.backgroundView = nil;
    }
    self.navigationItem.rightBarButtonItem.enabled = (self.entries.count > 0);
    [self.tableView reloadData];
}

#pragma mark - Eylemler

- (void)clearTapped {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Geçmişi Temizle"
                                                                   message:@"Tüm geçmiş kayıtları silinecek."
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Vazgeç" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Tümünü Sil" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        [[HistoryManager shared] clearAll];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

#pragma mark - UITableViewDataSource & Delegate

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.entries.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cellID = @"HistoryCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cellID];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:cellID];
        cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
        cell.detailTextLabel.font = [UIFont systemFontOfSize:12];
        cell.imageView.image = [UIImage systemImageNamed:@"clock"];
    }

    NSDictionary *entry = self.entries[indexPath.row];
    NSDate *date = [entry[@"date"] isKindOfClass:[NSDate class]] ? entry[@"date"] : nil;
    NSString *dateString = date ? [self.dateFormatter stringFromDate:date] : @"";

    cell.textLabel.text = entry[@"title"];
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%@  •  %@", dateString, entry[@"url"]];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSDictionary *entry = self.entries[indexPath.row];
    NSURL *url = [NSURL URLWithString:entry[@"url"]];
    if (url && self.onSelectURL) {
        self.onSelectURL(url);
    }
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return YES;
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle == UITableViewCellEditingStyleDelete) {
        // Silme sonrası bildirim gelir ve liste otomatik yenilenir
        [[HistoryManager shared] removeEntryAtIndex:indexPath.row];
    }
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

@end
