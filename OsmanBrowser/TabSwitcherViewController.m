#import "TabSwitcherViewController.h"
#import "UIStyle.h"

#pragma mark - Sekme kartı

@interface TabCardCell : UICollectionViewCell
@property (nonatomic, strong) UIImageView *thumbView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UIButton *closeButton;
@property (nonatomic, strong) UILabel *badgeLabel;
@property (nonatomic, copy) void (^onClose)(void);
@end

@implementation TabCardCell

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.contentView.backgroundColor = [UIColor secondarySystemBackgroundColor];
        self.contentView.layer.cornerRadius = 14.0;
        self.contentView.clipsToBounds = YES;

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
        _titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
        _titleLabel.numberOfLines = 1;
        [self.contentView addSubview:_titleLabel];

        _closeButton = [UIButton buttonWithType:UIButtonTypeSystem];
        _closeButton.translatesAutoresizingMaskIntoConstraints = NO;
        [_closeButton setImage:[UIImage systemImageNamed:@"xmark.circle.fill"] forState:UIControlStateNormal];
        _closeButton.tintColor = [UIColor secondaryLabelColor];
        [_closeButton addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];
        [self.contentView addSubview:_closeButton];

        _thumbView = [[UIImageView alloc] init];
        _thumbView.translatesAutoresizingMaskIntoConstraints = NO;
        _thumbView.contentMode = UIViewContentModeScaleAspectFill;
        _thumbView.clipsToBounds = YES;
        _thumbView.backgroundColor = [UIColor tertiarySystemBackgroundColor];
        [self.contentView addSubview:_thumbView];

        _badgeLabel = [[UILabel alloc] init];
        _badgeLabel.translatesAutoresizingMaskIntoConstraints = NO;
        _badgeLabel.text = @" GİZLİ ";
        _badgeLabel.font = [UIFont systemFontOfSize:10 weight:UIFontWeightBold];
        _badgeLabel.textColor = [UIColor whiteColor];
        _badgeLabel.backgroundColor = [UIColor colorWithRed:0.45 green:0.25 blue:0.75 alpha:1.0];
        _badgeLabel.layer.cornerRadius = 4.0;
        _badgeLabel.clipsToBounds = YES;
        _badgeLabel.hidden = YES;
        [self.contentView addSubview:_badgeLabel];

        [NSLayoutConstraint activateConstraints:@[
            [_titleLabel.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:10],
            [_titleLabel.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:4],
            [_titleLabel.heightAnchor constraintEqualToConstant:28],
            [_titleLabel.trailingAnchor constraintEqualToAnchor:_closeButton.leadingAnchor constant:-4],

            [_closeButton.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-4],
            [_closeButton.centerYAnchor constraintEqualToAnchor:_titleLabel.centerYAnchor],
            [_closeButton.widthAnchor constraintEqualToConstant:28],
            [_closeButton.heightAnchor constraintEqualToConstant:28],

            [_thumbView.topAnchor constraintEqualToAnchor:_titleLabel.bottomAnchor constant:2],
            [_thumbView.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor],
            [_thumbView.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor],
            [_thumbView.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor],

            [_badgeLabel.leadingAnchor constraintEqualToAnchor:_thumbView.leadingAnchor constant:8],
            [_badgeLabel.bottomAnchor constraintEqualToAnchor:_thumbView.bottomAnchor constant:-8]
        ]];
    }
    return self;
}

- (void)closeTapped {
    if (self.onClose) self.onClose();
}

- (void)prepareForReuse {
    [super prepareForReuse];
    self.onClose = nil;
    self.thumbView.image = nil;
}

@end

#pragma mark - Sekme değiştirici

@interface TabSwitcherViewController () <UICollectionViewDataSource, UICollectionViewDelegateFlowLayout>
@property (nonatomic, strong) UICollectionView *collectionView;
@property (nonatomic, strong) UILabel *headerLabel;
@property (nonatomic, strong) NSArray<BrowserTab *> *tabs;
@property (nonatomic, assign) NSInteger selectedIndex;
@end

@implementation TabSwitcherViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor systemBackgroundColor];
    if ([OsmanStyle usesDarkChrome]) {
        self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    }

    // Başlık
    self.headerLabel = [[UILabel alloc] init];
    self.headerLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.headerLabel.font = [UIFont systemFontOfSize:20 weight:UIFontWeightBold];
    self.headerLabel.textAlignment = NSTextAlignmentCenter;
    [self.view addSubview:self.headerLabel];

    // Alt buton çubuğu
    UIButton *newButton = [self barButtonWithTitle:@"Yeni Sekme" imageName:@"plus.square" action:@selector(newTabTapped)];
    UIButton *privateButton = [self barButtonWithTitle:@"Gizli Sekme" imageName:@"eye.slash" action:@selector(newPrivateTabTapped)];
    UIButton *doneButton = [self barButtonWithTitle:@"Bitti" imageName:nil action:@selector(doneTapped)];
    doneButton.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightBold];

    UIStackView *bar = [[UIStackView alloc] initWithArrangedSubviews:@[newButton, privateButton, doneButton]];
    bar.translatesAutoresizingMaskIntoConstraints = NO;
    bar.axis = UILayoutConstraintAxisHorizontal;
    bar.distribution = UIStackViewDistributionEqualSpacing;
    bar.alignment = UIStackViewAlignmentCenter;
    [self.view addSubview:bar];

    // Kart ızgarası
    UICollectionViewFlowLayout *layout = [[UICollectionViewFlowLayout alloc] init];
    layout.minimumInteritemSpacing = 14;
    layout.minimumLineSpacing = 14;
    layout.sectionInset = UIEdgeInsetsMake(12, 16, 16, 16);

    self.collectionView = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:layout];
    self.collectionView.translatesAutoresizingMaskIntoConstraints = NO;
    self.collectionView.backgroundColor = [UIColor clearColor];
    self.collectionView.dataSource = self;
    self.collectionView.delegate = self;
    [self.collectionView registerClass:[TabCardCell class] forCellWithReuseIdentifier:@"TabCard"];
    [self.view addSubview:self.collectionView];

    [NSLayoutConstraint activateConstraints:@[
        [self.headerLabel.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:12],
        [self.headerLabel.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16],
        [self.headerLabel.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],

        [bar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:24],
        [bar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-24],
        [bar.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-10],
        [bar.heightAnchor constraintEqualToConstant:44],

        [self.collectionView.topAnchor constraintEqualToAnchor:self.headerLabel.bottomAnchor constant:4],
        [self.collectionView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.collectionView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.collectionView.bottomAnchor constraintEqualToAnchor:bar.topAnchor constant:-4]
    ]];

    [self reloadFromDelegate];
}

- (UIButton *)barButtonWithTitle:(NSString *)title imageName:(NSString *)imageName action:(SEL)action {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:[NSString stringWithFormat:@" %@", title] forState:UIControlStateNormal];
    if (imageName) {
        [button setImage:[UIImage systemImageNamed:imageName] forState:UIControlStateNormal];
    }
    button.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    return [OsmanStyle orientationMask];
}

- (void)reloadFromDelegate {
    self.tabs = [self.delegate tabsForSwitcher] ?: @[];
    self.selectedIndex = [self.delegate selectedTabIndexForSwitcher];
    self.headerLabel.text = [NSString stringWithFormat:@"%lu Sekme", (unsigned long)self.tabs.count];
    [self.collectionView reloadData];
}

#pragma mark - Eylemler

- (void)doneTapped {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)newTabTapped {
    id<TabSwitcherDelegate> delegate = self.delegate;
    [self dismissViewControllerAnimated:YES completion:^{
        [delegate tabSwitcherDidRequestNewTabPrivate:NO];
    }];
}

- (void)newPrivateTabTapped {
    id<TabSwitcherDelegate> delegate = self.delegate;
    [self dismissViewControllerAnimated:YES completion:^{
        [delegate tabSwitcherDidRequestNewTabPrivate:YES];
    }];
}

- (void)closeTabAtIndex:(NSInteger)index {
    [self.delegate tabSwitcherDidCloseTabAtIndex:index];
    [self reloadFromDelegate];
}

#pragma mark - UICollectionViewDataSource

- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section {
    return self.tabs.count;
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath {
    TabCardCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"TabCard" forIndexPath:indexPath];
    BrowserTab *tab = self.tabs[indexPath.item];

    BOOL hideContent = NO;
    if (tab.isPrivate && [self.delegate respondsToSelector:@selector(tabSwitcherShouldHidePrivateContent)]) {
        hideContent = [self.delegate tabSwitcherShouldHidePrivateContent];
    }
    cell.titleLabel.text = hideContent ? @"Gizli Sekme" : [tab displayTitle];
    cell.thumbView.image = hideContent ? nil : tab.thumbnail;
    cell.badgeLabel.hidden = !tab.isPrivate;
    cell.contentView.backgroundColor = tab.isPrivate
        ? [OsmanStyle privateBackgroundColor]
        : [UIColor secondarySystemBackgroundColor];
    cell.titleLabel.textColor = tab.isPrivate ? [UIColor whiteColor] : [UIColor labelColor];

    BOOL selected = (indexPath.item == self.selectedIndex);
    cell.contentView.layer.borderWidth = selected ? 3.0 : 0.0;
    cell.contentView.layer.borderColor = self.view.tintColor.CGColor;

    __weak typeof(self) weakSelf = self;
    __weak typeof(collectionView) weakCollection = collectionView;
    __weak typeof(cell) weakCell = cell;
    cell.onClose = ^{
        NSIndexPath *current = [weakCollection indexPathForCell:weakCell];
        if (current) [weakSelf closeTabAtIndex:current.item];
    };
    return cell;
}

#pragma mark - UICollectionViewDelegateFlowLayout

- (CGSize)collectionView:(UICollectionView *)collectionView layout:(UICollectionViewLayout *)collectionViewLayout sizeForItemAtIndexPath:(NSIndexPath *)indexPath {
    CGFloat width = floor((collectionView.bounds.size.width - 16 * 2 - 14) / 2.0);
    return CGSizeMake(MAX(width, 100), MAX(width, 100) * 1.35);
}

- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
    NSInteger index = indexPath.item;
    id<TabSwitcherDelegate> delegate = self.delegate;
    [self dismissViewControllerAnimated:YES completion:^{
        [delegate tabSwitcherDidSelectTabAtIndex:index];
    }];
}

@end
