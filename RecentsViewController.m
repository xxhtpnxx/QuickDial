// Tab Gần đây: 10 số tự chọn (2 hàng × 5), bộ lọc, danh sách cuộc gọi, thống kê tháng.

#import "QDBackground.h"
#import "RecentsViewController.h"
#import "QDContactsUI.h"
#import "QDRecColors.h"
#import "QDStore.h"
#import "QDRecordings.h"
#import "PhoneUtils.h"
#import "QDSettings.h"
#import "CallDetailViewController.h"
#import <objc/runtime.h>
#import <ContactsUI/ContactsUI.h>

static NSString *const kFavKey = @"favorites";
static NSString *const kMergeKey = @"mergeByNumber";
static const NSInteger kFavCount = 10;

static UIColor *hexColor(uint32_t v) {
    return [UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0 green:((v >> 8) & 0xFF) / 255.0 blue:(v & 0xFF) / 255.0 alpha:1];
}

// Giao diện mới (đồng bộ Bàn phím bố cục A2) — cùng công tắc "set.dialLayout"
static BOOL QDRecNewUI(void) {
    id v = [NSUserDefaults.standardUserDefaults objectForKey:@"set.dialLayout"];
    return v ? [v boolValue] : YES;
}
static UIColor *QDRecTeal(void) { return hexColor(0x2DD4BF); }
static UIColor *QDRecPurple(void) { return hexColor(0xA855F7); }
static UIColor *QDRecFavColor(NSInteger i) {
    static uint32_t c[] = {0x30D158, 0x0A84FF, 0xFF9F0A, 0xBF5AF2, 0xFF375F, 0x64D2FF, 0xFFD60A, 0x2DD4BF, 0xFF453A, 0x5E5CE6};
    return hexColor(c[((i % 10) + 10) % 10]);
}

// Màu tuỳ chỉnh cho tên / số theo loại cuộc gọi (Cài đặt → Màu tên & số). Số chưa chỉnh = màu tên nhạt 80%
static uint32_t QDRecKindDefault(NSString *k) {
    if ([k isEqual:@"miss"]) return 0xFF453A;
    if ([k isEqual:@"app"]) return 0x64D2FF;
    if ([k isEqual:@"in"]) return 0x0A84FF;
    return 0x30D158;
}
UIColor *QDRecKindColor(NSString *kind, BOOL number) {
    UIColor *name = QDBGColorFromHex([NSUserDefaults.standardUserDefaults stringForKey:[@"set.cName." stringByAppendingString:kind]], hexColor(QDRecKindDefault(kind)));
    if (!number) return name;
    NSString *h = [NSUserDefaults.standardUserDefaults stringForKey:[@"set.cNum." stringByAppendingString:kind]];
    return h.length ? QDBGColorFromHex(h, name) : [name colorWithAlphaComponent:0.8];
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
@property (nonatomic, strong) NSLayoutConstraint *cw, *ch, *nh;
@property (nonatomic, strong) CAGradientLayer *ring;
@property (nonatomic, strong) CALayer *glow;
- (void)setNeon:(UIColor *)c;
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
            (_cw = [_circle.widthAnchor constraintEqualToConstant:46]),
            (_ch = [_circle.heightAnchor constraintEqualToConstant:46]),
            [_nameLabel.topAnchor constraintEqualToAnchor:_circle.bottomAnchor constant:4],
            [_nameLabel.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [_nameLabel.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
            [_nameLabel.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
            (_nh = [_nameLabel.heightAnchor constraintEqualToConstant:15]),   // cố định để tên không bị hàng dưới đè
        ]];
        [_nameLabel setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
    }
    return self;
}
- (void)setHighlighted:(BOOL)h {
    [super setHighlighted:h];
    self.alpha = h ? 0.5 : 1;
}
// Vòng viền chuyển màu (màu riêng → ngọc) phát sáng, giống Bàn phím
- (void)setNeon:(UIColor *)c {
    self.cw.constant = self.ch.constant = 36;
    self.circle.layer.cornerRadius = 18;
    self.nh.constant = 13;
    self.nameLabel.font = [UIFont systemFontOfSize:10];
    if (!c) { [self.ring removeFromSuperlayer]; [self.glow removeFromSuperlayer]; self.ring = nil; self.glow = nil; self.circle.layer.borderWidth = 1.5; return; }
    self.circle.layer.borderWidth = 0;
    if (!self.ring) {
        self.glow = [CALayer layer];
        self.glow.shadowOffset = CGSizeZero; self.glow.shadowRadius = 5; self.glow.shadowOpacity = 0.55;
        [self.layer insertSublayer:self.glow atIndex:0];
        self.ring = [CAGradientLayer layer];
        self.ring.type = kCAGradientLayerConic;
        self.ring.startPoint = CGPointMake(0.5, 0.5); self.ring.endPoint = CGPointMake(0.5, 0);
        CAShapeLayer *m = [CAShapeLayer layer];
        m.fillColor = UIColor.clearColor.CGColor; m.strokeColor = UIColor.blackColor.CGColor; m.lineWidth = 2;
        self.ring.mask = m;
        [self.layer addSublayer:self.ring];
    }
    self.ring.colors = @[(id)c.CGColor, (id)QDRecTeal().CGColor, (id)c.CGColor];
    self.glow.shadowColor = c.CGColor;
    [self setNeedsLayout];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    if (!self.ring) return;
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    CGRect r = CGRectInset(self.circle.frame, -2, -2);
    self.ring.frame = r; self.glow.frame = r;
    ((CAShapeLayer *)self.ring.mask).path = [UIBezierPath bezierPathWithOvalInRect:CGRectInset(CGRectMake(0, 0, r.size.width, r.size.height), 1, 1)].CGPath;
    self.glow.shadowPath = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(0, 0, r.size.width, r.size.height)].CGPath;
    [CATransaction commit];
}
@end

#pragma mark - Dòng kẻ trên/dưới ô tìm kiếm

@interface QDDivider : UIView
@property (nonatomic, strong) CAGradientLayer *grad;
- (void)applyStyle:(NSInteger)style;
@end

@implementation QDDivider
- (instancetype)init {
    if ((self = [super initWithFrame:CGRectZero])) {
        _grad = [CAGradientLayer layer];
        _grad.startPoint = CGPointMake(0, 0.5);
        _grad.endPoint = CGPointMake(1, 0.5);
        [self.layer addSublayer:_grad];
        self.userInteractionEnabled = NO;
    }
    return self;
}
- (void)layoutSubviews { [super layoutSubviews]; self.grad.frame = self.bounds; }
- (void)applyStyle:(NSInteger)style {
    self.hidden = style == 0;
    self.layer.shadowOpacity = 0;
    UIColor *teal = [UIColor colorWithRed:0.169 green:0.851 blue:0.788 alpha:1];
    switch (style) {
        case 1:
            self.grad.colors = @[(id)[UIColor colorWithWhite:0.18 alpha:1].CGColor, (id)[UIColor colorWithWhite:0.18 alpha:1].CGColor];
            self.grad.locations = nil;
            break;
        case 2:
            self.grad.colors = @[(id)[teal colorWithAlphaComponent:0].CGColor, (id)teal.CGColor, (id)[teal colorWithAlphaComponent:0].CGColor];
            self.grad.locations = @[@0, @0.5, @1];
            self.layer.shadowColor = teal.CGColor;
            self.layer.shadowOffset = CGSizeZero;
            self.layer.shadowRadius = 4;
            self.layer.shadowOpacity = 0.8;
            break;
        case 3:
            self.grad.colors = @[(id)[UIColor colorWithRed:1 green:0.839 blue:0.039 alpha:0.9].CGColor, (id)[UIColor.systemBlueColor colorWithAlphaComponent:0.9].CGColor,
                                 (id)[UIColor.systemGreenColor colorWithAlphaComponent:0.9].CGColor, (id)[UIColor.systemRedColor colorWithAlphaComponent:0.9].CGColor,
                                 (id)[UIColor colorWithRed:0.392 green:0.824 blue:1 alpha:0.9].CGColor];
            self.grad.locations = nil;
            break;
        default: break;
    }
}
@end

#pragma mark - Thanh lọc viền neon

static void QDGlow(UIView *v, UIColor *c, BOOL on) {
    v.layer.shadowColor = c.CGColor;
    v.layer.shadowOffset = CGSizeZero;
    v.layer.shadowRadius = on ? 6 : 0;
    v.layer.shadowOpacity = on ? 0.85 : 0;
}

@interface QDNeonSegment : UIControl
@property (nonatomic) NSInteger selectedSegmentIndex;
@property (nonatomic, strong) NSArray<UIButton *> *buttons;
@property (nonatomic, strong) NSArray<UIColor *> *colors;
@property (nonatomic) BOOL flat;     // kiểu mới: 1 thanh nền chung, ô chọn viền ngọc
- (instancetype)initWithItems:(NSArray<NSString *> *)items;
- (void)setColor:(UIColor *)c atIndex:(NSUInteger)i;
@end

@implementation QDNeonSegment
- (instancetype)initWithItems:(NSArray<NSString *> *)items {
    if ((self = [super initWithFrame:CGRectZero])) {
        NSMutableArray *bs = [NSMutableArray array];
        for (NSUInteger i = 0; i < items.count; i++) {
            UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
            [b setTitle:items[i] forState:UIControlStateNormal];
            b.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
            b.titleLabel.adjustsFontSizeToFitWidth = YES;
            b.titleLabel.minimumScaleFactor = 0.75;
            b.layer.cornerRadius = 5;
            b.layer.borderWidth = 1;
            b.tag = (NSInteger)i;
            [b addTarget:self action:@selector(tap:) forControlEvents:UIControlEventTouchUpInside];
            [bs addObject:b];
        }
        self.buttons = bs;
        UIStackView *st = [[UIStackView alloc] initWithArrangedSubviews:bs];
        st.distribution = UIStackViewDistributionFillEqually;
        st.spacing = 5;
        st.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:st];
        [NSLayoutConstraint activateConstraints:@[
            [st.topAnchor constraintEqualToAnchor:self.topAnchor], [st.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
            [st.leadingAnchor constraintEqualToAnchor:self.leadingAnchor], [st.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
            [self.heightAnchor constraintEqualToConstant:32],
        ]];
        NSMutableArray *cs = [NSMutableArray array];
        for (NSUInteger i = 0; i < items.count; i++) [cs addObject:UIColor.whiteColor];
        self.colors = cs;
    }
    return self;
}
- (void)setColor:(UIColor *)c atIndex:(NSUInteger)i {
    NSMutableArray *cs = [self.colors mutableCopy];
    if (i < cs.count) cs[i] = c;
    self.colors = cs;
    [self restyle];
}
- (void)setSelectedSegmentIndex:(NSInteger)i { _selectedSegmentIndex = i; [self restyle]; }
- (void)tap:(UIButton *)b {
    if (b.tag == self.selectedSegmentIndex) return;
    [[[UISelectionFeedbackGenerator alloc] init] selectionChanged];
    self.selectedSegmentIndex = b.tag;
    [self sendActionsForControlEvents:UIControlEventValueChanged];
}
- (void)restyle {
    if (self.flat) {
        self.backgroundColor = [UIColor colorWithWhite:0.165 alpha:1];
        self.layer.cornerRadius = 11;
        UIColor *t = QDRecTeal();
        for (UIButton *b in self.buttons) {
            BOOL on = b.tag == self.selectedSegmentIndex;
            [b setTitleColor:on ? t : [UIColor colorWithWhite:0.7 alpha:1] forState:UIControlStateNormal];
            b.titleLabel.font = [UIFont systemFontOfSize:13.5 weight:on ? UIFontWeightBold : UIFontWeightMedium];
            b.layer.cornerRadius = 8;
            b.layer.borderColor = (on ? [t colorWithAlphaComponent:0.7] : UIColor.clearColor).CGColor;
            b.backgroundColor = on ? [UIColor colorWithRed:0x1D / 255.0 green:0x1A / 255.0 blue:0x24 / 255.0 alpha:1] : UIColor.clearColor;
            QDGlow(b, t, NO);
        }
        return;
    }
    for (UIButton *b in self.buttons) {
        UIColor *c = self.colors[b.tag];
        BOOL on = b.tag == self.selectedSegmentIndex;
        [b setTitleColor:c forState:UIControlStateNormal];
        [b setTitleColor:[c colorWithAlphaComponent:0.5] forState:UIControlStateHighlighted];
        b.titleLabel.font = [UIFont systemFontOfSize:14 weight:on ? UIFontWeightBold : UIFontWeightMedium];
        b.layer.borderColor = [c colorWithAlphaComponent:on ? 1 : 0.45].CGColor;
        b.backgroundColor = on ? [c colorWithAlphaComponent:0.18] : UIColor.clearColor;
        QDGlow(b, c, on);
    }
}
@end

#pragma mark - Ô cuộc gọi

@interface QDCallCell : UITableViewCell
@property (nonatomic, strong) UIView *dot;
@property (nonatomic, strong) UILabel *title;
@property (nonatomic, strong) UILabel *sub;
@property (nonatomic, strong) UILabel *time;
@property (nonatomic, strong) UILabel *detail;
@property (nonatomic, strong) UIButton *rec;      // ▶ nghe ghi âm (Ghi âm XS)
@property (nonatomic, strong) NSLayoutConstraint *titleBeforeRec;   // bật khi có nút ▶
@property (nonatomic, strong) UIView *icon;            // kiểu mới: ô tròn chiều gọi
@property (nonatomic, strong) UIImageView *iconArrow;
@property (nonatomic, strong) UILabel *iconText;
@property (nonatomic, strong) CAGradientLayer *iconFill;
@property (nonatomic, strong) NSLayoutConstraint *titleAfterDot, *titleAfterIcon;
- (void)setKindColor:(UIColor *)c symbol:(NSString *)sym text:(NSString *)t style:(NSInteger)st;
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
        _rec = QDRecPlayButton(15);
        _rec.hidden = YES;
        for (UIView *v in @[_dot, _title, _sub, _time, _detail, _rec]) {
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
            (_titleAfterDot = [_title.leadingAnchor constraintEqualToAnchor:_dot.trailingAnchor constant:12]),
            [_title.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:9],
            [_title.trailingAnchor constraintLessThanOrEqualToAnchor:_time.leadingAnchor constant:-8],
            [_sub.leadingAnchor constraintEqualToAnchor:_title.leadingAnchor],
            [_sub.topAnchor constraintEqualToAnchor:_title.bottomAnchor constant:2],
            [_sub.trailingAnchor constraintLessThanOrEqualToAnchor:_detail.leadingAnchor constant:-8],
            [_time.trailingAnchor constraintEqualToAnchor:m.trailingAnchor],
            [_time.firstBaselineAnchor constraintEqualToAnchor:_title.firstBaselineAnchor],
            [_detail.trailingAnchor constraintEqualToAnchor:m.trailingAnchor],
            [_detail.firstBaselineAnchor constraintEqualToAnchor:_sub.firstBaselineAnchor],
            // ▶ nhỏ, căn giữa theo chiều dọc của dòng, đứng trước cột giờ/thời lượng
            [_rec.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor],
            [_rec.trailingAnchor constraintLessThanOrEqualToAnchor:_time.leadingAnchor constant:-6],
            [_rec.trailingAnchor constraintLessThanOrEqualToAnchor:_detail.leadingAnchor constant:-6],
            [_rec.widthAnchor constraintEqualToConstant:24], [_rec.heightAnchor constraintEqualToConstant:24],
            [_sub.trailingAnchor constraintLessThanOrEqualToAnchor:_rec.leadingAnchor constant:-4],
        ]];
        NSLayoutConstraint *hug1 = [_rec.trailingAnchor constraintEqualToAnchor:_time.leadingAnchor constant:-6];
        NSLayoutConstraint *hug2 = [_rec.trailingAnchor constraintEqualToAnchor:_detail.leadingAnchor constant:-6];
        hug1.priority = 700; hug2.priority = 700;
        hug1.active = hug2.active = YES;
        _titleBeforeRec = [_title.trailingAnchor constraintLessThanOrEqualToAnchor:_rec.leadingAnchor constant:-4];

        _icon = [UIView new];
        _icon.layer.cornerRadius = 18;
        _icon.hidden = YES;
        _iconFill = [CAGradientLayer layer];
        _iconFill.cornerRadius = 18;
        _iconFill.frame = CGRectMake(0, 0, 36, 36);
        [_icon.layer addSublayer:_iconFill];
        _iconArrow = [UIImageView new];
        _iconArrow.contentMode = UIViewContentModeCenter;
        _iconText = [UILabel new];
        _iconText.font = [UIFont systemFontOfSize:6.5 weight:UIFontWeightHeavy];
        _iconText.textAlignment = NSTextAlignmentCenter;
        for (UIView *v in @[_iconArrow, _iconText]) { v.translatesAutoresizingMaskIntoConstraints = NO; [_icon addSubview:v]; }
        _icon.translatesAutoresizingMaskIntoConstraints = NO;
        [self.contentView addSubview:_icon];
        [NSLayoutConstraint activateConstraints:@[
            [_icon.leadingAnchor constraintEqualToAnchor:m.leadingAnchor constant:-4],
            [_icon.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor],
            [_icon.widthAnchor constraintEqualToConstant:36], [_icon.heightAnchor constraintEqualToConstant:36],
            [_iconArrow.centerXAnchor constraintEqualToAnchor:_icon.centerXAnchor],
            [_iconArrow.centerYAnchor constraintEqualToAnchor:_icon.centerYAnchor constant:-4],
            [_iconText.centerXAnchor constraintEqualToAnchor:_icon.centerXAnchor],
            [_iconText.topAnchor constraintEqualToAnchor:_iconArrow.bottomAnchor constant:1],
        ]];
        _titleAfterIcon = [_title.leadingAnchor constraintEqualToAnchor:_icon.trailingAnchor constant:10];
    }
    return self;
}
// 0 nền mờ chuyển màu · 1 viền neon phát sáng · 2 nút đặc 3D
- (void)setKindColor:(UIColor *)c symbol:(NSString *)sym text:(NSString *)t style:(NSInteger)st {
    self.icon.hidden = NO; self.dot.hidden = YES;
    self.titleAfterDot.active = NO; self.titleAfterIcon.active = YES;
    BOOL solid = st == 2;
    self.iconArrow.image = [UIImage systemImageNamed:sym withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:12 weight:UIImageSymbolWeightHeavy]];
    self.iconArrow.tintColor = solid ? UIColor.whiteColor : c;
    self.iconText.text = t;
    self.iconText.textColor = solid ? UIColor.whiteColor : (st == 1 ? c : [UIColor colorWithWhite:0.88 alpha:1]);
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    if (st == 0) {
        self.iconFill.colors = @[(id)[c colorWithAlphaComponent:0.35].CGColor, (id)[c colorWithAlphaComponent:0.07].CGColor];
        self.iconFill.startPoint = CGPointZero; self.iconFill.endPoint = CGPointMake(1, 1);
        self.icon.layer.borderWidth = 1; self.icon.layer.borderColor = [c colorWithAlphaComponent:0.6].CGColor;
        self.icon.layer.shadowOpacity = 0;
    } else if (st == 1) {
        self.iconFill.colors = @[(id)[UIColor colorWithWhite:0.11 alpha:1].CGColor, (id)[UIColor colorWithWhite:0.11 alpha:1].CGColor];
        self.icon.layer.borderWidth = 1.5; self.icon.layer.borderColor = c.CGColor;
        self.icon.layer.shadowColor = c.CGColor; self.icon.layer.shadowOffset = CGSizeZero; self.icon.layer.shadowRadius = 5; self.icon.layer.shadowOpacity = 0.7;
    } else {
        self.iconFill.colors = @[(id)c.CGColor, (id)[c colorWithAlphaComponent:0.55].CGColor];
        self.iconFill.startPoint = CGPointMake(0.3, 0.2); self.iconFill.endPoint = CGPointMake(0.8, 1);
        self.icon.layer.borderWidth = 0;
        self.icon.layer.shadowColor = c.CGColor; self.icon.layer.shadowOffset = CGSizeMake(0, 2); self.icon.layer.shadowRadius = 4; self.icon.layer.shadowOpacity = 0.45;
    }
    [CATransaction commit];
}
@end

#pragma mark - Lịch chọn ngày

@interface QDCalendarSheet : UIViewController
@property (nonatomic, strong) NSDate *selected;
@property (nonatomic, strong) NSSet<NSString *> *daysWithCalls;   // "yyyy-MM-dd"
@property (nonatomic, assign) BOOL filtering;
@property (nonatomic, copy) void (^onPick)(NSDate *day);          // nil = bỏ lọc
@property (nonatomic, strong) NSDate *pending;                    // ngày đang chọn, chờ xác nhận
@property (nonatomic, assign) NSInteger month, year;              // tháng/năm đang xem
@property (nonatomic, strong) UIButton *monthButton, *yearButton, *confirmButton;
@property (nonatomic, strong) NSArray<UIButton *> *dayButtons;    // 6 × 7
@property (nonatomic, strong) NSCalendar *cal;
@end

@implementation QDCalendarSheet

- (NSString *)keyY:(NSInteger)y m:(NSInteger)m d:(NSInteger)d {
    return [NSString stringWithFormat:@"%04ld-%02ld-%02ld", (long)y, (long)m, (long)d];
}

- (UIButton *)pillWithAction:(UIAction *)action {
    UIButtonConfiguration *c = [UIButtonConfiguration tintedButtonConfiguration];
    c.baseForegroundColor = UIColor.systemGreenColor;
    c.baseBackgroundColor = UIColor.systemGreenColor;
    c.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    return [UIButton buttonWithConfiguration:c primaryAction:action];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.cal = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
    self.cal.firstWeekday = 2;   // Thứ 2 đầu tuần

    NSDateComponents *dc = [self.cal components:NSCalendarUnitYear | NSCalendarUnitMonth fromDate:self.selected ?: NSDate.date];
    self.month = dc.month;
    self.year = dc.year;
    self.pending = self.selected;
    __weak typeof(self) ws = self;

    UILabel *title = [UILabel new];
    title.text = @"Xem cuộc gọi theo ngày";
    title.font = [UIFont systemFontOfSize:18 weight:UIFontWeightSemibold];
    title.textAlignment = NSTextAlignmentCenter;

    // Hàng chọn tháng / năm (bấm chọn từ danh sách, không cuộn)
    UIButton *prev = [UIButton systemButtonWithImage:[UIImage systemImageNamed:@"chevron.left"] target:self action:@selector(prevMonth)];
    UIButton *next = [UIButton systemButtonWithImage:[UIImage systemImageNamed:@"chevron.right"] target:self action:@selector(nextMonth)];
    prev.tintColor = next.tintColor = UIColor.systemGreenColor;
    self.monthButton = [self pillWithAction:nil];
    self.yearButton = [self pillWithAction:nil];
    self.monthButton.showsMenuAsPrimaryAction = YES;
    self.yearButton.showsMenuAsPrimaryAction = YES;
    UIStackView *head = [[UIStackView alloc] initWithArrangedSubviews:@[prev, self.monthButton, self.yearButton, next]];
    head.spacing = 10;
    head.alignment = UIStackViewAlignmentCenter;
    head.distribution = UIStackViewDistributionFill;
    [prev.widthAnchor constraintEqualToConstant:36].active = YES;
    [next.widthAnchor constraintEqualToConstant:36].active = YES;
    [self.monthButton.widthAnchor constraintEqualToAnchor:self.yearButton.widthAnchor].active = YES;

    // Thứ
    NSMutableArray *wd = [NSMutableArray array];
    for (NSString *t in @[@"T2", @"T3", @"T4", @"T5", @"T6", @"T7", @"CN"]) {
        UILabel *l = [UILabel new];
        l.text = t;
        l.font = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
        l.textColor = UIColor.secondaryLabelColor;
        l.textAlignment = NSTextAlignmentCenter;
        [wd addObject:l];
    }
    UIStackView *week = [[UIStackView alloc] initWithArrangedSubviews:wd];
    week.distribution = UIStackViewDistributionFillEqually;

    // Lưới ngày 6 × 7
    NSMutableArray *btns = [NSMutableArray array];
    NSMutableArray *rows = [NSMutableArray array];
    for (int r = 0; r < 6; r++) {
        NSMutableArray *rb = [NSMutableArray array];
        for (int c = 0; c < 7; c++) {
            UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
            b.titleLabel.font = [UIFont systemFontOfSize:17];
            b.layer.cornerRadius = 21;
            [b addTarget:self action:@selector(dayTapped:) forControlEvents:UIControlEventTouchUpInside];
            UIView *dot = [UIView new];
            dot.tag = 99;
            dot.backgroundColor = UIColor.systemGreenColor;
            dot.layer.cornerRadius = 2.5;
            dot.userInteractionEnabled = NO;
            dot.translatesAutoresizingMaskIntoConstraints = NO;
            [b addSubview:dot];
            [NSLayoutConstraint activateConstraints:@[
                [dot.centerXAnchor constraintEqualToAnchor:b.centerXAnchor],
                [dot.bottomAnchor constraintEqualToAnchor:b.bottomAnchor constant:-3],
                [dot.widthAnchor constraintEqualToConstant:5],
                [dot.heightAnchor constraintEqualToConstant:5],
                [b.heightAnchor constraintEqualToConstant:42],
            ]];
            [rb addObject:b];
            [btns addObject:b];
        }
        UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:rb];
        row.distribution = UIStackViewDistributionFillEqually;
        row.spacing = 4;
        [rows addObject:row];
    }
    self.dayButtons = btns;
    UIStackView *grid = [[UIStackView alloc] initWithArrangedSubviews:rows];
    grid.axis = UILayoutConstraintAxisVertical;
    grid.spacing = 4;

    UILabel *hint = [UILabel new];
    hint.text = @"Chọn tháng, năm ở trên → chạm vào ngày → bấm Xác nhận. Chấm xanh là ngày có cuộc gọi.";
    hint.font = [UIFont systemFontOfSize:12];
    hint.textColor = UIColor.secondaryLabelColor;
    hint.numberOfLines = 0;
    hint.textAlignment = NSTextAlignmentCenter;

    UIButtonConfiguration *(^cfg)(NSString *, UIColor *) = ^UIButtonConfiguration *(NSString *t, UIColor *c) {
        UIButtonConfiguration *x = [UIButtonConfiguration tintedButtonConfiguration];
        x.title = t; x.baseForegroundColor = c; x.baseBackgroundColor = c;
        x.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
        return x;
    };
    NSMutableArray *bb = [NSMutableArray array];
    [bb addObject:[UIButton buttonWithConfiguration:cfg(@"Hôm nay", UIColor.systemGreenColor)
                                      primaryAction:[UIAction actionWithHandler:^(UIAction *a) { [ws pick:NSDate.date]; }]]];
    if (self.filtering)
        [bb addObject:[UIButton buttonWithConfiguration:cfg(@"Bỏ lọc ngày", UIColor.systemRedColor)
                                          primaryAction:[UIAction actionWithHandler:^(UIAction *a) { [ws pick:nil]; }]]];
    UIStackView *bar = [[UIStackView alloc] initWithArrangedSubviews:bb];
    bar.spacing = 10;
    bar.distribution = UIStackViewDistributionFillEqually;

    UIButtonConfiguration *cc = [UIButtonConfiguration filledButtonConfiguration];
    cc.baseBackgroundColor = UIColor.systemGreenColor;
    cc.baseForegroundColor = UIColor.blackColor;
    cc.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    self.confirmButton = [UIButton buttonWithConfiguration:cc primaryAction:[UIAction actionWithHandler:^(UIAction *a) {
        if (ws.pending) [ws pick:ws.pending];
    }]];

    UIStackView *st = [[UIStackView alloc] initWithArrangedSubviews:@[title, head, week, grid, hint, bar, self.confirmButton]];
    st.axis = UILayoutConstraintAxisVertical;
    st.spacing = 12;
    [st setCustomSpacing:6 afterView:week];
    st.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:st];
    UILayoutGuide *g = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [st.topAnchor constraintEqualToAnchor:g.topAnchor constant:18],
        [st.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:16],
        [st.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-16],
        [head.heightAnchor constraintEqualToConstant:40],
        [bar.heightAnchor constraintEqualToConstant:40],
        [self.confirmButton.heightAnchor constraintEqualToConstant:50],
    ]];
    [self reloadMonth];
}

- (void)setTitle:(NSString *)t onButton:(UIButton *)b {
    UIButtonConfiguration *c = b.configuration;
    c.attributedTitle = [[NSAttributedString alloc] initWithString:t attributes:@{ NSFontAttributeName: [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold] }];
    b.configuration = c;
}

- (void)reloadMonth {
    NSDateComponents *now = [self.cal components:NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay fromDate:NSDate.date];
    __weak typeof(self) ws = self;

    // Menu tháng
    [self setTitle:[NSString stringWithFormat:@"Tháng %ld ▾", (long)self.month] onButton:self.monthButton];
    NSMutableArray *mi = [NSMutableArray array];
    for (NSInteger m = 1; m <= 12; m++) {
        UIAction *a = [UIAction actionWithTitle:[NSString stringWithFormat:@"Tháng %ld", (long)m] image:nil identifier:nil handler:^(UIAction *x) {
            ws.month = m; [ws reloadMonth];
        }];
        a.state = (m == self.month) ? UIMenuElementStateOn : UIMenuElementStateOff;
        if (self.year == now.year && m > now.month) a.attributes = UIMenuElementAttributesDisabled;
        [mi addObject:a];
    }
    self.monthButton.menu = [UIMenu menuWithTitle:@"Chọn tháng" children:mi];

    // Menu năm: từ năm có cuộc gọi cũ nhất (ít nhất 5 năm) đến năm nay
    NSInteger minYear = now.year - 5;
    for (NSString *k in self.daysWithCalls) minYear = MIN(minYear, [[k substringToIndex:4] integerValue]);
    [self setTitle:[NSString stringWithFormat:@"%ld ▾", (long)self.year] onButton:self.yearButton];
    NSMutableArray *yi = [NSMutableArray array];
    for (NSInteger y = now.year; y >= minYear; y--) {
        UIAction *a = [UIAction actionWithTitle:[NSString stringWithFormat:@"Năm %ld", (long)y] image:nil identifier:nil handler:^(UIAction *x) {
            ws.year = y;
            if (y == now.year && ws.month > now.month) ws.month = now.month;
            [ws reloadMonth];
        }];
        a.state = (y == self.year) ? UIMenuElementStateOn : UIMenuElementStateOff;
        [yi addObject:a];
    }
    self.yearButton.menu = [UIMenu menuWithTitle:@"Chọn năm" children:yi];

    // Lưới ngày
    NSDateComponents *first = [NSDateComponents new];
    first.year = self.year; first.month = self.month; first.day = 1;
    NSDate *firstDate = [self.cal dateFromComponents:first];
    NSInteger days = [self.cal rangeOfUnit:NSCalendarUnitDay inUnit:NSCalendarUnitMonth forDate:firstDate].length;
    NSInteger wk = [self.cal component:NSCalendarUnitWeekday fromDate:firstDate];   // 1 = CN
    NSInteger offset = (wk + 5) % 7;                                                 // T2 = 0
    NSDateComponents *sel = self.pending ? [self.cal components:NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay fromDate:self.pending] : nil;

    for (NSInteger i = 0; i < (NSInteger)self.dayButtons.count; i++) {
        UIButton *b = self.dayButtons[i];
        NSInteger d = i - offset + 1;
        UIView *dot = [b viewWithTag:99];
        if (d < 1 || d > days) {
            [b setTitle:@"" forState:UIControlStateNormal];
            b.enabled = NO; b.backgroundColor = UIColor.clearColor; dot.hidden = YES; b.tag = 0;
            continue;
        }
        b.tag = d;
        [b setTitle:[NSString stringWithFormat:@"%ld", (long)d] forState:UIControlStateNormal];
        BOOL future = (self.year > now.year) || (self.year == now.year && (self.month > now.month || (self.month == now.month && d > now.day)));
        BOOL isToday = (self.year == now.year && self.month == now.month && d == now.day);
        BOOL isSel = sel && sel.year == self.year && sel.month == self.month && sel.day == d;
        b.enabled = !future;
        b.backgroundColor = isSel ? UIColor.systemGreenColor : UIColor.clearColor;
        UIColor *fg = future ? UIColor.tertiaryLabelColor : (isSel ? UIColor.blackColor : (isToday ? UIColor.systemGreenColor : UIColor.labelColor));
        [b setTitleColor:fg forState:UIControlStateNormal];
        [b setTitleColor:UIColor.tertiaryLabelColor forState:UIControlStateDisabled];
        b.titleLabel.font = [UIFont systemFontOfSize:17 weight:(isSel || isToday) ? UIFontWeightSemibold : UIFontWeightRegular];
        dot.hidden = ![self.daysWithCalls containsObject:[self keyY:self.year m:self.month d:d]];
        dot.backgroundColor = isSel ? UIColor.blackColor : UIColor.systemGreenColor;
    }
    [self updateConfirm];
}

- (void)prevMonth {
    if (--self.month < 1) { self.month = 12; self.year--; }
    [self reloadMonth];
}

- (void)nextMonth {
    NSDateComponents *now = [self.cal components:NSCalendarUnitYear | NSCalendarUnitMonth fromDate:NSDate.date];
    if (self.year == now.year && self.month >= now.month) return;
    if (++self.month > 12) { self.month = 1; self.year++; }
    [self reloadMonth];
}

- (void)dayTapped:(UIButton *)b {
    if (b.tag < 1) return;
    NSDateComponents *c = [NSDateComponents new];
    c.year = self.year; c.month = self.month; c.day = b.tag;
    self.pending = [self.cal dateFromComponents:c];
    [[UISelectionFeedbackGenerator new] selectionChanged];
    [self reloadMonth];
}

- (void)updateConfirm {
    NSDateFormatter *f = [NSDateFormatter new];
    f.dateFormat = @"dd/MM/yyyy";
    [self setTitle:self.pending ? [NSString stringWithFormat:@"Xác nhận · Xem ngày %@", [f stringFromDate:self.pending]] : @"Chọn một ngày trên lịch"
          onButton:self.confirmButton];
    self.confirmButton.enabled = (self.pending != nil);
}

- (void)pick:(NSDate *)day {
    void (^cb)(NSDate *) = self.onPick;
    [self dismissViewControllerAnimated:YES completion:^{ if (cb) cb(day); }];
}

@end

#pragma mark - Màn hình

@interface RecentsViewController () <UITableViewDataSource, UITableViewDelegate, CNContactPickerDelegate>
@property (nonatomic, strong) UITableView *table;
@property (nonatomic, strong) UIView *statsBar;
@property (nonatomic, strong) QDNeonSegment *filter;
@property (nonatomic, strong) NSArray<QDFavSlot *> *slots;
@property (nonatomic, strong) UILabel *statsLabel;
@property (nonatomic, strong) UISearchTextField *searchField;
@property (nonatomic, strong) NSLayoutConstraint *searchH, *searchW;
@property (nonatomic, strong) QDDivider *lineTop, *lineBottom;
@property (nonatomic, strong) NSArray<NSString *> *dayTitles;
@property (nonatomic, strong) NSArray<NSArray<QDCall *> *> *dayCalls;
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *favorites;
@property (nonatomic, assign) NSInteger pickingSlot;
@property (nonatomic, strong) NSDate *filterDay;                  // nil = không lọc ngày
@property (nonatomic, strong) UIButton *dayBtn, *monthBtn, *yearBtn, *todayBtn, *clearDayBtn;
@property (nonatomic, strong) NSArray<QDCall *> *dayRaw, *dayGrouped, *dayMerged;
@property (nonatomic, strong) UIView *searchBorder;
@property (nonatomic, strong) CAGradientLayer *searchBorderGrad;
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
    QDApplyAppBackground(self);
    __weak typeof(self) wrec = self;
    [NSNotificationCenter.defaultCenter addObserverForName:QDRecordingsChangedNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(NSNotification *n) { [wrec recRefreshVisible]; }];
    [NSNotificationCenter.defaultCenter addObserverForName:QDRecPlaybackNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(NSNotification *n) { [wrec recRefreshVisible]; }];
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    [self loadFavorites];

    // Ô tìm kiếm nằm sát danh sách (dưới hàng Ngày/Tháng/Năm), cỡ chỉnh trong Cài đặt
    self.searchField = [UISearchTextField new];
    self.searchField.placeholder = @"Tìm tên hoặc số";
    self.searchField.returnKeyType = UIReturnKeySearch;
    self.searchField.autocorrectionType = UITextAutocorrectionTypeNo;
    self.searchField.clearButtonMode = UITextFieldViewModeWhileEditing;
    [self.searchField addTarget:self action:@selector(rebuild) forControlEvents:UIControlEventEditingChanged];
    [self.searchField addTarget:self action:@selector(searchDone) forControlEvents:UIControlEventEditingDidEndOnExit];
    self.searchField.translatesAutoresizingMaskIntoConstraints = NO;
    self.searchField.borderStyle = UITextBorderStyleNone;
    self.searchField.backgroundColor = QDAppPanelColor([UIColor colorWithWhite:0.11 alpha:1]);
    self.searchField.layer.masksToBounds = YES;
    UIImageView *lens = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"magnifyingglass"]];
    lens.tintColor = UIColor.secondaryLabelColor;
    lens.contentMode = UIViewContentModeCenter;
    lens.frame = CGRectMake(0, 0, 26, 20);
    self.searchField.leftView = lens;
    self.searchField.leftViewMode = UITextFieldViewModeAlways;
    self.lineTop = [QDDivider new];
    self.lineBottom = [QDDivider new];
    for (UIView *v in @[self.lineTop, self.lineBottom]) v.translatesAutoresizingMaskIntoConstraints = NO;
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
    BOOL nu = QDRecNewUI();
    UIStackView *grid = [[UIStackView alloc] initWithArrangedSubviews:rows];
    grid.axis = UILayoutConstraintAxisVertical;
    grid.spacing = nu ? 4 : 10;
    grid.translatesAutoresizingMaskIntoConstraints = NO;
    if (nu) {
        UIView *panel = [UIView new];
        panel.backgroundColor = QDAppPanelColor([UIColor colorWithWhite:0.165 alpha:1]);
        panel.layer.cornerRadius = 16;
        panel.layer.cornerCurve = kCACornerCurveContinuous;
        panel.translatesAutoresizingMaskIntoConstraints = NO;
        [self.view addSubview:panel];
        [self.view addSubview:grid];
        [NSLayoutConstraint activateConstraints:@[
            [panel.topAnchor constraintEqualToAnchor:grid.topAnchor constant:-7], [panel.bottomAnchor constraintEqualToAnchor:grid.bottomAnchor constant:6],
            [panel.leadingAnchor constraintEqualToAnchor:grid.leadingAnchor constant:-2], [panel.trailingAnchor constraintEqualToAnchor:grid.trailingAnchor constant:2],
        ]];
    } else [self.view addSubview:grid];

    self.filter = [[QDNeonSegment alloc] initWithItems:nu ? @[@"Tất cả", @"Đi", @"Đến", @"Nhỡ", @"App"] : @[@"Tất cả", @"Gọi đi", @"Gọi đến", @"Nhỡ", @"Qua app"]];
    self.filter.flat = nu;
    [self.filter setColor:QDSettingColorAll() atIndex:0];
    [self.filter setColor:UIColor.systemBlueColor atIndex:1];
    [self.filter setColor:UIColor.systemGreenColor atIndex:2];
    [self.filter setColor:UIColor.systemRedColor atIndex:3];
    [self.filter setColor:[UIColor colorWithRed:0.392 green:0.824 blue:1 alpha:1] atIndex:4];
    self.filter.selectedSegmentIndex = 0;
    [self.filter addTarget:self action:@selector(rebuild) forControlEvents:UIControlEventValueChanged];
    self.filter.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.filter];

    // Chọn ngày nhanh: Ngày / Tháng / Năm mỗi thứ 1 ô
    self.dayBtn = [self datePill];
    self.monthBtn = [self datePill];
    self.yearBtn = [self datePill];
    self.todayBtn = [self datePill];
    [self.todayBtn addTarget:self action:@selector(todayOrClear) forControlEvents:UIControlEventTouchUpInside];
    self.clearDayBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.clearDayBtn setImage:[UIImage systemImageNamed:@"xmark.circle.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:20]] forState:UIControlStateNormal];
    self.clearDayBtn.tintColor = UIColor.secondaryLabelColor;
    self.clearDayBtn.accessibilityLabel = @"Bỏ lọc ngày";
    [self.clearDayBtn addTarget:self action:@selector(clearDay) forControlEvents:UIControlEventTouchUpInside];
    [self.clearDayBtn.widthAnchor constraintEqualToConstant:30].active = YES;
    // 4 ô bằng nhau, thẳng hàng với thanh lọc phía trên (nút ✕ gộp vào ô "Hôm nay" khi đang lọc)
    UIStackView *dateRow = [[UIStackView alloc] initWithArrangedSubviews:@[self.dayBtn, self.monthBtn, self.yearBtn, self.todayBtn]];
    dateRow.spacing = 5;
    dateRow.alignment = UIStackViewAlignmentFill;
    dateRow.distribution = UIStackViewDistributionFillEqually;
    dateRow.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:dateRow];
    [self.view addSubview:self.searchField];
    [self.view addSubview:self.lineTop];
    [self.view addSubview:self.lineBottom];
    if (!nu) [dateRow.heightAnchor constraintEqualToConstant:32].active = YES;

    self.table = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    if (@available(iOS 15.0, *)) self.table.sectionHeaderTopPadding = 0;
    self.table.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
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
    statsBar.backgroundColor = QDAppPanelColor(UIColor.secondarySystemBackgroundColor);
    self.statsBar = statsBar;
    statsBar.translatesAutoresizingMaskIntoConstraints = NO;
    [statsBar addSubview:self.statsLabel];
    [self.view addSubview:statsBar];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    if (nu) {
        // Thứ tự mới: Yêu thích → ô tìm → lọc → ngày; bỏ 2 vạch kẻ
        self.lineTop.hidden = self.lineBottom.hidden = YES;
        UIView *sb = [UIView new];   // viền tím → ngọc quanh ô tìm
        sb.userInteractionEnabled = NO;
        sb.translatesAutoresizingMaskIntoConstraints = NO;
        CAGradientLayer *g = [CAGradientLayer layer];
        g.colors = @[(id)QDRecPurple().CGColor, (id)QDRecTeal().CGColor];
        g.startPoint = CGPointMake(0, 0.5); g.endPoint = CGPointMake(1, 0.5);
        CAShapeLayer *mk = [CAShapeLayer layer];
        mk.fillColor = UIColor.clearColor.CGColor; mk.strokeColor = UIColor.blackColor.CGColor; mk.lineWidth = 1.3;
        g.mask = mk;
        [sb.layer addSublayer:g];
        self.searchBorder = sb; self.searchBorderGrad = g;
        [self.view addSubview:sb];
        [NSLayoutConstraint activateConstraints:@[
            [grid.topAnchor constraintEqualToAnchor:safe.topAnchor constant:10],
            [grid.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:14],
            [grid.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-14],
            [self.searchField.topAnchor constraintEqualToAnchor:grid.bottomAnchor constant:16],
            [self.searchField.centerXAnchor constraintEqualToAnchor:safe.centerXAnchor],
            [sb.topAnchor constraintEqualToAnchor:self.searchField.topAnchor], [sb.bottomAnchor constraintEqualToAnchor:self.searchField.bottomAnchor],
            [sb.leadingAnchor constraintEqualToAnchor:self.searchField.leadingAnchor], [sb.trailingAnchor constraintEqualToAnchor:self.searchField.trailingAnchor],
            [self.filter.topAnchor constraintEqualToAnchor:self.searchField.bottomAnchor constant:8],
            [self.filter.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:12],
            [self.filter.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-12],
            [dateRow.topAnchor constraintEqualToAnchor:self.filter.bottomAnchor constant:6],
            [dateRow.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:12],
            [dateRow.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-12],
            [self.table.topAnchor constraintEqualToAnchor:dateRow.bottomAnchor constant:6],
        ]];
        [dateRow.heightAnchor constraintEqualToConstant:28].active = YES;
        dateRow.spacing = 6;
    } else [NSLayoutConstraint activateConstraints:@[
        [grid.topAnchor constraintEqualToAnchor:safe.topAnchor constant:8],
        [grid.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:12],
        [grid.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-12],
        [self.filter.topAnchor constraintEqualToAnchor:grid.bottomAnchor constant:12],
        [self.filter.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:12],
        [self.filter.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-12],
        [dateRow.topAnchor constraintEqualToAnchor:self.filter.bottomAnchor constant:8],
        [dateRow.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:12],
        [dateRow.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-12],
        [self.lineTop.topAnchor constraintEqualToAnchor:dateRow.bottomAnchor constant:7],
        [self.lineTop.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.lineTop.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.lineTop.heightAnchor constraintEqualToConstant:1],
        [self.searchField.topAnchor constraintEqualToAnchor:self.lineTop.bottomAnchor constant:7],
        [self.searchField.centerXAnchor constraintEqualToAnchor:safe.centerXAnchor],
        [self.lineBottom.topAnchor constraintEqualToAnchor:self.searchField.bottomAnchor constant:7],
        [self.lineBottom.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.lineBottom.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.lineBottom.heightAnchor constraintEqualToConstant:1],
        [self.table.topAnchor constraintEqualToAnchor:self.lineBottom.bottomAnchor constant:2],
    ]];
    [NSLayoutConstraint activateConstraints:@[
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

    self.searchH = [self.searchField.heightAnchor constraintEqualToConstant:28];
    self.searchW = [self.searchField.widthAnchor constraintEqualToConstant:300];
    self.searchH.active = self.searchW.active = YES;
    [self applySearchSize];
    [self renderSlots];
    [self syncDateRow];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(reloadData)
                                               name:UIApplicationDidBecomeActiveNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(fontChanged:)
                                               name:QDSettingsChangedNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self.table selector:@selector(reloadData)
                                               name:QDLabelsChangedNotification object:nil];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [QDRecordings.shared stop];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self loadFavorites];   // có thể vừa thêm từ tab Bàn phím
    [self reloadData];
}

- (void)fontChanged:(NSNotification *)n {
    if (!n.object || [n.object isEqual:@"set.historyLimit"]) [self reloadData];
    if (!n.object || [n.object isEqual:@"set.colorAll"]) [self.filter setColor:QDSettingColorAll() atIndex:0];
    if (!n.object || [n.object isEqual:@"set.colorToday"]) [self syncDateRow];
    if (!n.object || [n.object hasPrefix:@"set.search"]) [self applySearchSize];
    self.statsBar.backgroundColor = QDAppPanelColor(UIColor.secondarySystemBackgroundColor);
    self.searchField.backgroundColor = QDAppPanelColor([UIColor colorWithWhite:0.11 alpha:1]);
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
    [self syncDateRow];
}

#pragma mark - Ô chọn Ngày / Tháng / Năm

- (UIButton *)datePill {
    UIButtonConfiguration *cfg = [UIButtonConfiguration plainButtonConfiguration];
    cfg.contentInsets = NSDirectionalEdgeInsetsMake(4, 6, 4, 6);
    cfg.imagePadding = 3;
    cfg.background.cornerRadius = 5;
    cfg.titleAlignment = UIButtonConfigurationTitleAlignmentCenter;
    cfg.background.strokeWidth = 1;
    UIButton *b = [UIButton buttonWithConfiguration:cfg primaryAction:nil];
    b.titleLabel.adjustsFontSizeToFitWidth = YES;
    return b;
}

// Viền neon: mỗi ô một màu, sáng lên khi đang lọc
- (UIColor *)pillColor:(UIButton *)b {
    if (QDRecNewUI()) return QDRecTeal();
    if (b == self.dayBtn)   return UIColor.systemOrangeColor;
    if (b == self.monthBtn) return UIColor.systemPinkColor;
    if (b == self.yearBtn)  return [UIColor colorWithRed:0.776 green:0.957 blue:0.196 alpha:1];
    return QDSettingColorToday();
}

- (void)setPill:(UIButton *)b text:(NSString *)t active:(BOOL)on {
    UIColor *c = [self pillColor:b];
    UIButtonConfiguration *cfg = b.configuration;
    cfg.attributedTitle = [[NSAttributedString alloc] initWithString:t attributes:@{
        NSFontAttributeName: [UIFont monospacedDigitSystemFontOfSize:QDRecNewUI() ? 13 : 15 weight:on ? UIFontWeightBold : UIFontWeightMedium],
        NSForegroundColorAttributeName: c }];
    if (b != self.todayBtn && !QDRecNewUI())
        cfg.image = [UIImage systemImageNamed:@"calendar" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:11 weight:UIImageSymbolWeightMedium]];
    cfg.baseForegroundColor = c;
    cfg.background.strokeColor = QDRecNewUI() ? (on || b == self.todayBtn ? c : [UIColor colorWithWhite:0.32 alpha:1]) : [c colorWithAlphaComponent:on ? 1 : 0.55];
    if (QDRecNewUI()) { cfg.background.cornerRadius = 9; if (!on && b != self.todayBtn) cfg.attributedTitle = [[NSAttributedString alloc] initWithString:t attributes:@{NSFontAttributeName: [UIFont systemFontOfSize:13 weight:UIFontWeightMedium], NSForegroundColorAttributeName: [UIColor colorWithWhite:0.7 alpha:1]}]; }
    cfg.background.backgroundColor = on ? [c colorWithAlphaComponent:0.18] : UIColor.clearColor;
    b.configuration = cfg;
    QDGlow(b, c, on);
}

- (NSDateComponents *)baseComps {
    NSCalendar *cal = NSCalendar.currentCalendar;
    return [cal components:NSCalendarUnitDay | NSCalendarUnitMonth | NSCalendarUnitYear fromDate:self.filterDay ?: [NSDate date]];
}

- (void)applyComps:(NSDateComponents *)c {
    NSCalendar *cal = NSCalendar.currentCalendar;
    NSDateComponents *first = [NSDateComponents new];
    first.year = c.year; first.month = c.month; first.day = 1;
    NSDate *m = [cal dateFromComponents:first];
    NSInteger maxDay = [cal rangeOfUnit:NSCalendarUnitDay inUnit:NSCalendarUnitMonth forDate:m].length;
    first.day = MIN(MAX(c.day, 1), maxDay);
    NSDate *d = [cal dateFromComponents:first];
    if (!d) return;
    [[[UISelectionFeedbackGenerator alloc] init] selectionChanged];
    [self applyDay:[cal startOfDayForDate:d]];
}

- (void)syncDateRow {
    if (!self.dayBtn) return;
    NSCalendar *cal = NSCalendar.currentCalendar;
    NSDateComponents *c = [self baseComps];
    BOOL on = self.filterDay != nil;
    [self setPill:self.dayBtn text:on ? [NSString stringWithFormat:@"Ngày %02ld ▾", (long)c.day] : @"Ngày ▾" active:on];
    [self setPill:self.monthBtn text:on ? [NSString stringWithFormat:@"Th %02ld ▾", (long)c.month] : @"Tháng ▾" active:on];
    [self setPill:self.yearBtn text:on ? [NSString stringWithFormat:@"%ld ▾", (long)c.year] : @"Năm ▾" active:on];
    [self setPill:self.todayBtn text:on ? @"✕ Bỏ lọc" : @"Hôm nay" active:on];

    // Ngày: 1 → số ngày của tháng đang chọn
    NSDateComponents *f = [NSDateComponents new];
    f.year = c.year; f.month = c.month; f.day = 1;
    NSInteger days = [cal rangeOfUnit:NSCalendarUnitDay inUnit:NSCalendarUnitMonth forDate:[cal dateFromComponents:f]].length;
    __weak typeof(self) ws = self;
    NSMutableArray *dItems = [NSMutableArray array];
    for (NSInteger d = days; d >= 1; d--) {
        UIAction *a = [UIAction actionWithTitle:[NSString stringWithFormat:@"Ngày %ld", (long)d] image:nil identifier:nil handler:^(UIAction *x) {
            NSDateComponents *b = [ws baseComps]; b.day = d; [ws applyComps:b];
        }];
        a.state = (on && d == c.day) ? UIMenuElementStateOn : UIMenuElementStateOff;
        [dItems insertObject:a atIndex:0];
    }
    self.dayBtn.menu = [UIMenu menuWithTitle:@"Chọn ngày" children:dItems];
    self.dayBtn.showsMenuAsPrimaryAction = YES;

    NSMutableArray *mItems = [NSMutableArray array];
    for (NSInteger m = 1; m <= 12; m++) {
        UIAction *a = [UIAction actionWithTitle:[NSString stringWithFormat:@"Tháng %ld", (long)m] image:nil identifier:nil handler:^(UIAction *x) {
            NSDateComponents *b = [ws baseComps]; b.month = m; [ws applyComps:b];
        }];
        a.state = (on && m == c.month) ? UIMenuElementStateOn : UIMenuElementStateOff;
        [mItems addObject:a];
    }
    self.monthBtn.menu = [UIMenu menuWithTitle:@"Chọn tháng" children:mItems];
    self.monthBtn.showsMenuAsPrimaryAction = YES;

    NSInteger thisYear = [cal component:NSCalendarUnitYear fromDate:[NSDate date]];
    NSMutableArray *yItems = [NSMutableArray array];
    for (NSInteger y = thisYear; y >= thisYear - 6; y--) {
        UIAction *a = [UIAction actionWithTitle:[NSString stringWithFormat:@"Năm %ld", (long)y] image:nil identifier:nil handler:^(UIAction *x) {
            NSDateComponents *b = [ws baseComps]; b.year = y; [ws applyComps:b];
        }];
        a.state = (on && y == c.year) ? UIMenuElementStateOn : UIMenuElementStateOff;
        [yItems addObject:a];
    }
    self.yearBtn.menu = [UIMenu menuWithTitle:@"Chọn năm" children:yItems];
    self.yearBtn.showsMenuAsPrimaryAction = YES;
}

- (void)todayOrClear {
    if (self.filterDay) [self clearDay]; else [self pickToday];
}

- (void)pickToday {
    [[[UISelectionFeedbackGenerator alloc] init] selectionChanged];
    [self applyDay:[NSCalendar.currentCalendar startOfDayForDate:[NSDate date]]];
}

- (void)clearDay {
    [self applyDay:nil];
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

- (void)showTodayMissed {
    [self loadViewIfNeeded];
    self.searchField.text = @"";
    [self.searchField resignFirstResponder];
    self.filter.selectedSegmentIndex = 3;   // Nhỡ
    [self.navigationController popToRootViewControllerAnimated:NO];
    [self applyDay:[NSCalendar.currentCalendar startOfDayForDate:[NSDate date]]];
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
    NSString *q = foldVN(self.searchField.text ?: @"");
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

- (void)searchDone { [self.searchField resignFirstResponder]; }

- (void)applySearchSize {
    CGFloat h = QDSettingSearchHeight();
    self.searchH.constant = h;
    self.searchField.font = [UIFont systemFontOfSize:MAX(11, round(h * 0.5))];
    self.searchField.layer.cornerRadius = MIN(QDSettingSearchRadius(), h / 2);
    [(UIImageView *)self.searchField.leftView setPreferredSymbolConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:MAX(10, round(h * 0.45))]];
    [self.lineTop applyStyle:QDSettingSearchLine()];
    [self.lineBottom applyStyle:QDSettingSearchLine()];
    [self.view setNeedsLayout];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (self.searchBorder) {
        [CATransaction begin]; [CATransaction setDisableActions:YES];
        self.searchBorderGrad.frame = self.searchBorder.bounds;
        ((CAShapeLayer *)self.searchBorderGrad.mask).path = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(self.searchBorder.bounds, 0.65, 0.65) cornerRadius:self.searchField.layer.cornerRadius].CGPath;
        [CATransaction commit];
    }
    CGFloat full = self.view.safeAreaLayoutGuide.layoutFrame.size.width - 24;
    CGFloat w = round(full * QDSettingSearchWidth() / 100.0);
    if (self.searchW && self.searchW.constant != w) self.searchW.constant = w;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return self.dayTitles.count; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return self.dayCalls[s].count; }
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s { return self.dayTitles[s]; }
- (void)tableView:(UITableView *)tv willDisplayHeaderView:(UIView *)v forSection:(NSInteger)s { QDAppStyleHeader(v); }

- (QDCall *)callAt:(NSIndexPath *)ip { return self.dayCalls[ip.section][ip.row]; }

// Số lạ đã gắn nhãn: hiện nhãn thay cho dãy số
- (NSString *)labelTitleFor:(QDCall *)c {
    if (c.name.length || !c.number.length || (c.app && !QDLooksLikePhone(c.number))) return nil;
    return QDLabelFor(c.number);
}

- (NSString *)displayNameFor:(QDCall *)c {
    if (c.name.length) return c.name;
    NSString *lab = [self labelTitleFor:c];
    if (lab) return [@"🏷 " stringByAppendingString:lab];
    if (c.app && !QDLooksLikePhone(c.number)) return [NSString stringWithFormat:@"Người dùng %@", c.app];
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

    cell.backgroundColor = QDAppBackgroundActive() ? UIColor.clearColor : UIColor.systemBackgroundColor;   // nền app tuỳ chọn hiện xuyên qua
    cell.dot.backgroundColor = colorForCall(c);
    NSString *title = [self displayNameFor:c];
    if (c.count > 1) title = [title stringByAppendingFormat:@" (%ld)", (long)c.count];
    cell.title.text = title;
    BOOL labelTitle = [self labelTitleFor:c] != nil;
    cell.title.textColor = labelTitle ? UIColor.systemPinkColor : colorForCall(c);   // tên/số cùng màu với chấm; nhãn màu hồng

    NSMutableArray *parts = [NSMutableArray array];
    BOOL appId = c.app && !QDLooksLikePhone(c.number);   // mã người dùng Zalo… không phải số điện thoại
    BOOL showNum = (c.name.length || labelTitle) && !appId;
    if (showNum) [parts addObject:QDFormatNumber(c.number)];
    NSString *carrier = appId ? nil : QDCarrierFor(c.number);
    if (carrier) [parts addObject:carrier];
    NSString *tag = QDLabelFor(c.number);
    if (tag && !labelTitle) [parts addObject:[@"#" stringByAppendingString:tag]];
    // Số điện thoại ở dòng phụ cũng mang màu theo loại cuộc gọi
    NSString *subText = parts.count ? [parts componentsJoinedByString:@" · "] : @" ";
    NSMutableAttributedString *sub = [[NSMutableAttributedString alloc] initWithString:subText attributes:@{
        NSForegroundColorAttributeName: UIColor.secondaryLabelColor,
    }];
    if (showNum && c.number.length) {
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
    if (QDRecNewUI()) {
        // Ô tròn chiều gọi: ĐI xanh lá · ĐẾN xanh dương · NHỠ đỏ · APP ngọc
        NSString *sym, *txt, *kind;
        if (c.kind == QDCallMissed) { kind = @"miss"; sym = @"xmark"; txt = @"NHỠ"; }
        else if (c.app) { kind = @"app"; sym = @"bubble.left.fill"; txt = @"APP"; }
        else if (c.kind == QDCallIn) { kind = @"in"; sym = @"arrow.down.left"; txt = @"ĐẾN"; }
        else { kind = @"out"; sym = @"arrow.up.right"; txt = @"ĐI"; }
        UIColor *kc = QDRecKindColor(kind, NO);      // màu tên + icon
        UIColor *numC = QDRecKindColor(kind, YES);   // màu số
        id st = [NSUserDefaults.standardUserDefaults objectForKey:@"set.recIcon"];
        [cell setKindColor:kc symbol:sym text:txt style:st ? [st integerValue] : 0];
        // Tên + số cùng màu cuộc gọi (tên đậm, phát sáng nhẹ; số nhạt hơn)
        cell.title.textColor = labelTitle ? UIColor.systemPinkColor : kc;
        cell.title.layer.shadowColor = kc.CGColor; cell.title.layer.shadowOffset = CGSizeZero;
        cell.title.layer.shadowRadius = 4; cell.title.layer.shadowOpacity = labelTitle ? 0 : 0.35;
        cell.tintColor = QDRecTeal();
        // Tên nhà mạng / app tô màu riêng
        NSMutableAttributedString *sub2 = [cell.sub.attributedText mutableCopy];
        NSString *carrierName = c.app ?: carrier;
        UIColor *cc = carrierName ? QDCarrierColor(carrierName) : nil;
        NSRange r = carrierName ? [sub2.string rangeOfString:carrierName] : NSMakeRange(NSNotFound, 0);
        if (cc && r.location != NSNotFound) {
            [sub2 addAttribute:NSForegroundColorAttributeName value:cc range:r];
            [sub2 addAttribute:NSFontAttributeName value:[UIFont systemFontOfSize:cell.sub.font.pointSize weight:UIFontWeightBold] range:r];
        }
        if (showNum && c.number.length) [sub2 addAttribute:NSForegroundColorAttributeName value:numC range:NSMakeRange(0, MIN(sub2.length, QDFormatNumber(c.number).length))];
        cell.sub.attributedText = sub2;
    } else {
        cell.icon.hidden = YES; cell.dot.hidden = NO;
        cell.title.layer.shadowOpacity = 0;
        cell.titleAfterIcon.active = NO; cell.titleAfterDot.active = YES;
    }
    cell.detail.textColor = UIColor.secondaryLabelColor;

    // ▶ nếu cuộc gọi có ghi âm trong Ghi âm XS
    // Nút ▶ chỉ có trong trang chi tiết (bấm ⓘ), danh sách để gọn
    NSDictionary *rec = nil;
    cell.rec.hidden = YES;
    cell.titleBeforeRec.active = rec != nil;
    if (rec) {
        cell.rec.accessibilityIdentifier = rec[@"id"];
        QDRecUpdatePlayButton(cell.rec, rec);
        if (!cell.rec.allTargets.count) {
            [cell.rec addTarget:self action:@selector(recTapped:) forControlEvents:UIControlEventTouchUpInside];
            [cell.rec addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(recLongPress:)]];
        }
        if ([rec[@"id"] isEqual:QDRecordings.shared.playingID]) {
            QDRecordings *R = QDRecordings.shared;
            cell.detail.text = [NSString stringWithFormat:@"%@ / %@", QDDurationText(R.currentTime), QDDurationText(R.duration)];
            cell.detail.textColor = UIColor.systemOrangeColor;
        } else {
            cell.detail.textColor = UIColor.secondaryLabelColor;
        }
    }
    return cell;
}

#pragma mark - Ghi âm (Ghi âm XS)

- (NSDictionary *)recForID:(NSString *)rid {
    for (NSIndexPath *ip in self.table.indexPathsForVisibleRows) {
        NSDictionary *r = [QDRecordings.shared recordForCall:[self callAt:ip]];
        if ([r[@"id"] isEqual:rid]) return r;
    }
    return nil;
}

- (void)recTapped:(UIButton *)b {
    [QDRecordings.shared togglePlay:[self recForID:b.accessibilityIdentifier] from:self];
}

- (void)recLongPress:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    NSDictionary *r = [self recForID:g.view.accessibilityIdentifier];
    if (r) QDOpenRecordingInApp(r);
}

- (void)recRefreshVisible {
    NSArray *ips = self.table.indexPathsForVisibleRows;
    if (ips.count) [self.table reloadRowsAtIndexPaths:ips withRowAnimation:UITableViewRowAnimationNone];
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    QDCall *c = [self callAt:ip];
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    [NSUserDefaults.standardUserDefaults setObject:c.number forKey:@"lastNumber"];
    QDDialVia(c.dialHandle ?: c.number, c.providerId, c.handleType);
}

- (void)tableView:(UITableView *)tv accessoryButtonTappedForRowWithIndexPath:(NSIndexPath *)ip {
    QDCall *c = [self callAt:ip];
    CallDetailViewController *d = [[CallDetailViewController alloc] initWithNumber:c.number name:c.name];
    d.providerId = c.providerId;
    d.app = c.app;
    d.dialHandle = c.dialHandle;
    d.handleType = c.handleType;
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
    UIContextualAction *label = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleNormal title:@"Nhãn"
        handler:^(UIContextualAction *a, UIView *v, void (^done)(BOOL)) { QDAskLabel(self, c.number, nil); done(YES); }];
    label.backgroundColor = UIColor.systemPinkColor;
    label.image = [UIImage systemImageNamed:@"tag.fill"];
    UISwipeActionsConfiguration *cfg = [UISwipeActionsConfiguration configurationWithActions:@[zalo, label, remind, copy]];
    cfg.performsFirstActionWithFullSwipe = NO;
    return cfg;
}

- (UIContextMenuConfiguration *)tableView:(UITableView *)tv contextMenuConfigurationForRowAtIndexPath:(NSIndexPath *)ip point:(CGPoint)point {
    QDCall *c = [self callAt:ip];
    return [UIContextMenuConfiguration configurationWithIdentifier:nil previewProvider:nil actionProvider:^UIMenu *(NSArray *s) {
        UIAction *call = [UIAction actionWithTitle:@"Gọi" image:[UIImage systemImageNamed:@"phone"] identifier:nil handler:^(UIAction *a) { QDDialVia(c.dialHandle ?: c.number, c.providerId, c.handleType); }];
        UIAction *zalo = [UIAction actionWithTitle:@"Tìm trên Zalo" image:[UIImage systemImageNamed:@"bubble.left"] identifier:nil handler:^(UIAction *a) { QDOpenZalo(c.number); }];
        UIAction *fbs = [UIAction actionWithTitle:@"Tìm căn" image:[UIImage systemImageNamed:@"magnifyingglass"] identifier:nil handler:^(UIAction *a) { QDSearchFacebook(c.number); }];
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
        return [UIMenu menuWithTitle:[self displayNameFor:c] children:QDLooksLikePhone(c.number) ? @[call, zalo, fbs, copy, label, remind, fav, info] : @[call, zalo, copy, label, remind, fav, info]];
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
            if (QDRecNewUI()) {
                UIColor *fc = QDRecFavColor(s.tag);
                [s setNeon:fc];
                s.circle.textColor = fc;
                s.circle.backgroundColor = [UIColor colorWithWhite:0.11 alpha:1];
                s.circle.font = [UIFont systemFontOfSize:13 weight:UIFontWeightBold];
                s.nameLabel.textColor = [UIColor colorWithWhite:0.82 alpha:1];
            }
        } else {
            s.circle.text = @"+";
            s.circle.textColor = UIColor.secondaryLabelColor;
            s.circle.backgroundColor = UIColor.clearColor;
            s.circle.layer.borderColor = [UIColor colorWithWhite:0.4 alpha:1].CGColor;
            s.circle.font = [UIFont systemFontOfSize:22 weight:UIFontWeightLight];
            s.nameLabel.text = @"Thêm";
            s.nameLabel.textColor = UIColor.secondaryLabelColor;
            if (QDRecNewUI()) { [s setNeon:nil]; s.circle.font = [UIFont systemFontOfSize:18 weight:UIFontWeightLight]; }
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
    // Giữ lâu → mở luôn bảng Thông tin; nút "Ô" trên thanh tiêu đề mở menu sửa ô (đổi người, đổi tên, chuyển, xoá)
    NSString *nm = [[QDStore shared] nameForNumber:f[@"number"]] ?: s.nameLabel.text;
    CallDetailViewController *d = [[CallDetailViewController alloc] initWithNumber:f[@"number"] name:nm];
    objc_setAssociatedObject(d, "qdSlot", s, OBJC_ASSOCIATION_RETAIN);
    UIBarButtonItem *slotItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"star.square.on.square"] style:UIBarButtonItemStylePlain target:self action:@selector(slotMenuFromDetail:)];
    d.navigationItem.leftItemsSupplementBackButton = YES;
    d.navigationItem.leftBarButtonItem = slotItem;
    [self.navigationController pushViewController:d animated:YES];
}

- (void)slotMenuFromDetail:(UIBarButtonItem *)item {
    UIViewController *d = self.navigationController.topViewController;
    QDFavSlot *s = objc_getAssociatedObject(d, "qdSlot");
    [self.navigationController popViewControllerAnimated:NO];
    if (s) [self slotMenu:s];
}

- (void)slotMenu:(QDFavSlot *)s {
    NSInteger i = s.tag;
    NSDictionary *f = self.favorites[i];
    if (![f[@"number"] length]) return;

    UIAlertController *a = [UIAlertController alertControllerWithTitle:s.nameLabel.text message:QDFormatNumber(f[@"number"])
                                                        preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:@"Tìm trên Zalo" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { QDOpenZalo(f[@"number"]); }]];
    [a addAction:[UIAlertAction actionWithTitle:@"🔍 Tìm căn" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { QDSearchFacebook(f[@"number"]); }]];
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
        QDPickContactNumber(self, ^(NSString *name, NSString *number) { [self addFavoriteName:name number:number atSlot:i]; });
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
