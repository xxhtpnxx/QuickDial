// Phone Magic — bàn phím số tối giản, mở lên là gọi.

#import "QDBackground.h"
#import "DialViewController.h"
#import "QDContactsUI.h"
#import "QDSimPicker.h"
#import "PhoneUtils.h"
#import "QDNumberPopover.h"
#import "QDSettings.h"
#import "QDStore.h"
#import "CallDetailViewController.h"
#import "RecentsViewController.h"
#import "QDRecordings.h"
#import <AudioToolbox/AudioToolbox.h>
#import <Contacts/Contacts.h>
#import <ContactsUI/ContactsUI.h>
#import <objc/message.h>
#import <objc/runtime.h>

static NSString *const kLastNumberKey = @"lastNumber";
static CGFloat gKeyScale = 1;   // bố cục mới (A2): phím nhỏ hơn ~15%
#define kKey (round(QDSettingKeySize() * gKeyScale))   // cỡ phím chỉnh trong Cài đặt
static BOOL QDNewDialLayout(void) {
    id v = [NSUserDefaults.standardUserDefaults objectForKey:@"set.dialLayout"];
    return v ? [v boolValue] : YES;
}
static UIColor *QDHexC(NSInteger v) { return [UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0 green:((v >> 8) & 0xFF) / 255.0 blue:(v & 0xFF) / 255.0 alpha:1]; }
static UIColor *QDFavColor(NSInteger i) {
    static NSInteger c[] = {0x30D158, 0x0A84FF, 0xFF9F0A, 0xBF5AF2, 0xFF375F, 0x64D2FF, 0xFFD60A, 0x2DD4BF, 0xFF453A, 0x5E5CE6};
    return QDHexC(c[((i % 10) + 10) % 10]);
}

#pragma mark - Nút phím

@interface QDKeyButton : UIButton
@property (nonatomic, copy) NSString *key;
@property (nonatomic, strong) CAGradientLayer *ring;     // viền bạc ánh kim
@property (nonatomic, strong) CAGradientLayer *inner;    // lòng phím xanh ngọc
@property (nonatomic, strong) CALayer *innerEdge;        // viền xanh đậm bên trong
@property (nonatomic, strong) CALayer *shade;            // tối đi khi bấm
@property (nonatomic, strong) UIImageView *keyImageView;  // phím dạng ảnh
@end

static UIColor *rgb(CGFloat r, CGFloat g, CGFloat b) { return [UIColor colorWithRed:r green:g blue:b alpha:1]; }

static UIFont *roundedFont(CGFloat size, UIFontWeight weight) {
    UIFont *base = [UIFont systemFontOfSize:size weight:weight];
    UIFontDescriptor *fd = [base.fontDescriptor fontDescriptorWithDesign:UIFontDescriptorSystemDesignRounded];
    return fd ? [UIFont fontWithDescriptor:fd size:size] : base;
}

@implementation QDKeyButton

+ (instancetype)keyWithDigit:(NSString *)digit letters:(NSString *)letters {
    QDKeyButton *b = [self buttonWithType:UIButtonTypeCustom];
    b.key = digit;
    b.backgroundColor = UIColor.clearColor;
    b.translatesAutoresizingMaskIntoConstraints = NO;
    [b.widthAnchor constraintEqualToConstant:kKey].active = YES;
    [b.heightAnchor constraintEqualToConstant:kKey].active = YES;

    b.ring = [CAGradientLayer layer];
    b.ring.colors = @[(id)rgb(0.98, 0.98, 0.99).CGColor, (id)rgb(0.62, 0.63, 0.66).CGColor,
                      (id)rgb(0.95, 0.95, 0.96).CGColor, (id)rgb(0.55, 0.56, 0.6).CGColor];
    b.ring.locations = @[@0, @0.45, @0.72, @1];
    b.ring.startPoint = CGPointMake(0.1, 0);
    b.ring.endPoint = CGPointMake(0.9, 1);

    b.inner = [CAGradientLayer layer];
    b.inner.colors = @[(id)rgb(0.66, 0.9, 0.96).CGColor, (id)rgb(0.42, 0.78, 0.88).CGColor, (id)rgb(0.3, 0.68, 0.8).CGColor];
    b.inner.locations = @[@0, @0.55, @1];
    b.inner.startPoint = CGPointMake(0.25, 0);
    b.inner.endPoint = CGPointMake(0.75, 1);

    b.innerEdge = [CALayer layer];
    b.innerEdge.borderWidth = 2;
    b.innerEdge.borderColor = [rgb(0.2, 0.55, 0.68) colorWithAlphaComponent:0.6].CGColor;

    b.shade = [CALayer layer];
    b.shade.backgroundColor = UIColor.blackColor.CGColor;
    b.shade.opacity = 0;

    [b.layer insertSublayer:b.ring atIndex:0];
    [b.layer insertSublayer:b.inner atIndex:1];
    [b.layer insertSublayer:b.innerEdge atIndex:2];
    [b.layer insertSublayer:b.shade atIndex:3];
    b.layer.shadowColor = UIColor.blackColor.CGColor;
    b.layer.shadowOpacity = 0.35;
    b.layer.shadowRadius = 3;
    b.layer.shadowOffset = CGSizeMake(0, 2);

    QDKeyTheme theme = QDSettingKeyTheme();
    CGFloat scale = kKey / 78.0;

    // Bộ "Ảnh phím": dùng ảnh trong Keys/ (giống hệt bộ phím mẫu)
    NSString *imgName = [digit isEqualToString:@"*"] ? @"star" : [digit isEqualToString:@"#"] ? @"hash" : digit;
    NSString *imgPath = [NSBundle.mainBundle pathForResource:[@"key-" stringByAppendingString:imgName] ofType:@"png" inDirectory:@"Keys"];
    UIImage *img = (theme == QDKeyThemeImage && imgPath) ? [UIImage imageWithContentsOfFile:imgPath] : nil;
    if (img) {
        for (CALayer *x in @[b.ring, b.inner, b.innerEdge, b.shade]) x.hidden = YES;
        b.layer.shadowOpacity = 0;
        UIImageView *iv = [[UIImageView alloc] initWithImage:img];
        iv.contentMode = UIViewContentModeScaleAspectFit;
        iv.userInteractionEnabled = NO;
        iv.translatesAutoresizingMaskIntoConstraints = NO;
        [b addSubview:iv];
        [NSLayoutConstraint activateConstraints:@[
            [iv.leadingAnchor constraintEqualToAnchor:b.leadingAnchor],
            [iv.trailingAnchor constraintEqualToAnchor:b.trailingAnchor],
            [iv.topAnchor constraintEqualToAnchor:b.topAnchor],
            [iv.bottomAnchor constraintEqualToAnchor:b.bottomAnchor],
        ]];
        b.keyImageView = iv;
        return b;
    }

    BOOL classic = (theme == QDKeyThemeClassic);
    if (classic) {
        // Cổ điển iOS: phím xám phẳng, chữ trắng
        UIColor *g = [UIColor colorWithWhite:0.2 alpha:1];
        b.ring.colors = @[(id)g.CGColor, (id)g.CGColor];
        b.inner.colors = @[(id)g.CGColor, (id)g.CGColor];
        b.innerEdge.hidden = YES;
        b.layer.shadowOpacity = 0;
    }
    UIColor *red = classic ? UIColor.whiteColor : rgb(0.86, 0.07, 0.12);

    // Số đỏ đậm, viền trắng, có bóng
    UILabel *d = [UILabel new];
    CGFloat size = ([digit isEqualToString:@"*"] ? 46 : 40) * scale;
    d.attributedText = [[NSAttributedString alloc] initWithString:digit attributes:classic ? @{
        NSFontAttributeName: [UIFont systemFontOfSize:size * 0.92 weight:UIFontWeightRegular],
        NSForegroundColorAttributeName: red,
    } : @{
        NSFontAttributeName: roundedFont(size, UIFontWeightHeavy),
        NSForegroundColorAttributeName: red,
        NSStrokeColorAttributeName: UIColor.whiteColor,
        NSStrokeWidthAttributeName: @(-4),
    }];
    if (classic) d.layer.shadowOpacity = 0;
    d.textAlignment = NSTextAlignmentCenter;
    d.layer.shadowColor = UIColor.blackColor.CGColor;
    d.layer.shadowOpacity = 0.4;
    d.layer.shadowRadius = 1.5;
    d.layer.shadowOffset = CGSizeMake(0, 1.5);

    UILabel *l = [UILabel new];
    l.attributedText = [[NSAttributedString alloc] initWithString:letters ?: @" " attributes:@{
        NSFontAttributeName: classic ? [UIFont systemFontOfSize:10 * scale weight:UIFontWeightBold] : roundedFont(11 * scale, UIFontWeightHeavy),
        NSKernAttributeName: @2,
        NSForegroundColorAttributeName: red,
    }];
    l.textAlignment = NSTextAlignmentCenter;

    UIStackView *st = [[UIStackView alloc] initWithArrangedSubviews:letters.length ? @[d, l] : @[d]];
    st.axis = UILayoutConstraintAxisVertical;
    st.alignment = UIStackViewAlignmentCenter;
    st.spacing = -7;
    st.userInteractionEnabled = NO;
    st.translatesAutoresizingMaskIntoConstraints = NO;
    [b addSubview:st];
    [st.centerXAnchor constraintEqualToAnchor:b.centerXAnchor].active = YES;
    [st.centerYAnchor constraintEqualToAnchor:b.centerYAnchor constant:letters.length ? 1 : -1].active = YES;
    return b;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    CGRect r = self.bounds;
    CGRect inRect = CGRectInset(r, 5, 5);
    self.ring.frame = r;
    self.ring.cornerRadius = r.size.width / 2;
    for (CALayer *x in @[self.inner, self.innerEdge, self.shade]) {
        x.frame = inRect;
        x.cornerRadius = inRect.size.width / 2;
    }
    self.layer.shadowPath = [UIBezierPath bezierPathWithOvalInRect:r].CGPath;
    [CATransaction commit];
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    if (self.keyImageView) {
        [UIView animateWithDuration:highlighted ? 0.05 : 0.2 animations:^{
            self.keyImageView.transform = highlighted ? CGAffineTransformMakeScale(0.92, 0.92) : CGAffineTransformIdentity;
            self.keyImageView.alpha = highlighted ? 0.75 : 1;
        }];
        return;
    }
    [CATransaction begin];
    [CATransaction setAnimationDuration:highlighted ? 0 : 0.25];
    self.shade.opacity = highlighted ? 0.28 : 0;
    [CATransaction commit];
}

@end

#pragma mark - Ô số gần đây

@interface QDRecentChip : UIControl
@property (nonatomic, strong) UIView *dot;
@property (nonatomic, strong) UILabel *nameLabel;
@property (nonatomic, strong) UILabel *subLabel;
@property (nonatomic, copy) NSString *number;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *providerId;
@property (nonatomic, copy) NSString *app;
@property (nonatomic, copy) NSString *dialHandle;
@property (nonatomic, assign) NSInteger handleType;
@property (nonatomic, strong) UIButton *infoButton;
@property (nonatomic, strong) UILabel *orderLabel;
@property (nonatomic, strong) UIView *orderPill;
@property (nonatomic, strong) NSArray<NSLayoutConstraint *> *orderCons;
@property (nonatomic, strong) NSArray<NSLayoutConstraint *> *wideCons, *compactCons;
@property (nonatomic, assign) BOOL compact;
@property (nonatomic, strong) UIButton *orderHit;     // vùng chạm số thứ tự (3 cột gọn) → khung thông tin
@property (nonatomic, strong) UIColor *kindColor;
@property (nonatomic, copy) NSString *whenText, *orderText;
@property (nonatomic, assign) NSInteger callKind;
- (void)setOrder:(NSString *)n color:(UIColor *)col style:(NSInteger)st;
@end

@implementation QDRecentChip
- (instancetype)init {
    if ((self = [super init])) {
        self.backgroundColor = [UIColor colorWithWhite:0.13 alpha:1];
        self.layer.cornerRadius = 10;
        _dot = [UIView new];
        _dot.layer.cornerRadius = 3.5;
        _nameLabel = [UILabel new];
        _nameLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
        _subLabel = [UILabel new];
        _subLabel.font = [UIFont monospacedDigitSystemFontOfSize:10 weight:UIFontWeightRegular];
        _subLabel.textColor = UIColor.secondaryLabelColor;
        for (UIView *v in @[_dot, _nameLabel, _subLabel]) {
            v.translatesAutoresizingMaskIntoConstraints = NO;
            v.userInteractionEnabled = NO;
            [self addSubview:v];
        }
        _infoButton = [UIButton buttonWithType:UIButtonTypeSystem];
        [_infoButton setImage:[UIImage systemImageNamed:@"info.circle" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:17]]
                     forState:UIControlStateNormal];
        _infoButton.tintColor = UIColor.systemGreenColor;
        _infoButton.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_infoButton];
        [NSLayoutConstraint activateConstraints:@[
            [_dot.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:8],
            [_dot.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [_dot.widthAnchor constraintEqualToConstant:7],
            [_dot.heightAnchor constraintEqualToConstant:7],
            [_infoButton.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
            [_infoButton.topAnchor constraintEqualToAnchor:self.topAnchor],
            [_infoButton.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
            [_infoButton.widthAnchor constraintEqualToConstant:32],
            [_nameLabel.topAnchor constraintEqualToAnchor:self.topAnchor constant:3],
            [_subLabel.leadingAnchor constraintEqualToAnchor:_nameLabel.leadingAnchor],
            [_subLabel.topAnchor constraintEqualToAnchor:_nameLabel.bottomAnchor constant:0],
        ]];
        // 2 cột: chấm màu + tên, ⓘ bên phải. 3 cột gọn: STT trước tên, không ⓘ, chữ dùng hết bề ngang
        _wideCons = @[
            [_nameLabel.leadingAnchor constraintEqualToAnchor:_dot.trailingAnchor constant:7],
            [_nameLabel.trailingAnchor constraintLessThanOrEqualToAnchor:_infoButton.leadingAnchor],
            [_subLabel.trailingAnchor constraintLessThanOrEqualToAnchor:_infoButton.leadingAnchor]];
        _compactCons = @[
            [_nameLabel.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:27],
            [_nameLabel.trailingAnchor constraintLessThanOrEqualToAnchor:self.trailingAnchor constant:-5],
            [_subLabel.trailingAnchor constraintLessThanOrEqualToAnchor:self.trailingAnchor constant:-5]];
        [NSLayoutConstraint activateConstraints:_wideCons];
        _orderHit = [UIButton buttonWithType:UIButtonTypeCustom];
        _orderHit.translatesAutoresizingMaskIntoConstraints = NO;
        _orderHit.hidden = YES;
        _orderHit.accessibilityLabel = @"Thông tin số";
        _orderPill = [UIView new];
        _orderPill.userInteractionEnabled = NO;
        _orderPill.translatesAutoresizingMaskIntoConstraints = NO;
        [self insertSubview:_orderPill belowSubview:_infoButton];
        _orderLabel = [UILabel new];
        _orderLabel.textAlignment = NSTextAlignmentCenter;
        _orderLabel.userInteractionEnabled = NO;
        _orderLabel.clipsToBounds = YES;
        _orderLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_orderLabel];
    }
    [self addSubview:_orderHit];
    [NSLayoutConstraint activateConstraints:@[
        [_orderHit.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
        [_orderHit.topAnchor constraintEqualToAnchor:self.topAnchor],
        [_orderHit.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
        [_orderHit.widthAnchor constraintEqualToConstant:30]]];
    return self;
}
// Số thứ tự cạnh ⓘ: 0 viên neon theo màu cuộc gọi, 1 huy hiệu đỏ trên góc ⓘ, 2 viên ghép "n ⓘ" viền neon, 3 không (đứng trước tên)
- (void)setOrder:(NSString *)n color:(UIColor *)col style:(NSInteger)st {
    if (self.orderCons) [NSLayoutConstraint deactivateConstraints:self.orderCons];
    self.orderCons = nil;
    self.orderLabel.hidden = self.orderPill.hidden = YES;
    self.orderLabel.layer.shadowOpacity = 0;
    self.orderLabel.layer.masksToBounds = YES;
    self.orderLabel.layer.backgroundColor = nil;
    self.orderLabel.layer.borderWidth = 0;
    self.wideCons.firstObject.constant = (st == 5 && n.length) ? 16 : 7;
    self.dot.hidden = self.compact || (st == 5 && n.length);
    if (st == 3 || !n.length) return;
    UILabel *L = self.orderLabel; UIView *P = self.orderPill;
    L.hidden = NO; L.text = n;
    NSMutableArray *c = [NSMutableArray array];
    if (st == 5) {   // A2: vòng số viền neon đứng trước tên (thay chấm màu), ⓘ giữ bên phải
        L.font = [UIFont monospacedDigitSystemFontOfSize:11 weight:UIFontWeightHeavy];
        L.textColor = col;
        L.backgroundColor = UIColor.clearColor;
        L.layer.backgroundColor = [UIColor colorWithWhite:0 alpha:0.4].CGColor;
        L.layer.borderWidth = 1.5; L.layer.borderColor = col.CGColor;
        L.layer.cornerRadius = 10;
        L.layer.masksToBounds = NO;
        L.layer.shadowColor = col.CGColor; L.layer.shadowRadius = 4; L.layer.shadowOpacity = 0.85; L.layer.shadowOffset = CGSizeZero;
        [c addObjectsFromArray:@[
            [L.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:5],
            [L.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [L.widthAnchor constraintEqualToConstant:20], [L.heightAnchor constraintEqualToConstant:20]]];
    } else if (st == 4) {   // 3 cột gọn: vòng màu nhỏ đứng trước tên
        L.font = [UIFont monospacedDigitSystemFontOfSize:10 weight:UIFontWeightHeavy];
        L.textColor = UIColor.blackColor;
        L.backgroundColor = col;
        L.layer.cornerRadius = 8;
        [c addObjectsFromArray:@[
            [L.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:6],
            [L.centerYAnchor constraintEqualToAnchor:self.nameLabel.centerYAnchor],
            [L.widthAnchor constraintEqualToConstant:16], [L.heightAnchor constraintEqualToConstant:16]]];
    } else if (st == 0) {
        L.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightBold];
        L.textColor = UIColor.blackColor;
        L.backgroundColor = UIColor.clearColor;
        L.layer.backgroundColor = col.CGColor;   // nền vẽ ở layer -> bo tròn mà vẫn có quầng sáng
        L.layer.cornerRadius = 10;
        L.layer.masksToBounds = NO;
        L.layer.shadowColor = col.CGColor; L.layer.shadowRadius = 5; L.layer.shadowOpacity = 0.9; L.layer.shadowOffset = CGSizeZero;
        [c addObjectsFromArray:@[
            [L.trailingAnchor constraintEqualToAnchor:self.infoButton.leadingAnchor constant:1],
            [L.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [L.widthAnchor constraintEqualToConstant:20], [L.heightAnchor constraintEqualToConstant:20],
            [self.nameLabel.trailingAnchor constraintLessThanOrEqualToAnchor:L.leadingAnchor constant:-3],
            [self.subLabel.trailingAnchor constraintLessThanOrEqualToAnchor:L.leadingAnchor constant:-3]]];
    } else if (st == 1) {
        L.font = [UIFont monospacedDigitSystemFontOfSize:10 weight:UIFontWeightBold];
        L.textColor = UIColor.whiteColor;
        L.backgroundColor = UIColor.systemPinkColor;
        L.layer.cornerRadius = 8;
        [c addObjectsFromArray:@[
            [L.centerXAnchor constraintEqualToAnchor:self.infoButton.centerXAnchor constant:9],
            [L.centerYAnchor constraintEqualToAnchor:self.infoButton.centerYAnchor constant:-9],
            [L.widthAnchor constraintEqualToConstant:16], [L.heightAnchor constraintEqualToConstant:16]]];
    } else {
        P.hidden = NO;
        P.backgroundColor = [col colorWithAlphaComponent:0.18];
        P.layer.cornerRadius = 13;
        P.layer.borderWidth = 1.5; P.layer.borderColor = col.CGColor;
        L.font = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightBold];
        L.textColor = col;
        L.backgroundColor = UIColor.clearColor;
        L.layer.cornerRadius = 0;
        [c addObjectsFromArray:@[
            [P.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-3],
            [P.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [P.heightAnchor constraintEqualToConstant:26],
            [P.leadingAnchor constraintEqualToAnchor:L.leadingAnchor constant:-7],
            [L.trailingAnchor constraintEqualToAnchor:self.infoButton.leadingAnchor constant:4],
            [L.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [self.nameLabel.trailingAnchor constraintLessThanOrEqualToAnchor:P.leadingAnchor constant:-3],
            [self.subLabel.trailingAnchor constraintLessThanOrEqualToAnchor:P.leadingAnchor constant:-3]]];
    }
    self.orderCons = c;
    [NSLayoutConstraint activateConstraints:c];
}
- (void)setCompact:(BOOL)c {
    if (_compact == c) return;
    _compact = c;
    [NSLayoutConstraint deactivateConstraints:c ? self.wideCons : self.compactCons];
    [NSLayoutConstraint activateConstraints:c ? self.compactCons : self.wideCons];
    self.dot.hidden = c;
    self.infoButton.hidden = c;
    self.orderHit.hidden = !c;
    if (c) [self bringSubviewToFront:self.orderHit];
}
- (void)setHighlighted:(BOOL)h {
    [super setHighlighted:h];
    self.alpha = h ? 0.55 : 1;
}
@end

static UIColor *QDKindColor(QDCall *c) {
    switch (c.kind) {
        case QDCallMissed: return UIColor.systemRedColor;
        case QDCallIn:     return UIColor.systemGreenColor;
        default:           return UIColor.systemBlueColor;   // gọi đi + không bắt máy
    }
}

#pragma mark - Vòng tròn số yêu thích

static NSString *QDInitials(NSString *name) {
    if (!name.length) return @"?";
    if ([name rangeOfCharacterFromSet:NSCharacterSet.letterCharacterSet].location == NSNotFound) {
        NSString *d = QDNormalizeVN(name);
        return [d substringFromIndex:d.length > 2 ? d.length - 2 : 0];
    }
    NSMutableString *ini = [NSMutableString string];
    for (NSString *part in [name componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceCharacterSet]) {
        if (part.length && ini.length < 2)
            [ini appendString:[[part substringWithRange:[part rangeOfComposedCharacterSequenceAtIndex:0]] uppercaseString]];
    }
    return ini.length ? ini : @"?";
}

@interface QDFavCircle : UIControl
@property (nonatomic, strong) UILabel *circle;
@property (nonatomic, strong) UILabel *nameLabel;
@property (nonatomic, copy) NSString *number;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, strong) NSLayoutConstraint *cw, *ch;
@property (nonatomic, strong) CAGradientLayer *ring;
@property (nonatomic, strong) CALayer *glow;
- (void)setNeonColor:(UIColor *)c size:(CGFloat)sz;
@end

@implementation QDFavCircle
- (instancetype)init {
    if ((self = [super init])) {
        _circle = [UILabel new];
        _circle.textAlignment = NSTextAlignmentCenter;
        _circle.layer.cornerRadius = 17;
        _circle.layer.borderWidth = 1.5;
        _circle.clipsToBounds = YES;
        _circle.adjustsFontSizeToFitWidth = YES;
        _circle.minimumScaleFactor = 0.6;
        _nameLabel = [UILabel new];
        _nameLabel.font = [UIFont systemFontOfSize:10 weight:UIFontWeightRegular];
        _nameLabel.textAlignment = NSTextAlignmentCenter;
        _nameLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        for (UIView *v in @[_circle, _nameLabel]) {
            v.translatesAutoresizingMaskIntoConstraints = NO;
            v.userInteractionEnabled = NO;
            [self addSubview:v];
        }
        [NSLayoutConstraint activateConstraints:@[
            [_circle.topAnchor constraintEqualToAnchor:self.topAnchor],
            [_circle.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
            (_cw = [_circle.widthAnchor constraintEqualToConstant:34]),
            (_ch = [_circle.heightAnchor constraintEqualToConstant:34]),
            [_nameLabel.topAnchor constraintEqualToAnchor:_circle.bottomAnchor constant:2],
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
// Kiểu mới: vòng viền chuyển màu (màu riêng → ngọc) phát sáng nhẹ; c = nil → bỏ
- (void)setNeonColor:(UIColor *)c size:(CGFloat)sz {
    self.cw.constant = self.ch.constant = sz;
    self.circle.layer.cornerRadius = sz / 2;
    if (!c) {
        [self.ring removeFromSuperlayer]; [self.glow removeFromSuperlayer];
        self.ring = nil; self.glow = nil;
        self.circle.layer.borderWidth = 1.5;
        return;
    }
    self.circle.layer.borderWidth = 0;
    if (!self.ring) {
        self.glow = [CALayer layer];
        self.glow.shadowOffset = CGSizeZero;
        self.glow.shadowRadius = 6;
        self.glow.shadowOpacity = 0.55;
        [self.layer insertSublayer:self.glow atIndex:0];
        self.ring = [CAGradientLayer layer];
        self.ring.type = kCAGradientLayerConic;
        self.ring.startPoint = CGPointMake(0.5, 0.5);
        self.ring.endPoint = CGPointMake(0.5, 0);
        CAShapeLayer *m = [CAShapeLayer layer];
        m.fillColor = UIColor.clearColor.CGColor;
        m.strokeColor = UIColor.blackColor.CGColor;
        m.lineWidth = 2;
        self.ring.mask = m;
        [self.layer addSublayer:self.ring];
    }
    UIColor *teal = QDHexC(0x2DD4BF);
    self.ring.colors = @[(id)c.CGColor, (id)teal.CGColor, (id)c.CGColor];
    self.glow.shadowColor = c.CGColor;
    [self setNeedsLayout];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    if (!self.ring) return;
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    CGRect r = CGRectInset(self.circle.frame, -2, -2);
    self.ring.frame = r;
    ((CAShapeLayer *)self.ring.mask).path = [UIBezierPath bezierPathWithOvalInRect:CGRectInset(CGRectMake(0, 0, r.size.width, r.size.height), 1, 1)].CGPath;
    self.glow.frame = r;
    self.glow.shadowPath = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(0, 0, r.size.width, r.size.height)].CGPath;
    [CATransaction commit];
}
@end

#pragma mark - Ô chức năng hai bên bàn phím

@interface QDSideButton : UIControl
@property (nonatomic, strong) UIView *box;
@property (nonatomic, strong) UIImageView *icon;
@property (nonatomic, strong) UILabel *label;
@property (nonatomic, strong) UIColor *color;
@property (nonatomic) BOOL needsNumber;
@property (nonatomic) BOOL lit;          // sáng lên (vd. số đã có nhãn)
+ (instancetype)buttonWithSymbol:(NSString *)sym title:(NSString *)title color:(UIColor *)c;
+ (instancetype)iconWithSymbol:(NSString *)sym color:(UIColor *)c size:(CGFloat)sz;
- (void)setAvailable:(BOOL)on;
@end

@implementation QDSideButton
+ (instancetype)buttonWithSymbol:(NSString *)sym title:(NSString *)title color:(UIColor *)c {
    QDSideButton *b = [QDSideButton new];
    b.color = c;
    b.box = [UIView new];
    b.box.layer.cornerRadius = 10;
    b.box.layer.borderWidth = 1;
    b.box.userInteractionEnabled = NO;
    b.icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:sym withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightMedium]]];
    b.icon.tintColor = c;
    b.icon.contentMode = UIViewContentModeCenter;
    b.label = [UILabel new];
    b.label.text = title;
    b.label.font = [UIFont systemFontOfSize:10 weight:UIFontWeightMedium];
    b.label.textColor = [UIColor colorWithWhite:0.8 alpha:1];
    b.label.textAlignment = NSTextAlignmentCenter;
    b.label.adjustsFontSizeToFitWidth = YES;
    b.label.minimumScaleFactor = 0.7;
    for (UIView *v in @[b.box, b.icon, b.label]) { v.translatesAutoresizingMaskIntoConstraints = NO; v.userInteractionEnabled = NO; [b addSubview:v]; }
    [NSLayoutConstraint activateConstraints:@[
        [b.box.topAnchor constraintEqualToAnchor:b.topAnchor],
        [b.box.centerXAnchor constraintEqualToAnchor:b.centerXAnchor],
        [b.box.widthAnchor constraintEqualToConstant:38], [b.box.heightAnchor constraintEqualToConstant:38],
        [b.icon.centerXAnchor constraintEqualToAnchor:b.box.centerXAnchor], [b.icon.centerYAnchor constraintEqualToAnchor:b.box.centerYAnchor],
        [b.label.topAnchor constraintEqualToAnchor:b.box.bottomAnchor constant:3],
        [b.label.leadingAnchor constraintEqualToAnchor:b.leadingAnchor], [b.label.trailingAnchor constraintEqualToAnchor:b.trailingAnchor],
        [b.label.bottomAnchor constraintEqualToAnchor:b.bottomAnchor],
        [b.widthAnchor constraintEqualToConstant:52],
    ]];
    [b setAvailable:YES];
    return b;
}
// Ô vuông nhỏ không chữ (bố cục mới, cụm 2×2 hai bên nút gọi)
+ (instancetype)iconWithSymbol:(NSString *)sym color:(UIColor *)c size:(CGFloat)sz {
    QDSideButton *b = [QDSideButton new];
    b.color = c;
    b.box = [UIView new];
    b.box.layer.cornerRadius = sz * 0.26;
    b.box.layer.borderWidth = 1;
    b.box.userInteractionEnabled = NO;
    b.icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:sym withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:sz * 0.42 weight:UIImageSymbolWeightMedium]]];
    b.icon.tintColor = c;
    b.icon.contentMode = UIViewContentModeCenter;
    for (UIView *v in @[b.box, b.icon]) { v.translatesAutoresizingMaskIntoConstraints = NO; v.userInteractionEnabled = NO; [b addSubview:v]; }
    b.translatesAutoresizingMaskIntoConstraints = NO;
    [NSLayoutConstraint activateConstraints:@[
        [b.box.topAnchor constraintEqualToAnchor:b.topAnchor], [b.box.bottomAnchor constraintEqualToAnchor:b.bottomAnchor],
        [b.box.leadingAnchor constraintEqualToAnchor:b.leadingAnchor], [b.box.trailingAnchor constraintEqualToAnchor:b.trailingAnchor],
        [b.icon.centerXAnchor constraintEqualToAnchor:b.box.centerXAnchor], [b.icon.centerYAnchor constraintEqualToAnchor:b.box.centerYAnchor],
        [b.widthAnchor constraintEqualToConstant:sz], [b.heightAnchor constraintEqualToConstant:sz],
    ]];
    [b setAvailable:YES];
    return b;
}
- (void)restyle {
    BOOL on = self.lit;
    self.box.backgroundColor = [self.color colorWithAlphaComponent:on ? 0.3 : 0.1];
    self.box.layer.borderColor = [self.color colorWithAlphaComponent:on ? 1 : 0.6].CGColor;
    self.box.layer.shadowColor = self.color.CGColor;
    self.box.layer.shadowOffset = CGSizeZero;
    self.box.layer.shadowRadius = 6;
    self.box.layer.shadowOpacity = on ? 0.8 : 0;
}
- (void)setLit:(BOOL)lit { _lit = lit; [self restyle]; }
- (void)setAvailable:(BOOL)on {
    self.alpha = on ? 1 : 0.35;
    [self restyle];
}
- (void)setHighlighted:(BOOL)h {
    [super setHighlighted:h];
    self.box.transform = h ? CGAffineTransformMakeScale(0.9, 0.9) : CGAffineTransformIdentity;
}
@end

#pragma mark - Màn hình chính

@interface DialViewController () <CNContactViewControllerDelegate, CNContactPickerDelegate>
@property (nonatomic, strong) NSMutableString *number;
@property (nonatomic, strong) UILabel *numberLabel;
@property (nonatomic, strong) UILabel *infoLabel;
@property (nonatomic, strong) UIButton *deleteButton;
@property (nonatomic, strong) UIView *pasteView;
@property (nonatomic, strong) UIButton *suggestButton;
@property (nonatomic, copy) NSString *suggestNumber;
@property (nonatomic, assign) BOOL waitingClip;
@property (nonatomic, strong) NSArray<QDRecentChip *> *recentChips;
@property (nonatomic, strong) UIStackView *recentGrid;
@property (nonatomic, strong) UIStackView *displayStack;
@property (nonatomic, strong) UIStackView *padStack;
@property (nonatomic, strong) NSMutableArray<NSLayoutConstraint *> *chipRowHeights;
@property (nonatomic, strong) NSArray<QDFavCircle *> *favCircles;
@property (nonatomic, strong) UIButton *summaryButton;
@property (nonatomic, strong) NSLayoutConstraint *gridLeading, *gridTrailing;
@property (nonatomic, strong) NSArray<UIView *> *gridRowViews;
@property (nonatomic, strong) UIStackView *favGrid;
@property (nonatomic, strong) UIStackView *sideLeft, *sideRight;
@property (nonatomic, strong) NSArray<QDSideButton *> *sideButtons;
@property (nonatomic, strong) QDSideButton *labelButton;
@property (nonatomic, strong) CNContactStore *store;
@property (nonatomic, assign) NSUInteger lookupToken;
@property (nonatomic, strong) UIView *content;                 // chứa toàn bộ giao diện (dựng lại khi đổi bố cục)
@property (nonatomic, assign) BOOL newLayout;                  // bố cục A2
@property (nonatomic, strong) UIView *numBox;                  // ô số viền tím → ngọc (C4)
@property (nonatomic, strong) CAGradientLayer *numBoxBorder;
@property (nonatomic, strong) UILabel *carrierPill;
@property (nonatomic, strong) UIButton *recentsLink;
@end

@implementation DialViewController

- (instancetype)init {
    if ((self = [super init])) {
        self.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"Bàn phím"
                                                        image:[UIImage systemImageNamed:@"circle.grid.3x3"]
                                                selectedImage:[UIImage systemImageNamed:@"circle.grid.3x3.fill"]];
    }
    return self;
}

- (void)openSaveForNumber:(NSString *)number {
    [self setNumberString:number];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 400 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ [self sideSave]; });
}

- (void)setNumberString:(NSString *)number {
    if (!self.isViewLoaded) [self loadViewIfNeeded];
    [self.number setString:number ?: @""];
    [self refresh];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    QDApplyAppBackground(self);
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.number = [NSMutableString string];
    self.store = [CNContactStore new];
    [self buildUI];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(settingsChanged)
                                               name:QDSettingsChangedNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(labelsChanged)
                                               name:QDLabelsChangedNotification object:nil];

    if ([CNContactStore authorizationStatusForEntityType:CNEntityTypeContacts] == CNAuthorizationStatusNotDetermined) {
        [self.store requestAccessForEntityType:CNEntityTypeContacts completionHandler:^(BOOL granted, NSError *e) {}];
    }
}

- (void)buildUI {
    [self.content removeFromSuperview];
    self.newLayout = QDNewDialLayout();
    gKeyScale = self.newLayout ? 0.85 : 1;
    self.content = [UIView new];
    self.content.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.content];
    [NSLayoutConstraint activateConstraints:@[
        [self.content.topAnchor constraintEqualToAnchor:self.view.topAnchor], [self.content.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [self.content.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor], [self.content.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
    ]];
    BOOL nl = self.newLayout;

    // Số đang gõ
    self.numberLabel = [UILabel new];
    self.numberLabel.font = [UIFont systemFontOfSize:36 weight:UIFontWeightRegular];
    self.numberLabel.textAlignment = NSTextAlignmentCenter;
    self.numberLabel.adjustsFontSizeToFitWidth = YES;
    self.numberLabel.minimumScaleFactor = 0.5;
    self.numberLabel.lineBreakMode = NSLineBreakByTruncatingHead;
    self.numberLabel.userInteractionEnabled = YES;
    [self.numberLabel addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(numberLongPress:)]];

    // Nhà mạng / tên danh bạ
    self.infoLabel = [UILabel new];
    self.infoLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    self.infoLabel.textColor = UIColor.secondaryLabelColor;
    self.infoLabel.textAlignment = NSTextAlignmentCenter;

    // Gợi ý số khớp từ danh bạ / lịch sử
    self.suggestButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.suggestButton.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    self.suggestButton.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    self.suggestButton.tintColor = UIColor.systemGreenColor;
    [self.suggestButton addTarget:self action:@selector(suggestTapped) forControlEvents:UIControlEventTouchUpInside];

    UIStackView *display;
    if (nl) {
        // C4: ô viền tím → ngọc; nhãn nhà mạng trái và nút xoá phải rộng bằng nhau, số ở chính giữa
        self.numberLabel.font = [UIFont systemFontOfSize:23 weight:UIFontWeightSemibold];
        self.infoLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
        self.suggestButton.titleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
        UIView *box = [UIView new];
        box.layer.cornerRadius = 20;
        CAGradientLayer *g = [CAGradientLayer layer];
        g.colors = @[(id)QDHexC(0xA855F7).CGColor, (id)QDHexC(0x2DD4BF).CGColor];
        g.startPoint = CGPointMake(0, 0.5); g.endPoint = CGPointMake(1, 0.5);
        CAShapeLayer *m = [CAShapeLayer layer];
        m.fillColor = UIColor.clearColor.CGColor; m.strokeColor = UIColor.blackColor.CGColor; m.lineWidth = 1.5;
        g.mask = m;
        g.opacity = 0.55;   // viền neon dịu hơn
        [box.layer addSublayer:g];
        box.backgroundColor = [UIColor colorWithRed:0x1D / 255.0 green:0x1A / 255.0 blue:0x24 / 255.0 alpha:1];
        box.layer.shadowColor = QDHexC(0xA855F7).CGColor;
        box.layer.shadowOpacity = 0.15; box.layer.shadowRadius = 8; box.layer.shadowOffset = CGSizeZero;
        self.numBox = box; self.numBoxBorder = g;
        self.carrierPill = [UILabel new];
        self.carrierPill.font = [UIFont systemFontOfSize:10 weight:UIFontWeightMedium];
        self.carrierPill.textAlignment = NSTextAlignmentCenter;
        self.carrierPill.adjustsFontSizeToFitWidth = YES; self.carrierPill.minimumScaleFactor = 0.7;
        self.carrierPill.layer.cornerRadius = 9; self.carrierPill.layer.borderWidth = 1;
        UIButton *del = [UIButton buttonWithType:UIButtonTypeSystem];
        del.tintColor = QDHexC(0xA855F7);
        [del setImage:[UIImage systemImageNamed:@"delete.left" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:20 weight:UIImageSymbolWeightMedium]] forState:UIControlStateNormal];
        [del addTarget:self action:@selector(deleteTapped) forControlEvents:UIControlEventTouchUpInside];
        [del addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(deleteLongPress:)]];
        self.deleteButton = del;
        for (UIView *v in @[self.carrierPill, self.numberLabel, del]) { v.translatesAutoresizingMaskIntoConstraints = NO; [box addSubview:v]; }
        [NSLayoutConstraint activateConstraints:@[
            [box.heightAnchor constraintEqualToConstant:40],
            [self.carrierPill.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:8],
            [self.carrierPill.centerYAnchor constraintEqualToAnchor:box.centerYAnchor],
            [self.carrierPill.widthAnchor constraintEqualToConstant:46], [self.carrierPill.heightAnchor constraintEqualToConstant:18],
            [del.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-8],
            [del.centerYAnchor constraintEqualToAnchor:box.centerYAnchor],
            [del.widthAnchor constraintEqualToConstant:46], [del.heightAnchor constraintEqualToConstant:38],
            [self.numberLabel.leadingAnchor constraintEqualToAnchor:self.carrierPill.trailingAnchor constant:4],
            [self.numberLabel.trailingAnchor constraintEqualToAnchor:del.leadingAnchor constant:-4],
            [self.numberLabel.centerYAnchor constraintEqualToAnchor:box.centerYAnchor],
            [self.numberLabel.heightAnchor constraintEqualToConstant:36],
        ]];
        // Dòng phụ dưới ô: tên danh bạ / nhãn, hoặc gợi ý số khớp
        UIView *sub = [UIView new];
        for (UIView *v in @[self.infoLabel, self.suggestButton]) { v.translatesAutoresizingMaskIntoConstraints = NO; [sub addSubview:v]; }
        [NSLayoutConstraint activateConstraints:@[
            [sub.heightAnchor constraintEqualToConstant:14],
            [self.infoLabel.leadingAnchor constraintEqualToAnchor:sub.leadingAnchor], [self.infoLabel.trailingAnchor constraintEqualToAnchor:sub.trailingAnchor],
            [self.infoLabel.centerYAnchor constraintEqualToAnchor:sub.centerYAnchor],
            [self.suggestButton.centerXAnchor constraintEqualToAnchor:sub.centerXAnchor], [self.suggestButton.centerYAnchor constraintEqualToAnchor:sub.centerYAnchor],
            [self.suggestButton.widthAnchor constraintLessThanOrEqualToAnchor:sub.widthAnchor],
        ]];
        display = [[UIStackView alloc] initWithArrangedSubviews:@[box, sub]];
        display.spacing = 2;
        display.alignment = UIStackViewAlignmentCenter;
        [sub.widthAnchor constraintEqualToAnchor:display.widthAnchor].active = YES;
    } else display = [[UIStackView alloc] initWithArrangedSubviews:@[self.numberLabel, self.infoLabel, self.suggestButton]];
    display.axis = UILayoutConstraintAxisVertical;
    if (!nl) display.spacing = 0;
    display.translatesAutoresizingMaskIntoConstraints = NO;
    [self.content addSubview:display];
    self.displayStack = display;
    // Ô số rộng 62% (gắn sau khi đã vào cây view, tránh lỗi "không chung tổ tiên" làm app thoát)
    if (nl) [self.numBox.widthAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.widthAnchor multiplier:0.72].active = YES;
    if (!nl) {
        [self.numberLabel.heightAnchor constraintEqualToConstant:42].active = YES;
        [self.infoLabel.heightAnchor constraintEqualToConstant:20].active = YES;
        [self.suggestButton.heightAnchor constraintEqualToConstant:22].active = YES;
    }

    [self buildPad];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [display.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:nl ? 16 : 60],    // chừa chỗ 2 icon tròn hai bên
        [display.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:nl ? -16 : -60],
    ]];

    // 10 số yêu thích: 2 hàng × 5 vòng tròn, chạm là gọi
    NSMutableArray *favs = [NSMutableArray array];
    NSMutableArray *favRows = [NSMutableArray array];
    for (int r = 0; r < 2; r++) {
        NSMutableArray *rc = [NSMutableArray array];
        for (int c = 0; c < 5; c++) {
            QDFavCircle *f = [QDFavCircle new];
            f.tag = r * 5 + c;
            [f addTarget:self action:@selector(favTapped:) forControlEvents:UIControlEventTouchUpInside];
            [f addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(favLongPress:)]];
            [rc addObject:f];
            [favs addObject:f];
        }
        UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:rc];
        row.distribution = UIStackViewDistributionFillEqually;
        row.spacing = nl ? 2 : 6;
        [favRows addObject:row];
    }
    self.favCircles = favs;
    UIStackView *favGrid = [[UIStackView alloc] initWithArrangedSubviews:favRows];
    favGrid.axis = UILayoutConstraintAxisVertical;
    favGrid.spacing = nl ? 8 : 6;
    favGrid.translatesAutoresizingMaskIntoConstraints = NO;
    [self.content addSubview:favGrid];
    self.favGrid = favGrid;

    // Tóm tắt hôm nay — chạm mở tab Gần đây, lọc Nhỡ hôm nay
    UIButtonConfiguration *scfg = [UIButtonConfiguration filledButtonConfiguration];
    scfg.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    scfg.baseBackgroundColor = [UIColor colorWithWhite:0.13 alpha:1];
    scfg.contentInsets = NSDirectionalEdgeInsetsMake(3, 14, 3, 14);
    self.summaryButton = [UIButton buttonWithConfiguration:scfg primaryAction:nil];
    [self.summaryButton addTarget:self action:@selector(summaryTapped) forControlEvents:UIControlEventTouchUpInside];
    self.summaryButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self.content addSubview:self.summaryButton];

    [NSLayoutConstraint activateConstraints:@[
        [favGrid.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:nl ? 14 : 18],
        [favGrid.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:nl ? -14 : -18],
        [self.summaryButton.topAnchor constraintEqualToAnchor:favGrid.bottomAnchor constant:nl ? 12 : 6],
        nl ? [self.summaryButton.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:12]
           : [self.summaryButton.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [self.summaryButton.heightAnchor constraintEqualToConstant:24],
    ]];

    // Số gần đây: 4 hàng × 3 ô; kiểu 2 cột ẩn ô thứ 3 mỗi hàng. Mới nhất trước
    NSMutableArray *chips = [NSMutableArray array];
    NSMutableArray *gridRows = [NSMutableArray array];
    for (int r = 0; r < 4; r++) {
        NSMutableArray *rc = [NSMutableArray array];
        for (int c = 0; c < 3; c++) {
            QDRecentChip *chip = [QDRecentChip new];
            [chip addTarget:self action:@selector(recentChipTapped:) forControlEvents:UIControlEventTouchUpInside];
            [chip addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(recentChipLongPress:)]];
            [chip.orderHit addTarget:self action:@selector(recentOrderTapped:) forControlEvents:UIControlEventTouchUpInside];
            chip.hidden = YES;
            [chip.infoButton addTarget:self action:@selector(recentInfoTapped:) forControlEvents:UIControlEventTouchUpInside];
            [rc addObject:chip];
            [chips addObject:chip];
        }
        UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:rc];
        row.distribution = UIStackViewDistributionFillEqually;
        row.spacing = 6;
        NSLayoutConstraint *rh = [row.heightAnchor constraintEqualToConstant:28];
        rh.priority = 999;
        rh.active = YES;
        if (!self.chipRowHeights) self.chipRowHeights = [NSMutableArray array];
        [self.chipRowHeights addObject:rh];
        [gridRows addObject:row];
    }
    self.recentChips = chips;
    self.gridRowViews = gridRows;
    self.recentGrid = [[UIStackView alloc] initWithArrangedSubviews:gridRows];
    self.recentGrid.axis = UILayoutConstraintAxisVertical;
    self.recentGrid.spacing = 3;
    self.recentGrid.translatesAutoresizingMaskIntoConstraints = NO;
    [self.content addSubview:self.recentGrid];
    [NSLayoutConstraint activateConstraints:@[
        // Nằm sát phía trên dòng hiện số / nút Dán, gần bàn phím
        [self.recentGrid.bottomAnchor constraintEqualToAnchor:display.topAnchor constant:nl ? -14 : -2],
    ]];
    // Bố cục gọn: khối trên bám xuống bàn phím, phần trống dư đẩy lên trên cùng;
    // khoảng giữa "Hôm nay" và số gần đây chỉ giãn tối đa 12pt.
    UILayoutGuide *topGap = [UILayoutGuide new], *midGap = [UILayoutGuide new];
    [self.content addLayoutGuide:topGap];
    [self.content addLayoutGuide:midGap];
    NSLayoutConstraint *eq = [midGap.heightAnchor constraintEqualToAnchor:topGap.heightAnchor];
    eq.priority = UILayoutPriorityDefaultLow;
    [NSLayoutConstraint activateConstraints:@[
        [topGap.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [topGap.bottomAnchor constraintEqualToAnchor:favGrid.topAnchor constant:nl ? -34 : 0],
        [topGap.heightAnchor constraintGreaterThanOrEqualToConstant:2],
        [midGap.topAnchor constraintEqualToAnchor:self.summaryButton.bottomAnchor],
        [midGap.bottomAnchor constraintEqualToAnchor:self.recentGrid.topAnchor],
        [midGap.heightAnchor constraintGreaterThanOrEqualToConstant:6],
        [midGap.heightAnchor constraintLessThanOrEqualToConstant:nl ? 6 : 12],
        eq,
    ]];
    self.gridLeading = [self.recentGrid.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:16];
    self.gridTrailing = [self.recentGrid.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-16];
    self.gridLeading.active = self.gridTrailing.active = YES;

    // Nút Dán ở chỗ hiện số (chỉ hiện khi chưa gõ gì) — đọc thẳng bộ nhớ tạm
    UIButtonConfiguration *pcfg = [UIButtonConfiguration filledButtonConfiguration];
    pcfg.title = @"Dán";
    pcfg.image = [UIImage systemImageNamed:@"doc.on.clipboard" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:14]];
    pcfg.imagePadding = 6;
    pcfg.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    pcfg.baseBackgroundColor = [UIColor colorWithWhite:0.22 alpha:0.45];
    pcfg.baseForegroundColor = [UIColor colorWithWhite:1 alpha:0.45];
    pcfg.contentInsets = NSDirectionalEdgeInsetsMake(4, 14, 4, 14);
    if (nl) {
        // Chỉ còn icon dán nhỏ, mờ, nằm giữa ô (không chữ, không nền)
        pcfg = [UIButtonConfiguration plainButtonConfiguration];
        pcfg.image = [UIImage systemImageNamed:@"doc.on.clipboard" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightRegular]];
        pcfg.baseForegroundColor = [UIColor colorWithWhite:1 alpha:0.22];
        pcfg.contentInsets = NSDirectionalEdgeInsetsMake(4, 30, 4, 30);
    }
    UIButton *pasteBtn = [UIButton buttonWithConfiguration:pcfg primaryAction:nil];
    [pasteBtn addTarget:self action:@selector(pasteFromClipboard) forControlEvents:UIControlEventTouchUpInside];
    self.pasteView = pasteBtn;
    self.pasteView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.content addSubview:self.pasteView];
    [NSLayoutConstraint activateConstraints:@[
        [self.pasteView.centerXAnchor constraintEqualToAnchor:nl ? self.numBox.centerXAnchor : self.numberLabel.centerXAnchor],
        [self.pasteView.centerYAnchor constraintEqualToAnchor:nl ? self.numBox.centerYAnchor : display.centerYAnchor],
        [self.pasteView.heightAnchor constraintEqualToConstant:nl ? 36 : 30],
        [self.pasteView.widthAnchor constraintGreaterThanOrEqualToConstant:84],
    ]];


    if (nl) [self buildNewExtras];
    [self refresh];
    [self refreshRecents];
    [self refreshFavorites];
}

// Bố cục A2: tiêu đề Yêu thích + khung bo sau 10 vòng tròn + nút "Gần đây ›"
- (void)buildNewExtras {
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    UIView *panel = [UIView new];
    panel.backgroundColor = QDAppPanelColor([UIColor colorWithWhite:0.165 alpha:1]);
    panel.layer.cornerRadius = 18;
    panel.layer.cornerCurve = kCACornerCurveContinuous;
    panel.userInteractionEnabled = NO;
    panel.translatesAutoresizingMaskIntoConstraints = NO;
    [self.content insertSubview:panel belowSubview:self.favGrid];
    UILabel *title = [UILabel new];
    title.text = @"★ Yêu thích";
    title.font = [UIFont systemFontOfSize:17 weight:UIFontWeightBold];
    title.textColor = UIColor.whiteColor;
    UIButton *edit = [UIButton buttonWithType:UIButtonTypeSystem];
    [edit setTitle:@"Sửa" forState:UIControlStateNormal];
    edit.titleLabel.font = [UIFont systemFontOfSize:14];
    edit.tintColor = UIColor.systemGreenColor;
    [edit addTarget:self action:@selector(openRecentsTab) forControlEvents:UIControlEventTouchUpInside];
    UIButton *link = [UIButton buttonWithType:UIButtonTypeSystem];
    [link setTitle:@"Gần đây ›" forState:UIControlStateNormal];
    link.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
    link.tintColor = UIColor.systemGreenColor;
    [link addTarget:self action:@selector(openRecentsTab) forControlEvents:UIControlEventTouchUpInside];
    self.recentsLink = link;
    for (UIView *v in @[title, edit, link]) { v.translatesAutoresizingMaskIntoConstraints = NO; [self.content addSubview:v]; }
    [NSLayoutConstraint activateConstraints:@[
        [panel.topAnchor constraintEqualToAnchor:self.favGrid.topAnchor constant:-9],
        [panel.bottomAnchor constraintEqualToAnchor:self.favGrid.bottomAnchor constant:7],
        [panel.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:12],
        [panel.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-12],
        [title.bottomAnchor constraintEqualToAnchor:panel.topAnchor constant:-5],
        [title.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:18],
        [edit.centerYAnchor constraintEqualToAnchor:title.centerYAnchor],
        [edit.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-18],
        [link.centerYAnchor constraintEqualToAnchor:self.summaryButton.centerYAnchor],
        [link.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-16],
    ]];
}

- (void)openRecentsTab {
    UITabBarController *tabs = self.tabBarController;
    for (NSUInteger i = 0; i < tabs.viewControllers.count; i++) {
        UIViewController *vc = tabs.viewControllers[i];
        UIViewController *root = [vc isKindOfClass:UINavigationController.class] ? ((UINavigationController *)vc).viewControllers.firstObject : vc;
        if ([root isKindOfClass:RecentsViewController.class]) { tabs.selectedIndex = i; return; }
    }
}

#pragma mark - Nhập số

- (void)keyDown:(QDKeyButton *)b {
    if (self.number.length >= 32) return;
    [self.number appendString:b.key];

    NSDictionary *tones = @{@"*": @1210, @"#": @1211};
    SystemSoundID tone = tones[b.key] ? [tones[b.key] unsignedIntValue] : 1200 + (SystemSoundID)[b.key intValue];
    if (QDSettingKeySound()) AudioServicesPlaySystemSound(tone);
    if (QDSettingKeyHaptic()) [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
    [self refresh];
}

- (void)zeroLongPress:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    if ([self.number hasSuffix:@"0"]) {
        [self.number replaceCharactersInRange:NSMakeRange(self.number.length - 1, 1) withString:@"+"];
        [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
        [self refresh];
    }
}

- (void)suggestTapped {
    if (!self.suggestNumber.length) return;
    [self.number setString:self.suggestNumber];
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
    [self refresh];
}

- (void)buildPad {
    [self.padStack removeFromSuperview];
    [self.sideLeft removeFromSuperview];
    [self.sideRight removeFromSuperview];
    // Bàn phím
    NSArray *keys = @[@[@"1", @""], @[@"2", @"ABC"], @[@"3", @"DEF"],
                      @[@"4", @"GHI"], @[@"5", @"JKL"], @[@"6", @"MNO"],
                      @[@"7", @"PQRS"], @[@"8", @"TUV"], @[@"9", @"WXYZ"],
                      @[@"*", @""], @[@"0", @"+"], @[@"#", @""]];
    NSMutableArray *rows = [NSMutableArray array];
    for (int r = 0; r < 4; r++) {
        NSMutableArray *rowKeys = [NSMutableArray array];
        for (int c = 0; c < 3; c++) {
            NSArray *k = keys[r * 3 + c];
            QDKeyButton *b = [QDKeyButton keyWithDigit:k[0] letters:[k[1] length] ? k[1] : nil];
            [b addTarget:self action:@selector(keyDown:) forControlEvents:UIControlEventTouchDown];
            if ([k[0] isEqualToString:@"0"]) {
                UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(zeroLongPress:)];
                lp.minimumPressDuration = 0.5;
                lp.cancelsTouchesInView = NO;
                [b addGestureRecognizer:lp];
            }
            [rowKeys addObject:b];
        }
        UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:rowKeys];
        row.spacing = self.newLayout ? 24 : 26;
        [rows addObject:row];
    }
    if (self.newLayout) { [self buildNewPadWithRows:rows]; return; }

    // Hàng dưới: (trống) – Gọi – Xoá
    UIView *spacer = [UIView new];
    spacer.translatesAutoresizingMaskIntoConstraints = NO;
    [spacer.widthAnchor constraintEqualToConstant:kKey].active = YES;
    [spacer.heightAnchor constraintEqualToConstant:kKey].active = YES;

    UIButton *call = [UIButton buttonWithType:UIButtonTypeCustom];
    call.backgroundColor = UIColor.systemGreenColor;
    call.layer.cornerRadius = kKey / 2;
    call.layer.borderWidth = 4;
    call.layer.borderColor = [UIColor colorWithWhite:0.85 alpha:1].CGColor;
    call.tintColor = UIColor.whiteColor;
    [call setImage:[UIImage systemImageNamed:@"phone.fill"
                           withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:30 weight:UIImageSymbolWeightMedium]]
          forState:UIControlStateNormal];
    call.translatesAutoresizingMaskIntoConstraints = NO;
    [call.widthAnchor constraintEqualToConstant:kKey].active = YES;
    [call.heightAnchor constraintEqualToConstant:kKey].active = YES;
    [call addTarget:self action:@selector(callTapped) forControlEvents:UIControlEventTouchUpInside];

    self.deleteButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.deleteButton.tintColor = UIColor.secondaryLabelColor;
    [self.deleteButton setImage:[UIImage systemImageNamed:@"delete.left.fill"
                                        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:24]]
                       forState:UIControlStateNormal];
    self.deleteButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self.deleteButton.widthAnchor constraintEqualToConstant:kKey].active = YES;
    [self.deleteButton.heightAnchor constraintEqualToConstant:kKey].active = YES;
    [self.deleteButton addTarget:self action:@selector(deleteTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.deleteButton addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(deleteLongPress:)]];

    UIStackView *bottom = [[UIStackView alloc] initWithArrangedSubviews:@[spacer, call, self.deleteButton]];
    bottom.spacing = 26;
    [rows addObject:bottom];

    UIStackView *pad = [[UIStackView alloc] initWithArrangedSubviews:rows];
    pad.axis = UILayoutConstraintAxisVertical;
    pad.spacing = 12;
    pad.alignment = UIStackViewAlignmentCenter;
    pad.translatesAutoresizingMaskIntoConstraints = NO;
    [self.content addSubview:pad];
    self.padStack = pad;

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [pad.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [pad.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-16],
        [self.displayStack.bottomAnchor constraintEqualToAnchor:pad.topAnchor constant:-4],
    ]];
    [self buildSideButtonsAlongside:rows];
}

// Bố cục A2: 4 hàng phím + hàng dưới [cụm 2×2] [Gọi] [cụm 2×2]
// Bố cục A2: 4 nút có chữ mỗi bên dọc theo phím số; hàng dưới [SIM 1] [Gọi] [SIM 2]
- (UIControl *)simCallButton:(NSInteger)n {
    UIControl *b = [UIControl new];
    UIView *ring = [UIView new];
    ring.userInteractionEnabled = NO;
    ring.layer.cornerRadius = 14;
    CAGradientLayer *g = [CAGradientLayer layer];
    g.colors = @[(id)QDHexC(0xA855F7).CGColor, (id)QDHexC(0x2DD4BF).CGColor];
    g.startPoint = CGPointZero; g.endPoint = CGPointMake(1, 1);
    g.frame = CGRectMake(0, 0, 48, 48); g.cornerRadius = 14;
    [ring.layer addSublayer:g];
    UIImageView *iv = [[UIImageView alloc] initWithImage:QDSimIcon(n)];
    iv.contentMode = UIViewContentModeScaleAspectFill;
    iv.clipsToBounds = YES; iv.layer.cornerRadius = 12.5;
    UILabel *l = [UILabel new];
    l.text = [NSString stringWithFormat:@"Gọi SIM %ld", (long)n];
    l.font = [UIFont systemFontOfSize:10 weight:UIFontWeightMedium];
    l.textColor = [UIColor colorWithWhite:0.75 alpha:1];
    for (UIView *v in @[ring, iv, l]) { v.translatesAutoresizingMaskIntoConstraints = NO; v.userInteractionEnabled = NO; [b addSubview:v]; }
    [NSLayoutConstraint activateConstraints:@[
        [ring.topAnchor constraintEqualToAnchor:b.topAnchor], [ring.centerXAnchor constraintEqualToAnchor:b.centerXAnchor],
        [ring.widthAnchor constraintEqualToConstant:48], [ring.heightAnchor constraintEqualToConstant:48],
        [iv.centerXAnchor constraintEqualToAnchor:ring.centerXAnchor], [iv.centerYAnchor constraintEqualToAnchor:ring.centerYAnchor],
        [iv.widthAnchor constraintEqualToConstant:45], [iv.heightAnchor constraintEqualToConstant:45],
        [l.topAnchor constraintEqualToAnchor:ring.bottomAnchor constant:3], [l.centerXAnchor constraintEqualToAnchor:b.centerXAnchor],
        [l.bottomAnchor constraintEqualToAnchor:b.bottomAnchor],
        [b.widthAnchor constraintEqualToConstant:60],
    ]];
    b.tag = n;
    [b addTarget:self action:@selector(simCallTapped:) forControlEvents:UIControlEventTouchUpInside];
    [b addTarget:self action:@selector(simCallDown:) forControlEvents:UIControlEventTouchDown | UIControlEventTouchDragEnter];
    [b addTarget:self action:@selector(simCallUp:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel | UIControlEventTouchDragExit];
    return b;
}
- (void)simCallDown:(UIControl *)b { [UIView animateWithDuration:0.1 animations:^{ b.transform = CGAffineTransformMakeScale(0.92, 0.92); }]; }
- (void)simCallUp:(UIControl *)b { [UIView animateWithDuration:0.12 animations:^{ b.transform = CGAffineTransformIdentity; }]; }

// Gọi thẳng bằng SIM 1 / SIM 2, không hỏi
- (void)simCallTapped:(UIControl *)b {
    if (!self.number.length) {
        NSString *last = [NSUserDefaults.standardUserDefaults stringForKey:kLastNumberKey];
        if (last.length) { [self.number setString:last]; [self refresh]; }
        return;
    }
    NSArray *sims = QDSimList();
    NSInteger idx = b.tag - 1;
    [NSUserDefaults.standardUserDefaults setObject:[self.number copy] forKey:kLastNumberKey];
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    if (idx < (NSInteger)sims.count) QDDialWithSim([self.number copy], sims[idx]);
    else { QDFlash(self, [NSString stringWithFormat:@"Máy không có SIM %ld", (long)b.tag]); }
}

- (void)buildNewPadWithRows:(NSMutableArray *)rows {
    CGFloat cs = round(kKey * 1.18);
    UIButton *call = [UIButton buttonWithType:UIButtonTypeCustom];
    call.backgroundColor = UIColor.systemGreenColor;
    call.layer.cornerRadius = cs / 2;
    call.layer.borderWidth = 4;
    call.layer.borderColor = [UIColor colorWithWhite:0.85 alpha:1].CGColor;
    call.tintColor = UIColor.whiteColor;
    [call setImage:[UIImage systemImageNamed:@"phone.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:cs * 0.4 weight:UIImageSymbolWeightMedium]] forState:UIControlStateNormal];
    call.translatesAutoresizingMaskIntoConstraints = NO;
    [call.widthAnchor constraintEqualToConstant:cs].active = YES;
    [call.heightAnchor constraintEqualToConstant:cs].active = YES;
    [call addTarget:self action:@selector(callTapped) forControlEvents:UIControlEventTouchUpInside];

    UIStackView *bottom = [[UIStackView alloc] initWithArrangedSubviews:@[[self simCallButton:1], call, [self simCallButton:2]]];
    bottom.spacing = 28;
    bottom.alignment = UIStackViewAlignmentCenter;
    [rows addObject:bottom];

    UIStackView *pad = [[UIStackView alloc] initWithArrangedSubviews:rows];
    pad.axis = UILayoutConstraintAxisVertical;
    pad.spacing = 11;
    pad.alignment = UIStackViewAlignmentCenter;
    pad.translatesAutoresizingMaskIntoConstraints = NO;
    [pad setCustomSpacing:14 afterView:rows[3]];
    [self.content addSubview:pad];
    self.padStack = pad;

    QDSideButton *zalo = [QDSideButton buttonWithSymbol:@"message.circle" title:@"Zalo" color:QDHexC(0x0A84FF)];
    QDSideButton *sms = [QDSideButton buttonWithSymbol:@"message" title:@"Tin nhắn" color:QDHexC(0x30D158)];
    QDSideButton *save = [QDSideButton buttonWithSymbol:@"person.crop.circle.badge.plus" title:@"Lưu DB" color:QDHexC(0xFF9F0A)];
    QDSideButton *lookup = [QDSideButton buttonWithSymbol:@"globe" title:@"Tra số" color:QDHexC(0x64D2FF)];
    QDSideButton *contacts = [QDSideButton buttonWithSymbol:@"person.crop.circle" title:@"Danh bạ" color:QDHexC(0xFF9F0A)];
    QDSideButton *copy = [QDSideButton buttonWithSymbol:@"doc.on.doc" title:@"Chép số" color:QDHexC(0xFFD60A)];
    QDSideButton *label = [QDSideButton buttonWithSymbol:@"tag" title:@"Nhãn" color:QDHexC(0xFF375F)];
    QDSideButton *rec = [QDSideButton buttonWithSymbol:@"waveform" title:@"Ghi âm" color:QDHexC(0xFF6961)];
    [zalo addTarget:self action:@selector(sideZalo) forControlEvents:UIControlEventTouchUpInside];
    [sms addTarget:self action:@selector(sideSMS) forControlEvents:UIControlEventTouchUpInside];
    [save addTarget:self action:@selector(sideSave) forControlEvents:UIControlEventTouchUpInside];
    [lookup addTarget:self action:@selector(sideLookup) forControlEvents:UIControlEventTouchUpInside];
    [contacts addTarget:self action:@selector(pickContact) forControlEvents:UIControlEventTouchUpInside];
    [copy addTarget:self action:@selector(sideCopy) forControlEvents:UIControlEventTouchUpInside];
    [label addTarget:self action:@selector(sideLabel) forControlEvents:UIControlEventTouchUpInside];
    [rec addTarget:self action:@selector(sideRecordings) forControlEvents:UIControlEventTouchUpInside];
    self.sideButtons = @[zalo, sms, save, lookup, contacts, copy, label, rec];
    self.labelButton = label;
    UIStackView *(^col)(NSArray *) = ^UIStackView *(NSArray *bs) {
        UIStackView *st = [[UIStackView alloc] initWithArrangedSubviews:bs];
        st.axis = UILayoutConstraintAxisVertical;
        st.distribution = UIStackViewDistributionEqualCentering;
        st.alignment = UIStackViewAlignmentCenter;
        st.translatesAutoresizingMaskIntoConstraints = NO;
        [self.content addSubview:st];
        return st;
    };
    self.sideLeft = col(@[zalo, sms, save, lookup]);
    self.sideRight = col(@[contacts, copy, label, rec]);
    UIView *row0 = rows[0], *row3 = rows[3];
    UILayoutGuide *gl = [UILayoutGuide new], *gr = [UILayoutGuide new];
    [self.content addLayoutGuide:gl];
    [self.content addLayoutGuide:gr];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [pad.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [pad.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-6],
        [self.displayStack.bottomAnchor constraintEqualToAnchor:pad.topAnchor constant:-2],
        [gl.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [gl.trailingAnchor constraintEqualToAnchor:row0.leadingAnchor],
        [gr.leadingAnchor constraintEqualToAnchor:row0.trailingAnchor],
        [gr.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [self.sideLeft.centerXAnchor constraintEqualToAnchor:gl.centerXAnchor],
        [self.sideRight.centerXAnchor constraintEqualToAnchor:gr.centerXAnchor],
        [self.sideLeft.topAnchor constraintEqualToAnchor:row0.topAnchor constant:2],
        [self.sideLeft.bottomAnchor constraintEqualToAnchor:row3.bottomAnchor constant:-2],
        [self.sideRight.topAnchor constraintEqualToAnchor:row0.topAnchor constant:2],
        [self.sideRight.bottomAnchor constraintEqualToAnchor:row3.bottomAnchor constant:-2],
    ]];
    [self updateSideButtons];
}

// 6 ô chức năng: trái Zalo / Tin nhắn / Lưu DB, phải Gọi lại / Chép số / Nhãn
- (void)buildSideButtonsAlongside:(NSArray<UIView *> *)rows {
    UIColor *(^hex)(NSInteger) = ^UIColor *(NSInteger v) {
        return [UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0 green:((v >> 8) & 0xFF) / 255.0 blue:(v & 0xFF) / 255.0 alpha:1];
    };
    QDSideButton *lastCall = [QDSideButton buttonWithSymbol:@"clock.arrow.circlepath" title:@"Vừa gọi" color:hex(0x2BD9C9)];
    QDSideButton *contacts = [QDSideButton buttonWithSymbol:@"person.crop.circle" title:@"Danh bạ" color:hex(0xFF9F0A)];
    [lastCall addTarget:self action:@selector(fillLastNumber) forControlEvents:UIControlEventTouchUpInside];
    [contacts addTarget:self action:@selector(pickContact) forControlEvents:UIControlEventTouchUpInside];
    QDSideButton *zalo = [QDSideButton buttonWithSymbol:@"message.circle" title:@"Zalo" color:hex(0x0A84FF)];
    QDSideButton *sms  = [QDSideButton buttonWithSymbol:@"message" title:@"Tin nhắn" color:hex(0x30D158)];
    QDSideButton *save = [QDSideButton buttonWithSymbol:@"person.crop.circle.badge.plus" title:@"Lưu DB" color:hex(0xFF9F0A)];
    QDSideButton *redial = [QDSideButton buttonWithSymbol:@"phone.arrow.up.right" title:@"Gọi lại" color:hex(0x2BD9C9)];
    QDSideButton *copy = [QDSideButton buttonWithSymbol:@"doc.on.doc" title:@"Chép số" color:hex(0xFFD60A)];
    QDSideButton *label = [QDSideButton buttonWithSymbol:@"tag" title:@"Nhãn" color:hex(0xFF375F)];
    QDSideButton *lookup = [QDSideButton buttonWithSymbol:@"globe" title:@"Tra số" color:hex(0x64D2FF)];
    QDSideButton *rec = [QDSideButton buttonWithSymbol:@"waveform" title:@"Ghi âm" color:hex(0xFF6961)];
    zalo.needsNumber = sms.needsNumber = save.needsNumber = copy.needsNumber = lookup.needsNumber = rec.needsNumber = YES;
    [lookup addTarget:self action:@selector(sideLookup) forControlEvents:UIControlEventTouchUpInside];
    [rec addTarget:self action:@selector(sideRecordings) forControlEvents:UIControlEventTouchUpInside];
    [zalo addTarget:self action:@selector(sideZalo) forControlEvents:UIControlEventTouchUpInside];
    [sms addTarget:self action:@selector(sideSMS) forControlEvents:UIControlEventTouchUpInside];
    [save addTarget:self action:@selector(sideSave) forControlEvents:UIControlEventTouchUpInside];
    [redial addTarget:self action:@selector(sideRedial) forControlEvents:UIControlEventTouchUpInside];
    [copy addTarget:self action:@selector(sideCopy) forControlEvents:UIControlEventTouchUpInside];
    [label addTarget:self action:@selector(sideLabel) forControlEvents:UIControlEventTouchUpInside];
    self.sideButtons = @[lastCall, zalo, sms, save, lookup, contacts, redial, copy, label, rec];
    self.labelButton = label;

    UIStackView *(^col)(NSArray *) = ^UIStackView *(NSArray *bs) {
        UIStackView *st = [[UIStackView alloc] initWithArrangedSubviews:bs];
        st.axis = UILayoutConstraintAxisVertical;
        st.distribution = UIStackViewDistributionEqualCentering;
        st.alignment = UIStackViewAlignmentCenter;
        st.translatesAutoresizingMaskIntoConstraints = NO;
        [self.content addSubview:st];
        return st;
    };
    self.sideLeft = col(@[lastCall, zalo, sms, save, lookup]);
    self.sideRight = col(@[contacts, redial, copy, label, rec]);
    UIView *firstRow = rows.firstObject, *lastDigitRow = rows[3];
    // Nằm giữa khoảng trống hai bên phím số, trải dọc từ hàng 1 tới hàng 4
    UILayoutGuide *gl = [UILayoutGuide new], *gr = [UILayoutGuide new];
    [self.content addLayoutGuide:gl];
    [self.content addLayoutGuide:gr];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [gl.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [gl.trailingAnchor constraintEqualToAnchor:firstRow.leadingAnchor],
        [gr.leadingAnchor constraintEqualToAnchor:firstRow.trailingAnchor],
        [gr.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [self.sideLeft.centerXAnchor constraintEqualToAnchor:gl.centerXAnchor],
        [self.sideRight.centerXAnchor constraintEqualToAnchor:gr.centerXAnchor],
        [self.sideLeft.topAnchor constraintEqualToAnchor:self.displayStack.topAnchor constant:4],
        [self.sideLeft.bottomAnchor constraintEqualToAnchor:lastDigitRow.bottomAnchor constant:-4],
        [self.sideRight.topAnchor constraintEqualToAnchor:self.displayStack.topAnchor constant:4],
        [self.sideRight.bottomAnchor constraintEqualToAnchor:lastDigitRow.bottomAnchor constant:-4],
    ]];
    [self updateSideButtons];
}

- (void)updateSideButtons {
    BOOL has = self.number.length > 0;
    for (QDSideButton *b in self.sideButtons) [b setAvailable:YES];   // luôn sáng
    (void)has;
    self.labelButton.lit = has && QDLabelFor(self.number) != nil;
}

- (NSString *)currentNumber { return [self.number copy]; }

- (BOOL)needNumber {
    if (self.number.length) return YES;
    QDFlash(self, @"Gõ hoặc dán số trước");
    return NO;
}

- (void)sideZalo { if ([self needNumber]) QDOpenZalo(self.currentNumber); }

- (void)sideSMS {
    if (![self needNumber]) return;
    NSURL *u = [NSURL URLWithString:[@"sms:" stringByAppendingString:QDNormalizeVN(self.currentNumber)]];
    [UIApplication.sharedApplication openURL:u options:@{} completionHandler:nil];
}

- (void)sideSave {
    if (![self needNumber]) return;
    __weak typeof(self) ws = self;
    QDPresentNewContact(self, QDNormalizeVN(self.currentNumber), QDLabelFor(self.currentNumber), ^(BOOL saved) {
        if (saved) [[QDStore shared] reloadWithCompletion:^{ [ws refresh]; [ws refreshRecents]; }];
    });
}

- (void)contactViewController:(CNContactViewController *)vc didCompleteWithContact:(CNContact *)contact {
    void (^reload)(void) = ^{ [[QDStore shared] reloadWithCompletion:^{ [self refresh]; [self refreshRecents]; }]; };
    if (contact) [self dismissViewControllerAnimated:YES completion:reload];   // đã lưu → đóng hẳn
    else [vc dismissViewControllerAnimated:YES completion:reload];             // huỷ form → về thẻ
}

- (void)closePresented { [self dismissViewControllerAnimated:YES completion:nil]; }

- (void)sideRedial {
    QDCall *last = [QDStore shared].rawCalls.firstObject;
    if (!last.number.length) { QDFlash(self, @"Chưa có cuộc gọi nào"); return; }
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    QDDialVia(last.dialHandle ?: last.number, last.providerId, last.handleType);
}

- (void)sideCopy {
    if (![self needNumber]) return;
    UIPasteboard.generalPasteboard.string = QDNormalizeVN(self.currentNumber);
    QDFlash(self, [NSString stringWithFormat:@"Đã chép %@", QDFormatNumber(self.currentNumber)]);
}

// Tra số lạ: tìm Google cả dạng 0xxx, có cách và +84
- (void)sideLookup {
    if (![self needNumber]) return;
    NSString *n = QDNormalizeVN(self.currentNumber);
    NSMutableArray *forms = [NSMutableArray arrayWithObject:[NSString stringWithFormat:@"\"%@\"", n]];
    if (n.length == 10 && [n hasPrefix:@"0"]) {
        [forms addObject:[NSString stringWithFormat:@"\"%@\"", QDFormatNumber(n)]];
        [forms addObject:[NSString stringWithFormat:@"\"+84%@\"", [n substringFromIndex:1]]];
    }
    NSURLComponents *u = [NSURLComponents componentsWithString:@"https://www.google.com/search"];
    u.queryItems = @[[NSURLQueryItem queryItemWithName:@"q" value:[forms componentsJoinedByString:@" OR "]]];
    [UIApplication.sharedApplication openURL:u.URL options:@{} completionHandler:nil];
}

// Ghi âm: danh sách bản ghi của số đang gõ (Ghi âm XS), chạm để nghe
- (void)sideRecordings {
    if (![self needNumber]) return;
    NSString *name = [[QDStore shared] nameForNumber:self.currentNumber] ?: QDLabelFor(self.currentNumber);
    QDPresentRecordingsForNumber(self, QDNormalizeVN(self.currentNumber), name ?: QDFormatNumber(self.currentNumber));
}

#pragma mark - Hai nút cạnh Dán

// Điền số của cuộc gọi gần nhất (bỏ qua ID Zalo… không phải số điện thoại)
- (void)fillLastNumber {
    NSString *n = nil;
    for (QDCall *c in [QDStore shared].rawCalls) {
        if (c.number.length && QDLooksLikePhone(c.number)) { n = c.number; break; }
    }
    if (!n) n = [NSUserDefaults.standardUserDefaults stringForKey:kLastNumberKey];
    if (!n.length) { QDFlash(self, @"Chưa có cuộc gọi nào"); return; }
    [[[UISelectionFeedbackGenerator alloc] init] selectionChanged];
    [self.number setString:QDNormalizeVN(n)];
    [self refresh];
}

- (void)pickContact {
    __weak typeof(self) ws = self;
    QDPickContactNumber(self, ^(NSString *name, NSString *number) { [ws fillFromContactNumber:number]; });
}

- (void)fillFromContactNumber:(NSString *)raw {
    NSString *n = QDCleanNumber(raw);
    if (!n.length) return;
    [self.number setString:QDNormalizeVN(n)];
    [self refresh];
}

- (void)contactPicker:(CNContactPickerViewController *)picker didSelectContact:(CNContact *)contact {
    [self fillFromContactNumber:contact.phoneNumbers.firstObject.value.stringValue];
}

- (void)contactPicker:(CNContactPickerViewController *)picker didSelectContactProperty:(CNContactProperty *)prop {
    if ([prop.value isKindOfClass:CNPhoneNumber.class]) [self fillFromContactNumber:((CNPhoneNumber *)prop.value).stringValue];
}

- (void)sideLabel {
    __weak typeof(self) ws = self;
    if (self.number.length) {
        QDAskLabel(self, self.currentNumber, ^{ [ws refresh]; [ws refreshRecents]; });
        return;
    }
    // Chưa gõ số → chọn trong các số lạ gọi gần đây
    NSMutableArray<QDCall *> *picks = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    for (QDCall *c in [QDStore shared].rawCalls) {
        if (c.name.length || !c.number.length || !QDLooksLikePhone(c.number) || [seen containsObject:c.number]) continue;
        [seen addObject:c.number];
        [picks addObject:c];
        if (picks.count == 12) break;
    }
    if (!picks.count) { QDFlash(self, @"Không có số lạ nào gần đây"); return; }
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Gắn nhãn cho số gần đây"
        message:@"Các số lạ (chưa có trong danh bạ), mới nhất trước" preferredStyle:UIAlertControllerStyleActionSheet];
    NSDateFormatter *f = [NSDateFormatter new];
    f.dateFormat = @"dd/MM HH:mm";
    for (QDCall *c in picks) {
        NSString *tag = QDLabelFor(c.number);
        NSString *t = [NSString stringWithFormat:@"%@ · %@%@", QDFormatNumber(c.number), [f stringFromDate:c.date], tag ? [@"  🏷 " stringByAppendingString:tag] : @""];
        [a addAction:[UIAlertAction actionWithTitle:t style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
            QDAskLabel(ws, c.number, ^{ [ws refresh]; [ws refreshRecents]; });
        }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:@"Đóng" style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = self.labelButton;
    [self presentViewController:a animated:YES completion:nil];
}

- (void)labelsChanged { [self refresh]; [self refreshRecents]; }

- (void)settingsChanged {
    if (QDNewDialLayout() != self.newLayout) { [self buildUI]; return; }
    [self buildPad];
    [self refresh];
    [self refreshRecents];
}

- (void)refreshRecents {
    [self updateSummary];
    BOOL compact = !self.newLayout && QDSettingChipLayout() == 1;
    // 3 cột: 4 số → 1 hàng, 6 → 2 hàng, 8 → 3 hàng (9 ô). Bố cục A2: 2 cột × 4 hàng, đọc dọc (1 5 / 2 6 / 3 7 / 4 8)
    NSInteger showRows = self.newLayout ? 4 : (compact ? MAX(1, (QDSettingRecentCount() + 1) / 3) : QDSettingRecentCount() / 2);
    NSInteger want = compact ? showRows * 3 : (self.newLayout ? 8 : QDSettingRecentCount());
    NSMutableArray<QDCall *> *picked = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    for (QDCall *c in [QDStore shared].rawCalls) {
        if (!c.number.length || [seen containsObject:c.number]) continue;
        [seen addObject:c.number];
        [picked addObject:c];
        if ((NSInteger)picked.count == want) break;
    }
    static NSDateFormatter *today, *other;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        today = [NSDateFormatter new]; today.dateFormat = @"HH:mm";
        other = [NSDateFormatter new]; other.dateFormat = @"dd/MM HH:mm";
    });
    CGFloat cf = QDSettingChipFont();
    for (NSLayoutConstraint *c in self.chipRowHeights) c.constant = round(cf * (self.newLayout ? 2.1 : 2.2) * QDSettingChipHeight() / 100.0);
    self.recentGrid.spacing = self.newLayout ? 6 : 3;   // số trên – số dưới cách ra cho dễ nhìn
    UIColor *chipBg = QDAppBackgroundActive() ? [UIColor colorWithWhite:1 alpha:0.10 * QDSettingChipAlpha() / 100.0]   // nền app tuỳ chọn: ô kính sáng nhẹ
                                              : [UIColor colorWithWhite:0.13 alpha:QDSettingChipAlpha() / 100.0];
    UIButtonConfiguration *sc0 = self.summaryButton.configuration;
    sc0.baseBackgroundColor = self.newLayout ? UIColor.clearColor : QDAppPanelColor([UIColor colorWithWhite:0.13 alpha:1]);
    self.summaryButton.configuration = sc0;
    for (NSUInteger r = 0; r < self.gridRowViews.count; r++) self.gridRowViews[r].hidden = (NSInteger)r >= showRows;
    CGFloat radius = QDSettingChipRadius();
    [self.view setNeedsLayout];
    for (NSUInteger i = 0; i < self.recentChips.count; i++) {
        QDRecentChip *chip = self.recentChips[i];
        chip.nameLabel.font = [UIFont systemFontOfSize:cf weight:UIFontWeightSemibold];
        chip.subLabel.font = [UIFont monospacedDigitSystemFontOfSize:round(cf * 0.77) weight:UIFontWeightRegular];
        chip.backgroundColor = chipBg;
        chip.layer.cornerRadius = radius;
        NSUInteger row = i / 3, colIdx = i % 3;
        chip.compact = compact;
        if (!compact && colIdx == 2) { chip.hidden = YES; chip.number = nil; continue; }
        // 2 cột: đọc từ trên xuống cột trái (1,2,3) rồi cột phải (4,5,6). 3 cột: đọc theo hàng ngang
        NSUInteger pi = compact ? row * 3 + colIdx : colIdx * (NSUInteger)MAX(showRows, 1) + row;
        if ((NSInteger)row >= showRows || pi >= picked.count) { chip.hidden = NO; chip.alpha = 0; chip.userInteractionEnabled = NO; chip.number = nil; continue; }
        QDCall *c = picked[pi];
        UIColor *col = QDKindColor(c);
        chip.number = c.number;
        chip.providerId = c.providerId;
        chip.app = c.app;
        chip.dialHandle = c.dialHandle;
        chip.handleType = c.handleType;
        chip.name = c.name;
        chip.dot.backgroundColor = col;
        NSString *chipTag = (!c.name.length && QDLooksLikePhone(c.number)) ? QDLabelFor(c.number) : nil;
        chip.nameLabel.text = c.name.length ? c.name : (chipTag ? [@"🏷 " stringByAppendingString:chipTag] : QDFormatNumber(c.number));
        chip.nameLabel.textColor = chipTag ? UIColor.systemPinkColor : col;
        NSString *order = [NSString stringWithFormat:@"%lu", (unsigned long)(pi + 1)];
        NSString *when = [[NSCalendar currentCalendar] isDateInToday:c.date] ? [today stringFromDate:c.date] : [other stringFromDate:c.date];
        BOOL appId = c.app && !QDLooksLikePhone(c.number);
        if (appId && !c.name.length) chip.nameLabel.text = [NSString stringWithFormat:@"Người dùng %@", c.app];
        // Số thứ tự: cạnh ⓘ (kiểu chọn trong Cài đặt) hoặc đứng trước tên
        NSInteger ost = compact ? 4 : (self.newLayout ? 5 : QDSettingChipOrderStyle());
        [chip setOrder:order color:col style:ost];
        chip.kindColor = col;
        chip.whenText = when;
        chip.orderText = order;
        chip.callKind = c.kind;
        NSMutableAttributedString *nm = [[NSMutableAttributedString alloc] initWithString:(ost == 3 ? [order stringByAppendingString:@". "] : @"")
            attributes:@{NSFontAttributeName: [UIFont monospacedDigitSystemFontOfSize:cf weight:UIFontWeightBold],
                         NSForegroundColorAttributeName: [UIColor colorWithWhite:0.6 alpha:1]}];
        [nm appendAttributedString:[[NSAttributedString alloc] initWithString:chip.nameLabel.text ?: @""
            attributes:@{NSFontAttributeName: chip.nameLabel.font, NSForegroundColorAttributeName: chip.nameLabel.textColor}]];
        chip.nameLabel.attributedText = nm;
        NSString *carrier = c.app ?: QDCarrierFor(c.number);
        if (chipTag || !carrier) {
            chip.subLabel.text = chipTag ? [NSString stringWithFormat:@"%@ · %@", when, QDFormatNumber(c.number)] : when;
        } else {
            // Giờ màu xám, tên nhà mạng / app tô màu riêng (Viettel đỏ, Zalo xanh…)
            UIFont *sf = chip.subLabel.font;
            UIColor *cc = QDCarrierColor(carrier);
            NSMutableAttributedString *sub = [[NSMutableAttributedString alloc] initWithString:[when stringByAppendingString:@" · "]
                attributes:@{NSFontAttributeName: sf, NSForegroundColorAttributeName: UIColor.secondaryLabelColor}];
            [sub appendAttributedString:[[NSAttributedString alloc] initWithString:carrier attributes:@{
                NSFontAttributeName: cc ? [UIFont systemFontOfSize:sf.pointSize weight:UIFontWeightBold] : sf,
                NSForegroundColorAttributeName: cc ?: UIColor.secondaryLabelColor}]];
            chip.subLabel.attributedText = sub;
        }
        chip.hidden = NO;
        chip.alpha = 1;
        chip.userInteractionEnabled = YES;
    }
}

- (void)recentChipTapped:(QDRecentChip *)chip {
    if (!chip.number.length) return;
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    [NSUserDefaults.standardUserDefaults setObject:chip.number forKey:@"lastNumber"];
    QDDialVia(chip.dialHandle ?: chip.number, chip.providerId, chip.handleType);
}

// Chạm số thứ tự (3 cột gọn): khung thông tin ngay dưới ô với Gọi · Zalo · Sao chép · Sửa
- (void)recentOrderTapped:(UIButton *)sender {
    QDRecentChip *chip = (QDRecentChip *)sender.superview;
    if (![chip isKindOfClass:QDRecentChip.class] || !chip.number.length) return;
    BOOL phone = QDLooksLikePhone(chip.number);
    NSString *fmt = phone ? QDFormatNumber(QDNormalizeVN(chip.number)) : chip.number;
    NSString *title = chip.name.length ? chip.name : (phone ? fmt : [NSString stringWithFormat:@"Người dùng %@", chip.app ?: @""]);
    NSString *kind = @"";
    switch ((QDCallKind)chip.callKind) {
        case QDCallOut:       kind = @"↗ Gọi đi"; break;
        case QDCallCancelled: kind = @"↗ Không bắt máy"; break;
        case QDCallIn:        kind = @"↙ Gọi đến"; break;
        case QDCallMissed:    kind = @"✕ Gọi nhỡ"; break;
    }
    QDNumberPopover *p = [QDNumberPopover new];
    p.order = chip.orderText;
    p.title = title;
    p.phoneText = (chip.name.length && phone) ? fmt : nil;
    p.kindText = chip.whenText.length ? [NSString stringWithFormat:@"%@ %@", kind, chip.whenText] : kind;
    NSString *carrier = phone ? QDCarrierFor(chip.number) : nil;
    p.source = chip.app ?: carrier;
    p.network = chip.app ? carrier : nil;
    p.color = chip.kindColor;
    p.clipText = phone ? QDNormalizeVN(chip.number) : chip.number;
    __weak typeof(self) ws = self;
    __weak QDRecentChip *wc = chip;
    NSString *number = chip.number;
    p.onCall = ^{ if (wc) [ws recentChipTapped:wc]; };
    // Máy 2 SIM + là số điện thoại (kể cả cuộc gọi qua Zalo có số): gọi thẳng số đó bằng SIM 1 / SIM 2
    NSArray *sims = phone ? QDSimList() : nil;
    if (sims.count >= 2) {
        p.sims = sims;
        NSString *dialNum = QDNormalizeVN(number);
        p.onSim = ^(NSDictionary *sim) {
            [NSUserDefaults.standardUserDefaults setObject:number forKey:@"lastNumber"];
            QDDialWithSim(dialNum, sim);
        };
    }
    if (phone) p.onZalo = ^{ QDOpenZalo(number); };
    if (phone) p.onFacebook = ^{ QDSearchFacebook(number); };
    // Sửa: số điện thoại → sửa tên trong danh bạ (chưa có thì thêm liên hệ mới); ID app → gắn nhãn
    NSString *nm = chip.name;
    p.onEdit = ^{
        if (!ws) return;
        if (!phone) { QDAskLabel(ws, number, ^{ [ws refreshRecents]; }); return; }
        QDPresentEditContact(ws, QDNormalizeVN(number), nm, ^(BOOL saved) {
            if (saved) [[QDStore shared] reloadWithCompletion:^{ [ws refresh]; [ws refreshRecents]; [ws refreshFavorites]; }];
        });
    };
    p.onDetail = ^{ if (wc) [ws showDetailForChip:wc]; };
    [p showInView:self.view anchor:chip band:self.recentGrid];
}

- (void)recentInfoTapped:(UIButton *)sender {
    QDRecentChip *chip = (QDRecentChip *)sender.superview;
    if (![chip isKindOfClass:QDRecentChip.class]) return;
    [self showDetailForChip:chip];
}

- (void)showDetailForChip:(QDRecentChip *)chip {
    if (!chip.number.length) return;
    CallDetailViewController *d = [[CallDetailViewController alloc] initWithNumber:chip.number name:chip.name];
    d.providerId = chip.providerId;
    d.app = chip.app;
    d.dialHandle = chip.dialHandle;
    d.handleType = chip.handleType;
    [self presentDetail:d];
}

- (void)presentDetail:(CallDetailViewController *)d {
    __weak typeof(self) ws = self;
    d.onAddFavorite = ^(NSString *name, NSString *number) {
        [ws addFavoriteName:name number:number];
    };
    d.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose
                                                                                       target:self action:@selector(closeDetail)];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:d];
    nav.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)closeDetail {
    [self dismissViewControllerAnimated:YES completion:nil];
}

// Thêm vào 10 số tự chọn (dùng chung với tab Gần đây)
- (void)addFavoriteName:(NSString *)name number:(NSString *)number {
    NSMutableArray *favs = [[NSUserDefaults.standardUserDefaults arrayForKey:@"favorites"] mutableCopy] ?: [NSMutableArray array];
    while (favs.count < 10) [favs addObject:@{}];
    NSInteger slot = -1;
    for (NSInteger i = 0; i < 10; i++) {
        id f = favs[i];
        if (![f isKindOfClass:NSDictionary.class] || ![f[@"number"] length]) { slot = i; break; }
    }
    UIViewController *top = self.presentedViewController ?: self;
    if (slot < 0) { QDFlash(top, @"Đã đủ 10 số. Vào tab Gần đây, giữ lâu một ô để thay."); return; }
    NSString *n = QDNormalizeVN(number).length >= 8 ? QDNormalizeVN(number) : number;
    favs[slot] = @{ @"name": name ?: @"", @"number": n };
    [NSUserDefaults.standardUserDefaults setObject:favs forKey:@"favorites"];
    QDFlash(top, [NSString stringWithFormat:@"Đã thêm vào ô số %ld", (long)slot + 1]);
}

- (void)recentChipLongPress:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    QDRecentChip *chip = (QDRecentChip *)g.view;
    if (!chip.number.length) return;
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    NSString *title = chip.nameLabel.text;
    if (!chip.compact) { QDPresentNumberMenu(self, title, chip.number, chip); return; }
    // 3 cột gọn không có nút ⓘ: đưa "Thông tin" lên đầu menu giữ lâu
    __weak typeof(self) ws = self;
    __weak QDRecentChip *wc = chip;
    QDPresentNumberMenuEx(self, title, chip.number, chip, @"Thông tin", ^{ if (wc) [ws showDetailForChip:wc]; });
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self refreshFavorites];
    [[QDStore shared] reloadWithCompletion:^{ [self refresh]; [self refreshRecents]; [self refreshFavorites]; }];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (self.numBox) {
        [CATransaction begin]; [CATransaction setDisableActions:YES];
        self.numBoxBorder.frame = self.numBox.bounds;
        ((CAShapeLayer *)self.numBoxBorder.mask).path = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(self.numBox.bounds, 0.75, 0.75) cornerRadius:19.25].CGPath;
        [CATransaction commit];
    }
    // Chiều ngang 8 số gần đây: thu vào giữa theo %
    CGFloat w = self.view.safeAreaLayoutGuide.layoutFrame.size.width - 32;
    CGFloat inset = 16 + floor(w * (1 - QDSettingChipWidth() / 100.0) / 2);
    if (self.gridLeading.constant != inset) {
        self.gridLeading.constant = inset;
        self.gridTrailing.constant = -inset;
    }
}

#pragma mark - Số yêu thích + tóm tắt hôm nay

- (void)refreshFavorites {
    NSArray *saved = [NSUserDefaults.standardUserDefaults arrayForKey:@"favorites"];
    for (QDFavCircle *f in self.favCircles) {
        NSDictionary *e = f.tag < (NSInteger)saved.count ? saved[f.tag] : nil;
        if (![e isKindOfClass:NSDictionary.class]) e = nil;
        NSString *number = e[@"number"];
        f.number = number.length ? number : nil;
        if (f.number) {
            NSString *name = e[@"name"];
            if (!name.length) name = [[QDStore shared] nameForNumber:number] ?: QDFormatNumber(number);
            f.name = name;
            f.circle.text = QDInitials(name);
            f.circle.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
            f.circle.textColor = UIColor.whiteColor;
            f.circle.backgroundColor = [UIColor colorWithWhite:0.23 alpha:1];
            f.circle.layer.borderColor = UIColor.systemGreenColor.CGColor;
            f.nameLabel.text = name;
            f.nameLabel.textColor = [UIColor colorWithWhite:0.87 alpha:1];
            if (self.newLayout) {
                UIColor *fc = QDFavColor(f.tag);
                [f setNeonColor:fc size:40];
                f.circle.font = [UIFont systemFontOfSize:14 weight:UIFontWeightBold];
                f.circle.textColor = fc;
                f.circle.backgroundColor = [UIColor colorWithWhite:0.11 alpha:1];
                f.nameLabel.font = [UIFont systemFontOfSize:11];
            } else [f setNeonColor:nil size:34];
        } else {
            f.name = nil;
            f.circle.text = @"+";
            f.circle.font = [UIFont systemFontOfSize:18 weight:UIFontWeightLight];
            f.circle.textColor = UIColor.tertiaryLabelColor;
            f.circle.backgroundColor = UIColor.clearColor;
            f.circle.layer.borderColor = [UIColor colorWithWhite:0.3 alpha:1].CGColor;
            f.nameLabel.text = @" ";
            [f setNeonColor:nil size:self.newLayout ? 40 : 34];
            f.circle.layer.borderWidth = 1.5;
        }
    }
}

- (void)favTapped:(QDFavCircle *)f {
    if (!f.number) {   // ô trống → sang tab Gần đây để chọn số
        UITabBarController *tabs = self.tabBarController;
        if (tabs.viewControllers.count) tabs.selectedIndex = tabs.viewControllers.count - 1;
        return;
    }
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    [NSUserDefaults.standardUserDefaults setObject:f.number forKey:kLastNumberKey];
    QDDial(f.number);
}

- (void)favLongPress:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    QDFavCircle *f = (QDFavCircle *)g.view;
    if (!f.number) return;
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    // Giữ lâu số yêu thích → mở luôn bảng Thông tin
    NSString *nm = [[QDStore shared] nameForNumber:f.number] ?: f.name;
    [self presentDetail:[[CallDetailViewController alloc] initWithNumber:f.number name:nm]];
}

- (void)applyOffsets {
    // Dịch từng cụm lên/xuống theo Cài đặt (transform: không làm xô lệch bố cục, chạm vẫn đúng chỗ)
    self.favGrid.transform = CGAffineTransformMakeTranslation(0, QDSettingOffsetFavs());
    self.summaryButton.transform = CGAffineTransformMakeTranslation(0, QDSettingOffsetSummary());
    self.recentGrid.transform = CGAffineTransformMakeTranslation(0, QDSettingOffsetRecents());
}

- (void)updateSummary {
    [self applyOffsets];
    NSCalendar *cal = NSCalendar.currentCalendar;
    NSInteger total = 0, missed = 0;
    for (QDCall *c in [QDStore shared].rawCalls) {
        if (![cal isDateInToday:c.date]) continue;
        total++;
        if (c.kind == QDCallMissed) missed++;
    }
    UIFont *f = [UIFont systemFontOfSize:13 weight:UIFontWeightRegular];
    UIFont *b = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    NSMutableAttributedString *t = [[NSMutableAttributedString alloc] initWithString:@"Hôm nay: "
        attributes:@{NSFontAttributeName: f, NSForegroundColorAttributeName: [UIColor colorWithWhite:0.78 alpha:1]}];
    [t appendAttributedString:[[NSAttributedString alloc] initWithString:[NSString stringWithFormat:@"%ld cuộc", (long)total]
        attributes:@{NSFontAttributeName: b, NSForegroundColorAttributeName: UIColor.whiteColor}]];
    [t appendAttributedString:[[NSAttributedString alloc] initWithString:@" · "
        attributes:@{NSFontAttributeName: f, NSForegroundColorAttributeName: [UIColor colorWithWhite:0.78 alpha:1]}]];
    [t appendAttributedString:[[NSAttributedString alloc] initWithString:[NSString stringWithFormat:@"%ld nhỡ", (long)missed]
        attributes:@{NSFontAttributeName: b, NSForegroundColorAttributeName: missed ? UIColor.systemRedColor : [UIColor colorWithWhite:0.78 alpha:1]}]];
    if (!self.newLayout) [t appendAttributedString:[[NSAttributedString alloc] initWithString:@"  ›"
        attributes:@{NSFontAttributeName: f, NSForegroundColorAttributeName: UIColor.secondaryLabelColor}]];
    UIButtonConfiguration *cfg = self.summaryButton.configuration;
    if (self.newLayout) { cfg.baseBackgroundColor = UIColor.clearColor; cfg.contentInsets = NSDirectionalEdgeInsetsMake(3, 6, 3, 6); }
    cfg.attributedTitle = t;
    cfg.cornerStyle = UIButtonConfigurationCornerStyleFixed;
    cfg.background.cornerRadius = QDSettingSummaryRadius();
    self.summaryButton.configuration = cfg;
}

- (void)summaryTapped {
    UITabBarController *tabs = self.tabBarController;
    for (NSUInteger i = 0; i < tabs.viewControllers.count; i++) {
        UIViewController *vc = tabs.viewControllers[i];
        UIViewController *root = [vc isKindOfClass:UINavigationController.class] ? ((UINavigationController *)vc).viewControllers.firstObject : vc;
        if ([root isKindOfClass:RecentsViewController.class]) {
            [(RecentsViewController *)root showTodayMissed];
            tabs.selectedIndex = i;
            return;
        }
    }
}

- (void)deleteTapped {
    if (!self.number.length) return;
    [self.number deleteCharactersInRange:NSMakeRange(self.number.length - 1, 1)];
    [self refresh];
}

- (void)deleteLongPress:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    [self.number setString:@""];
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    [self refresh];
}

- (void)applyPasted:(NSString *)s {
    NSString *clean = QDCleanNumber(s ?: @"");
    if (clean.length) {
        [self.number setString:clean];
        [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
        [self refresh];
    }
}

// Lấy số điện thoại đầu tiên trong một đoạn chữ bất kỳ
static NSString *QDFirstPhoneIn(NSString *text) {
    if (!text.length) return nil;
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"\\+?\\d[\\d \\-\\.\\(\\)\\u00a0]{4,}\\d" options:0 error:nil];
    NSTextCheckingResult *m = [re firstMatchInString:text options:0 range:NSMakeRange(0, text.length)];
    NSString *found = m ? [text substringWithRange:m.range] : text;
    return QDCleanNumber(found);
}

static void QDClipReady(CFNotificationCenterRef c, void *observer, CFStringRef n, const void *obj, CFDictionaryRef info);

// Nút Dán: nhờ tweak trong SpringBoard đọc bộ nhớ tạm (app bị iOS chặn đọc trực tiếp)
- (void)pasteFromClipboard {
    static BOOL registered = NO;
    if (!registered) {
        registered = YES;
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), (__bridge const void *)self, QDClipReady,
                                        CFSTR("com.tweak.quickdial/clip-ready"), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
    }
    self.waitingClip = YES;
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFSTR("com.tweak.quickdial/clip-request"), NULL, NULL, true);

    // Không có phản hồi sau 1 giây → thử đọc trực tiếp, cuối cùng là ô nhập tay
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (!self.waitingClip) return;
        self.waitingClip = NO;
        NSString *direct = nil;
        @try { direct = UIPasteboard.generalPasteboard.string; } @catch (NSException *e) {}
        NSString *num = QDFirstPhoneIn(direct);
        if (num.length) [self applyPasted:num];
        else [self askPasteManually];
    });
}

static void QDClipReady(CFNotificationCenterRef c, void *observer, CFStringRef n, const void *obj, CFDictionaryRef info) {
    DialViewController *vc = (__bridge DialViewController *)observer;
    dispatch_async(dispatch_get_main_queue(), ^{ [vc clipArrived]; });
}

- (void)clipArrived {
    if (!self.waitingClip) return;
    self.waitingClip = NO;
    CFStringRef domain = CFSTR("com.tweak.quickdial.clip");
    CFPreferencesAppSynchronize(domain);
    NSString *s = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("clip"), domain));
    // Xoá ngay bản lưu tạm
    CFPreferencesSetAppValue(CFSTR("clip"), NULL, domain);
    CFPreferencesAppSynchronize(domain);

    NSString *num = QDFirstPhoneIn([s isKindOfClass:NSString.class] ? s : nil);
    if (num.length) [self applyPasted:num];
    else QDFlash(self, @"Bộ nhớ tạm chưa có số điện thoại");
}

- (void)askPasteManually {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Dán số"
                                                               message:@"Chạm vào ô bên dưới → chọn Dán → Xong"
                                                        preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"Dán số hoặc đoạn chữ có số";
        tf.clearButtonMode = UITextFieldViewModeWhileEditing;
        tf.keyboardType = UIKeyboardTypePhonePad;
    }];
    __weak UIAlertController *wa = a;
    [a addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
    UIAlertAction *ok = [UIAlertAction actionWithTitle:@"Xong" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        NSString *num = QDFirstPhoneIn(wa.textFields.firstObject.text);
        if (num.length) [self applyPasted:num];
        else QDFlash(self, @"Không thấy số điện thoại");
    }];
    [a addAction:ok];
    a.preferredAction = ok;
    [self presentViewController:a animated:YES completion:^{
        [wa.textFields.firstObject becomeFirstResponder];
    }];
}

- (void)numberLongPress:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:nil message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:@"Dán số" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        [self pasteFromClipboard];
    }]];
    if (QDNormalizeVN(self.number).length >= 8) {
        NSString *n = [self.number copy];
        [a addAction:[UIAlertAction actionWithTitle:@"Tìm trên Zalo" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
            QDOpenZalo(n);
        }]];
        [a addAction:[UIAlertAction actionWithTitle:@"🔍 Tìm căn" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
            QDSearchFacebook(n);
        }]];
    }
    if (self.number.length) {
        [a addAction:[UIAlertAction actionWithTitle:@"Sao chép số" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
            UIPasteboard.generalPasteboard.string = self.number;
        }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = self.numberLabel;
    a.popoverPresentationController.sourceRect = self.numberLabel.bounds;
    [self presentViewController:a animated:YES completion:nil];
}

#pragma mark - Gọi

- (void)callTapped {
    if (!self.number.length) {
        // Giống iOS: bấm gọi khi trống → điền lại số vừa gọi
        NSString *last = [NSUserDefaults.standardUserDefaults stringForKey:kLastNumberKey];
        if (last.length) { [self.number setString:last]; [self refresh]; }
        return;
    }
    [NSUserDefaults.standardUserDefaults setObject:[self.number copy] forKey:kLastNumberKey];
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    QDDial(self.number);
}

#pragma mark - Hiển thị

- (void)refresh {
    [self updateSideButtons];
    self.numberLabel.text = self.number.length ? QDFormatNumber(self.number) : @" ";
    // Không dùng hidden: stack view sẽ rút nút ra và làm lệch nút gọi
    BOOL empty = (self.number.length == 0);
    self.deleteButton.alpha = empty ? 0 : 1;
    self.deleteButton.userInteractionEnabled = !empty;
    self.pasteView.hidden = !empty;

    NSString *carrier = QDCarrierFor(self.number);
    NSString *tag = QDLabelFor(self.number);
    self.infoLabel.text = tag ? [NSString stringWithFormat:@"%@ · #%@", carrier ?: @"", tag] : (carrier ?: @" ");
    if (self.newLayout) {
        // Nhà mạng nằm trong nhãn trái của ô số; dòng dưới chỉ còn tên / nhãn
        UIColor *cc = carrier ? (QDCarrierColor(carrier) ?: UIColor.systemGreenColor) : UIColor.clearColor;
        self.carrierPill.text = carrier ?: @"";
        self.carrierPill.textColor = cc;
        self.carrierPill.layer.borderColor = [cc colorWithAlphaComponent:0.5].CGColor;
        self.carrierPill.alpha = (!empty && carrier) ? 1 : 0;
        self.numberLabel.alpha = empty ? 0 : 1;
        self.infoLabel.text = tag ? [@"#" stringByAppendingString:tag] : @" ";
    }

    NSArray *sug = [[QDStore shared] bestSuggestionForDigits:self.number];
    self.suggestNumber = sug[1];
    if (sug) {
        NSString *t = [sug[0] length] ? [NSString stringWithFormat:@"%@ · %@", sug[0], QDFormatNumber(sug[1])] : QDFormatNumber(sug[1]);
        [self.suggestButton setTitle:t forState:UIControlStateNormal];
        self.suggestButton.alpha = 1;
        self.suggestButton.userInteractionEnabled = YES;
    } else {
        [self.suggestButton setTitle:@" " forState:UIControlStateNormal];
        self.suggestButton.alpha = 0;
        self.suggestButton.userInteractionEnabled = NO;
    }
    if (self.newLayout) self.infoLabel.alpha = sug ? 0 : 1;

    NSUInteger token = ++self.lookupToken;
    NSString *n = QDNormalizeVN(self.number);
    if (n.length < 8 || [CNContactStore authorizationStatusForEntityType:CNEntityTypeContacts] != CNAuthorizationStatusAuthorized) return;

    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSPredicate *pred = [CNContact predicateForContactsMatchingPhoneNumber:[CNPhoneNumber phoneNumberWithStringValue:n]];
        NSArray *keys = @[[CNContactFormatter descriptorForRequiredKeysForStyle:CNContactFormatterStyleFullName]];
        CNContact *c = [[self.store unifiedContactsMatchingPredicate:pred keysToFetch:keys error:nil] firstObject];
        NSString *name = c ? [CNContactFormatter stringFromContact:c style:CNContactFormatterStyleFullName] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (token != self.lookupToken || !name.length) return;
            self.infoLabel.text = self.newLayout ? name : (carrier ? [NSString stringWithFormat:@"%@ · %@", name, carrier] : name);
        });
    });
}

@end
