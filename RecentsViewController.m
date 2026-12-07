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

#pragma mark - Lịch chọn ngày

@interface QDCalendarSheet : UIViewController <UICalendarViewDelegate, UICalendarSelectionSingleDateDelegate>
@property (nonatomic, strong) NSDate *selected;
@property (nonatomic, strong) NSSet<NSString *> *daysWithCalls;   // "yyyy-MM-dd"
@property (nonatomic, assign) BOOL filtering;
@property (nonatomic, copy) void (^onPick)(NSDate *day);          // nil = bỏ lọc
@property (nonatomic, strong) UIDatePicker *picker;               // iOS 15
@property (nonatomic, strong) NSDate *pending;                    // ngày đang chọn, chờ xác nhận
@property (nonatomic, strong) UIButton *confirmButton;
@end

@implementation QDCalendarSheet

static NSString *QDDayKey(NSDateComponents *c) {
    return [NSString stringWithFormat:@"%04ld-%02ld-%02ld", (long)c.year, (long)c.month, (long)c.day];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;

    UILabel *title = [UILabel new];
    title.text = @"Xem cuộc gọi theo ngày";
    title.font = [UIFont systemFontOfSize:18 weight:UIFontWeightSemibold];
    title.textAlignment = NSTextAlignmentCenter;

    UIView *calView;
    NSCalendar *greg = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
    greg.locale = [NSLocale localeWithLocaleIdentifier:@"vi_VN"];
    greg.firstWeekday = 2;   // tuần bắt đầu từ Thứ 2
    if (@available(iOS 16.0, *)) {
        UICalendarView *cv = [UICalendarView new];
        cv.calendar = greg;
        cv.locale = greg.locale;
        cv.fontDesign = UIFontDescriptorSystemDesignRounded;
        cv.tintColor = UIColor.systemGreenColor;
        cv.delegate = self;
        cv.availableDateRange = [[NSDateInterval alloc] initWithStartDate:[NSDate dateWithTimeIntervalSince1970:946684800] endDate:NSDate.date];
        UICalendarSelectionSingleDate *sel = [[UICalendarSelectionSingleDate alloc] initWithDelegate:self];
        NSDate *show = self.selected ?: NSDate.date;
        NSDateComponents *dc = [greg components:NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay fromDate:show];
        if (self.selected) sel.selectedDate = dc;
        cv.visibleDateComponents = dc;     // mở đúng tháng hiện tại / tháng đang lọc
        self.pending = self.selected;
        cv.selectionBehavior = sel;
        calView = cv;
    } else {
        self.picker = [UIDatePicker new];
        self.picker.datePickerMode = UIDatePickerModeDate;
        self.picker.preferredDatePickerStyle = UIDatePickerStyleInline;
        self.picker.maximumDate = NSDate.date;
        self.picker.locale = greg.locale;
        self.picker.tintColor = UIColor.systemGreenColor;
        if (self.selected) self.picker.date = self.selected;
        __weak typeof(self) wself = self;
        [self.picker addAction:[UIAction actionWithHandler:^(UIAction *a) { [wself updateConfirm]; }] forControlEvents:UIControlEventValueChanged];
        calView = self.picker;
    }

    UIButtonConfiguration *(^cfg)(NSString *, UIColor *) = ^UIButtonConfiguration *(NSString *t, UIColor *c) {
        UIButtonConfiguration *x = [UIButtonConfiguration tintedButtonConfiguration];
        x.title = t;
        x.baseForegroundColor = c;
        x.baseBackgroundColor = c;
        x.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
        return x;
    };
    NSMutableArray *btns = [NSMutableArray array];
    __weak typeof(self) ws = self;
    [btns addObject:[UIButton buttonWithConfiguration:cfg(@"Hôm nay", UIColor.systemGreenColor)
                                        primaryAction:[UIAction actionWithHandler:^(UIAction *a) { [ws pick:NSDate.date]; }]]];
    if (self.filtering) {
        [btns addObject:[UIButton buttonWithConfiguration:cfg(@"Bỏ lọc ngày", UIColor.systemRedColor)
                                            primaryAction:[UIAction actionWithHandler:^(UIAction *a) { [ws pick:nil]; }]]];
    }
    UIStackView *bar = [[UIStackView alloc] initWithArrangedSubviews:btns];
    bar.spacing = 10;
    bar.distribution = UIStackViewDistributionFillEqually;

    UILabel *hint = [UILabel new];
    hint.text = @"Chạm vào một ngày rồi bấm Xác nhận. Ngày có chấm xanh là ngày có cuộc gọi.";
    hint.font = [UIFont systemFontOfSize:12];
    hint.textColor = UIColor.secondaryLabelColor;
    hint.numberOfLines = 0;
    hint.textAlignment = NSTextAlignmentCenter;

    // Nút xác nhận: chọn ngày xong mới bấm để xem
    UIButtonConfiguration *cc = [UIButtonConfiguration filledButtonConfiguration];
    cc.baseBackgroundColor = UIColor.systemGreenColor;
    cc.baseForegroundColor = UIColor.blackColor;
    cc.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    self.confirmButton = [UIButton buttonWithConfiguration:cc primaryAction:[UIAction actionWithHandler:^(UIAction *a) {
        NSDate *d = ws.picker ? ws.picker.date : ws.pending;
        if (d) [ws pick:d];
    }]];
    [self updateConfirm];

    UIStackView *st = [[UIStackView alloc] initWithArrangedSubviews:@[title, calView, hint, bar, self.confirmButton]];
    st.axis = UILayoutConstraintAxisVertical;
    st.spacing = 12;
    st.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:st];
    UILayoutGuide *g = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [st.topAnchor constraintEqualToAnchor:g.topAnchor constant:18],
        [st.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:16],
        [st.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-16],
        [bar.heightAnchor constraintEqualToConstant:40],
        [self.confirmButton.heightAnchor constraintEqualToConstant:50],
    ]];
}

- (void)updateConfirm {
    NSDate *d = self.picker ? self.picker.date : self.pending;
    NSDateFormatter *f = [NSDateFormatter new];
    f.dateFormat = @"dd/MM/yyyy";
    UIButtonConfiguration *c = self.confirmButton.configuration;
    c.attributedTitle = [[NSAttributedString alloc] initWithString:d ? [NSString stringWithFormat:@"Xác nhận · Xem ngày %@", [f stringFromDate:d]] : @"Chọn một ngày trên lịch"
                                                        attributes:@{ NSFontAttributeName: [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold] }];
    self.confirmButton.configuration = c;
    self.confirmButton.enabled = (d != nil);
}

- (void)pick:(NSDate *)day {
    void (^cb)(NSDate *) = self.onPick;
    [self dismissViewControllerAnimated:YES completion:^{ if (cb) cb(day); }];
}

- (UICalendarViewDecoration *)calendarView:(UICalendarView *)cv decorationForDateComponents:(NSDateComponents *)dc API_AVAILABLE(ios(16.0)) {
    if ([self.daysWithCalls containsObject:QDDayKey(dc)])
        return [UICalendarViewDecoration decorationWithColor:UIColor.systemGreenColor size:UICalendarViewDecorationSizeSmall];
    return nil;
}

- (void)dateSelection:(UICalendarSelectionSingleDate *)selection didSelectDate:(NSDateComponents *)dc API_AVAILABLE(ios(16.0)) {
    if (!dc) return;
    NSDate *d = [NSCalendar.currentCalendar dateFromComponents:dc];
    if (d) { self.pending = d; [self updateConfirm]; }   // chỉ chọn, chờ bấm Xác nhận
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
@property (nonatomic, strong) NSDate *filterDay;                  // nil = không lọc ngày
@property (nonatomic, strong) NSArray<QDCall *> *dayRaw, *dayGrouped, *dayMerged;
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
    [self updateTitle];
}

- (void)toggleMerge {
    BOOL m = ![self merged];
    [NSUserDefaults.standardUserDefaults setBool:m forKey:kMergeKey];
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
    [self updateMergeButton];
    [self rebuild];
}

- (NSString *)dayText:(NSDate *)d {
    NSDateFormatter *f = [NSDateFormatter new];
    f.dateFormat = @"dd/MM/yyyy";
    return [f stringFromDate:d];
}

- (void)updateTitle {
    BOOL m = [self merged];
    if (self.filterDay) {
        self.navigationItem.title = [NSString stringWithFormat:@"Ngày %@%@", [self dayText:self.filterDay], m ? @" · gộp" : @""];
    } else {
        self.navigationItem.title = m ? @"Gần đây · gộp theo số" : @"Gần đây";
    }
    UIBarButtonItem *calBtn = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:self.filterDay ? @"calendar.circle.fill" : @"calendar"]
                                                               style:UIBarButtonItemStylePlain target:self action:@selector(openCalendar)];
    calBtn.tintColor = self.filterDay ? UIColor.systemGreenColor : UIColor.secondaryLabelColor;
    calBtn.accessibilityLabel = @"Lịch";
    self.navigationItem.leftBarButtonItem = calBtn;
}

- (void)openCalendar {
    NSMutableSet *days = [NSMutableSet set];
    NSCalendar *cal = NSCalendar.currentCalendar;
    for (QDCall *c in [QDStore shared].rawCalls) {
        NSDateComponents *dc = [cal components:NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay fromDate:c.date];
        [days addObject:[NSString stringWithFormat:@"%04ld-%02ld-%02ld", (long)dc.year, (long)dc.month, (long)dc.day]];
    }
    QDCalendarSheet *sheet = [QDCalendarSheet new];
    sheet.selected = self.filterDay;
    sheet.filtering = self.filterDay != nil;
    sheet.daysWithCalls = days;
    __weak typeof(self) ws = self;
    sheet.onPick = ^(NSDate *day) { [ws applyDay:day]; };
    sheet.modalPresentationStyle = UIModalPresentationPageSheet;
    UISheetPresentationController *sp = sheet.sheetPresentationController;
    sp.detents = @[UISheetPresentationControllerDetent.largeDetent];
    sp.prefersGrabberVisible = YES;
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)applyDay:(NSDate *)day {
    self.filterDay = day;
    [self updateTitle];
    if (!day) { self.dayRaw = self.dayGrouped = self.dayMerged = nil; [self rebuild]; return; }
    [[QDStore shared] loadDay:day completion:^(NSArray *raw, NSArray *grouped, NSArray *merged) {
        self.dayRaw = raw; self.dayGrouped = grouped; self.dayMerged = merged;
        [self rebuild];
        if (self.table.numberOfSections) [self.table scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0] atScrollPosition:UITableViewScrollPositionTop animated:NO];
    }];
}

- (void)reloadData {
    [[QDStore shared] reloadWithCompletion:^{
        [self renderSlots];
        if (self.filterDay) [self applyDay:self.filterDay];
        else [self rebuild];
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
    NSArray<QDCall *> *source = self.filterDay ? ([self merged] ? self.dayMerged : self.dayGrouped)
                                               : ([self merged] ? store.mergedCalls : store.calls);
    for (QDCall *c in source) {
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

    if (!self.filterDay && store.historyError && !store.calls.count) {
        UILabel *l = [UILabel new];
        l.text = store.historyError;
        l.numberOfLines = 0;
        l.textAlignment = NSTextAlignmentCenter;
        l.textColor = UIColor.secondaryLabelColor;
        self.table.backgroundView = l;
    } else if (!titles.count) {
        UILabel *l = [UILabel new];
        l.text = self.filterDay ? @"Không có cuộc gọi trong ngày này" : @"Không có cuộc gọi";
        l.textAlignment = NSTextAlignmentCenter;
        l.textColor = UIColor.secondaryLabelColor;
        self.table.backgroundView = l;
    } else {
        self.table.backgroundView = nil;
    }
    NSString *loaded = [NSString stringWithFormat:@"Đang hiển thị: %lu / %ld",
                        (unsigned long)store.rawCalls.count, (long)QDSettingHistoryLimit()];
    self.statsLabel.text = self.filterDay
        ? [NSString stringWithFormat:@"Ngày %@: %lu cuộc gọi", [self dayText:self.filterDay], (unsigned long)self.dayRaw.count]
        : loaded;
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
    if (c.app && QDNormalizeVN(c.number).length < 8) return [NSString stringWithFormat:@"Người dùng %@", c.app];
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
    BOOL appId = c.app && QDNormalizeVN(c.number).length < 8;   // mã người dùng Zalo… không phải số điện thoại
    if (c.name.length && !appId) [parts addObject:QDFormatNumber(c.number)];
    NSString *carrier = appId ? nil : QDCarrierFor(c.number);
    if (carrier) [parts addObject:carrier];
    NSString *tag = QDLabelFor(c.number);
    if (tag) [parts addObject:[@"#" stringByAppendingString:tag]];
    // Số điện thoại ở dòng phụ cũng mang màu theo loại cuộc gọi
    NSString *subText = parts.count ? [parts componentsJoinedByString:@" · "] : @" ";
    NSMutableAttributedString *sub = [[NSMutableAttributedString alloc] initWithString:subText attributes:@{
        NSForegroundColorAttributeName: UIColor.secondaryLabelColor,
    }];
    if (c.name.length && c.number.length && !appId) {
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
    QDDialVia(c.number, c.providerId);
}

- (void)tableView:(UITableView *)tv accessoryButtonTappedForRowWithIndexPath:(NSIndexPath *)ip {
    QDCall *c = [self callAt:ip];
    CallDetailViewController *d = [[CallDetailViewController alloc] initWithNumber:c.number name:c.name];
    d.providerId = c.providerId;
    d.app = c.app;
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
        UIAction *call = [UIAction actionWithTitle:@"Gọi" image:[UIImage systemImageNamed:@"phone"] identifier:nil handler:^(UIAction *a) { QDDialVia(c.number, c.providerId); }];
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
