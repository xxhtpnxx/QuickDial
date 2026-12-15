// Bảng chọn SIM khi gọi (kiểu NiceCall, viền neon) + màn cài đặt
#import "QDSimPicker.h"
#import "PhoneUtils.h"
#import "QDBackground.h"
#import <objc/runtime.h>
#import <objc/message.h>
#import <dlfcn.h>
#import <CoreTelephony/CTTelephonyNetworkInfo.h>
#import <CoreTelephony/CTCarrier.h>

void QDDialPlain(NSString *number);

#pragma mark - Nhật ký (dùng chung file với khung cuộc gọi)

static void QDSimLog(NSString *fmt, ...) {
    va_list ap; va_start(ap, fmt);
    NSString *m = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    NSDateFormatter *df = [NSDateFormatter new]; df.dateFormat = @"HH:mm:ss.SSS";
    NSString *line = [NSString stringWithFormat:@"%@ [app sim] %@\n", [df stringFromDate:NSDate.date], m];
    NSString *path = @"/var/mobile/Documents/PhoneMagic-call.log";
    NSFileHandle *h = [NSFileHandle fileHandleForWritingAtPath:path];
    if (!h) { [line writeToFile:path atomically:NO encoding:NSUTF8StringEncoding error:nil]; return; }
    [h seekToEndOfFile];
    [h writeData:[line dataUsingEncoding:NSUTF8StringEncoding]];
    [h closeFile];
}

#pragma mark - Cài đặt

static NSUserDefaults *UD(void) { return NSUserDefaults.standardUserDefaults; }
static id simGet(NSString *k) { return [UD() objectForKey:k]; }
static double simNum(NSString *k, double d) { id v = simGet(k); return [v respondsToSelector:@selector(doubleValue)] ? [v doubleValue] : d; }
static BOOL simAskOn(void) { id v = simGet(@"set.simAsk"); return v ? [v boolValue] : YES; }
static UIColor *simColor(void) { return QDBGColorFromHex(simGet(@"set.simColor"), [UIColor colorWithRed:0x2D / 255.0 green:0xD4 / 255.0 blue:0xBF / 255.0 alpha:1]); }
static UIColor *simColor2(void) { return QDBGColorFromHex(simGet(@"set.simColor2"), [UIColor colorWithRed:1 green:0.23 blue:0.19 alpha:1]); }
static CGFloat simBorder(void) { return MAX(0.1, MIN(3, simNum(@"set.simBorder", 1.5))); }
static CGFloat simGlow(void) { return MAX(0, MIN(100, simNum(@"set.simGlow", 70))) / 100.0; }
static NSInteger simBtnStyle(void) { return (NSInteger)simNum(@"set.simBtn", 0); }          // 0 viên thuốc, 1 tròn
static CGFloat simPillW(void) { return MAX(25, MIN(100, simNum(@"set.simPillW", 38))); }    // % bề ngang bảng
static CGFloat simWidth(void) { return MAX(50, MIN(100, simNum(@"set.simWidth", 65))); }   // % bề ngang màn hình
static NSInteger simPos(void) { return (NSInteger)simNum(@"set.simPos", 0); }               // 0 dưới, 1 giữa
static CGFloat simK(void) { return 0.36 + 0.64 * simWidth() / 100.0; }                      // hệ số co icon/chữ
static CGFloat simRoundSz(void) { return MAX(40, MIN(80, simNum(@"set.simRoundSz", 54))); } // pt
static NSString *simLine(NSInteger i) {
    id v = simGet(i == 1 ? @"set.simLine1" : @"set.simLine2");
    if ([v isKindOfClass:NSString.class]) return v;
    return i == 1 ? @"iPhone 14 Pro Max 1TB" : @"iOS 16.5 Jailbreak";
}
static NSString *simImagePath(NSInteger i) { return [NSString stringWithFormat:@"/var/mobile/Library/PhoneMagic/sim%ld.png", (long)i]; }
static UIImage *simImage(NSInteger i) {
    UIImage *im = [UIImage imageWithContentsOfFile:simImagePath(i)];
    return im ?: [UIImage imageNamed:i == 1 ? @"SIM1" : @"SIM2"];
}

UIImage *QDSimIcon(NSInteger simNumber) { return simImage(MAX(1, MIN(2, simNumber))); }
UIColor *QDSimAccentColor(void) { return simColor(); }

#pragma mark - Lấy danh sách SIM (TelephonyUtilities)

static id QDTUCenter(void) {
    dlopen("/System/Library/PrivateFrameworks/TelephonyUtilities.framework/TelephonyUtilities", RTLD_LAZY);
    Class CC = objc_getClass("TUCallCenter");
    return CC ? ((id (*)(id, SEL))objc_msgSend)(CC, NSSelectorFromString(@"sharedInstance")) : nil;
}

static id QDKV(id o, NSString *k) { @try { return [o valueForKey:k]; } @catch (NSException *e) { return nil; } }

static id QDTelProvider(id center) {
    id pm = QDKV(center, @"providerManager");
    id p = QDKV(pm, @"telephonyProvider");
    if (!p) {
        id d = QDKV(pm, @"providersByIdentifier");
        if ([d isKindOfClass:NSDictionary.class]) p = d[@"com.apple.coretelephony"];
    }
    return p;
}

NSArray<NSDictionary *> *QDSimList(void) {
    NSMutableArray *out = [NSMutableArray array];
    @try {
        id prov = QDTelProvider(QDTUCenter());
        id ids = QDKV(prov, @"prioritizedSenderIdentities");
        if ([ids isKindOfClass:NSOrderedSet.class]) ids = [ids array];
        if (![ids isKindOfClass:NSArray.class]) return out;

        // Tên nhà mạng theo khe SIM (dự phòng khi không đọc được số SIM)
        NSArray *carriers = @[];
        CTTelephonyNetworkInfo *ni = [CTTelephonyNetworkInfo new];
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        NSDictionary *provs = ni.serviceSubscriberCellularProviders;
        NSMutableArray *cn = [NSMutableArray array];
        for (NSString *k in [provs.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
            NSString *n = ((CTCarrier *)provs[k]).carrierName;
            [cn addObject:n.length ? n : @""];
        }
#pragma clang diagnostic pop
        carriers = cn;

        NSInteger i = 0;
        for (id sid in ids) {
            NSMutableDictionary *d = [NSMutableDictionary dictionary];
            id u = QDKV(sid, @"UUID"); if (u) d[@"uuid"] = u;
            id a = QDKV(sid, @"accountUUID"); if (a) d[@"acc"] = a;
            NSString *s = QDKV(sid, @"localizedShortName"); if ([s isKindOfClass:NSString.class]) d[@"short"] = s;
            NSString *n = QDKV(sid, @"localizedName"); if ([n isKindOfClass:NSString.class]) d[@"name"] = n;
            id h = QDKV(sid, @"handle");
            NSString *num = QDKV(h, @"value");
            if ([num isKindOfClass:NSString.class] && num.length) d[@"number"] = QDNormalizeVN(num);
            NSString *car = d[@"number"] ? QDCarrierFor(d[@"number"]) : nil;
            if (!car.length && i < (NSInteger)carriers.count && [carriers[i] length]) car = carriers[i];
            d[@"carrier"] = car.length ? car : (d[@"name"] ?: [NSString stringWithFormat:@"SIM %ld", (long)i + 1]);
            d[@"index"] = @(i);
            [out addObject:d];
            i++;
        }
    } @catch (NSException *e) {
        QDSimLog(@"lỗi đọc SIM: %@", e.reason);
    }
    return out;
}

BOOL QDSimShouldAsk(NSString *number) {
    if (!number.length || !simAskOn()) return NO;
    return QDSimList().count >= 2;
}

#pragma mark - Gọi bằng SIM chỉ định

void QDDialWithSim(NSString *number, NSDictionary *sim) {
    id center = QDTUCenter();
    id prov = QDTelProvider(center);
    Class DR = objc_getClass("TUDialRequest"), H = objc_getClass("TUHandle");
    if (!center || !prov || !DR || !H || !sim) { QDSimLog(@"thiếu TU -> gọi thường"); QDDialPlain(number); return; }
    @try {
        id h = ((id (*)(id, SEL, NSInteger, id))objc_msgSend)([H alloc], NSSelectorFromString(@"initWithType:value:"), 2, number);
        id req = ((id (*)(id, SEL, id))objc_msgSend)([DR alloc], NSSelectorFromString(@"initWithProvider:"), prov);
        [req setValue:h forKey:@"handle"];
        @try { if (sim[@"uuid"]) [req setValue:sim[@"uuid"] forKey:@"localSenderIdentityUUID"]; } @catch (NSException *e) { QDSimLog(@"không gán localSenderIdentityUUID: %@", e.reason); }
        @try { if (sim[@"acc"]) [req setValue:sim[@"acc"] forKey:@"localSenderIdentityAccountUUID"]; } @catch (NSException *e) { QDSimLog(@"không gán accountUUID: %@", e.reason); }
        NSURL *u = QDKV(req, @"URL");
        QDSimLog(@"gọi %@ bằng SIM %@ (%@) uuid=%@ acc=%@ url=%@", number, sim[@"index"], sim[@"short"], sim[@"uuid"], sim[@"acc"], u);

        SEL launch = NSSelectorFromString(@"launchAppForDialRequest:completion:");
        if ([center respondsToSelector:launch]) {
            NSString *n = [number copy];
            void (^cb)(id) = ^(id err) {
                QDSimLog(@"launchAppForDialRequest -> %@", err ?: @"ok");
                if (!err) return;
                // Chỉ gọi lại kiểu thường khi chắc chắn chưa có cuộc gọi nào (tránh 2 cuộc gọi đè nhau)
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    NSArray *calls = QDKV(center, @"currentCalls");
                    QDSimLog(@"sau lỗi: đang có %lu cuộc gọi", (unsigned long)calls.count);
                    if (!calls.count) QDDialPlain(n);
                });
            };
            ((void (*)(id, SEL, id, id))objc_msgSend)(center, launch, req, cb);
            return;
        }
        SEL dial = NSSelectorFromString(@"dialWithRequest:");
        id call = [center respondsToSelector:dial] ? ((id (*)(id, SEL, id))objc_msgSend)(center, dial, req) : nil;
        QDSimLog(@"dialWithRequest -> %@", call ? @"ok" : @"rỗng");
        if (call) return;
        if (u) {
            Class ws = objc_getClass("LSApplicationWorkspace");
            id w = ((id (*)(id, SEL))objc_msgSend)(ws, NSSelectorFromString(@"defaultWorkspace"));
            BOOL ok = ((BOOL (*)(id, SEL, id, id))objc_msgSend)(w, NSSelectorFromString(@"openSensitiveURL:withOptions:"), u, nil);
            QDSimLog(@"mở URL -> %d", ok);
            if (ok) return;
        }
    } @catch (NSException *e) {
        QDSimLog(@"lỗi gọi bằng SIM: %@", e.reason);
    }
    QDDialPlain(number);
}

#pragma mark - Bảng chọn SIM

@interface QDSimPickerVC : UIViewController
@property (nonatomic, copy) NSString *number;
@property (nonatomic, strong) NSArray<NSDictionary *> *sims;
@property (nonatomic) BOOL preview;           // xem thử trong Cài đặt: không gọi
@property (nonatomic) CGFloat tabIconY;       // tâm hàng icon thanh tab (toạ độ màn hình), 0 = không có
@property (nonatomic, strong) UIView *panel, *cancel, *dim;
@end

@implementation QDSimPickerVC

- (instancetype)init {
    if ((self = [super init])) {
        self.modalPresentationStyle = UIModalPresentationOverFullScreen;
        self.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
    }
    return self;
}

static void QDGlow(CALayer *l, UIColor *c, CGFloat strength, CGFloat radius) {
    l.shadowColor = c.CGColor;
    l.shadowOpacity = strength;
    l.shadowRadius = radius;
    l.shadowOffset = CGSizeZero;
}

- (UILabel *)label:(NSString *)t size:(CGFloat)s weight:(UIFontWeight)w color:(UIColor *)c {
    UILabel *l = [UILabel new];
    l.text = t; l.font = [UIFont systemFontOfSize:s weight:w]; l.textColor = c;
    l.textAlignment = NSTextAlignmentCenter;
    l.adjustsFontSizeToFitWidth = YES; l.minimumScaleFactor = 0.6;
    return l;
}

- (UIView *)simBox:(NSDictionary *)sim index:(NSInteger)i suggested:(BOOL)sug color:(UIColor *)c bw:(CGFloat)bw glow:(CGFloat)glow {
    CGFloat k = simK(), isz = round(56 * k);
    UIControl *box = [UIControl new];
    box.layer.cornerRadius = 12; box.layer.cornerCurve = kCACornerCurveContinuous;
    box.layer.borderWidth = bw;
    box.layer.borderColor = (sug ? c : [c colorWithAlphaComponent:0.5]).CGColor;
    if (sug && glow > 0) QDGlow(box.layer, c, 0.8 * glow, 6);
    box.tag = i;
    [box addTarget:self action:@selector(simTapped:) forControlEvents:UIControlEventTouchUpInside];
    [box addTarget:self action:@selector(simDown:) forControlEvents:UIControlEventTouchDown | UIControlEventTouchDragEnter];
    [box addTarget:self action:@selector(simUp:) forControlEvents:UIControlEventTouchUpOutside | UIControlEventTouchCancel | UIControlEventTouchDragExit];

    UILabel *car = [self label:sim[@"carrier"] size:15 * k weight:UIFontWeightRegular color:[UIColor colorWithWhite:0.92 alpha:1]];

    UIView *dot = [UIView new];
    dot.backgroundColor = sug ? c : UIColor.systemGrayColor;
    dot.layer.cornerRadius = 3.5;
    [dot.widthAnchor constraintEqualToConstant:7].active = YES;
    [dot.heightAnchor constraintEqualToConstant:7].active = YES;
    if (sug) QDGlow(dot.layer, c, 0.9, 3);
    UIImageView *iv = [[UIImageView alloc] initWithImage:simImage(MIN(2, i + 1))];
    iv.contentMode = UIViewContentModeScaleAspectFill;
    iv.clipsToBounds = YES; iv.layer.cornerRadius = isz * 0.22; iv.layer.cornerCurve = kCACornerCurveContinuous;
    [iv.widthAnchor constraintEqualToConstant:isz].active = YES;
    [iv.heightAnchor constraintEqualToConstant:isz].active = YES;
    UIView *ivWrap = [UIView new];   // bóng sáng không bị clipsToBounds cắt
    ivWrap.translatesAutoresizingMaskIntoConstraints = NO;
    iv.translatesAutoresizingMaskIntoConstraints = NO;
    [ivWrap addSubview:iv];
    [NSLayoutConstraint activateConstraints:@[[iv.leadingAnchor constraintEqualToAnchor:ivWrap.leadingAnchor], [iv.trailingAnchor constraintEqualToAnchor:ivWrap.trailingAnchor],
                                              [iv.topAnchor constraintEqualToAnchor:ivWrap.topAnchor], [iv.bottomAnchor constraintEqualToAnchor:ivWrap.bottomAnchor]]];
    if (sug && glow > 0) { ivWrap.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, isz, isz) cornerRadius:isz * 0.22].CGPath; QDGlow(ivWrap.layer, c, 0.9 * glow, 8); }
    UIView *sp = [UIView new];
    [sp.widthAnchor constraintEqualToConstant:7].active = YES;
    UIStackView *mid = [[UIStackView alloc] initWithArrangedSubviews:@[dot, ivWrap, sp]];
    mid.spacing = 9 * k; mid.alignment = UIStackViewAlignmentCenter;

    NSString *shortName = [sim[@"short"] length] ? sim[@"short"] : (i == 0 ? @"1" : @"2");
    UILabel *badge = [self label:[NSString stringWithFormat:@" %@ ", [shortName substringToIndex:MIN((NSUInteger)2, shortName.length)]] size:MAX(8, 10 * k) weight:UIFontWeightHeavy color:UIColor.whiteColor];
    badge.backgroundColor = i == 0 ? UIColor.systemBlueColor : UIColor.systemPinkColor;
    badge.layer.cornerRadius = 3; badge.clipsToBounds = YES;
    NSString *num = sim[@"number"] ? QDFormatNumber(sim[@"number"]) : (sim[@"name"] ?: @"");
    UILabel *nl = [self label:num size:MAX(9.5, 12.5 * k) weight:UIFontWeightRegular color:[UIColor colorWithWhite:0.8 alpha:1]];
    UIStackView *bot = [[UIStackView alloc] initWithArrangedSubviews:@[badge, nl]];
    bot.spacing = 5; bot.alignment = UIStackViewAlignmentCenter;

    UIStackView *v = [[UIStackView alloc] initWithArrangedSubviews:@[car, mid, bot]];
    v.axis = UILayoutConstraintAxisVertical; v.alignment = UIStackViewAlignmentCenter; v.spacing = 9 * k;
    v.userInteractionEnabled = NO;
    v.translatesAutoresizingMaskIntoConstraints = NO;
    [box addSubview:v];
    [NSLayoutConstraint activateConstraints:@[
        [v.topAnchor constraintEqualToAnchor:box.topAnchor constant:12 * k],
        [v.bottomAnchor constraintEqualToAnchor:box.bottomAnchor constant:-13 * k],
        [v.leadingAnchor constraintGreaterThanOrEqualToAnchor:box.leadingAnchor constant:4],
        [v.trailingAnchor constraintLessThanOrEqualToAnchor:box.trailingAnchor constant:-4],
        [v.centerXAnchor constraintEqualToAnchor:box.centerXAnchor],
    ]];
    return box;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.clearColor;
    UIColor *c = simColor();
    CGFloat bw = simBorder(), glow = simGlow();
    UIColor *bg = [UIColor colorWithRed:40 / 255.0 green:40 / 255.0 blue:44 / 255.0 alpha:0.97];

    UIView *dim = [UIView new];
    dim.backgroundColor = [UIColor colorWithWhite:0 alpha:0.45];
    dim.frame = self.view.bounds;
    dim.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [dim addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(close)]];
    [self.view addSubview:dim];
    self.dim = dim;

    // Bảng ngoài
    UIView *panel = [UIView new];
    panel.backgroundColor = bg;
    panel.layer.cornerRadius = 16; panel.layer.cornerCurve = kCACornerCurveContinuous;
    panel.layer.borderWidth = bw; panel.layer.borderColor = c.CGColor;
    if (glow > 0) QDGlow(panel.layer, c, glow, 14);
    panel.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:panel];
    self.panel = panel;

    // Ô chữ (1 hoặc 2 dòng)
    NSString *l1 = simLine(1), *l2 = simLine(2);
    if (!l1.length && !l2.length) { l1 = @"Chọn SIM để gọi"; l2 = QDFormatNumber(QDNormalizeVN(self.number)); }
    UIView *tbox = [UIView new];
    tbox.layer.cornerRadius = 10; tbox.layer.cornerCurve = kCACornerCurveContinuous;
    tbox.layer.borderWidth = MAX(0.1, bw * 0.7); tbox.layer.borderColor = [c colorWithAlphaComponent:0.5].CGColor;
    // Chữ xanh neon (theo màu viền), dòng 2 nhạt hơn
    tbox.layer.borderColor = c.CGColor;
    if (glow > 0) QDGlow(tbox.layer, c, 0.6 * glow, 5);
    tbox.backgroundColor = bg;
    NSMutableArray *tl = [NSMutableArray array];
    if (l1.length) [tl addObject:[self label:l1 size:MAX(11, 15 * simK()) weight:UIFontWeightSemibold color:c]];
    UIColor *c2 = simColor2();
    if (l2.length) [tl addObject:[self label:l2 size:MAX(10, (l1.length ? 13 : 15) * simK()) weight:UIFontWeightSemibold color:(l1.length ? c2 : c)]];
    for (UILabel *x in tl) { x.layer.shadowColor = x.textColor.CGColor; x.layer.shadowOpacity = 0.9 * MAX(glow, 0.3); x.layer.shadowRadius = 4; x.layer.shadowOffset = CGSizeZero; }
    UIStackView *ts = [[UIStackView alloc] initWithArrangedSubviews:tl];
    ts.axis = UILayoutConstraintAxisVertical; ts.spacing = 1; ts.alignment = UIStackViewAlignmentCenter;
    ts.translatesAutoresizingMaskIntoConstraints = NO;
    [tbox addSubview:ts];
    [NSLayoutConstraint activateConstraints:@[
        [ts.topAnchor constraintEqualToAnchor:tbox.topAnchor constant:8], [ts.bottomAnchor constraintEqualToAnchor:tbox.bottomAnchor constant:-8],
        [ts.leadingAnchor constraintEqualToAnchor:tbox.leadingAnchor constant:8], [ts.trailingAnchor constraintEqualToAnchor:tbox.trailingAnchor constant:-8],
    ]];

    // SIM gợi ý: cùng nhà mạng với số đang gọi, không có thì SIM đầu
    NSString *callee = QDCarrierFor(self.number);
    NSInteger sug = 0;
    for (NSInteger i = 0; i < (NSInteger)self.sims.count; i++)
        if (callee && [self.sims[i][@"carrier"] isEqualToString:callee]) { sug = i; break; }
    NSMutableArray *boxes = [NSMutableArray array];
    for (NSInteger i = 0; i < (NSInteger)MIN((NSUInteger)2, self.sims.count); i++)
        [boxes addObject:[self simBox:self.sims[i] index:i suggested:i == sug color:c bw:bw glow:glow]];
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:boxes];
    row.distribution = UIStackViewDistributionFillEqually; row.spacing = 6;

    UIStackView *inner = [[UIStackView alloc] initWithArrangedSubviews:@[tbox, row]];
    inner.axis = UILayoutConstraintAxisVertical; inner.spacing = 6;
    inner.translatesAutoresizingMaskIntoConstraints = NO;
    [panel addSubview:inner];
    [NSLayoutConstraint activateConstraints:@[
        [inner.topAnchor constraintEqualToAnchor:panel.topAnchor constant:7], [inner.bottomAnchor constraintEqualToAnchor:panel.bottomAnchor constant:-7],
        [inner.leadingAnchor constraintEqualToAnchor:panel.leadingAnchor constant:7], [inner.trailingAnchor constraintEqualToAnchor:panel.trailingAnchor constant:-7],
    ]];

    // Nút Huỷ: viên thuốc hoặc tròn
    BOOL round = simBtnStyle() == 1;
    UIButton *cb = [UIButton buttonWithType:UIButtonTypeCustom];
    [cb setTitle:@"Huỷ" forState:UIControlStateNormal];
    [cb setTitleColor:c forState:UIControlStateNormal];
    [cb setTitleColor:[c colorWithAlphaComponent:0.5] forState:UIControlStateHighlighted];
    cb.titleLabel.font = [UIFont systemFontOfSize:(round ? MAX(13, simRoundSz() * 0.28) : 17) weight:UIFontWeightBold];
    cb.titleLabel.layer.shadowColor = c.CGColor; cb.titleLabel.layer.shadowOpacity = 0.6 * glow; cb.titleLabel.layer.shadowRadius = 4; cb.titleLabel.layer.shadowOffset = CGSizeZero;
    cb.backgroundColor = bg;
    cb.layer.borderWidth = bw; cb.layer.borderColor = c.CGColor;
    if (glow > 0) QDGlow(cb.layer, c, glow, 12);
    [cb addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];
    cb.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:cb];
    self.cancel = cb;

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    NSMutableArray *cs = [@[
        [panel.centerXAnchor constraintEqualToAnchor:safe.centerXAnchor],
        [panel.widthAnchor constraintEqualToAnchor:safe.widthAnchor multiplier:simWidth() / 100.0 constant:-20 * simWidth() / 100.0],
        [cb.topAnchor constraintEqualToAnchor:panel.bottomAnchor constant:12],
        [cb.centerXAnchor constraintEqualToAnchor:panel.centerXAnchor],
    ] mutableCopy];
    // Dưới: đáy nút Huỷ ngang chữ thanh tab (như cũ). Giữa: nổi giữa màn hình
    if (simPos() == 1) [cs addObject:[panel.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor constant:-30]];
    else if (self.tabIconY > 0) [cs addObject:[cb.centerYAnchor constraintEqualToAnchor:self.view.topAnchor constant:self.tabIconY]];
    else [cs addObject:[cb.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-8]];
    if (round) {
        CGFloat s = simRoundSz();
        cb.layer.cornerRadius = s / 2;
        [cs addObject:[cb.widthAnchor constraintEqualToConstant:s]];
        [cs addObject:[cb.heightAnchor constraintEqualToConstant:s]];
    } else {
        cb.layer.cornerRadius = 16; cb.layer.cornerCurve = kCACornerCurveContinuous;
        NSLayoutConstraint *pw = [cb.widthAnchor constraintEqualToAnchor:panel.widthAnchor multiplier:simPillW() / 100.0];
        pw.priority = UILayoutPriorityDefaultHigh;
        [cs addObject:pw];
        [cs addObject:[cb.widthAnchor constraintGreaterThanOrEqualToConstant:76]];
        [cs addObject:[cb.heightAnchor constraintEqualToConstant:48]];
    }
    [NSLayoutConstraint activateConstraints:cs];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.view layoutIfNeeded];
    CGFloat dy = self.view.bounds.size.height - self.panel.frame.origin.y;
    if (simPos() == 1) dy = 40;
    self.panel.transform = self.cancel.transform = CGAffineTransformMakeTranslation(0, dy);
    [UIView animateWithDuration:0.42 delay:0 usingSpringWithDamping:0.86 initialSpringVelocity:0.4 options:0 animations:^{
        self.panel.transform = self.cancel.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (void)simDown:(UIControl *)b { [UIView animateWithDuration:0.12 animations:^{ b.transform = CGAffineTransformMakeScale(0.96, 0.96); b.alpha = 0.8; }]; }
- (void)simUp:(UIControl *)b { [UIView animateWithDuration:0.15 animations:^{ b.transform = CGAffineTransformIdentity; b.alpha = 1; }]; }

- (void)simTapped:(UIControl *)b {
    [self simUp:b];
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    NSDictionary *sim = self.sims[b.tag];
    NSString *n = self.number;
    BOOL pv = self.preview;
    [self dismissAnimated:^{ if (!pv) QDDialWithSim(n, sim); }];
}

- (void)close { [self dismissAnimated:nil]; }

- (void)dismissAnimated:(void (^)(void))after {
    CGFloat dy = self.view.bounds.size.height - self.panel.frame.origin.y;
    [UIView animateWithDuration:0.22 animations:^{
        self.panel.transform = self.cancel.transform = CGAffineTransformMakeTranslation(0, dy);
        self.dim.alpha = 0;
    } completion:^(BOOL f) {
        [self dismissViewControllerAnimated:NO completion:after];
    }];
}
@end

static UIViewController *QDSimTopVC(void) {
    UIWindow *key = nil;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes)
        if ([s isKindOfClass:UIWindowScene.class])
            for (UIWindow *w in ((UIWindowScene *)s).windows) if (w.isKeyWindow) key = w;
    UIViewController *vc = key.rootViewController;
    while (vc.presentedViewController && !vc.presentedViewController.isBeingDismissed) vc = vc.presentedViewController;
    return vc;
}

// Tâm hàng icon thanh tab: nút Huỷ căn thẳng hàng này
static CGFloat QDSimTabIconY(UIViewController *top) {
    UITabBarController *tc = [top isKindOfClass:UITabBarController.class] ? (UITabBarController *)top : top.tabBarController;
    if (!tc) for (UIViewController *v = top; v; v = v.presentingViewController) if ((tc = v.tabBarController ?: ([v isKindOfClass:UITabBarController.class] ? (UITabBarController *)v : nil))) break;
    UITabBar *bar = tc.tabBar;
    if (!bar || bar.hidden || !bar.window) return 0;
    for (UIView *b in bar.subviews) {
        if (![NSStringFromClass(b.class) containsString:@"TabBarButton"]) continue;
        for (UIView *x in b.subviews)
            if ([x isKindOfClass:UIImageView.class] && x.bounds.size.height > 8)
                return [x convertPoint:CGPointMake(CGRectGetMidX(x.bounds), CGRectGetMidY(x.bounds)) toView:nil].y;
    }
    return [bar convertPoint:CGPointMake(0, 4 + 15) toView:nil].y;   // dự phòng: icon ~30pt sát mép trên
}

static void QDSimShow(NSString *number, NSArray *sims, BOOL preview) {
    QDSimPickerVC *p = [QDSimPickerVC new];
    p.number = number; p.sims = sims; p.preview = preview;
    UIViewController *top = QDSimTopVC();
    p.tabIconY = QDSimTabIconY(top);
    if (!top) { if (!preview) QDDialPlain(number); return; }
    [top presentViewController:p animated:NO completion:nil];
}

void QDSimPresent(NSString *number) {
    NSArray *sims = QDSimList();
    if (sims.count < 2) { QDDialPlain(number); return; }
    QDSimShow(number, sims, NO);
}

#pragma mark - Cài đặt bảng chọn SIM

@interface QDSimSettingsVC () <UIColorPickerViewControllerDelegate, UIImagePickerControllerDelegate, UINavigationControllerDelegate>
@property (nonatomic) NSInteger pickingSim;
@property (nonatomic) BOOL pickingColor2;
@end

@implementation QDSimSettingsVC

- (instancetype)initWithStyle:(UITableViewStyle)style {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) self.title = @"Chọn SIM khi gọi";
    return self;
}
- (void)viewDidLoad { [super viewDidLoad]; QDApplyAppBackground(self); }

- (void)set:(NSString *)k value:(id)v {
    if (v) [UD() setObject:v forKey:k]; else [UD() removeObjectForKey:k];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return 4; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    return s == 0 ? 2 : (s == 1 ? 3 : (s == 2 ? 8 : 3));
}
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s {
    return @[@"", @"Dòng chữ trên bảng", @"Viền, kích thước & nút Huỷ", @"Ảnh SIM"][s];
}
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    if (s == 0) {
        NSArray *sims = QDSimList();
        if (sims.count < 2) return [NSString stringWithFormat:@"Máy đang nhận %lu SIM nên sẽ gọi thẳng, không hiện bảng.", (unsigned long)sims.count];
        NSMutableArray *a = [NSMutableArray array];
        for (NSDictionary *d in sims) [a addObject:[NSString stringWithFormat:@"%@ %@%@", d[@"short"] ?: @"", d[@"carrier"], d[@"number"] ? [@" · " stringByAppendingString:d[@"number"]] : @""]];
        return [@"Đang có: " stringByAppendingString:[a componentsJoinedByString:@" | "]];
    }
    if (s == 1) return @"Dòng 1 cùng màu viền (xanh neon), Dòng 2 màu riêng (mặc định đỏ). Để trống Dòng 2 = chỉ 1 dòng. Để trống cả 2 = hiện số đang gọi.";
    if (s == 3) return @"Chọn ảnh từ Thư viện để thay ảnh SIM 1 / SIM 2.";
    return nil;
}

- (UISlider *)slider:(float)mn max:(float)mx value:(float)v changed:(void (^)(float))ch done:(void (^)(float))done {
    UISlider *sl = [[UISlider alloc] initWithFrame:CGRectMake(0, 0, 160, 30)];
    sl.minimumValue = mn; sl.maximumValue = mx; sl.value = v;
    sl.minimumTrackTintColor = simColor();
    [sl addAction:[UIAction actionWithHandler:^(UIAction *a) { ch(((UISlider *)a.sender).value); }] forControlEvents:UIControlEventValueChanged];
    [sl addAction:[UIAction actionWithHandler:^(UIAction *a) { done(((UISlider *)a.sender).value); }] forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside];
    return sl;
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    NSInteger s = ip.section, r = ip.row;
    if (s == 0 && r == 0) {
        cell.textLabel.text = @"Hỏi chọn SIM khi gọi";
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        UISwitch *sw = [UISwitch new]; sw.on = simAskOn(); sw.onTintColor = simColor();
        [sw addAction:[UIAction actionWithHandler:^(UIAction *a) { [self set:@"set.simAsk" value:@(((UISwitch *)a.sender).isOn)]; }] forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = sw;
    } else if (s == 0) {
        cell.textLabel.text = @"Xem thử bảng chọn SIM";
        cell.textLabel.textColor = UIColor.systemBlueColor;
    } else if (s == 1 && r == 2) {
        cell.textLabel.text = @"Màu Dòng 2";
        UIView *sw = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 26, 26)];
        sw.layer.cornerRadius = 13; sw.backgroundColor = simColor2();
        cell.accessoryView = sw;
    } else if (s == 1) {
        cell.textLabel.text = r == 0 ? @"Dòng 1" : @"Dòng 2";
        NSString *t = simLine(r + 1);
        cell.detailTextLabel.text = t.length ? t : @"(trống)";
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    } else if (s == 2) {
        __weak UITableViewCell *wc = cell;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        switch (r) {
            case 0: {
                cell.textLabel.text = @"Màu viền";
                cell.selectionStyle = UITableViewCellSelectionStyleDefault;
                UIView *sw = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 26, 26)];
                sw.layer.cornerRadius = 13; sw.backgroundColor = simColor();
                sw.layer.shadowColor = simColor().CGColor; sw.layer.shadowOpacity = 0.8; sw.layer.shadowRadius = 5; sw.layer.shadowOffset = CGSizeZero;
                cell.accessoryView = sw;
                break;
            }
            case 1: {
                cell.textLabel.text = [NSString stringWithFormat:@"Độ dày viền · %.1fpt", simBorder()];
                cell.accessoryView = [self slider:0.1 max:3 value:simBorder() changed:^(float v) {
                    wc.textLabel.text = [NSString stringWithFormat:@"Độ dày viền · %.1fpt", round(v * 10) / 10];
                } done:^(float v) { [self set:@"set.simBorder" value:@(round(v * 10) / 10)]; }];
                break;
            }
            case 2: {
                cell.textLabel.text = [NSString stringWithFormat:@"Độ sáng viền · %.0f", simGlow() * 100];
                cell.accessoryView = [self slider:0 max:100 value:simGlow() * 100 changed:^(float v) {
                    wc.textLabel.text = [NSString stringWithFormat:@"Độ sáng viền · %.0f", round(v)];
                } done:^(float v) { [self set:@"set.simGlow" value:@(round(v))]; }];
                break;
            }
            case 3: {
                cell.textLabel.text = @"Kiểu nút Huỷ";
                NSArray *names = @[@"Viên thuốc", @"Tròn"];
                NSInteger cur = MAX(0, MIN(1, simBtnStyle()));
                NSMutableArray *items = [NSMutableArray array];
                for (NSInteger k = 0; k < 2; k++) {
                    UIAction *a = [UIAction actionWithTitle:names[k] image:nil identifier:nil handler:^(UIAction *x) {
                        [self set:@"set.simBtn" value:@(k)];
                        [tv reloadSections:[NSIndexSet indexSetWithIndex:2] withRowAnimation:UITableViewRowAnimationNone];
                    }];
                    a.state = k == cur ? UIMenuElementStateOn : UIMenuElementStateOff;
                    [items addObject:a];
                }
                UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
                [b setTitle:[names[cur] stringByAppendingString:@" ▾"] forState:UIControlStateNormal];
                b.tintColor = simColor();
                b.menu = [UIMenu menuWithTitle:@"Kiểu nút Huỷ" children:items];
                b.showsMenuAsPrimaryAction = YES;
                [b sizeToFit];
                cell.accessoryView = b;
                break;
            }
            case 4: {
                BOOL round_ = simBtnStyle() == 1;
                NSString *fmt = round_ ? @"Cỡ nút tròn · %.0fpt" : @"Bề ngang nút · %.0f%%";
                float v = round_ ? simRoundSz() : simPillW();
                cell.textLabel.text = [NSString stringWithFormat:fmt, v];
                cell.accessoryView = [self slider:(round_ ? 40 : 25) max:(round_ ? 80 : 100) value:v changed:^(float x) {
                    wc.textLabel.text = [NSString stringWithFormat:fmt, round(x)];
                } done:^(float x) { [self set:(round_ ? @"set.simRoundSz" : @"set.simPillW") value:@(round(x))]; }];
                break;
            }
            case 5: {
                cell.textLabel.text = [NSString stringWithFormat:@"Độ rộng bảng · %.0f%%", simWidth()];
                cell.accessoryView = [self slider:50 max:100 value:simWidth() changed:^(float x) {
                    wc.textLabel.text = [NSString stringWithFormat:@"Độ rộng bảng · %.0f%%", round(x)];
                } done:^(float x) { [self set:@"set.simWidth" value:@(round(x))]; }];
                break;
            }
            case 6: {
                cell.textLabel.text = @"Vị trí bảng";
                NSArray *names = @[@"Phía dưới", @"Giữa màn hình"];
                NSInteger cur = MAX(0, MIN(1, simPos()));
                NSMutableArray *items = [NSMutableArray array];
                for (NSInteger k = 0; k < 2; k++) {
                    UIAction *a = [UIAction actionWithTitle:names[k] image:nil identifier:nil handler:^(UIAction *x) {
                        [self set:@"set.simPos" value:@(k)];
                        [tv reloadSections:[NSIndexSet indexSetWithIndex:2] withRowAnimation:UITableViewRowAnimationNone];
                    }];
                    a.state = k == cur ? UIMenuElementStateOn : UIMenuElementStateOff;
                    [items addObject:a];
                }
                UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
                [b setTitle:[names[cur] stringByAppendingString:@" ▾"] forState:UIControlStateNormal];
                b.tintColor = simColor();
                b.menu = [UIMenu menuWithTitle:@"Vị trí bảng" children:items];
                b.showsMenuAsPrimaryAction = YES;
                [b sizeToFit];
                cell.accessoryView = b;
                break;
            }
            default:
                cell.textLabel.text = @"Dùng lại kiểu mặc định";
                cell.textLabel.textColor = UIColor.systemRedColor;
                cell.selectionStyle = UITableViewCellSelectionStyleDefault;
                break;
        }
    } else {
        if (r < 2) {
            cell.textLabel.text = r == 0 ? @"Ảnh SIM 1" : @"Ảnh SIM 2";
            UIImageView *iv = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, 34, 34)];
            iv.image = simImage(r + 1); iv.layer.cornerRadius = 8; iv.clipsToBounds = YES;
            cell.accessoryView = iv;
        } else {
            cell.textLabel.text = @"Dùng lại ảnh SIM mặc định";
            cell.textLabel.textColor = UIColor.systemRedColor;
        }
    }
    return cell;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    NSInteger s = ip.section, r = ip.row;
    if (s == 0 && r == 1) {
        NSArray *sims = QDSimList();
        if (sims.count < 2) {   // máy 1 SIM: vẫn cho xem thử bằng dữ liệu mẫu
            sims = @[@{@"short": @"C", @"carrier": @"Viettel", @"number": @"0866000123", @"index": @0},
                     @{@"short": @"P", @"carrier": @"Vinaphone", @"number": @"0915000456", @"index": @1}];
        }
        QDSimShow(@"0989220010", sims, YES);
    } else if (s == 1 && r == 2) {
        self.pickingColor2 = YES;
        UIColorPickerViewController *cp = [UIColorPickerViewController new];
        cp.delegate = self; cp.supportsAlpha = NO; cp.selectedColor = simColor2();
        [self presentViewController:cp animated:YES completion:nil];
    } else if (s == 1) {
        NSString *key = r == 0 ? @"set.simLine1" : @"set.simLine2";
        UIAlertController *a = [UIAlertController alertControllerWithTitle:(r == 0 ? @"Dòng 1" : @"Dòng 2") message:nil preferredStyle:UIAlertControllerStyleAlert];
        [a addTextFieldWithConfigurationHandler:^(UITextField *f) { f.text = simLine(r + 1); f.clearButtonMode = UITextFieldViewModeAlways; }];
        [a addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
        [a addAction:[UIAlertAction actionWithTitle:@"Lưu" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
            NSString *t = [a.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
            [self set:key value:t ?: @""];
            [tv reloadData];
        }]];
        [self presentViewController:a animated:YES completion:nil];
    } else if (s == 2 && r == 0) {
        self.pickingColor2 = NO;
        UIColorPickerViewController *cp = [UIColorPickerViewController new];
        cp.delegate = self; cp.supportsAlpha = NO; cp.selectedColor = simColor();
        [self presentViewController:cp animated:YES completion:nil];
    } else if (s == 2 && r == 7) {
        for (NSString *k in @[@"set.simColor", @"set.simColor2", @"set.simBorder", @"set.simGlow", @"set.simBtn", @"set.simPillW", @"set.simRoundSz", @"set.simWidth", @"set.simPos"]) [self set:k value:nil];
        [tv reloadData];
    } else if (s == 3 && r < 2) {
        self.pickingSim = r + 1;
        UIImagePickerController *ipc = [UIImagePickerController new];
        ipc.sourceType = UIImagePickerControllerSourceTypePhotoLibrary;
        ipc.delegate = self;
        [self presentViewController:ipc animated:YES completion:nil];
    } else if (s == 3) {
        [NSFileManager.defaultManager removeItemAtPath:simImagePath(1) error:nil];
        [NSFileManager.defaultManager removeItemAtPath:simImagePath(2) error:nil];
        [tv reloadData];
    }
}

- (void)saveColor:(UIColorPickerViewController *)vc { [self set:(self.pickingColor2 ? @"set.simColor2" : @"set.simColor") value:QDBGHexFromColor(vc.selectedColor)]; [self.tableView reloadData]; }
- (void)colorPickerViewControllerDidSelectColor:(UIColorPickerViewController *)vc { [self saveColor:vc]; }
- (void)colorPickerViewControllerDidFinish:(UIColorPickerViewController *)vc { [self saveColor:vc]; }

- (void)imagePickerController:(UIImagePickerController *)picker didFinishPickingMediaWithInfo:(NSDictionary *)info {
    UIImage *im = info[UIImagePickerControllerOriginalImage];
    [picker dismissViewControllerAnimated:YES completion:nil];
    if (!im) return;
    // Cắt vuông ở giữa, thu về 192px
    CGFloat side = MIN(im.size.width, im.size.height);
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(192, 192)];
    UIImage *sq = [r imageWithActions:^(UIGraphicsImageRendererContext *c) {
        CGFloat sc = 192 / side;
        [im drawInRect:CGRectMake(-(im.size.width - side) / 2 * sc, -(im.size.height - side) / 2 * sc, im.size.width * sc, im.size.height * sc)];
    }];
    NSString *path = simImagePath(self.pickingSim);
    [NSFileManager.defaultManager createDirectoryAtPath:path.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
    [UIImagePNGRepresentation(sq) writeToFile:path atomically:YES];
    [self.tableView reloadData];
}
- (void)imagePickerControllerDidCancel:(UIImagePickerController *)picker { [picker dismissViewControllerAnimated:YES completion:nil]; }
@end
