// Tab Gần đây: 10 số tự chọn (2 hàng × 5), bộ lọc, danh sách cuộc gọi, thống kê tháng.

#import "RecentsViewController.h"
#import "QDStore.h"
#import "PhoneUtils.h"
#import "QDSettings.h"
#import "CallDetailViewController.h"
#import <ContactsUI/ContactsUI.h>

static NSString *const kFavKey = @"favorites";
static NSString *const kMergeKey = @"mergeByNumber";
static const NSInteger kFavCount = 10;

static UIColor *hexColor(uint32_t v) {
    return [UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0 green:((v >> 8) & 0xFF) / 255.0 blue:(v & 0xFF) / 255.0 alpha:1];
}

static UIColor *colorForCall(QDCall *c) {
    switch (c.kind) {
        case QDCallMissed:    return UIColor.systemRedColor;
        case QDCallIn:        return UIColor.systemGreenColor;
        case QDCallOut:       return UIColor.systemBlueColor;
        case QDCallCancelled: return UIColor.systemBlueColor;     // gọi đi không bắt máy = màu gọi đi
    }
    return UIColor.labelColor;
}

static NSString *initialsFor(NSString *name) {
    if (!name.length) return @"?";
    if ([name rangeOfCharacterFromSet:NSCharacterSet.letterCharacterSet].location == NSNotFound)
        return [QDNormalizeVN(name) substringToIndex:MIN(2, QDNormalizeVN(name).length)];
    NSMutableString *ini = [NSMutableString string];
    for (NSString *part in [name componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceCharacterSet]) {
        if (part.length && ini.length < 2)
            [ini appendString:[[part substringWithRange:[part rangeOfComposedCharacterSequenceAtIndex:0]] uppercaseString]];
    }
    return ini.length ? ini : @"?";
}

static NSString *foldVN(NSString *s) {
    s = [s stringByReplacingOccurrencesOfString:@"Đ" withString:@"D"];
    s = [s stringByReplacingOccurrencesOfString:@"đ" withString:@"d"];
    return [[s stringByFoldingWithOptions:NSDiacriticInsensitiveSearch locale:nil] lowercaseString];
}

#pragma mark - Ô số tự chọn

@interface QDFavSlot : UIControl
@property (nonatomic, strong) UILabel *circle;
@property (nonatomic, strong) UILabel *nameLabel;
@end

@implementation QDFavSlot
- (instancetype)init {
    if ((self = [super init])) {
        _circle = [UILabel new];
        _circle.textAlignment = NSTextAlignmentCenter;
        _circle.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
        _circle.layer.cornerRadius = 23;
        _circle.layer.masksToBounds = YES;
        _circle.layer.borderWidth = 2;
        _circle.translatesAutoresizingMaskIntoConstraints = NO;
        _nameLabel = [UILabel new];
        _nameLabel.font = [UIFont systemFontOfSize:11];
        _nameLabel.textAlignment = NSTextAlignmentCenter;
        _nameLabel.textColor = UIColor.secondaryLabelColor;
        _nameLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _nameLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_circle];
        [self addSubview:_nameLabel];
        [NSLayoutConstraint activateConstraints:@[
            [_circle.topAnchor constraintEqualToAnchor:self.topAnchor],
            [_circle.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
            [_circle.widthAnchor constraintEqualToConstant:46],
            [_circle.heightAnchor constraintEqualToConstant:46],
            [_nameLabel.topAnchor constraintEqualToAnchor:_circle.bottomAnchor constant:4],
            [_nameLabel.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [_nameLabel.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
            [_nameLabel.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
        ]];
    }
    return self;
}
- (void)setHighlighted:(BOOL)h {
    [super setHighlighted:h];
    self.alpha = h ? 0.5 : 1;
}
@end

#pragma mark - Ô cuộc gọi

@interface QDCallCell : UITableViewCell
@property (nonatomic, strong) UIView *dot;
@property (nonatomic, strong) UILabel *title;
@property (nonatomic, strong) UILabel *sub;
@property (nonatomic, strong) UILabel *time;
@property (nonatomic, strong) UILabel *detail;
@end

@implementation QDCallCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)rid {
    if ((self = [super initWithStyle:style reuseIdentifier:rid])) {
        _dot = [UIView new];
        _dot.layer.cornerRadius = 4.5;
        _title = [UILabel new];
        _title.font = [UIFont systemFontOfSize:17 weight:UIFontWeightMedium];
        _sub = [UILabel new];
        _sub.font = [UIFont systemFontOfSize:13];
        _sub.textColor = UIColor.secondaryLabelColor;
        _time = [UILabel new];
        _time.font = [UIFont monospacedDigitSystemFontOfSize:14 weight:UIFontWeightRegular];
        _time.textColor = UIColor.secondaryLabelColor;
        _time.textAlignment = NSTextAlignmentRight;
        _detail = [UILabel new];
        _detail.font = [UIFont systemFontOfSize:13];
        _detail.textColor = UIColor.secondaryLabelColor;
        _detail.textAlignment = NSTextAlignmentRight;
        for (UIView *v in @[_dot, _title, _sub, _time, _detail]) {
            v.translatesAutoresizingMaskIntoConstraints = NO;
            [self.contentView addSubview:v];
        }
        [_time setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [_detail setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        UILayoutGuide *m = self.contentView.layoutMarginsGuide;
        [NSLayoutConstraint activateConstraints:@[
            [_dot.leadingAnchor constraintEqualToAnchor:m.leadingAnchor],
            [_dot.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor],
            [_dot.widthAnchor constraintEqualToConstant:9],
            [_dot.heightAnchor constraintEqualToConstant:9],
            [_title.leadingAnchor constraintEqualToAnchor:_dot.trailingAnchor constant:12],
            [_title.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:9],
            [_title.trailingAnchor constraintLessThanOrEqualToAnchor:_time.leadingAnchor constant:-8],
            [_sub.leadingAnchor constraintEqualToAnchor:_title.leadingAnchor],
            [_sub.topAnchor constraintEqualToAnchor:_title.bottomAnchor constant:2],
            [_sub.trailingAnchor constraintLessThanOrEqualToAnchor:_detail.leadingAnchor constant:-8],
            [_time.trailingAnchor constraintEqualToAnchor:m.trailingAnchor],
            [_time.firstBaselineAnchor constraintEqualToAnchor:_title.firstBaselineAnchor],
            [_detail.trailingAnchor constraintEqualToAnchor:m.trailingAnchor],
            [_detail.firstBaselineAnchor constraintEqualToAnchor:_sub.firstBaselineAnchor],
        ]];
    }
    return self;
}
@end

#pragma mark - Màn hình

@interface RecentsViewController () <UITableViewDataSource, UITableViewDelegate, UISearchResultsUpdating, CNContactPickerDelegate>
@property (nonatomic, strong) UITableView *table;
@property (nonatomic, strong) UISegmentedControl *filter;
@property (nonatomic, strong) NSArray<QDFavSlot *> *slots;
@property (nonatomic, strong) UILabel *statsLabel;
@property (nonatomic, strong) UISearchController *search;
@property (nonatomic, strong) NSArray<NSString *> *dayTitles;
@property (nonatomic, strong) NSArray<NSArray<QDCall *> *> *dayCalls;
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *favorites;
@property (nonatomic, assign) NSInteger pickingSlot;
@end

@implementation RecentsViewController

- (instancetype)init {
    if ((self = [super init])) {
        self.title = @"Gần đây";
        self.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"Gần đây"
                                                        image:[UIImage systemImageNamed:@"clock"]
                                                selectedImage:[UIImage systemImageNamed:@"clock.fill"]];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    [self loadFavorites];

    self.search = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.search.searchResultsUpdater = self;
    self.search.obscuresBackgroundDuringPresentation = NO;
    self.search.searchBar.placeholder = @"Tìm tên hoặc số";
    self.navigationItem.searchController = self.search;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    self.definesPresentationContext = YES;
    [self updateMergeButton];

    // 10 ô tự chọn: 2 hàng × 5
    NSMutableArray *slots = [NSMutableArray array];
    NSMutableArray *rows = [NSMutableArray array];
    for (NSInteger r = 0; r < 2; r++) {
        NSMutableArray *rowSlots = [NSMutableArray array];
        for (NSInteger c = 0; c < 5; c++) {
            QDFavSlot *s = [QDFavSlot new];
            s.tag = r * 5 + c;
            [s addTarget:self action:@selector(slotTapped:) forControlEvents:UIControlEventTouchUpInside];
            [s addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(slotLongPress:)]];
            [rowSlots addObject:s];
            [slots addObject:s];
        }
        UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:rowSlots];
        row.distribution = UIStackViewDistributionFillEqually;
        row.spacing = 6;
        [rows addObject:row];
    }
    self.slots = slots;
    UIStackView *grid = [[UIStackView alloc] initWithArrangedSubviews:rows];
    grid.axis = UILayoutConstraintAxisVertical;
    grid.spacing = 10;
    grid.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:grid];

    self.filter = [[UISegmentedControl alloc] initWithItems:@[@"Tất cả", @"Gọi đi", @"Gọi đến", @"Nhỡ", @"Qua app"]];
    self.filter.selectedSegmentIndex = 0;
    [self.filter addTarget:self action:@selector(rebuild) forControlEvents:UIControlEventValueChanged];
    self.filter.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.filter];

    self.table = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    self.table.dataSource = self;
    self.table.delegate = self;
    self.table.rowHeight = round(QDSettingRecentsFont() * 3.5);
    [self.table registerClass:QDCallCell.class forCellReuseIdentifier:@"call"];
    self.table.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.table];

    self.statsLabel = [UILabel new];
    self.statsLabel.font = [UIFont systemFontOfSize:12];
    self.statsLabel.textColor = UIColor.secondaryLabelColor;
    self.statsLabel.numberOfLines = 0;
    self.statsLabel.textAlignment = NSTextAlignmentCenter;
    self.statsLabel.translatesAutoresizingMaskIntoConstraints = NO;
    UIView *statsBar = [UIView new];
    statsBar.backgroundColor = UIColor.secondarySystemBackgroundColor;
    statsBar.translatesAutoresizingMaskIntoConstraints = NO;
    [statsBar addSubview:self.statsLabel];
    [self.view addSubview:statsBar];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [grid.topAnchor constraintEqualToAnchor:safe.topAnchor constant:8],
        [grid.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:12],
        [grid.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-12],
        [self.filter.topAnchor constraintEqualToAnchor:grid.bottomAnchor constant:12],
        [self.filter.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:12],
        [self.filter.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-12],
        [self.table.topAnchor constraintEqualToAnchor:self.filter.bottomAnchor constant:8],
        [self.table.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.table.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.table.bottomAnchor constraintEqualToAnchor:statsBar.topAnchor],
        [statsBar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [statsBar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [statsBar.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],
        [self.statsLabel.topAnchor constraintEqualToAnchor:statsBar.topAnchor constant:6],
        [self.statsLabel.bottomAnchor constraintEqualToAnchor:statsBar.bottomAnchor constant:-6],
        [self.statsLabel.leadingAnchor constraintEqualToAnchor:statsBar.leadingAnchor constant:16],
        [self.statsLabel.trailingAnchor constraintEqualToAnchor:statsBar.trailingAnchor constant:-16],
    ]];

    [self renderSlots];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(reloadData)
                                               name:UIApplicationDidBecomeActiveNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(fontChanged:)
                                               name:QDSettingsChangedNotification object:nil];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self loadFavorites];   // có thể vừa thêm từ tab Bàn phím
    [self reloadData];
}

- (void)fontChanged:(NSNotification *)n {
    if (!n.object || [n.object isEqual:@"set.historyLimit"]) [self reloadData];
    self.table.rowHeight = round(QDSettingRecentsFont() * 3.5);
    [self.table reloadData];
}

- (BOOL)merged { return [NSUserDefaults.standardUserDefaults boolForKey:kMergeKey]; }

- (void)updateMergeButton {
    BOOL m = [self merged];
    UIImage *img = [UIImage systemImageNamed:m ? @"square.stack.3d.up.fill" : @"square.stack.3d.up"];
    UIBarButtonItem *b = [[UIBarButtonItem alloc] initWithImage:img style:UIBarButtonItemStylePlain target:self action:@selector(toggleMerge)];
    b.tintColor = m ? UIColor.systemGreenColor : UIColor.secondaryLabelColor;
    b.accessibilityLabel = m ? @"Đang gộp theo số" : @"Gộp theo số";
    self.navigationItem.rightBarButtonItem = b;
    self.navigationItem.prompt = nil;
    self.navigationItem.title = m ? @"Gần đây · gộp theo số" : @"Gần đây";
}

- (void)toggleMerge {
    BOOL m = ![self merged];
    [NSUserDefaults.standardUserDefaults setBool:m forKey:kMergeKey];
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
    [self updateMergeButton];
    [self rebuild];
}

- (void)reloadData {
    [[QDStore shared] reloadWithCompletion:^{
        [self renderSlots];
        [self rebuild];
    }];
}

#pragma mark - Danh sách

- (BOOL)call:(QDCall *)c passesFilter:(NSInteger)f {
    switch (f) {
        case 1: return c.app == nil && (c.kind == QDCallOut || c.kind == QDCallCancelled);
        case 2: return c.app == nil && c.kind == QDCallIn;
        case 3: return c.kind == QDCallMissed;
        case 4: return c.app != nil;
        default: return YES;
    }
}

- (NSString *)dayTitleFor:(NSDate *)d {
    NSCalendar *cal = NSCalendar.currentCalendar;
    if ([cal isDateInToday:d]) return @"Hôm nay";
    if ([cal isDateInYesterday:d]) return @"Hôm qua";
    static NSDateFormatter *f;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        f = [NSDateFormatter new];
        f.locale = [NSLocale localeWithLocaleIdentifier:@"vi_VN"];
        f.dateFormat = @"EEEE, dd/MM";
    });
    NSString *s = [f stringFromDate:d];
    return s.length ? [[[s substringToIndex:1] uppercaseString] stringByAppendingString:[s substringFromIndex:1]] : s;
}

- (void)rebuild {
    QDStore *store = [QDStore shared];
    NSString *q = foldVN(self.search.searchBar.text ?: @"");
    q = [q stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    NSString *qDigits = QDNormalizeVN(q);

    NSMutableArray *titles = [NSMutableArray array];
    NSMutableArray *groups = [NSMutableArray array];
    for (QDCall *c in ([self merged] ? store.mergedCalls : store.calls)) {
        if (![self call:c passesFilter:self.filter.selectedSegmentIndex]) continue;
        if (q.length) {
            BOOL hit = (c.name && [foldVN(c.name) containsString:q]) || (qDigits.length >= 3 && [c.number containsString:qDigits]);
            if (!hit) continue;
        }
        NSString *t = [self dayTitleFor:c.date];
        if (![titles.lastObject isEqualToString:t]) {
            [titles addObject:t];
            [groups addObject:[NSMutableArray array]];
        }
        [groups.lastObject addObject:c];
    }
    self.dayTitles = titles;
    self.dayCalls = groups;
    [self.table reloadData];

    if (store.historyError && !store.calls.count) {
        UILabel *l = [UILabel new];
        l.text = store.historyError;
        l.numberOfLines = 0;
        l.textAlignment = NSTextAlignmentCenter;
        l.textColor = UIColor.secondaryLabelColor;
        self.table.backgroundView = l;
    } else if (!titles.count) {
        UILabel *l = [UILabel new];
        l.text = @"Không có cuộc gọi";
        l.textAlignment = NSTextAlignmentCenter;
        l.textColor = UIColor.secondaryLabelColor;
        self.table.backgroundView = l;
    } else {
        self.table.backgroundView = nil;
    }
    NSString *loaded = [NSString stringWithFormat:@"Đang hiển thị: %lu / %ld",
                        (unsigned long)store.rawCalls.count, (long)QDSettingHistoryLimit()];
    self.statsLabel.text = loaded;   // đã bỏ thống kê phút gọi đi theo yêu cầu
}

- (void)updateSearchResultsForSearchController:(UISearchController *)sc {
    [self rebuild];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return self.dayTitles.count; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return self.dayCalls[s].count; }
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s { return self.dayTitles[s]; }

- (QDCall *)callAt:(NSIndexPath *)ip { return self.dayCalls[ip.section][ip.row]; }

- (NSString *)displayNameFor:(QDCall *)c {
    if (c.name.length) return c.name;
    return c.number.length ? QDFormatNumber(c.number) : @"Số ẩn";
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    QDCallCell *cell = [tv dequeueReusableCellWithIdentifier:@"call" forIndexPath:ip];
    QDCall *c = [self callAt:ip];
    CGFloat fs = QDSettingRecentsFont();
    cell.title.font = [UIFont systemFontOfSize:fs weight:UIFontWeightMedium];
    cell.sub.font = [UIFont systemFontOfSize:round(fs * 0.76)];
    cell.time.font = [UIFont monospacedDigitSystemFontOfSize:round(fs * 0.82) weight:UIFontWeightRegular];
    cell.detail.font = [UIFont systemFontOfSize:round(fs * 0.76)];

    cell.dot.backgroundColor = colorForCall(c);
    NSString *title = [self displayNameFor:c];
    if (c.count > 1) title = [title stringByAppendingFormat:@" (%ld)", (long)c.count];
    cell.title.text = title;
    cell.title.textColor = colorForCall(c);   // tên/số cùng màu với chấm

    NSMutableArray *parts = [NSMutableArray array];
    if (c.name.length) [parts addObject:QDFormatNumber(c.number)];
    NSString *carrier = QDCarrierFor(c.number);
    if (carrier) [parts addObject:carrier];
    NSString *tag = QDLabelFor(c.number);
    if (tag) [parts addObject:[@"#" stringByAppendingString:tag]];
    // Số điện thoại ở dòng phụ cũng mang màu theo loại cuộc gọi
    NSString *subText = parts.count ? [parts componentsJoinedByString:@" · "] : @" ";
    NSMutableAttributedString *sub = [[NSMutableAttributedString alloc] initWithString:subText attributes:@{
        NSForegroundColorAttributeName: UIColor.secondaryLabelColor,
    }];
    if (c.name.length && c.number.length) {
        [sub addAttribute:NSForegroundColorAttributeName value:[colorForCall(c) colorWithAlphaComponent:0.85]
                    range:NSMakeRange(0, QDFormatNumber(c.number).length)];
    }
    cell.sub.attributedText = sub;

    // Ngày + giờ: 07/12 18:34 (khác năm thì thêm năm: 28/12/25 09:03)
    static NSDateFormatter *tfYear, *tfOld;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        tfYear = [NSDateFormatter new]; tfYear.dateFormat = @"dd/MM HH:mm";
        tfOld = [NSDateFormatter new];  tfOld.dateFormat = @"dd/MM/yy HH:mm";
    });
    NSCalendar *cal = NSCalendar.currentCalendar;
    BOOL sameYear = [cal component:NSCalendarUnitYear fromDate:c.date] == [cal component:NSCalendarUnitYear fromDate:NSDate.date];
    cell.time.text = [(sameYear ? tfYear : tfOld) stringFromDate:c.date];

    NSString *detail;
    switch (c.kind) {
        case QDCallMissed:    detail = @"Nhỡ"; break;
        case QDCallCancelled: detail = @"Không bắt máy"; break;
        default:              detail = QDDurationText(c.duration); break;
    }
    if ([self merged] && c.count > 1 && c.totalDuration > 0) detail = [NSString stringWithFormat:@"Tổng %@", QDDurationText(c.totalDuration)];
    cell.detail.text = c.app ? [NSString stringWithFormat:@"%@ · %@", c.app, detail] : detail;
    cell.accessoryType = UITableViewCellAccessoryDetailButton;
    cell.tintColor = UIColor.systemGreenColor;
    return cell;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    QDCall *c = [self callAt:ip];
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    [NSUserDefaults.standardUserDefaults setObject:c.number forKey:@"lastNumber"];
    QDDial(c.number);
}

- (void)tableView:(UITableView *)tv accessoryButtonTappedForRowWithIndexPath:(NSIndexPath *)ip {
    QDCall *c = [self callAt:ip];
    CallDetailViewController *d = [[CallDetailViewController alloc] initWithNumber:c.number name:c.name];
    __weak typeof(self) ws = self;
    d.onAddFavorite = ^(NSString *name, NSString *number) {
        [ws addFavoriteName:name number:number atSlot:-1];
        [ws.navigationController popViewControllerAnimated:YES];
    };
    [self.navigationController pushViewController:d animated:YES];
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)tv trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)ip {
    QDCall *c = [self callAt:ip];
    UIContextualAction *zalo = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleNormal title:@"Zalo"
        handler:^(UIContextualAction *a, UIView *v, void (^done)(BOOL)) { QDOpenZalo(c.number); done(YES); }];
    zalo.backgroundColor = hexColor(0x0068FF);
    UIContextualAction *remind = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleNormal title:@"Nhắc"
        handler:^(UIContextualAction *a, UIView *v, void (^done)(BOOL)) { [self askReminderFor:c]; done(YES); }];
    remind.backgroundColor = UIColor.systemOrangeColor;
    UIContextualAction *copy = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleNormal title:@"Chép"
        handler:^(UIContextualAction *a, UIView *v, void (^done)(BOOL)) {
            UIPasteboard.generalPasteboard.string = c.number;
            done(YES);
        }];
    copy.backgroundColor = UIColor.systemGrayColor;
    UISwipeActionsConfiguration *cfg = [UISwipeActionsConfiguration configurationWithActions:@[zalo, remind, copy]];
    cfg.performsFirstActionWithFullSwipe = NO;
    return cfg;
}

- (UIContextMenuConfiguration *)tableView:(UITableView *)tv contextMenuConfigurationForRowAtIndexPath:(NSIndexPath *)ip point:(CGPoint)point {
    QDCall *c = [self callAt:ip];
    return [UIContextMenuConfiguration configurationWithIdentifier:nil previewProvider:nil actionProvider:^UIMenu *(NSArray *s) {
        UIAction *call = [UIAction actionWithTitle:@"Gọi" image:[UIImage systemImageNamed:@"phone"] identifier:nil handler:^(UIAction *a) { QDDial(c.number); }];
        UIAction *zalo = [UIAction actionWithTitle:@"Tìm trên Zalo" image:[UIImage systemImageNamed:@"bubble.left"] identifier:nil handler:^(UIAction *a) { QDOpenZalo(c.number); }];
        UIAction *copy = [UIAction actionWithTitle:@"Sao chép số" image:[UIImage systemImageNamed:@"doc.on.doc"] identifier:nil handler:^(UIAction *a) {
            UIPasteboard.generalPasteboard.string = c.number;
        }];
        UIAction *remind = [UIAction actionWithTitle:@"Nhắc gọi lại" image:[UIImage systemImageNamed:@"alarm"] identifier:nil handler:^(UIAction *a) { [self askReminderFor:c]; }];
        UIAction *fav = [UIAction actionWithTitle:@"Thêm vào 10 số" image:[UIImage systemImageNamed:@"star"] identifier:nil handler:^(UIAction *a) {
            [self addFavoriteName:c.name.length ? c.name : c.number number:c.number atSlot:-1];
        }];
        UIAction *label = [UIAction actionWithTitle:@"Gắn nhãn" image:[UIImage systemImageNamed:@"tag"] identifier:nil handler:^(UIAction *a) {
            QDAskLabel(self, c.number, ^{ [self.table reloadData]; });
        }];
        UIAction *info = [UIAction actionWithTitle:@"Thông tin" image:[UIImage systemImageNamed:@"info.circle"] identifier:nil handler:^(UIAction *a) {
            [self tableView:tv accessoryButtonTappedForRowWithIndexPath:ip];
        }];
        return [UIMenu menuWithTitle:[self displayNameFor:c] children:@[call, zalo, copy, label, remind, fav, info]];
    }];
}

#pragma mark - Nhắc gọi lại

- (void)askReminderFor:(QDCall *)c {
    QDAskReminder(self, c.number, [self displayNameFor:c], self.view);
}

- (void)flash:(NSString *)msg {
    QDFlash(self, msg);
}

#pragma mark - 10 số tự chọn

- (void)loadFavorites {
    NSArray *saved = [NSUserDefaults.standardUserDefaults arrayForKey:kFavKey];
    self.favorites = [NSMutableArray array];
    for (NSInteger i = 0; i < kFavCount; i++) {
        id e = i < (NSInteger)saved.count ? saved[i] : nil;
        [self.favorites addObject:[e isKindOfClass:NSDictionary.class] ? e : @{}];
    }
}

- (void)saveFavorites {
    [NSUserDefaults.standardUserDefaults setObject:self.favorites forKey:kFavKey];
    [self renderSlots];
}

- (void)renderSlots {
    for (QDFavSlot *s in self.slots) {
        NSDictionary *f = self.favorites[s.tag];
        NSString *number = f[@"number"];
        if (number.length) {
            NSString *name = f[@"name"];
            if (!name.length) name = [[QDStore shared] nameForNumber:number] ?: QDFormatNumber(number);
            s.circle.text = initialsFor(name);
            s.circle.textColor = UIColor.whiteColor;
            s.circle.backgroundColor = [UIColor colorWithWhite:0.28 alpha:1];
            s.circle.layer.borderColor = UIColor.systemGreenColor.CGColor;
            s.circle.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
            s.nameLabel.text = name;
            s.nameLabel.textColor = UIColor.labelColor;
        } else {
            s.circle.text = @"+";
            s.circle.textColor = UIColor.secondaryLabelColor;
            s.circle.backgroundColor = UIColor.clearColor;
            s.circle.layer.borderColor = [UIColor colorWithWhite:0.4 alpha:1].CGColor;
            s.circle.font = [UIFont systemFontOfSize:22 weight:UIFontWeightLight];
            s.nameLabel.text = @"Thêm";
            s.nameLabel.textColor = UIColor.secondaryLabelColor;
        }
    }
}

- (void)slotTapped:(QDFavSlot *)s {
    NSDictionary *f = self.favorites[s.tag];
    NSString *number = f[@"number"];
    if (number.length) {
        [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
        [NSUserDefaults.standardUserDefaults setObject:number forKey:@"lastNumber"];
        QDDial(number);
    } else {
        [self chooseForSlot:s.tag source:s];
    }
}

- (void)slotLongPress:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    QDFavSlot *s = (QDFavSlot *)g.view;
    NSInteger i = s.tag;
    NSDictionary *f = self.favorites[i];
    if (![f[@"number"] length]) { [self chooseForSlot:i source:s]; return; }
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];

    UIAlertController *a = [UIAlertController alertControllerWithTitle:s.nameLabel.text message:QDFormatNumber(f[@"number"])
                                                        preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:@"Tìm trên Zalo" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { QDOpenZalo(f[@"number"]); }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Đổi người" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [self chooseForSlot:i source:s]; }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Đổi tên hiển thị" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [self renameSlot:i]; }]];
    if (i > 0) [a addAction:[UIAlertAction actionWithTitle:@"Chuyển sang trái" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        [self.favorites exchangeObjectAtIndex:i withObjectAtIndex:i - 1];
        [self saveFavorites];
    }]];
    if (i < kFavCount - 1) [a addAction:[UIAlertAction actionWithTitle:@"Chuyển sang phải" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        [self.favorites exchangeObjectAtIndex:i withObjectAtIndex:i + 1];
        [self saveFavorites];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Xoá khỏi ô" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) {
        self.favorites[i] = @{};
        [self saveFavorites];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = s;
    a.popoverPresentationController.sourceRect = s.bounds;
    [self presentViewController:a animated:YES completion:nil];
}

- (void)chooseForSlot:(NSInteger)i source:(UIView *)source {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"Ô số %ld", (long)i + 1] message:nil
                                                        preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:@"Chọn từ danh bạ" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        self.pickingSlot = i;
        CNContactPickerViewController *p = [CNContactPickerViewController new];
        p.delegate = self;
        p.displayedPropertyKeys = @[CNContactPhoneNumbersKey];
        p.predicateForEnablingContact = [NSPredicate predicateWithFormat:@"phoneNumbers.@count > 0"];
        [self presentViewController:p animated:YES completion:nil];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Tự gõ số…" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        UIAlertController *input = [UIAlertController alertControllerWithTitle:@"Thêm số" message:nil preferredStyle:UIAlertControllerStyleAlert];
        [input addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.placeholder = @"Tên hiển thị (không bắt buộc)"; }];
        [input addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.placeholder = @"Số điện thoại"; tf.keyboardType = UIKeyboardTypePhonePad; }];
        __weak UIAlertController *win = input;
        [input addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
        [input addAction:[UIAlertAction actionWithTitle:@"Lưu" style:UIAlertActionStyleDefault handler:^(UIAlertAction *y) {
            NSString *name = win.textFields[0].text;
            NSString *num = QDCleanNumber(win.textFields[1].text ?: @"");
            if (num.length) [self addFavoriteName:name number:num atSlot:i];
        }]];
        [self presentViewController:input animated:YES completion:nil];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = source;
    a.popoverPresentationController.sourceRect = source.bounds;
    [self presentViewController:a animated:YES completion:nil];
}

- (void)renameSlot:(NSInteger)i {
    NSDictionary *f = self.favorites[i];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Tên hiển thị" message:nil preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.text = f[@"name"]; tf.clearButtonMode = UITextFieldViewModeWhileEditing; }];
    __weak UIAlertController *wa = a;
    [a addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"Lưu" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        NSMutableDictionary *m = [f mutableCopy];
        m[@"name"] = wa.textFields.firstObject.text ?: @"";
        self.favorites[i] = m;
        [self saveFavorites];
    }]];
    [self presentViewController:a animated:YES completion:nil];
}

// slot = -1: điền vào ô trống đầu tiên
- (void)addFavoriteName:(NSString *)name number:(NSString *)number atSlot:(NSInteger)slot {
    if (slot < 0) {
        for (NSInteger i = 0; i < kFavCount; i++) {
            if (![self.favorites[i][@"number"] length]) { slot = i; break; }
        }
        if (slot < 0) { [self flash:@"Đã đủ 10 số. Giữ lâu một ô để thay."]; return; }
    }
    NSString *n = QDNormalizeVN(number).length >= 8 ? QDNormalizeVN(number) : number;
    self.favorites[slot] = @{ @"name": name ?: @"", @"number": n };
    [self saveFavorites];
}

- (void)contactPicker:(CNContactPickerViewController *)picker didSelectContactProperty:(CNContactProperty *)prop {
    if (![prop.value isKindOfClass:CNPhoneNumber.class]) return;
    NSString *num = ((CNPhoneNumber *)prop.value).stringValue;
    NSString *name = [CNContactFormatter stringFromContact:prop.contact style:CNContactFormatterStyleFullName];
    [self addFavoriteName:name number:num atSlot:self.pickingSlot];
}

@end
