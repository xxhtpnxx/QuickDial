// Màn hình ⓘ: thông tin số, Zalo, sao chép, nhãn, lịch sử gọi với số này.

#import "QDBackground.h"
#import "CallDetailViewController.h"
#import "QDContactsUI.h"
#import "QDStore.h"
#import "PhoneUtils.h"
#import "QDRecordings.h"
#import <objc/runtime.h>
#import <ContactsUI/ContactsUI.h>

static UIImage *dotImage(UIColor *c) {
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(10, 10)];
    return [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        [c setFill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(0, 0, 10, 10)] fill];
    }];
}

static UIColor *kindColor(QDCall *c) {
    switch (c.kind) {
        case QDCallMissed:    return UIColor.systemRedColor;
        case QDCallIn:        return UIColor.systemGreenColor;
        case QDCallOut:       return UIColor.systemBlueColor;
        case QDCallCancelled: return UIColor.systemBlueColor;     // gọi đi không bắt máy = màu gọi đi
    }
    return UIColor.grayColor;
}

static NSString *kindText(QDCall *c) {
    NSString *t;
    switch (c.kind) {
        case QDCallMissed:    t = @"Gọi nhỡ"; break;
        case QDCallIn:        t = @"Gọi đến"; break;
        case QDCallOut:       t = @"Gọi đi"; break;
        case QDCallCancelled: t = @"Gọi đi · không bắt máy"; break;
    }
    return c.app ? [NSString stringWithFormat:@"%@ · %@", c.app, t] : t;
}

typedef NS_ENUM(NSInteger, QDInfoRow) { QDRowNumber, QDRowCarrier, QDRowLabel, QDRowZalo, QDRowZaloCopy, QDRowCopy, QDRowAddContact, QDRowEditContact, QDRowFavorite, QDRowAppCall, QDRowAppOpen, QDRowSMS, QDRowNote, QDRowRemind };

// Lịch sử ở trên, thông tin ở dưới
static const NSInteger kSecHistory = 0;
static const NSInteger kSecInfo = 1;

@interface CallDetailViewController () <CNContactViewControllerDelegate>
@property (nonatomic, copy) NSString *number;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, strong) NSArray<QDCall *> *history;
@property (nonatomic, strong) NSArray<NSNumber *> *rows;
@property (nonatomic, strong) UILabel *subLabel;
@end

@implementation CallDetailViewController

- (instancetype)initWithNumber:(NSString *)number name:(NSString *)name {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _number = [number copy];
        _name = [name copy];
    }
    return self;
}

- (NSString *)zaloLink { return [@"zalo.me/" stringByAppendingString:QDNormalizeVN(self.number)]; }
- (BOOL)isAppId { return self.app.length && !QDLooksLikePhone(self.number); }   // mã Zalo…, không phải số điện thoại
- (BOOL)isPhone { return ![self isAppId] && QDNormalizeVN(self.number).length >= 8; }
- (NSString *)displayName {
    if (self.name.length) return self.name;
    if ([self isAppId]) return [NSString stringWithFormat:@"Người dùng %@", self.app];
    return self.number.length ? QDFormatNumber(self.number) : @"Số ẩn";
}

- (void)viewDidLoad {
    [super viewDidLoad];
    QDApplyAppBackground(self);
    self.title = @"Thông tin";
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;

    NSMutableArray *h = [NSMutableArray array];
    for (QDCall *c in [QDStore shared].rawCalls) if ([c.number isEqualToString:self.number]) [h addObject:c];
    self.history = h;
    // Lấy nhà cung cấp gọi (Zalo…) từ lịch sử nếu chưa có
    if (!self.providerId.length || !self.app.length) {
        for (QDCall *c in h) {
            if (c.app.length) {
                if (!self.providerId.length) self.providerId = c.providerId;
                if (!self.app.length) self.app = c.app;
                if (!self.dialHandle.length) { self.dialHandle = c.dialHandle; self.handleType = c.handleType; }
                break;
            }
        }
    }

    [self buildRows];

    [self buildHeader];
}

- (void)buildRows {
    if ([self isAppId]) {
        // ID Zalo…: gọi qua app, mở app, sao chép ID
        self.rows = @[@(QDRowNumber)];
        self.navigationItem.rightBarButtonItem = nil;
        return;
    }
    // Gọi / Zalo / Nhắn tin / Chép số đã có ở hàng nút trên → danh sách chỉ còn thông tin + việc phụ
    NSMutableArray *rows = [NSMutableArray arrayWithObject:@(QDRowNumber)];
    if (QDCarrierFor(self.number)) [rows addObject:@(QDRowCarrier)];
    // Nhắc gọi, Lưu danh bạ, 10 số, Link Zalo đã thành nút ở lưới trên
    if ([self isPhone]) [rows addObjectsFromArray:@[@(QDRowNote), @(QDRowLabel), @(QDRowZalo)]];
    if (self.number.length && ![self isAppId]) {
        BOOL saved = [[QDStore shared] nameForNumber:self.number] != nil;
        self.navigationItem.rightBarButtonItem = saved
            ? [[UIBarButtonItem alloc] initWithTitle:@"Sửa" style:UIBarButtonItemStylePlain target:self action:@selector(editContact)]
            : nil;
    }
    self.rows = rows;
}

- (void)buildHeader {
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 250)];
    UIColor *teal = [UIColor colorWithRed:0x2D / 255.0 green:0xD4 / 255.0 blue:0xBF / 255.0 alpha:1];
    UIColor *purple = [UIColor colorWithRed:0xA8 / 255.0 green:0x55 / 255.0 blue:0xF7 / 255.0 alpha:1];

    // Ảnh đại diện: vòng viền chuyển màu tím → ngọc phát sáng, chữ cái màu ngọc
    UIView *ring = [UIView new];
    ring.layer.cornerRadius = 40;
    ring.layer.shadowColor = teal.CGColor; ring.layer.shadowOpacity = 0.5; ring.layer.shadowRadius = 10; ring.layer.shadowOffset = CGSizeZero;
    CAGradientLayer *g = [CAGradientLayer layer];
    g.type = kCAGradientLayerConic;
    g.startPoint = CGPointMake(0.5, 0.5); g.endPoint = CGPointMake(0.5, 0);
    g.colors = @[(id)purple.CGColor, (id)teal.CGColor, (id)purple.CGColor];
    g.frame = CGRectMake(0, 0, 80, 80); g.cornerRadius = 40;
    [ring.layer addSublayer:g];
    UILabel *avatar = [UILabel new];
    NSMutableString *ini = [NSMutableString string];
    for (NSString *p in [[self displayName] componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceCharacterSet]) {
        if (p.length && ini.length < 2) [ini appendString:[[p substringWithRange:[p rangeOfComposedCharacterSequenceAtIndex:0]] uppercaseString]];
    }
    avatar.text = ini.length ? ini : @"?";
    avatar.font = [UIFont systemFontOfSize:28 weight:UIFontWeightBold];
    avatar.textAlignment = NSTextAlignmentCenter;
    avatar.textColor = teal;
    avatar.backgroundColor = [UIColor colorWithWhite:0.1 alpha:1];
    avatar.layer.cornerRadius = 37.5;
    avatar.layer.masksToBounds = YES;

    UILabel *nameL = [UILabel new];
    nameL.text = [self displayName];
    nameL.font = [UIFont systemFontOfSize:24 weight:UIFontWeightBold];
    nameL.textAlignment = NSTextAlignmentCenter;
    nameL.adjustsFontSizeToFitWidth = YES;
    nameL.minimumScaleFactor = 0.6;

    self.subLabel = [UILabel new];
    self.subLabel.font = [UIFont systemFontOfSize:15];
    self.subLabel.textColor = UIColor.secondaryLabelColor;
    self.subLabel.textAlignment = NSTextAlignmentCenter;
    [self updateSubLabel];

    // Lưới nút vuông đặc 4 cột: Gọi · Zalo · Nhắn tin · Chép số / Nhắc gọi · Lưu danh bạ · 10 số · Link Zalo
    // Hàng trên 4 nút to: Gọi · Zalo · Nhắn tin · Tìm căn. Khung dưới nút nhỏ: Chép số · Nhắc gọi · Lưu danh bạ · (10 số) · Link Zalo
    UIColor *zaloBlue = [UIColor colorWithRed:0.04 green:0.45 blue:1 alpha:1];
    NSMutableArray *big = [NSMutableArray array], *small = [NSMutableArray array];
    if ([self isAppId]) {
        [big addObject:[self gridButton:[NSString stringWithFormat:@"Gọi %@", self.app] icon:@"phone.fill" color:UIColor.systemGreenColor size:60 action:@selector(doCall)]];
        [big addObject:[self gridButton:[NSString stringWithFormat:@"Mở %@", self.app] icon:@"arrow.up.forward.app.fill" color:zaloBlue size:60 action:@selector(doOpenApp)]];
        [big addObject:[self gridButton:@"Chép ID" icon:@"doc.on.doc.fill" color:UIColor.systemOrangeColor size:60 action:@selector(doCopy)]];
    } else {
        BOOL ph = [self isPhone];
        [big addObject:[self gridButton:@"Gọi" icon:@"phone.fill" color:UIColor.systemGreenColor size:60 action:@selector(doCall)]];
        if (ph) {
            [big addObject:[self gridButton:@"Zalo" icon:@"#Zalo" color:zaloBlue size:60 action:@selector(doZalo)]];
            [big addObject:[self gridButton:@"Nhắn tin" icon:@"message.fill" color:[UIColor colorWithRed:0.18 green:0.78 blue:0.84 alpha:1] size:60 action:@selector(doSMS)]];
            [big addObject:[self gridButton:@"Tìm căn" icon:@"magnifyingglass" color:[UIColor colorWithRed:0.09 green:0.47 blue:0.95 alpha:1] size:60 action:@selector(doFacebook)]];
        }
        [small addObject:[self gridButton:@"Chép số" icon:@"doc.on.doc.fill" color:UIColor.systemOrangeColor size:44 action:@selector(doCopy)]];
        if (ph) [small addObject:[self gridButton:@"Nhắc gọi" icon:@"alarm.fill" color:[UIColor colorWithRed:1 green:0.54 blue:0.1 alpha:1] size:44 action:@selector(doRemind:)]];
        if (self.number.length) {
            BOOL saved = [[QDStore shared] nameForNumber:self.number] != nil;
            UIColor *cg = [UIColor colorWithRed:0.18 green:0.82 blue:0.62 alpha:1];
            [small addObject:saved ? [self gridButton:@"Sửa liên hệ" icon:@"person.crop.circle.fill" color:cg size:44 action:@selector(editContact)]
                                   : [self gridButton:@"Lưu danh bạ" icon:@"person.crop.circle.badge.plus" color:cg size:44 action:@selector(addToContacts)]];
        }
        if (self.onAddFavorite && self.number.length) [small addObject:[self gridButton:@"10 số" icon:@"star.fill" color:[UIColor colorWithRed:1 green:0.8 blue:0.25 alpha:1] size:44 action:@selector(doFavorite)]];
        if (ph) [small addObject:[self gridButton:@"Link Zalo" icon:@"link" color:[UIColor colorWithRed:0.35 green:0.6 blue:1 alpha:1] size:44 action:@selector(doCopyZalo)]];
    }
    while (big.count < 4) [big addObject:[UIView new]];
    UIStackView *bigRow = [[UIStackView alloc] initWithArrangedSubviews:big];
    bigRow.distribution = UIStackViewDistributionFillEqually;
    bigRow.spacing = 8;
    NSMutableArray *parts = [NSMutableArray arrayWithObject:bigRow];
    if (small.count) {
        while (small.count < 4) [small addObject:[UIView new]];
        UIStackView *smallRow = [[UIStackView alloc] initWithArrangedSubviews:small];
        smallRow.distribution = UIStackViewDistributionFillEqually;
        smallRow.spacing = 4;
        smallRow.translatesAutoresizingMaskIntoConstraints = NO;
        UIView *panel = [UIView new];
        panel.backgroundColor = [UIColor colorWithWhite:1 alpha:0.07];
        panel.layer.cornerRadius = 16;
        [panel addSubview:smallRow];
        [NSLayoutConstraint activateConstraints:@[
            [smallRow.topAnchor constraintEqualToAnchor:panel.topAnchor constant:12],
            [smallRow.bottomAnchor constraintEqualToAnchor:panel.bottomAnchor constant:-10],
            [smallRow.leadingAnchor constraintEqualToAnchor:panel.leadingAnchor constant:4],
            [smallRow.trailingAnchor constraintEqualToAnchor:panel.trailingAnchor constant:-4]]];
        [parts addObject:panel];
    }
    UIStackView *bar = [[UIStackView alloc] initWithArrangedSubviews:parts];
    bar.axis = UILayoutConstraintAxisVertical;
    bar.spacing = 12;
    CGRect hf = header.frame;
    hf.size.height = 10 + 80 + 12 + 30 + 4 + 20 + 18 + (60 + 19) + (small.count ? 12 + 12 + 44 + 19 + 10 : 0) + 10;
    header.frame = hf;

    for (UIView *v in @[ring, avatar, nameL, self.subLabel, bar]) {
        v.translatesAutoresizingMaskIntoConstraints = NO;
        [header addSubview:v];
    }
    [NSLayoutConstraint activateConstraints:@[
        [ring.topAnchor constraintEqualToAnchor:header.topAnchor constant:10],
        [ring.centerXAnchor constraintEqualToAnchor:header.centerXAnchor],
        [ring.widthAnchor constraintEqualToConstant:80], [ring.heightAnchor constraintEqualToConstant:80],
        [avatar.centerXAnchor constraintEqualToAnchor:ring.centerXAnchor], [avatar.centerYAnchor constraintEqualToAnchor:ring.centerYAnchor],
        [avatar.widthAnchor constraintEqualToConstant:75], [avatar.heightAnchor constraintEqualToConstant:75],
        [nameL.topAnchor constraintEqualToAnchor:ring.bottomAnchor constant:12],
        [nameL.leadingAnchor constraintEqualToAnchor:header.leadingAnchor constant:20],
        [nameL.trailingAnchor constraintEqualToAnchor:header.trailingAnchor constant:-20],
        [self.subLabel.topAnchor constraintEqualToAnchor:nameL.bottomAnchor constant:4],
        [self.subLabel.leadingAnchor constraintEqualToAnchor:header.leadingAnchor constant:20],
        [self.subLabel.trailingAnchor constraintEqualToAnchor:header.trailingAnchor constant:-20],
        [bar.topAnchor constraintEqualToAnchor:self.subLabel.bottomAnchor constant:18],
        [bar.leadingAnchor constraintEqualToAnchor:header.leadingAnchor constant:18],
        [bar.trailingAnchor constraintEqualToAnchor:header.trailingAnchor constant:-18],
    ]];
    self.tableView.tableHeaderView = header;
}

- (void)updateSubLabel {
    NSMutableArray *parts = [NSMutableArray array];
    if ([self isAppId]) [parts addObject:[NSString stringWithFormat:@"ID %@: %@", self.app, self.number]];
    else if (self.name.length && self.number.length) [parts addObject:QDFormatNumber(self.number)];
    NSString *c = QDCarrierFor(self.number);
    if (c) [parts addObject:c];
    NSString *tag = QDLabelFor(self.number);
    if (tag) [parts addObject:[@"#" stringByAppendingString:tag]];
    self.subLabel.text = parts.count ? [parts componentsJoinedByString:@" · "] : @" ";
}

// Ảnh chữ (vd "Zalo") làm icon
static UIImage *QDTextGlyph(NSString *t, CGFloat size) {
    UIFont *f = [UIFont systemFontOfSize:size weight:UIFontWeightHeavy];
    CGSize sz = [t sizeWithAttributes:@{NSFontAttributeName: f}];
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(ceil(sz.width), ceil(sz.height))];
    UIImage *img = [r imageWithActions:^(UIGraphicsImageRendererContext *c) {
        [t drawAtPoint:CGPointZero withAttributes:@{NSFontAttributeName: f, NSForegroundColorAttributeName: UIColor.whiteColor}];
    }];
    return [img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

static UIImage *QDGlyph(NSString *icon, CGFloat pt, CGFloat textPt) {
    if ([icon hasPrefix:@"#"]) return QDTextGlyph([icon substringFromIndex:1], textPt);
    return [UIImage systemImageNamed:icon withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:pt weight:UIImageSymbolWeightSemibold]];
}

// Ô vuông màu đặc + icon trắng (icon đầu dòng Thông tin)
static UIImage *QDSquareIcon(NSString *icon, UIColor *color) {
    CGFloat s = 29;
    UIImage *g = QDGlyph(icon, 15, 9.5);
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(s, s)];
    return [[r imageWithActions:^(UIGraphicsImageRendererContext *c) {
        [color setFill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, s, s) cornerRadius:8] fill];
        UIImage *w = [g imageWithTintColor:UIColor.whiteColor renderingMode:UIImageRenderingModeAlwaysOriginal];
        CGFloat k = MIN(1, MIN(19 / w.size.width, 19 / w.size.height));
        CGSize ws = CGSizeMake(w.size.width * k, w.size.height * k);
        [w drawInRect:CGRectMake((s - ws.width) / 2, (s - ws.height) / 2, ws.width, ws.height)];
    }] imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
}

// Nút vuông đặc 52pt + chữ dưới (lưới nút trên)
- (UIView *)gridButton:(NSString *)title icon:(NSString *)icon color:(UIColor *)color size:(CGFloat)sz action:(SEL)sel {
    UIButtonConfiguration *cfg = [UIButtonConfiguration filledButtonConfiguration];
    cfg.image = QDGlyph(icon, sz > 50 ? 24 : 18, sz > 50 ? 15 : 11.5);
    cfg.baseBackgroundColor = color;
    cfg.baseForegroundColor = UIColor.whiteColor;
    cfg.background.cornerRadius = sz > 50 ? 17 : 12;
    cfg.cornerStyle = UIButtonConfigurationCornerStyleFixed;
    UIButton *b = [UIButton buttonWithConfiguration:cfg primaryAction:nil];
    [b addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
    b.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *l = [UILabel new];
    l.text = title;
    l.font = [UIFont systemFontOfSize:sz > 50 ? 12.5 : 11.5 weight:UIFontWeightSemibold];
    l.textColor = [UIColor colorWithWhite:0.93 alpha:1];
    l.textAlignment = NSTextAlignmentCenter;
    l.adjustsFontSizeToFitWidth = YES; l.minimumScaleFactor = 0.75;
    l.translatesAutoresizingMaskIntoConstraints = NO;
    UIView *v = [UIView new];
    [v addSubview:b]; [v addSubview:l];
    [NSLayoutConstraint activateConstraints:@[
        [b.topAnchor constraintEqualToAnchor:v.topAnchor], [b.centerXAnchor constraintEqualToAnchor:v.centerXAnchor],
        [b.widthAnchor constraintEqualToConstant:sz], [b.heightAnchor constraintEqualToConstant:sz],
        [l.topAnchor constraintEqualToAnchor:b.bottomAnchor constant:5],
        [l.leadingAnchor constraintEqualToAnchor:v.leadingAnchor], [l.trailingAnchor constraintEqualToAnchor:v.trailingAnchor],
        [l.bottomAnchor constraintEqualToAnchor:v.bottomAnchor],
        [v.heightAnchor constraintEqualToConstant:sz + 19],
    ]];
    return v;
}

// Nút chép nhỏ đặc màu ở cuối dòng
- (UIButton *)copyAccessory:(UIColor *)color action:(SEL)sel {
    UIButtonConfiguration *cfg = [UIButtonConfiguration filledButtonConfiguration];
    cfg.image = [UIImage systemImageNamed:@"doc.on.doc" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:12 weight:UIImageSymbolWeightSemibold]];
    cfg.baseBackgroundColor = [color colorWithAlphaComponent:0.85];
    cfg.baseForegroundColor = UIColor.whiteColor;
    cfg.background.cornerRadius = 8;
    cfg.cornerStyle = UIButtonConfigurationCornerStyleFixed;
    cfg.contentInsets = NSDirectionalEdgeInsetsZero;
    UIButton *b = [UIButton buttonWithConfiguration:cfg primaryAction:nil];
    b.frame = CGRectMake(0, 0, 30, 30);
    [b addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (UIButton *)actionButton:(NSString *)title icon:(NSString *)icon color:(UIColor *)color action:(SEL)sel {
    UIButtonConfiguration *cfg = [UIButtonConfiguration filledButtonConfiguration];
    cfg.title = title;
    cfg.image = [UIImage systemImageNamed:icon withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:17]];
    cfg.imagePlacement = NSDirectionalRectEdgeTop;
    cfg.imagePadding = 4;
    cfg.baseBackgroundColor = [color colorWithAlphaComponent:0.14];
    cfg.baseForegroundColor = color;
    cfg.cornerStyle = UIButtonConfigurationCornerStyleLarge;
    cfg.background.strokeColor = [color colorWithAlphaComponent:0.55];
    cfg.background.strokeWidth = 1;
    cfg.titleTextAttributesTransformer = ^NSDictionary *(NSDictionary *a) {
        NSMutableDictionary *m = [a mutableCopy];
        m[NSFontAttributeName] = [UIFont systemFontOfSize:11 weight:UIFontWeightMedium];
        return m;
    };
    UIButton *b = [UIButton buttonWithConfiguration:cfg primaryAction:nil];
    [b addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
    b.layer.shadowColor = color.CGColor; b.layer.shadowOpacity = 0.25; b.layer.shadowRadius = 6; b.layer.shadowOffset = CGSizeZero;
    return b;
}

#pragma mark - Hành động

// Màn hình chuẩn iOS: "Tạo liên hệ mới" / "Thêm vào liên hệ hiện có", số đã điền sẵn
- (void)addToContacts {
    NSString *n = QDNormalizeVN(self.number).length ? QDNormalizeVN(self.number) : self.number;
    __weak typeof(self) ws = self;
    QDPresentNewContact(self, n, QDLabelFor(n), ^(BOOL saved) {
        if (!saved) return;
        [[QDStore shared] reloadWithCompletion:^{
            NSString *nm = [[QDStore shared] nameForNumber:ws.number];
            if (nm.length) ws.name = nm;
            [ws buildRows]; [ws buildHeader]; [ws.tableView reloadData];
        }];
    });
}

// Mở liên hệ đã lưu ở chế độ sửa
- (void)editContact {
    NSString *n = QDNormalizeVN(self.number).length ? QDNormalizeVN(self.number) : self.number;
    CNContactStore *store = [CNContactStore new];
    NSPredicate *pred = [CNContact predicateForContactsMatchingPhoneNumber:[CNPhoneNumber phoneNumberWithStringValue:n]];
    CNContact *c = [[store unifiedContactsMatchingPredicate:pred keysToFetch:@[[CNContactViewController descriptorForRequiredKeys]] error:nil] firstObject];
    if (!c) { QDFlash(self, @"Không tìm thấy liên hệ"); return; }
    CNContactViewController *vc = [CNContactViewController viewControllerForContact:c];
    vc.contactStore = store;
    vc.allowsEditing = YES;
    vc.allowsActions = NO;
    vc.delegate = self;
    [self.navigationController pushViewController:vc animated:YES];
    // Vào thẳng chế độ sửa (nếu iOS cho phép), không thì người dùng bấm "Sửa" trên thẻ
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIBarButtonItem *edit = vc.navigationItem.rightBarButtonItem;
        if (edit.target && edit.action && [edit.target respondsToSelector:edit.action]) {
            ((void (*)(id, SEL, id))[edit.target methodForSelector:edit.action])(edit.target, edit.action, edit);
        }
    });
}

// Quay lại từ màn hình sửa/thêm → cập nhật tên, dòng, tiêu đề
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (!self.isMovingToParentViewController) {
        [[QDStore shared] reloadWithCompletion:^{
            NSString *nm = [[QDStore shared] nameForNumber:self.number];
            if (nm.length) self.name = nm;
            [self buildRows];
            [self buildHeader];
            [self.tableView reloadData];
        }];
    }
}

- (void)contactViewController:(CNContactViewController *)vc didCompleteWithContact:(CNContact *)contact {
    if (!contact) return;
    NSString *name = [CNContactFormatter stringFromContact:contact style:CNContactFormatterStyleFullName];
    [[QDStore shared] reloadWithCompletion:^{
        if (name.length) self.name = name;
        [self buildRows];
        [self buildHeader];
        [self.tableView reloadData];
        QDFlash(self, @"Đã lưu vào danh bạ");
    }];
}

- (void)doCall {
    if (!self.number.length) return;
    [NSUserDefaults.standardUserDefaults setObject:self.number forKey:@"lastNumber"];
    QDDialVia(self.dialHandle ?: self.number, self.providerId, self.handleType);
}
- (void)doZalo { QDOpenZalo(self.number); }
- (void)doSMS {
    NSString *n = QDNormalizeVN(self.number).length ? QDNormalizeVN(self.number) : self.number;
    [UIApplication.sharedApplication openURL:[NSURL URLWithString:[@"sms:" stringByAppendingString:n]] options:@{} completionHandler:nil];
}
- (void)doCopy {
    UIPasteboard.generalPasteboard.string = QDNormalizeVN(self.number).length ? QDNormalizeVN(self.number) : self.number;
    QDFlash(self, [self isAppId] ? @"Đã sao chép ID" : @"Đã sao chép số");
}
- (void)doFacebook { QDSearchFacebook(self.number); }
- (void)doOpenApp { QDOpenAppBundle(self.providerId); }
- (void)doFavorite { if (self.onAddFavorite) self.onAddFavorite([self displayName], self.number); }
- (void)doCopyZalo {
    UIPasteboard.generalPasteboard.string = [@"https://" stringByAppendingString:[self zaloLink]];
    QDFlash(self, @"Đã sao chép link Zalo");
}
- (void)doRemind:(UIView *)sender { QDAskReminder(self, self.number, [self displayName], sender); }

#pragma mark - Ghi âm (Ghi âm XS)

- (void)recObserve {
    static char key;
    if (objc_getAssociatedObject(self, &key)) return;
    objc_setAssociatedObject(self, &key, @YES, OBJC_ASSOCIATION_RETAIN);
    __weak typeof(self) ws = self;
    [NSNotificationCenter.defaultCenter addObserverForName:QDRecordingsChangedNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(NSNotification *n) { [ws.tableView reloadData]; }];
    [NSNotificationCenter.defaultCenter addObserverForName:QDRecPlaybackNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(NSNotification *n) { [ws recRefreshVisible]; }];
}

- (void)recRefreshVisible {
    for (NSIndexPath *ip in self.tableView.indexPathsForVisibleRows) {
        if (ip.section != kSecHistory || ip.row >= (NSInteger)self.history.count) continue;
        UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:ip];
        [self recConfigure:cell call:self.history[ip.row]];
    }
}

- (void)recConfigure:(UITableViewCell *)cell call:(QDCall *)c {
    NSDictionary *rec = [QDRecordings.shared recordForCall:c];
    if (!rec) { cell.accessoryView = nil; return; }
    UIButton *b = [cell.accessoryView isKindOfClass:UIButton.class] ? (UIButton *)cell.accessoryView : nil;
    if (!b) {
        b = QDRecPlayButton(17);
        [b addTarget:self action:@selector(recTapped:) forControlEvents:UIControlEventTouchUpInside];
        [b addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(recLongPress:)]];
        cell.accessoryView = b;
    }
    b.accessibilityIdentifier = rec[@"id"];
    QDRecUpdatePlayButton(b, rec);
    QDRecordings *R = QDRecordings.shared;
    if ([rec[@"id"] isEqual:R.playingID]) {
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ / %@", QDDurationText(R.currentTime), QDDurationText(R.duration)];
        cell.detailTextLabel.textColor = UIColor.systemOrangeColor;
    }
}

- (NSDictionary *)recForButton:(UIView *)b {
    for (QDCall *c in self.history) {
        NSDictionary *r = [QDRecordings.shared recordForCall:c];
        if ([r[@"id"] isEqual:b.accessibilityIdentifier]) return r;
    }
    return nil;
}

- (void)recTapped:(UIButton *)b {
    [QDRecordings.shared togglePlay:[self recForButton:b] from:self];
    [self.tableView reloadData];
}

- (void)recLongPress:(UILongPressGestureRecognizer *)g {
    if (g.state == UIGestureRecognizerStateBegan) {
        NSDictionary *r = [self recForButton:g.view];
        if (r) QDOpenRecordingInApp(r);
    }
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    if (self.isMovingFromParentViewController || self.isBeingDismissed) [QDRecordings.shared stop];
}

#pragma mark - Bảng

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return 2; }

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    return s == kSecInfo ? self.rows.count : self.history.count;
}

- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s {
    if (s == kSecInfo) return @"Thông tin";
    double total = 0;
    for (QDCall *c in self.history) total += c.duration;
    return [NSString stringWithFormat:@"Lịch sử · %lu cuộc · %@", (unsigned long)self.history.count, QDDurationText(total)];
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    if (ip.section == kSecHistory) {
        UITableViewCell *cell = [tv dequeueReusableCellWithIdentifier:@"h"] ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"h"];
        QDCall *c = self.history[ip.row];
        static NSDateFormatter *f;
        static dispatch_once_t once;
        dispatch_once(&once, ^{ f = [NSDateFormatter new]; f.dateFormat = @"dd/MM/yyyy  HH:mm"; });
        cell.imageView.image = dotImage(kindColor(c));
        cell.textLabel.text = [f stringFromDate:c.date];
        cell.textLabel.font = [UIFont monospacedDigitSystemFontOfSize:15 weight:UIFontWeightRegular];
        cell.textLabel.textColor = kindColor(c);
        cell.detailTextLabel.textColor = kindColor(c);
        NSString *d = (c.kind == QDCallMissed || c.kind == QDCallCancelled) ? kindText(c) : [NSString stringWithFormat:@"%@ · %@", kindText(c), QDDurationText(c.duration)];
        cell.detailTextLabel.text = d;
        cell.detailTextLabel.font = [UIFont systemFontOfSize:13];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        [self recObserve];
        [self recConfigure:cell call:c];
        return cell;
    }

    UITableViewCell *cell = [tv dequeueReusableCellWithIdentifier:@"i"] ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"i"];
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.accessoryView = nil;
    cell.imageView.image = nil;
    cell.textLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    cell.textLabel.textColor = UIColor.labelColor;
    cell.detailTextLabel.textColor = UIColor.secondaryLabelColor;
    switch ((QDInfoRow)self.rows[ip.row].integerValue) {
        case QDRowNumber:
            cell.textLabel.text = [self isAppId] ? [NSString stringWithFormat:@"ID %@", self.app] : @"Số điện thoại";
            cell.detailTextLabel.text = self.number.length ? QDFormatNumber(QDNormalizeVN(self.number).length ? QDNormalizeVN(self.number) : self.number) : @"Số ẩn";
            cell.detailTextLabel.textColor = UIColor.systemGreenColor;
            cell.imageView.image = QDSquareIcon([self isAppId] ? @"person.fill" : @"phone.fill", UIColor.systemGreenColor);
            if (self.number.length) cell.accessoryView = [self copyAccessory:UIColor.systemGreenColor action:@selector(doCopy)];
            break;
        case QDRowNote: {
            NSString *note = [self noteText];
            cell.textLabel.text = @"Ghi chú";
            cell.detailTextLabel.text = note ?: @"Thêm ghi chú";
            cell.detailTextLabel.numberOfLines = 2;
            cell.detailTextLabel.textColor = note ? UIColor.labelColor : UIColor.systemGreenColor;
            cell.imageView.image = QDSquareIcon(@"note.text", [UIColor colorWithRed:1 green:0.8 blue:0.25 alpha:1]);
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
            break;
        }
        case QDRowSMS:
            cell.textLabel.text = @"Nhắn tin";
            cell.textLabel.textColor = UIColor.systemGreenColor;
            cell.detailTextLabel.text = nil;
            cell.imageView.image = [UIImage systemImageNamed:@"message.fill"];
            cell.imageView.tintColor = UIColor.systemGreenColor;
            break;
        case QDRowCarrier:
            cell.textLabel.text = @"Nhà mạng";
            cell.detailTextLabel.text = QDCarrierFor(self.number);
            cell.imageView.image = QDSquareIcon(@"antenna.radiowaves.left.and.right", UIColor.systemRedColor);
            break;
        case QDRowLabel:
            cell.textLabel.text = @"Nhãn";
            cell.detailTextLabel.text = QDLabelFor(self.number) ?: @"Thêm nhãn";
            cell.imageView.image = QDSquareIcon(@"tag.fill", UIColor.systemPinkColor);
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
            break;
        case QDRowZalo:
            cell.textLabel.text = @"Zalo";
            cell.detailTextLabel.text = [self zaloLink];
            cell.detailTextLabel.textColor = UIColor.systemBlueColor;
            cell.imageView.image = QDSquareIcon(@"#Zalo", [UIColor colorWithRed:0.04 green:0.45 blue:1 alpha:1]);
            cell.accessoryView = [self copyAccessory:[UIColor colorWithRed:0.04 green:0.45 blue:1 alpha:1] action:@selector(doCopyZalo)];
            break;
        case QDRowZaloCopy:
            cell.textLabel.text = @"Sao chép link Zalo";
            cell.textLabel.textColor = UIColor.systemBlueColor;
            cell.detailTextLabel.text = nil;
            break;
        case QDRowCopy:
            cell.textLabel.text = [self isAppId] ? [NSString stringWithFormat:@"Sao chép ID %@", self.app] : @"Sao chép số";
            cell.textLabel.textColor = UIColor.systemBlueColor;
            cell.detailTextLabel.text = nil;
            break;
        case QDRowAddContact:
            cell.textLabel.text = @"Thêm vào danh bạ";
            cell.textLabel.textColor = UIColor.systemBlueColor;
            cell.detailTextLabel.text = nil;
            cell.imageView.image = [UIImage systemImageNamed:@"person.crop.circle.badge.plus"];
            cell.imageView.tintColor = UIColor.systemBlueColor;
            break;
        case QDRowEditContact:
            cell.textLabel.text = @"Sửa liên hệ";
            cell.textLabel.textColor = UIColor.systemBlueColor;
            cell.detailTextLabel.text = nil;
            cell.imageView.image = [UIImage systemImageNamed:@"pencil.circle"];
            cell.imageView.tintColor = UIColor.systemBlueColor;
            break;
        case QDRowAppCall:
            cell.textLabel.text = [NSString stringWithFormat:@"Gọi qua %@", self.app];
            cell.textLabel.textColor = UIColor.systemGreenColor;
            cell.detailTextLabel.text = nil;
            cell.imageView.image = [UIImage systemImageNamed:@"phone.fill"];
            cell.imageView.tintColor = UIColor.systemGreenColor;
            break;
        case QDRowAppOpen:
            cell.textLabel.text = [NSString stringWithFormat:@"Mở %@", self.app];
            cell.textLabel.textColor = UIColor.systemBlueColor;
            cell.detailTextLabel.text = nil;
            cell.imageView.image = [UIImage systemImageNamed:@"arrow.up.forward.app"];
            cell.imageView.tintColor = UIColor.systemBlueColor;
            break;
        case QDRowRemind:
            cell.textLabel.text = @"Nhắc gọi lại";
            cell.textLabel.textColor = UIColor.systemOrangeColor;
            cell.detailTextLabel.text = nil;
            cell.imageView.image = [UIImage systemImageNamed:@"alarm.fill"];
            cell.imageView.tintColor = UIColor.systemOrangeColor;
            break;
        case QDRowFavorite:
            cell.textLabel.text = @"Thêm vào 10 số";
            cell.textLabel.textColor = UIColor.systemBlueColor;
            cell.detailTextLabel.text = nil;
            break;
    }
    return cell;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (ip.section == kSecHistory) {   // chạm dòng có ghi âm = nghe
        NSDictionary *r = [QDRecordings.shared recordForCall:self.history[ip.row]];
        if (r) { [QDRecordings.shared togglePlay:r from:self]; [tv reloadData]; }
        return;
    }
    if (ip.section != kSecInfo) return;
    switch ((QDInfoRow)self.rows[ip.row].integerValue) {
        case QDRowNumber:   [self doCall]; break;
        case QDRowCarrier:  break;
        case QDRowNote: [self editNote]; break;
        case QDRowSMS: {
            NSString *n = QDNormalizeVN(self.number).length ? QDNormalizeVN(self.number) : self.number;
            [UIApplication.sharedApplication openURL:[NSURL URLWithString:[@"sms:" stringByAppendingString:n]] options:@{} completionHandler:nil];
            break;
        }
        case QDRowLabel: {
            QDAskLabel(self, self.number, ^{
                [self updateSubLabel];
                [self.tableView reloadData];
            });
            break;
        }
        case QDRowZalo:     [self doZalo]; break;
        case QDRowZaloCopy:
            UIPasteboard.generalPasteboard.string = [@"https://" stringByAppendingString:[self zaloLink]];
            QDFlash(self, @"Đã sao chép link Zalo");
            break;
        case QDRowCopy:     [self doCopy]; break;
        case QDRowAppCall:  [self doCall]; break;
        case QDRowAppOpen:  QDOpenAppBundle(self.providerId); break;
        case QDRowAddContact: [self addToContacts]; break;
        case QDRowEditContact: [self editContact]; break;
        case QDRowRemind: [self doRemind:[tv cellForRowAtIndexPath:ip] ?: tv]; break;
        case QDRowFavorite:
            if (self.onAddFavorite) self.onAddFavorite([self displayName], self.number);
            break;
    }
}

#pragma mark - Ghi chú (dùng chung với khung cuộc gọi)

- (NSString *)noteText {
    CFPreferencesAppSynchronize(CFSTR("com.tweak.quickdial.notes"));
    NSDictionary *d = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("notes"), CFSTR("com.tweak.quickdial.notes")));
    NSString *s = [d isKindOfClass:NSDictionary.class] ? d[QDNormalizeVN(self.number)] : nil;
    return [s isKindOfClass:NSString.class] && s.length ? s : nil;
}

- (void)editNote {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Ghi chú" message:QDFormatNumber(self.number) preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.text = [self noteText]; tf.placeholder = @"Vd: cần 2PN, tầm 12tr, xem cuối tuần"; tf.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    __weak UIAlertController *wa = a;
    [a addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"Lưu" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        NSString *t = [wa.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        CFPreferencesAppSynchronize(CFSTR("com.tweak.quickdial.notes"));
        NSDictionary *old = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("notes"), CFSTR("com.tweak.quickdial.notes")));
        NSMutableDictionary *d = [old isKindOfClass:NSDictionary.class] ? [old mutableCopy] : [NSMutableDictionary dictionary];
        NSString *k = QDNormalizeVN(self.number);
        if (t.length) d[k] = t; else [d removeObjectForKey:k];
        CFPreferencesSetAppValue(CFSTR("notes"), (__bridge CFPropertyListRef)d, CFSTR("com.tweak.quickdial.notes"));
        CFPreferencesAppSynchronize(CFSTR("com.tweak.quickdial.notes"));
        [self.tableView reloadData];
    }]];
    [self presentViewController:a animated:YES completion:nil];
}


@end
