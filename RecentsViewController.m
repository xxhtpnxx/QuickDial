// Tab Gần đây: 10 số tự chọn (2 hàng × 5), bộ lọc, danh sách cuộc gọi, thống kê tháng.

#import "RecentsViewController.h"
#import "QDStore.h"
#import "PhoneUtils.h"
#import <ContactsUI/ContactsUI.h>
#import <UserNotifications/UserNotifications.h>

static NSString *const kFavKey = @"favorites";
static const NSInteger kFavCount = 10;

static UIColor *hexColor(uint32_t v) {
    return [UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0 green:((v >> 8) & 0xFF) / 255.0 blue:(v & 0xFF) / 255.0 alpha:1];
}

static UIColor *colorForCall(QDCall *c) {
    if (c.app && ![c.app isEqualToString:@"FaceTime"]) return hexColor(0xAF52DE);
    switch (c.kind) {
        case QDCallMissed:    return hexColor(0xFF3B30);
        case QDCallIn:        return hexColor(0x34C759);
        case QDCallOut:       return hexColor(0x007AFF);
        case QDCallCancelled: return hexColor(0xFF9500);
    }
    return UIColor.grayColor;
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
        _time.font = [UIFont systemFontOfSize:15];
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
    self.table.rowHeight = 60;
    [self.table registerClass:QDCallCell.class forCellReuseIdentifier:@"call"];
    self.table.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.table];

    self.statsLabel = [UILabel new];
    self.statsLabel.font = [UIFont systemFontOfSize:12];
    self.statsLabel.textColor = UIColor.secondaryLabelColor;
    self.statsLabel.numberOfLines = 2;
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
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadData];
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
    for (QDCall *c in store.calls) {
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
    self.statsLabel.text = store.monthStats ?: @" ";
}

- (void)updateSearchResultsForSearchController:(UISearchController *)sc {
    [self rebuild];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return self.dayTitles.count; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return self.dayCalls[s].count; }
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s { return self.dayTitles[s]; }

- (QDCall *)callAt:(NSIndexPath *)ip { return self.dayCalls[ip.section][ip.row]; }

- (NSString *)displayNameFor:(QDCall *)c {
    return c.name.length ? c.name : QDFormatNumber(c.number);
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    QDCallCell *cell = [tv dequeueReusableCellWithIdentifier:@"call" forIndexPath:ip];
    QDCall *c = [self callAt:ip];

    cell.dot.backgroundColor = colorForCall(c);
    NSString *title = [self displayNameFor:c];
    if (c.count > 1) title = [title stringByAppendingFormat:@" (%ld)", (long)c.count];
    cell.title.text = title;
    cell.title.textColor = (c.kind == QDCallMissed) ? UIColor.systemRedColor : UIColor.labelColor;

    NSMutableArray *parts = [NSMutableArray array];
    if (c.name.length) [parts addObject:QDFormatNumber(c.number)];
    NSString *carrier = QDCarrierFor(c.number);
    if (carrier) [parts addObject:carrier];
    NSString *tag = QDLabelFor(c.number);
    if (tag) [parts addObject:[@"#" stringByAppendingString:tag]];
    cell.sub.text = parts.count ? [parts componentsJoinedByString:@" · "] : @" ";

    static NSDateFormatter *tf;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ tf = [NSDateFormatter new]; tf.dateFormat = @"HH:mm"; });
    cell.time.text = [tf stringFromDate:c.date];

    NSString *detail;
    switch (c.kind) {
        case QDCallMissed:    detail = @"Nhỡ"; break;
        case QDCallCancelled: detail = @"Không bắt máy"; break;
        default:              detail = QDDurationText(c.duration); break;
    }
    cell.detail.text = c.app ? [NSString stringWithFormat:@"%@ · %@", c.app, detail] : detail;
    return cell;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    QDCall *c = [self callAt:ip];
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    [NSUserDefaults.standardUserDefaults setObject:c.number forKey:@"lastNumber"];
    QDDial(c.number);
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
        return [UIMenu menuWithTitle:[self displayNameFor:c] children:@[call, zalo, copy, remind, fav]];
    }];
}

#pragma mark - Nhắc gọi lại

- (void)askReminderFor:(QDCall *)c {
    NSString *name = [self displayNameFor:c];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"Nhắc gọi lại %@", name] message:nil
                                                        preferredStyle:UIAlertControllerStyleActionSheet];
    void (^add)(NSString *, NSDate *) = ^(NSString *t, NSDate *d) {
        [a addAction:[UIAlertAction actionWithTitle:t style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
            [self scheduleCallback:c.number name:name at:d];
        }]];
    };
    add(@"Sau 15 phút", [NSDate dateWithTimeIntervalSinceNow:15 * 60]);
    add(@"Sau 1 giờ", [NSDate dateWithTimeIntervalSinceNow:3600]);
    NSCalendar *cal = NSCalendar.currentCalendar;
    NSDate *tonight = [cal dateBySettingHour:20 minute:0 second:0 ofDate:NSDate.date options:0];
    if ([tonight timeIntervalSinceNow] > 60) add(@"Tối nay 20:00", tonight);
    else add(@"Sáng mai 8:00", [cal dateBySettingHour:8 minute:0 second:0
                                               ofDate:[cal dateByAddingUnit:NSCalendarUnitDay value:1 toDate:NSDate.date options:0] options:0]);
    [a addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = self.view;
    a.popoverPresentationController.sourceRect = self.view.bounds;
    [self presentViewController:a animated:YES completion:nil];
}

- (void)scheduleCallback:(NSString *)number name:(NSString *)name at:(NSDate *)when {
    UNUserNotificationCenter *center = UNUserNotificationCenter.currentNotificationCenter;
    [center requestAuthorizationWithOptions:UNAuthorizationOptionAlert | UNAuthorizationOptionSound completionHandler:^(BOOL granted, NSError *e) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!granted) { [self flash:@"Chưa cho phép thông báo cho Gọi nhanh"]; return; }
            UNMutableNotificationContent *c = [UNMutableNotificationContent new];
            c.title = [NSString stringWithFormat:@"Gọi lại cho %@", name];
            c.body = [NSString stringWithFormat:@"%@ — chạm để gọi", QDFormatNumber(number)];
            c.sound = UNNotificationSound.defaultSound;
            c.userInfo = @{ @"qdCallback": number };
            UNTimeIntervalNotificationTrigger *t = [UNTimeIntervalNotificationTrigger triggerWithTimeInterval:MAX(5, [when timeIntervalSinceNow]) repeats:NO];
            NSString *rid = [NSString stringWithFormat:@"qd.callback.%@.%.0f", number, NSDate.date.timeIntervalSince1970];
            [center addNotificationRequest:[UNNotificationRequest requestWithIdentifier:rid content:c trigger:t] withCompletionHandler:^(NSError *err) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    NSDateFormatter *f = [NSDateFormatter new];
                    f.dateFormat = @"HH:mm";
                    [self flash:err ? @"Không hẹn được" : [NSString stringWithFormat:@"Đã hẹn gọi lại lúc %@", [f stringFromDate:when]]];
                });
            }];
        });
    }];
}

- (void)flash:(NSString *)msg {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:msg message:nil preferredStyle:UIAlertControllerStyleAlert];
    [self presentViewController:a animated:YES completion:^{
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [a dismissViewControllerAnimated:YES completion:nil];
        });
    }];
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
