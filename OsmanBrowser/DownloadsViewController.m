#import "DownloadsViewController.h"
#import "DownloadManager.h"
#import <QuickLook/QuickLook.h>

@interface DownloadsViewController () <QLPreviewControllerDataSource>

@property (nonatomic, strong) NSArray<DownloadItem *> *active;
@property (nonatomic, strong) NSArray<NSDictionary *> *files;
@property (nonatomic, strong) NSDateFormatter *dateFormatter;
@property (nonatomic, strong) UILabel *emptyLabel;
@property (nonatomic, strong) NSURL *previewURL;

@end

@implementation DownloadsViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"İndirilenler";

    self.dateFormatter = [[NSDateFormatter alloc] init];
    self.dateFormatter.dateStyle = NSDateFormatterShortStyle;
    self.dateFormatter.timeStyle = NSDateFormatterShortStyle;

    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Dosyalar"
                                                                              style:UIBarButtonItemStylePlain
                                                                             target:self
                                                                             action:@selector(openInFilesTapped)];

    self.emptyLabel = [[UILabel alloc] init];
    self.emptyLabel.textAlignment = NSTextAlignmentCenter;
    self.emptyLabel.numberOfLines = 0;
    self.emptyLabel.textColor = [UIColor secondaryLabelColor];
    self.emptyLabel.font = [UIFont systemFontOfSize:15];
    self.emptyLabel.text = @"Henüz indirilen dosya yok.\nİndirdiğin dosyalar burada listelenir.";

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(reloadDownloads)
                                                 name:OsmanDownloadsDidChangeNotification
                                               object:nil];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadDownloads];
}

- (void)reloadDownloads {
    self.active = [[DownloadManager shared] activeItems];
    self.files = [[DownloadManager shared] finishedFiles];
    self.tableView.backgroundView = (self.active.count + self.files.count == 0) ? self.emptyLabel : nil;
    [self.tableView reloadData];
}

#pragma mark - Eylemler

// İndirilenler klasörünü Dosyalar uygulamasında aç
- (void)openInFilesTapped {
    NSString *path = [DownloadManager downloadsDirectory].path;
    NSString *encoded = [path stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLPathAllowedCharacterSet]];
    NSURL *url = [NSURL URLWithString:[@"shareddocuments://" stringByAppendingString:encoded ?: path]];
    if (url) {
        [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
    }
}

- (void)shareFileAtURL:(NSURL *)url fromIndexPath:(NSIndexPath *)indexPath {
    UIActivityViewController *vc = [[UIActivityViewController alloc] initWithActivityItems:@[url] applicationActivities:nil];
    UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:indexPath];
    vc.popoverPresentationController.sourceView = cell ?: self.view;
    [self presentViewController:vc animated:YES completion:nil];
}

#pragma mark - UITableViewDataSource

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 2;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == 0 && self.active.count > 0) return @"İndiriliyor";
    if (section == 1 && self.files.count > 0) return @"İndirilenler";
    return nil;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? self.active.count : self.files.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"DownloadCell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"DownloadCell"];
        cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
        cell.detailTextLabel.font = [UIFont systemFontOfSize:12];
    }

    if (indexPath.section == 0) {
        DownloadItem *item = self.active[indexPath.row];
        cell.textLabel.text = item.filename;
        cell.detailTextLabel.text = [NSString stringWithFormat:@"İndiriliyor… %%%ld", (long)lround(item.progress * 100.0)];
        cell.imageView.image = [UIImage systemImageNamed:@"arrow.down.circle"];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    } else {
        NSDictionary *file = self.files[indexPath.row];
        NSString *size = [NSByteCountFormatter stringFromByteCount:[file[@"size"] longLongValue]
                                                        countStyle:NSByteCountFormatterCountStyleFile];
        cell.textLabel.text = file[@"name"];
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%@  •  %@", size, [self.dateFormatter stringFromDate:file[@"date"]]];
        cell.imageView.image = [UIImage systemImageNamed:@"doc"];
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    }
    return cell;
}

#pragma mark - UITableViewDelegate

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section != 1) return;

    NSDictionary *file = self.files[indexPath.row];
    self.previewURL = file[@"url"];

    QLPreviewController *preview = [[QLPreviewController alloc] init];
    preview.dataSource = self;
    [self presentViewController:preview animated:YES completion:nil];
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) {
        DownloadItem *item = self.active[indexPath.row];
        UIContextualAction *cancel = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive
                                                                             title:@"İptal"
                                                                           handler:^(UIContextualAction *action, UIView *view, void (^completionHandler)(BOOL)) {
            [[DownloadManager shared] cancelItem:item];
            completionHandler(YES);
        }];
        return [UISwipeActionsConfiguration configurationWithActions:@[cancel]];
    }

    NSURL *url = self.files[indexPath.row][@"url"];
    UIContextualAction *delete = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive
                                                                         title:@"Sil"
                                                                       handler:^(UIContextualAction *action, UIView *view, void (^completionHandler)(BOOL)) {
        [[DownloadManager shared] deleteFileAtURL:url];
        completionHandler(YES);
    }];
    return [UISwipeActionsConfiguration configurationWithActions:@[delete]];
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView leadingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section != 1) return nil;

    NSURL *url = self.files[indexPath.row][@"url"];
    UIContextualAction *share = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleNormal
                                                                        title:@"Paylaş"
                                                                      handler:^(UIContextualAction *action, UIView *view, void (^completionHandler)(BOOL)) {
        [self shareFileAtURL:url fromIndexPath:indexPath];
        completionHandler(YES);
    }];
    share.backgroundColor = self.view.tintColor;
    return [UISwipeActionsConfiguration configurationWithActions:@[share]];
}

#pragma mark - QLPreviewControllerDataSource

- (NSInteger)numberOfPreviewItemsInPreviewController:(QLPreviewController *)controller {
    return self.previewURL ? 1 : 0;
}

- (id<QLPreviewItem>)previewController:(QLPreviewController *)controller previewItemAtIndex:(NSInteger)index {
    return (id<QLPreviewItem>)self.previewURL;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

@end
