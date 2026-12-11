#import "AIChatViewController.h"
#import "AILogoView.h"
#import "OsHereAI.h"
#import "UIStyle.h"

#pragma mark - Baloncuk hücresi

@interface AIBubbleCell : UITableViewCell
@property (nonatomic, strong) UIView *bubble;
@property (nonatomic, strong) UILabel *messageLabel;
@property (nonatomic, strong) NSLayoutConstraint *leftConstraint;
@property (nonatomic, strong) NSLayoutConstraint *rightConstraint;
@property (nonatomic, strong) NSLayoutConstraint *centerConstraint;
- (void)configureWithRole:(NSString *)role text:(NSString *)text tint:(UIColor *)tint;
@end

@implementation AIBubbleCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        self.backgroundColor = [UIColor clearColor];

        _bubble = [[UIView alloc] init];
        _bubble.translatesAutoresizingMaskIntoConstraints = NO;
        _bubble.layer.cornerRadius = 16.0;
        [self.contentView addSubview:_bubble];

        _messageLabel = [[UILabel alloc] init];
        _messageLabel.translatesAutoresizingMaskIntoConstraints = NO;
        _messageLabel.numberOfLines = 0;
        _messageLabel.font = [UIFont systemFontOfSize:16];
        [_bubble addSubview:_messageLabel];

        _leftConstraint = [_bubble.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:12];
        _rightConstraint = [_bubble.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-12];
        _centerConstraint = [_bubble.centerXAnchor constraintEqualToAnchor:self.contentView.centerXAnchor];

        [NSLayoutConstraint activateConstraints:@[
            [_bubble.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:4],
            [_bubble.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-4],
            [_bubble.widthAnchor constraintLessThanOrEqualToAnchor:self.contentView.widthAnchor multiplier:0.82],

            [_messageLabel.topAnchor constraintEqualToAnchor:_bubble.topAnchor constant:9],
            [_messageLabel.bottomAnchor constraintEqualToAnchor:_bubble.bottomAnchor constant:-9],
            [_messageLabel.leadingAnchor constraintEqualToAnchor:_bubble.leadingAnchor constant:13],
            [_messageLabel.trailingAnchor constraintEqualToAnchor:_bubble.trailingAnchor constant:-13]
        ]];
    }
    return self;
}

- (void)configureWithRole:(NSString *)role text:(NSString *)text tint:(UIColor *)tint {
    self.leftConstraint.active = NO;
    self.rightConstraint.active = NO;
    self.centerConstraint.active = NO;
    self.messageLabel.text = text;
    self.messageLabel.textAlignment = NSTextAlignmentNatural;

    if ([role isEqualToString:@"user"]) {
        self.rightConstraint.active = YES;
        self.bubble.backgroundColor = tint;
        self.messageLabel.textColor = [UIColor whiteColor];
        self.messageLabel.font = [UIFont systemFontOfSize:16];
    } else if ([role isEqualToString:@"ai"]) {
        self.leftConstraint.active = YES;
        self.bubble.backgroundColor = [UIColor secondarySystemBackgroundColor];
        self.messageLabel.textColor = [UIColor labelColor];
        self.messageLabel.font = [UIFont systemFontOfSize:16];
    } else if ([role isEqualToString:@"typing"]) {
        self.leftConstraint.active = YES;
        self.bubble.backgroundColor = [UIColor secondarySystemBackgroundColor];
        self.messageLabel.textColor = [UIColor secondaryLabelColor];
        self.messageLabel.font = [UIFont italicSystemFontOfSize:15];
    } else {
        // "system" ve "error": ortada, baloncuksuz küçük not
        self.centerConstraint.active = YES;
        self.bubble.backgroundColor = [UIColor clearColor];
        self.messageLabel.textAlignment = NSTextAlignmentCenter;
        self.messageLabel.font = [UIFont italicSystemFontOfSize:12];
        self.messageLabel.textColor = [role isEqualToString:@"error"] ? [UIColor systemRedColor] : [UIColor tertiaryLabelColor];
    }
}

@end

#pragma mark - Sohbet ekranı

@interface AIChatViewController () <UITableViewDataSource, UITableViewDelegate, UITextFieldDelegate>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UITextField *inputField;
@property (nonatomic, strong) UIButton *sendButton;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) UILabel *emptyLabel;
@property (nonatomic, strong) NSArray<AIMessage *> *rows;
@end

@implementation AIChatViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor systemBackgroundColor];
    if ([OsmanStyle usesDarkChrome]) {
        self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    }

    [self setupNavigation];
    [self setupViews];

    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:self selector:@selector(refresh) name:OsHereAIMessagesDidChangeNotification object:nil];
    [center addObserver:self selector:@selector(refreshStatus) name:OsHereAIStateDidChangeNotification object:nil];

    [[OsHereAI shared] wakeUpIfNeeded];
    [self refresh];
    [self refreshStatus];
}

- (void)setupNavigation {
    AILogoView *logo = [[AILogoView alloc] initWithFrame:CGRectMake(0, 0, 28, 28)];
    [logo.widthAnchor constraintEqualToConstant:28].active = YES;
    [logo.heightAnchor constraintEqualToConstant:28].active = YES;

    UILabel *title = [[UILabel alloc] init];
    title.text = @"OsHere Ai";
    title.font = [UIFont systemFontOfSize:16 weight:UIFontWeightBold];

    self.statusLabel = [[UILabel alloc] init];
    self.statusLabel.font = [UIFont systemFontOfSize:11];
    self.statusLabel.textColor = [UIColor secondaryLabelColor];

    UIStackView *texts = [[UIStackView alloc] initWithArrangedSubviews:@[title, self.statusLabel]];
    texts.axis = UILayoutConstraintAxisVertical;
    texts.alignment = UIStackViewAlignmentLeading;

    UIStackView *titleView = [[UIStackView alloc] initWithArrangedSubviews:@[logo, texts]];
    titleView.axis = UILayoutConstraintAxisHorizontal;
    titleView.spacing = 8;
    titleView.alignment = UIStackViewAlignmentCenter;
    self.navigationItem.titleView = titleView;

    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Kapat"
                                                                             style:UIBarButtonItemStylePlain
                                                                            target:self
                                                                            action:@selector(closeTapped)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Temizle"
                                                                              style:UIBarButtonItemStylePlain
                                                                             target:self
                                                                             action:@selector(clearTapped)];
}

- (void)setupViews {
    self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    self.tableView.translatesAutoresizingMaskIntoConstraints = NO;
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.tableView.allowsSelection = NO;
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 52;
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeInteractive;
    [self.tableView registerClass:[AIBubbleCell class] forCellReuseIdentifier:@"AIBubble"];
    [self.view addSubview:self.tableView];

    self.emptyLabel = [[UILabel alloc] init];
    self.emptyLabel.text = @"Merhaba! Ben OsHere Ai.\nBir şey yazarak sohbet başlat. Arama yaptığında da yorum yapabilirim.";
    self.emptyLabel.numberOfLines = 0;
    self.emptyLabel.textAlignment = NSTextAlignmentCenter;
    self.emptyLabel.textColor = [UIColor secondaryLabelColor];
    self.emptyLabel.font = [UIFont systemFontOfSize:15];

    // Mesaj yazma çubuğu (klavyeyle birlikte yükselir)
    UIView *bar = [[UIView alloc] init];
    bar.translatesAutoresizingMaskIntoConstraints = NO;
    bar.backgroundColor = [UIColor secondarySystemBackgroundColor];
    [self.view addSubview:bar];

    self.inputField = [[UITextField alloc] init];
    self.inputField.translatesAutoresizingMaskIntoConstraints = NO;
    self.inputField.placeholder = @"OsHere Ai'ya yaz…";
    self.inputField.backgroundColor = [UIColor tertiarySystemBackgroundColor];
    self.inputField.layer.cornerRadius = 18.0;
    self.inputField.returnKeyType = UIReturnKeySend;
    self.inputField.delegate = self;
    self.inputField.leftView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 14, 36)];
    self.inputField.leftViewMode = UITextFieldViewModeAlways;
    [bar addSubview:self.inputField];

    self.sendButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.sendButton.translatesAutoresizingMaskIntoConstraints = NO;
    UIImageSymbolConfiguration *symbolConfig = [UIImageSymbolConfiguration configurationWithPointSize:30];
    [self.sendButton setImage:[UIImage systemImageNamed:@"arrow.up.circle.fill" withConfiguration:symbolConfig]
                     forState:UIControlStateNormal];
    [self.sendButton addTarget:self action:@selector(sendTapped) forControlEvents:UIControlEventTouchUpInside];
    [bar addSubview:self.sendButton];

    [NSLayoutConstraint activateConstraints:@[
        [self.tableView.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [self.tableView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.tableView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.tableView.bottomAnchor constraintEqualToAnchor:bar.topAnchor],

        [bar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [bar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [bar.bottomAnchor constraintEqualToAnchor:self.view.keyboardLayoutGuide.topAnchor],
        [bar.heightAnchor constraintEqualToConstant:56],

        [self.inputField.leadingAnchor constraintEqualToAnchor:bar.leadingAnchor constant:12],
        [self.inputField.centerYAnchor constraintEqualToAnchor:bar.centerYAnchor],
        [self.inputField.heightAnchor constraintEqualToConstant:38],
        [self.inputField.trailingAnchor constraintEqualToAnchor:self.sendButton.leadingAnchor constant:-8],

        [self.sendButton.trailingAnchor constraintEqualToAnchor:bar.trailingAnchor constant:-10],
        [self.sendButton.centerYAnchor constraintEqualToAnchor:bar.centerYAnchor],
        [self.sendButton.widthAnchor constraintEqualToConstant:36],
        [self.sendButton.heightAnchor constraintEqualToConstant:36]
    ]];
}

#pragma mark - Güncelleme

- (void)refreshStatus {
    OsHereAI *ai = [OsHereAI shared];
    self.statusLabel.text = [ai stateDescription];
    UIColor *color = (ai.state == OsHereAIStateOnline) ? [UIColor systemGreenColor] : [UIColor secondaryLabelColor];
    self.statusLabel.textColor = color;
}

- (void)refresh {
    OsHereAI *ai = [OsHereAI shared];
    self.rows = ai.messages;
    self.tableView.backgroundView = (self.rows.count == 0 && !ai.thinking) ? self.emptyLabel : nil;
    [self.tableView reloadData];
    [self scrollToBottom];
}

- (void)scrollToBottom {
    NSInteger count = [self.tableView numberOfRowsInSection:0];
    if (count == 0) return;
    NSIndexPath *last = [NSIndexPath indexPathForRow:count - 1 inSection:0];
    [self.tableView scrollToRowAtIndexPath:last atScrollPosition:UITableViewScrollPositionBottom animated:YES];
}

#pragma mark - Eylemler

- (void)closeTapped {
    [self.inputField resignFirstResponder];
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)clearTapped {
    [[OsHereAI shared] clearConversation];
}

- (void)sendTapped {
    NSString *text = self.inputField.text;
    if ([text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].length == 0) return;
    self.inputField.text = @"";
    [[OsHereAI shared] sendUserMessage:text];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [self sendTapped];
    return NO;
}

#pragma mark - UITableViewDataSource

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.rows.count + ([OsHereAI shared].thinking ? 1 : 0);
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    AIBubbleCell *cell = [tableView dequeueReusableCellWithIdentifier:@"AIBubble" forIndexPath:indexPath];
    if (indexPath.row >= (NSInteger)self.rows.count) {
        [cell configureWithRole:@"typing" text:@"yazıyor…" tint:self.view.tintColor];
    } else {
        AIMessage *message = self.rows[indexPath.row];
        [cell configureWithRole:message.role text:message.text tint:self.view.tintColor];
    }
    return cell;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

@end
