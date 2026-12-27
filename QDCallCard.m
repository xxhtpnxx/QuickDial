// QDCallCard.m — chạy trong SpringBoard (cùng tweak QuickDialClip)
// Khung cuộc gọi kiểu A: số/tên · ● REC giờ · 🏷 nhãn; chạm để mở rộng (thông tin + nút nhanh).
// Rung khi bắt máy / cúp máy. Bảng nhanh sau cuộc gọi với số lạ.
// Cài đặt: domain com.tweak.quickdial.call (app Phone Magic → Cài đặt → Khung cuộc gọi).

#import "QDBackground.h"
#import <UIKit/UIKit.h>
#import <Contacts/Contacts.h>
#import <AudioToolbox/AudioToolbox.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <sqlite3.h>
#import <dlfcn.h>

#define CALL_DOMAIN  CFSTR("com.tweak.quickdial.call")
#define NOTES_DOMAIN CFSTR("com.tweak.quickdial.notes")
#define LABEL_DOMAIN CFSTR("com.apple.mobilephone")

#pragma mark - Nhật ký (Filza: /var/mobile/Documents/PhoneMagic-call.log)

void QDLog(NSString *fmt, ...) {
    va_list ap; va_start(ap, fmt);
    NSString *m = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    static NSDateFormatter *df; if (!df) { df = [NSDateFormatter new]; df.dateFormat = @"HH:mm:ss.SSS"; }
    NSString *line = [NSString stringWithFormat:@"%@ %@\n", [df stringFromDate:NSDate.date], m];
    NSString *path = @"/var/mobile/Documents/PhoneMagic-call.log";
    NSFileHandle *h = [NSFileHandle fileHandleForWritingAtPath:path];
    if (!h) { [line writeToFile:path atomically:NO encoding:NSUTF8StringEncoding error:nil]; return; }
    if (h.seekToEndOfFile > 200000) { [h truncateFileAtOffset:0]; }
    [h writeData:[line dataUsingEncoding:NSUTF8StringEncoding]];
    [h closeFile];
}

#pragma mark - Tiện ích

static BOOL cfgBool(NSString *k, BOOL d) {
    id v = CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)k, CALL_DOMAIN));
    return [v respondsToSelector:@selector(boolValue)] ? [v boolValue] : d;
}

static double cfgNum(NSString *k, double d, double lo, double hi) {
    id v = CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)k, CALL_DOMAIN));
    double x = [v respondsToSelector:@selector(doubleValue)] ? [v doubleValue] : d;
    return MAX(lo, MIN(hi, x));
}

static NSString *ccNorm(NSString *raw) {
    if (![raw isKindOfClass:NSString.class]) return @"";
    NSMutableString *d = [NSMutableString string];
    for (NSUInteger i = 0; i < raw.length; i++) { unichar c = [raw characterAtIndex:i]; if (c >= '0' && c <= '9') [d appendFormat:@"%C", c]; }
    if ([raw hasPrefix:@"+84"] || ([d hasPrefix:@"84"] && (d.length == 11 || d.length == 12))) return [@"0" stringByAppendingString:[d substringFromIndex:2]];
    return d;
}

static NSString *ccFormat(NSString *n) {
    if (n.length == 10) return [NSString stringWithFormat:@"%@ %@ %@", [n substringToIndex:4], [n substringWithRange:NSMakeRange(4, 3)], [n substringFromIndex:7]];
    return n;
}

static NSString *ccCarrier(NSString *p) {
    if ([p hasPrefix:@"02"] && p.length == 11) return @"Máy bàn";
    if (p.length < 3 || ![p hasPrefix:@"0"]) return nil;
    NSDictionary *g = @{@"Viettel": @[@"032", @"033", @"034", @"035", @"036", @"037", @"038", @"039", @"086", @"096", @"097", @"098"],
                        @"Vinaphone": @[@"081", @"082", @"083", @"084", @"085", @"088", @"091", @"094"],
                        @"MobiFone": @[@"070", @"076", @"077", @"078", @"079", @"089", @"090", @"093"],
                        @"Vietnamobile": @[@"052", @"056", @"058", @"092"], @"Gmobile": @[@"059", @"099"], @"iTel": @[@"087"]};
    NSString *pre = [p substringToIndex:3];
    for (NSString *k in g) if ([g[k] containsObject:pre]) return k;
    return nil;
}

static NSDictionary *ccLabels(void) {
    CFPreferencesAppSynchronize(LABEL_DOMAIN);
    NSDictionary *d = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("PTNumberLabels"), LABEL_DOMAIN));
    return [d isKindOfClass:NSDictionary.class] ? d : @{};
}
static NSString *ccLabel(NSString *n) { NSString *l = ccLabels()[n]; return [l isKindOfClass:NSString.class] && l.length ? l : nil; }
static void ccSetLabel(NSString *n, NSString *l) {
    NSMutableDictionary *d = [ccLabels() mutableCopy];
    l = [l stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (l.length) d[n] = l; else [d removeObjectForKey:n];
    CFPreferencesSetAppValue(CFSTR("PTNumberLabels"), (__bridge CFPropertyListRef)d, LABEL_DOMAIN);
    CFPreferencesAppSynchronize(LABEL_DOMAIN);
}

static NSDictionary *ccNotes(void) {
    CFPreferencesAppSynchronize(NOTES_DOMAIN);
    NSDictionary *d = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("notes"), NOTES_DOMAIN));
    return [d isKindOfClass:NSDictionary.class] ? d : @{};
}
static NSString *ccNote(NSString *n) { NSString *s = ccNotes()[n]; return [s isKindOfClass:NSString.class] && s.length ? s : nil; }
static void ccSetNote(NSString *n, NSString *s) {
    NSMutableDictionary *d = [ccNotes() mutableCopy];
    s = [s stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (s.length) d[n] = s; else [d removeObjectForKey:n];
    CFPreferencesSetAppValue(CFSTR("notes"), (__bridge CFPropertyListRef)d, NOTES_DOMAIN);
    CFPreferencesAppSynchronize(NOTES_DOMAIN);
}

static NSString *ccContactName(NSString *n) {
    if (n.length < 3 || [CNContactStore authorizationStatusForEntityType:CNEntityTypeContacts] != CNAuthorizationStatusAuthorized) return nil;
    @try {
        NSPredicate *p = [CNContact predicateForContactsMatchingPhoneNumber:[CNPhoneNumber phoneNumberWithStringValue:n]];
        NSArray *keys = @[[CNContactFormatter descriptorForRequiredKeysForStyle:CNContactFormatterStyleFullName]];
        CNContact *c = [[CNContactStore new] unifiedContactsMatchingPredicate:p keysToFetch:keys error:nil].firstObject;
        return c ? [CNContactFormatter stringFromContact:c style:CNContactFormatterStyleFullName] : nil;
    } @catch (NSException *e) { return nil; }
}

static UIImage *ccContactThumb(NSString *n) {
    if (n.length < 3 || [CNContactStore authorizationStatusForEntityType:CNEntityTypeContacts] != CNAuthorizationStatusAuthorized) return nil;
    @try {
        NSPredicate *p = [CNContact predicateForContactsMatchingPhoneNumber:[CNPhoneNumber phoneNumberWithStringValue:n]];
        CNContact *c = [[CNContactStore new] unifiedContactsMatchingPredicate:p keysToFetch:@[CNContactThumbnailImageDataKey] error:nil].firstObject;
        return c.thumbnailImageData ? [UIImage imageWithData:c.thumbnailImageData] : nil;
    } @catch (NSException *e) { return nil; }
}
// Cảnh báo số rác: trùng đầu số trong danh sách chặn -> đỏ; số quốc tế khác +84 -> cam
static NSString *ccSpam(NSString *raw, NSString *norm, BOOL *red) {
    *red = NO;
    if (![raw isKindOfClass:NSString.class]) return nil;
    NSMutableString *d = [NSMutableString string];
    for (NSUInteger i = 0; i < raw.length; i++) { unichar c = [raw characterAtIndex:i]; if ((c >= '0' && c <= '9') || (c == '+' && !d.length)) [d appendFormat:@"%C", c]; }
    if ([d hasPrefix:@"00"]) d = [[@"+" stringByAppendingString:[d substringFromIndex:2]] mutableCopy];
    CFPreferencesAppSynchronize(CFSTR("com.tweak.quickdial.block"));
    NSArray *pf = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("blockPrefixes"), CFSTR("com.tweak.quickdial.block")));
    if ([pf isKindOfClass:NSArray.class]) for (NSString *p0 in pf) {
        if (![p0 isKindOfClass:NSString.class]) continue;
        NSString *p = [p0 stringByReplacingOccurrencesOfString:@" " withString:@""];
        if (!p.length) continue;
        BOOL hit = [p hasPrefix:@"+"] ? [d hasPrefix:p] : ([norm hasPrefix:p] || [d hasPrefix:p]);
        if (hit) { *red = YES; return [@"⚠ Nghi số rác · đầu số " stringByAppendingString:p]; }
    }
    if ([d hasPrefix:@"+"] && ![d hasPrefix:@"+84"] && d.length > 4) return [NSString stringWithFormat:@"🌐 Số quốc tế · %@", [d substringToIndex:MIN((NSUInteger)4, d.length)]];
    return nil;
}

// Lịch sử với số này: số lần gọi, lần gần nhất (đọc thẳng CallHistory)
static NSString *ccHistory(NSString *n) {
    if (n.length < 3) return nil;
    sqlite3 *db = NULL;
    if (sqlite3_open_v2("/var/mobile/Library/CallHistoryDB/CallHistory.storedata", &db, SQLITE_OPEN_READONLY, NULL) != SQLITE_OK) { if (db) sqlite3_close(db); return nil; }
    NSString *intl = [n hasPrefix:@"0"] ? [n substringFromIndex:1] : n;
    NSString *sql = @"SELECT COUNT(*), MAX(ZDATE) FROM ZCALLRECORD WHERE ZADDRESS IN (?1, ?2, ?3)";
    sqlite3_stmt *st = NULL;
    NSString *out = nil;
    if (sqlite3_prepare_v2(db, sql.UTF8String, -1, &st, NULL) == SQLITE_OK) {
        sqlite3_bind_text(st, 1, n.UTF8String, -1, SQLITE_TRANSIENT);
        sqlite3_bind_text(st, 2, [@"+84" stringByAppendingString:intl].UTF8String, -1, SQLITE_TRANSIENT);
        sqlite3_bind_text(st, 3, [@"84" stringByAppendingString:intl].UTF8String, -1, SQLITE_TRANSIENT);
        if (sqlite3_step(st) == SQLITE_ROW) {
            int cnt = sqlite3_column_int(st, 0);
            double last = sqlite3_column_double(st, 1);
            if (cnt > 0 && last > 0) {
                NSDateFormatter *f = [NSDateFormatter new];
                f.dateFormat = @"dd/MM HH:mm";
                out = [NSString stringWithFormat:@"Lần thứ %d · lần trước %@", cnt + 1,
                       [f stringFromDate:[NSDate dateWithTimeIntervalSinceReferenceDate:last]]];
            } else {
                out = @"Lần đầu gọi";
            }
        }
        sqlite3_finalize(st);
    }
    sqlite3_close(db);
    return out;
}


// Tên cho cuộc gọi qua app (Zalo…): bỏ qua chuỗi ID kiểu "ZIDFNLmXW5t3..."
static BOOL ccLooksLikeID(NSString *x) {
    if (![x isKindOfClass:NSString.class] || !x.length) return YES;
    if ([x hasPrefix:@"ZID"]) return YES;
    if ([x rangeOfCharacterFromSet:NSCharacterSet.whitespaceCharacterSet].location == NSNotFound && x.length >= 14) {
        NSCharacterSet *notAlnum = [[NSCharacterSet alphanumericCharacterSet] invertedSet];
        NSString *t = [x stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"=_-"]];
        if ([t rangeOfCharacterFromSet:notAlnum].location == NSNotFound) return YES;
    }
    return NO;
}
static NSString *ccHistoryName(NSString *addr) {
    if (!addr.length) return nil;
    sqlite3 *db = NULL;
    if (sqlite3_open_v2("/var/mobile/Library/CallHistoryDB/CallHistory.storedata", &db, SQLITE_OPEN_READONLY, NULL) != SQLITE_OK) { if (db) sqlite3_close(db); return nil; }
    NSString *out = nil;
    sqlite3_stmt *st = NULL;
    if (sqlite3_prepare_v2(db, "SELECT ZNAME FROM ZCALLRECORD WHERE ZADDRESS = ?1 AND ZNAME IS NOT NULL AND ZNAME != '' ORDER BY ZDATE DESC LIMIT 1", -1, &st, NULL) == SQLITE_OK) {
        sqlite3_bind_text(st, 1, addr.UTF8String, -1, SQLITE_TRANSIENT);
        if (sqlite3_step(st) == SQLITE_ROW) {
            const unsigned char *t = sqlite3_column_text(st, 0);
            if (t) out = [NSString stringWithUTF8String:(const char *)t];
        }
        sqlite3_finalize(st);
    }
    sqlite3_close(db);
    return ccLooksLikeID(out) ? nil : out;
}
// Bỏ ký tự ẩn (đánh dấu hướng chữ, khoảng trắng không ngắt…) mà Zalo hay chèn quanh số
static NSString *ccClean(NSString *x) {
    if (![x isKindOfClass:NSString.class]) return nil;
    static NSRegularExpression *re;
    if (!re) re = [NSRegularExpression regularExpressionWithPattern:@"[\\x{00A0}\\x{200B}-\\x{200F}\\x{202A}-\\x{202E}\\x{2060}-\\x{2069}\\x{FEFF}\\p{Cc}]" options:0 error:nil];
    NSString *y = [re stringByReplacingMatchesInString:x options:0 range:NSMakeRange(0, x.length) withTemplate:@""];
    return [y stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}
static BOOL ccLooksLikePhone(NSString *x) {
    x = ccClean(x);
    if (![x isKindOfClass:NSString.class]) return NO;
    NSCharacterSet *ok = [NSCharacterSet characterSetWithCharactersInString:@"+0123456789 .-()"];
    if ([x rangeOfCharacterFromSet:ok.invertedSet].location != NSNotFound) return NO;
    NSUInteger d = 0; for (NSUInteger k = 0; k < x.length; k++) { unichar ch = [x characterAtIndex:k]; if (ch >= 0x30 && ch <= 0x39) d++; }
    return d >= 8;
}
static NSString *ccVoipName(id call, NSString *raw) {
    raw = ccClean(raw);
    NSString *phone = ccLooksLikePhone(raw) ? raw : nil;
    NSString *best = nil;
    for (NSString *k in @[@"callerNameFromNetwork", @"localizedCallerName", @"name", @"displayName"]) {
        NSString *v = nil;
        @try { v = [call valueForKey:k]; } @catch (NSException *e) {}
        v = ccClean(v);
        QDLog(@"voip: %@ = '%@'", k, v);
        if (![v isKindOfClass:NSString.class] || !v.length) continue;
        if (ccLooksLikePhone(v)) { if (!phone) phone = v; continue; }   // Zalo hay gửi số "+849..." làm tên
        if ([v isEqualToString:raw] || ccLooksLikeID(v)) continue;
        best = v; break;
    }
    if (best) return best;
    if (phone) {
        NSString *n = ccNorm(phone);
        NSString *nm = ccLabel(n) ?: ccContactName(n);
        if (nm.length) return nm;
        NSString *intl = [n hasPrefix:@"0"] ? [n substringFromIndex:1] : n;
        for (NSString *a in @[phone, n, [@"+84" stringByAppendingString:intl], [@"84" stringByAppendingString:intl]]) {
            nm = ccHistoryName(a);
            if (nm.length && !ccLooksLikePhone(nm)) return nm;
        }
    }
    NSString *h = ccHistoryName(raw);
    if (h.length && !ccLooksLikePhone(h)) return h;
    return phone ? ccFormat(ccNorm(phone)) : nil;
}
static NSString *ccFooter(void) {
    id ft = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("footerText"), CALL_DOMAIN));
    NSString *f = [ft isKindOfClass:NSString.class] ? ft : @"iPhone 14 Pro Max 1TB - iOS 16.5 Jailbreak";
    f = [f stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return f.length ? f : nil;
}
static id ccCenter(void) {
    dlopen("/System/Library/PrivateFrameworks/TelephonyUtilities.framework/TelephonyUtilities", RTLD_LAZY);
    Class cc = objc_getClass("TUCallCenter");
    return cc ? ((id (*)(id, SEL))objc_msgSend)(cc, NSSelectorFromString(@"sharedInstance")) : nil;
}

static id ccKV(id o, NSString *k) { @try { return [o valueForKey:k]; } @catch (NSException *e) { return nil; } }

static void ccVibrate(void) { AudioServicesPlaySystemSound(kSystemSoundID_Vibrate); }

#pragma mark - Cửa sổ cho chạm xuyên qua chỗ trống

@interface QDPassWindow : UIWindow
@property (nonatomic, strong) NSArray<UIView *> *extraHit;   // nút nằm ngoài khung (2 tai)
@end
@implementation QDPassWindow
- (UIView *)hitTest:(CGPoint)p withEvent:(UIEvent *)e {
    for (UIView *x in self.extraHit) {
        if (x.hidden || x.alpha < 0.05 || x.superview.hidden || x.superview.alpha < 0.05) continue;
        if (CGRectContainsPoint(CGRectInset(x.bounds, -4, -4), [x convertPoint:p fromView:self])) return x;
    }
    UIView *v = [super hitTest:p withEvent:e];
    if (v == self || v == self.rootViewController.view) return nil;
    return v;
}
- (BOOL)_canBecomeKeyWindow { return YES; }
@end

#pragma mark - Khung cuộc gọi

BOOL QDCallCardSuppressSystemUI(void);
BOOL QDCallCardOverlayShowing(void);
void QDCallCardDismissOverlay(void);
void QDCallCardRefreshSystemUI(void);
void QDCallCardApplyOverlay(UIViewController *vc);

@interface QDCallCard : NSObject
@property (nonatomic, strong) QDPassWindow *window;
@property (nonatomic, strong) UIView *card, *more, *sheet;
@property (nonatomic, strong) UIButton *leftBtn, *rightBtn;
@property (nonatomic, strong) UIButton *earL, *earR;
@property (nonatomic) CGAffineTransform panBase;     // 2 nút "tai gấu" chéo trên 2 góc khung: Zalo · Lưu DB
@property (nonatomic, strong) UILabel *nameLabel, *subLabel, *tagLabel, *infoLabel, *footLabel;
@property (nonatomic, strong) UIView *footSep;
@property (nonatomic, strong) UIView *panel;
@property (nonatomic, strong) QDBGView *cardBGV, *panelBGV;              // khung riêng chứa 8 icon (vuốt xuống / chạm)
@property (nonatomic, strong) UIImageView *avatarView;
@property (nonatomic, strong) UILabel *avatarInit, *infoTop, *warnLabel, *toastLabel;
@property (nonatomic, strong) UIImage *avatarImg;
@property (nonatomic, copy) NSString *rawNumber, *spamText;
@property (nonatomic) BOOL spamRed, held;
@property (nonatomic, strong) NSArray<UIButton *> *quick;
@property (nonatomic, strong) id call;
@property (nonatomic, copy) NSString *uid, *number, *name, *history;
@property (nonatomic) BOOL incoming, connected, expanded, muted, everConnected, preview, showPad;
@property (nonatomic, strong) UIView *pad;
@property (nonatomic, copy) NSString *prevApp;      // app đang mở trước khi gọi
@property (nonatomic) BOOL dismissedFull;            // đã đẩy màn hình gọi mặc định xuống (1 lần / cuộc)
@property (nonatomic, strong) NSDate *fullSince, *overlaySince;
@property (nonatomic) BOOL forceFull;
@property (nonatomic) BOOL minimized;                // kéo khung lên/xuống mép -> thu thành nút tròn
@property (nonatomic, strong) UIButton *bubble;
@property (nonatomic, strong) UIView *dock;          // 8 nút tách khỏi khung (kiểu B / G)
@property (nonatomic, strong) NSArray<NSString *> *quickTitles, *quickIcons;
@property (nonatomic, strong) NSArray<UILabel *> *quickCaps;   // chữ dưới icon tròn
@property (nonatomic) BOOL bubbleBottom;
@property (nonatomic) NSInteger logTicks;                // giữ lâu khung -> mở lại màn hình iOS đầy đủ
@property (nonatomic, strong) UILabel *padLabel;
@property (nonatomic, strong) NSDate *connectDate, *recStart;
@property (nonatomic, strong) NSTimer *tick;
@property (nonatomic, strong) NSTimer *sheetTimer;
+ (instancetype)shared;
@end

@implementation QDCallCard

+ (instancetype)shared { static QDCallCard *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [QDCallCard new]; }); return s; }

- (UIViewController *)host { return self.window.rootViewController; }

- (void)ensureWindow {
    if (self.window) return;
    UIWindowScene *scene = nil;
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes)
        if ([sc isKindOfClass:UIWindowScene.class]) { scene = (UIWindowScene *)sc; break; }
    QDPassWindow *w = scene ? [[QDPassWindow alloc] initWithWindowScene:scene] : [[QDPassWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    w.frame = UIScreen.mainScreen.bounds;
    w.windowLevel = UIWindowLevelStatusBar + 90;
    w.backgroundColor = UIColor.clearColor;
    UIViewController *vc = [UIViewController new];
    vc.view.backgroundColor = UIColor.clearColor;
    w.rootViewController = vc;
    w.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    SEL secure = NSSelectorFromString(@"_setSecure:");
    if ([w respondsToSelector:secure]) ((void (*)(id, SEL, BOOL))objc_msgSend)(w, secure, YES);   // hiện cả trên màn hình khoá
    w.hidden = YES;
    self.window = w;

    UIView *c = [UIView new];
    c.backgroundColor = [UIColor colorWithRed:0.19 green:0.19 blue:0.2 alpha:0.97];
    c.layer.cornerRadius = 26;
    c.layer.cornerCurve = kCACornerCurveContinuous;
    c.layer.shadowColor = UIColor.blackColor.CGColor;
    c.layer.shadowOpacity = 0.45;
    c.layer.shadowRadius = 14;
    c.layer.shadowOffset = CGSizeMake(0, 6);
    [c addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(toggleExpand)]];
    UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(longPressFull:)];
    lp.minimumPressDuration = 0.6;
    [c addGestureRecognizer:lp];
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(panCard:)];
    [c addGestureRecognizer:pan];
    [vc.view addSubview:c];
    self.card = c;
    UIButton *bb = [UIButton buttonWithType:UIButtonTypeCustom];
    bb.frame = CGRectMake(0, 0, 46, 46);
    bb.layer.cornerRadius = 23;
    bb.backgroundColor = UIColor.systemGreenColor;
    bb.tintColor = UIColor.whiteColor;
    [bb setImage:[UIImage systemImageNamed:@"phone.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:19 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
    bb.layer.shadowColor = UIColor.systemGreenColor.CGColor; bb.layer.shadowOpacity = 0.8; bb.layer.shadowRadius = 8; bb.layer.shadowOffset = CGSizeZero;
    bb.hidden = YES;
    [bb addTarget:self action:@selector(restoreFromBubble) forControlEvents:UIControlEventTouchUpInside];
    [vc.view addSubview:bb];
    self.bubble = bb;
    UIView *dk = [UIView new];
    dk.hidden = YES;
    dk.layer.cornerCurve = kCACornerCurveContinuous;
    [vc.view insertSubview:dk belowSubview:c];
    self.dock = dk;

    UIButton *(^round)(void) = ^UIButton *{
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.layer.cornerRadius = 23;
        b.tintColor = UIColor.whiteColor;
        [c addSubview:b];
        return b;
    };
    self.leftBtn = round();
    self.rightBtn = round();
    // Tai gấu: nền + viền giống khung, chỉ icon có màu
    UIButton *(^ear)(void) = ^UIButton *{
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.frame = CGRectMake(0, 0, 32, 32);
        b.layer.cornerRadius = 16;
        b.layer.borderWidth = 1;
        b.layer.shadowColor = UIColor.blackColor.CGColor; b.layer.shadowOpacity = 0.4; b.layer.shadowRadius = 6; b.layer.shadowOffset = CGSizeMake(0, 3);
        [c addSubview:b];
        return b;
    };
    self.earL = ear();
    [self.earL setTitle:@"Zalo" forState:UIControlStateNormal];
    self.earL.titleLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightHeavy];
    [self.earL setTitleColor:[UIColor colorWithRed:0.24 green:0.6 blue:1 alpha:1] forState:UIControlStateNormal];
    [self.earL addTarget:self action:@selector(qZalo) forControlEvents:UIControlEventTouchUpInside];
    self.earR = ear();
    self.earR.tintColor = UIColor.systemOrangeColor;
    [self.earR setImage:[UIImage systemImageNamed:@"person.crop.circle.badge.plus" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
    [self.earR addTarget:self action:@selector(earSave) forControlEvents:UIControlEventTouchUpInside];
    w.extraHit = @[self.earL, self.earR];
    [self.leftBtn addTarget:self action:@selector(leftTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.rightBtn addTarget:self action:@selector(rightTapped) forControlEvents:UIControlEventTouchUpInside];

    UILabel *(^lbl)(UIFont *, UIColor *) = ^UILabel *(UIFont *f, UIColor *col) {
        UILabel *l = [UILabel new];
        l.font = f; l.textColor = col; l.textAlignment = NSTextAlignmentCenter;
        l.adjustsFontSizeToFitWidth = YES; l.minimumScaleFactor = 0.7;
        [c addSubview:l];
        return l;
    };
    self.nameLabel = lbl([UIFont systemFontOfSize:18 weight:UIFontWeightSemibold], UIColor.whiteColor);
    self.subLabel = lbl([UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightMedium], [UIColor colorWithWhite:0.82 alpha:1]);
    self.tagLabel = lbl([UIFont systemFontOfSize:13 weight:UIFontWeightSemibold], UIColor.systemPinkColor);
    self.footLabel = lbl([UIFont systemFontOfSize:11.5 weight:UIFontWeightSemibold], [UIColor colorWithRed:0.25 green:0.9 blue:0.85 alpha:1]);
    self.footSep = [UIView new];
    self.footSep.hidden = YES;
    [c addSubview:self.footSep];
    self.infoTop = lbl([UIFont systemFontOfSize:10.5 weight:UIFontWeightMedium], [UIColor colorWithWhite:0.74 alpha:1]);
    self.infoTop.numberOfLines = 2;
    self.warnLabel = lbl([UIFont systemFontOfSize:11.5 weight:UIFontWeightBold], UIColor.systemRedColor);
    UIImageView *av = [UIImageView new];
    av.clipsToBounds = YES; av.layer.cornerRadius = 16; av.contentMode = UIViewContentModeScaleAspectFill;
    UILabel *ai = [UILabel new];
    ai.textAlignment = NSTextAlignmentCenter; ai.textColor = UIColor.whiteColor;
    ai.font = [UIFont systemFontOfSize:12 weight:UIFontWeightBold];
    ai.frame = CGRectMake(0, 0, 32, 32);
    [av addSubview:ai];
    [c addSubview:av];
    self.avatarView = av; self.avatarInit = ai;

    UIView *m = [UIView new];
    m.hidden = YES;
    UIView *pn = [UIView new];
    pn.hidden = YES;
    pn.layer.cornerRadius = 24; pn.layer.cornerCurve = kCACornerCurveContinuous;
    pn.layer.shadowColor = UIColor.blackColor.CGColor; pn.layer.shadowOpacity = 0.4; pn.layer.shadowRadius = 14; pn.layer.shadowOffset = CGSizeMake(0, 6);
    UISwipeGestureRecognizer *up = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(closePanel)];
    up.direction = UISwipeGestureRecognizerDirectionUp;
    [pn addGestureRecognizer:up];
    [c.superview addSubview:pn];
    self.panel = pn;
    [pn addSubview:m];
    self.more = m;
    UIView *line = [UIView new];
    line.backgroundColor = [UIColor colorWithWhite:1 alpha:0.15];
    line.tag = 77;
    [m addSubview:line];
    UILabel *info = [UILabel new];
    info.numberOfLines = 0;
    info.font = [UIFont systemFontOfSize:12.5];
    info.textColor = [UIColor colorWithWhite:0.9 alpha:1];
    [m addSubview:info];
    self.infoLabel = info;

    NSArray *defs = @[@[@"mic.slash", @"Tắt mic", @0xBF5AF2, @"qMute"], @[@"circle.grid.3x3.fill", @"Bàn phím", @0x64D2FF, @"qPad"],
                      @[@"person.crop.circle", @"Danh bạ", @0x0A84FF, @"qContacts"], @[@"person.crop.circle.badge.plus", @"Thêm", @0xFF9F0A, @"qAdd"],
                      @[@"message.circle", @"Zalo", @0x0A84FF, @"qZalo"], @[@"doc.on.doc", @"Chép", @0xFFD60A, @"qCopy"],
                      @[@"tag", @"Nhãn", @0xFF375F, @"qLabel"], @[@"note.text", @"Ghi chú", @0x30D158, @"qNote"]];
    NSMutableArray *qs = [NSMutableArray array];
    for (NSArray *d in defs) {
        NSInteger hex = [d[2] integerValue];
        UIColor *col = [UIColor colorWithRed:((hex >> 16) & 255) / 255.0 green:((hex >> 8) & 255) / 255.0 blue:(hex & 255) / 255.0 alpha:1];
        UIButtonConfiguration *cfg = [UIButtonConfiguration plainButtonConfiguration];
        cfg.image = [UIImage systemImageNamed:d[0] withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightMedium]];
        cfg.title = d[1];
        cfg.imagePlacement = NSDirectionalRectEdgeTop;
        cfg.imagePadding = 3;
        cfg.baseForegroundColor = col;
        cfg.contentInsets = NSDirectionalEdgeInsetsMake(5, 2, 5, 2);
        cfg.titleTextAttributesTransformer = ^NSDictionary *(NSDictionary *a) {
            NSMutableDictionary *x = [a mutableCopy]; x[NSFontAttributeName] = [UIFont systemFontOfSize:10 weight:UIFontWeightSemibold]; return x;
        };
        cfg.background.cornerRadius = 9;
        cfg.background.strokeWidth = 1.2;
        cfg.background.strokeColor = [col colorWithAlphaComponent:0.7];
        cfg.background.backgroundColor = UIColor.clearColor;   // nền trong suốt: chỉ viền + icon + chữ màu
        UIButton *b = [UIButton buttonWithConfiguration:cfg primaryAction:nil];
        [b addTarget:self action:NSSelectorFromString(d[3]) forControlEvents:UIControlEventTouchUpInside];
        [m addSubview:b];
        [qs addObject:b];
    }
    self.quick = qs;
    NSMutableArray *caps = [NSMutableArray array];
    for (NSUInteger i = 0; i < qs.count; i++) {
        UILabel *cl = [UILabel new];
        cl.textAlignment = NSTextAlignmentCenter; cl.hidden = YES;
        cl.adjustsFontSizeToFitWidth = YES; cl.minimumScaleFactor = 0.7;
        cl.textColor = ((UIButton *)qs[i]).configuration.baseForegroundColor;
        [m addSubview:cl];
        [caps addObject:cl];
    }
    self.quickCaps = caps;
    NSMutableArray *tt = [NSMutableArray array]; for (NSArray *d in defs) [tt addObject:d[1]];
    self.quickTitles = tt;
    NSMutableArray *ics = [NSMutableArray array]; for (NSArray *d in defs) [ics addObject:d[0]];
    self.quickIcons = ics;

    // Bàn phím gửi số cho tổng đài (DTMF)
    UIView *pad = [UIView new];
    pad.hidden = YES;
    [m addSubview:pad];
    self.pad = pad;
    UILabel *pl = [UILabel new];
    pl.font = [UIFont monospacedDigitSystemFontOfSize:20 weight:UIFontWeightMedium];
    pl.textColor = UIColor.whiteColor;
    pl.textAlignment = NSTextAlignmentCenter;
    pl.adjustsFontSizeToFitWidth = YES;
    [pad addSubview:pl];
    self.padLabel = pl;
    for (NSString *k in @[@"1", @"2", @"3", @"4", @"5", @"6", @"7", @"8", @"9", @"*", @"0", @"#"]) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        [b setTitle:k forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont systemFontOfSize:19 weight:UIFontWeightSemibold];
        [b setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
        [b setTitleColor:[UIColor colorWithWhite:1 alpha:0.4] forState:UIControlStateHighlighted];
        b.backgroundColor = [UIColor colorWithWhite:1 alpha:0.12];
        [b addTarget:self action:@selector(padKey:) forControlEvents:UIControlEventTouchUpInside];
        [pad addSubview:b];
    }
}

#pragma mark Trạng thái cuộc gọi

- (void)callChanged:(id)call {
    int status = [ccKV(call, @"status") intValue];
    BOOL outgoing = [ccKV(call, @"outgoing") boolValue];
    NSString *uid = ccKV(call, @"uniqueProxyIdentifier");
    if (![uid isKindOfClass:NSString.class]) uid = [NSString stringWithFormat:@"%p", call];
    // Chỉ cuộc gọi di động thường (bỏ qua Zalo/FaceTime… qua CallKit)
    NSString *pid = ccKV(ccKV(call, @"provider"), @"identifier");
    BOOL voip = [pid isKindOfClass:NSString.class] && pid.length && ![pid hasPrefix:@"com.apple.coretelephony"] && ![pid isEqualToString:@"com.apple.telephonyutilities.callservicesd"];
    if (voip && ([pid containsString:@"facetime"] || [pid containsString:@"FaceTime"])) return;   // FaceTime: để iOS lo

    if (status == 6 || status == 5) {
        if ([uid isEqualToString:self.uid])
            QDLog(@"kết thúc status=%d out=%d lý do=%@ endedReason=%@ sender=%@ sau %.1fs nối=%d",
                  status, outgoing, ccKV(call, @"disconnectedReason"), ccKV(call, @"endedReason"),
                  ccKV(ccKV(call, @"localSenderIdentity"), @"localizedShortName"),
                  self.connectDate ? -self.connectDate.timeIntervalSinceNow : 0, self.everConnected);
        if ([uid isEqualToString:self.uid]) [self callEnded];
        return;
    }
    if (status != 1 && status != 3 && status != 4) return;

    if (self.preview) { self.preview = NO; self.uid = nil; }
    if (![uid isEqualToString:self.uid]) {
        // Cuộc gọi mới
        QDLog(@"cuộc gọi mới status=%d out=%d pid=%@ front=%@", status, outgoing, pid, [self frontmostBundle]);
        self.uid = uid;
        self.call = call;
        self.incoming = !outgoing;
        self.connected = NO; self.everConnected = NO; self.expanded = NO; self.muted = NO; self.showPad = NO;
        self.dismissedFull = NO; self.fullSince = nil; self.overlaySince = nil; self.forceFull = NO; self.minimized = NO; self.card.transform = CGAffineTransformIdentity; self.logTicks = 0;
        NSString *fb = [self frontmostBundle];
        self.prevApp = [fb isEqualToString:@"com.apple.InCallService"] ? nil : fb;
        self.connectDate = nil;
        NSString *raw = ccKV(ccKV(call, @"handle"), @"value");
        if (![raw isKindOfClass:NSString.class]) raw = ccKV(call, @"destinationID");
        self.number = ccNorm(raw);
        self.rawNumber = [raw isKindOfClass:NSString.class] ? raw : nil;
        self.name = nil; self.history = nil; self.avatarImg = nil; self.held = NO;
        BOOL red = NO;
        self.spamText = cfgBool(@"spamWarn", YES) ? ccSpam(raw, self.number, &red) : nil;
        self.spamRed = red;
        if (voip) {
            // Cuộc gọi qua app (Zalo, Messenger…): tên hiển thị từ CallKit, ID không phải số điện thoại
            NSString *dn = ccVoipName(call, [raw isKindOfClass:NSString.class] ? raw : nil);
            NSString *app = ccKV(ccKV(call, @"provider"), @"localizedName");
            if (![app isKindOfClass:NSString.class] || !app.length) app = @"Ứng dụng";
            self.name = dn ? [NSString stringWithFormat:@"%@ · %@", dn, app] : app;
            if (self.number.length < 8 || self.number.length > 12) self.number = @"";
            [self hideSheet];
            self.call = call;
            if (status == 1) { self.connected = YES; self.everConnected = YES; self.connectDate = [NSDate date]; }
            [self show];
            return;
        }
        NSString *n = self.number;
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            NSString *nm = ccContactName(n), *h = ccHistory(n);
            UIImage *th = ccContactThumb(n);
            dispatch_async(dispatch_get_main_queue(), ^{
                if (![n isEqualToString:self.number]) return;
                self.name = nm; self.history = h; self.avatarImg = th;
                [self render];
            });
        });
        [self hideSheet];
    }
    self.call = call;
    if (voip && ![self.name containsString:@" · "]) {   // app cập nhật tên muộn -> thử lấy lại
        NSString *rh = ccKV(ccKV(call, @"handle"), @"value");
        NSString *dn = ccVoipName(call, [rh isKindOfClass:NSString.class] ? rh : nil);
        if (dn) self.name = [NSString stringWithFormat:@"%@ · %@", dn, self.name ?: @"Ứng dụng"];
    }
    if (status == 1 && !self.connected) {
        self.connected = YES; self.everConnected = YES;
        self.connectDate = [NSDate date];
        if (cfgBool(@"vibrate", YES) && !self.incoming) ccVibrate();
    }
    [self show];
}

- (void)callEnded {
    BOOL was = self.everConnected;
    NSString *n = self.number;
    NSTimeInterval dur = self.connectDate ? -self.connectDate.timeIntervalSinceNow : 0;
    BOOL incoming = self.incoming;
    self.uid = nil; self.call = nil; self.connected = NO; self.forceFull = NO;
    self.minimized = NO; self.bubble.hidden = YES; self.dock.hidden = YES; self.panel.hidden = YES; self.expanded = NO; self.card.transform = CGAffineTransformIdentity;
    QDCallCardRefreshSystemUI();
    // Quay lại app đang dùng trước khi gọi
    if (cfgBool(@"backAfter", NO) && self.prevApp.length && ![self isLocked]) {
        NSString *back = self.prevApp;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (QDCallCard.shared.uid || [[QDCallCard.shared frontmostBundle] isEqualToString:back]) return;
            id sb = UIApplication.sharedApplication;
            SEL l = NSSelectorFromString(@"launchApplicationWithIdentifier:suspended:");
            if ([sb respondsToSelector:l]) ((BOOL (*)(id, SEL, id, BOOL))objc_msgSend)(sb, l, back, NO);
        });
    }
    [self.tick invalidate]; self.tick = nil;
    self.card.hidden = YES;
    if (was && cfgBool(@"vibrate", YES)) ccVibrate();
    // Bảng nhanh với số lạ (đã nói chuyện, hoặc mình gọi đi)
    if (cfgBool(@"afterSheet", YES) && n.length >= 8 && !self.name && (was || !incoming)) [self showSheetFor:n duration:dur];
    else self.window.hidden = YES;
}

#pragma mark Hiển thị

- (NSString *)frontmostBundle {
    @try {
        id sb = UIApplication.sharedApplication;
        SEL fm = NSSelectorFromString(@"_accessibilityFrontMostApplication");
        id app = [sb respondsToSelector:fm] ? ((id (*)(id, SEL))objc_msgSend)(sb, fm) : nil;
        NSString *bid = ccKV(app, @"bundleIdentifier");
        return [bid isKindOfClass:NSString.class] ? bid : nil;
    } @catch (NSException *e) { return nil; }
}
- (BOOL)isLocked {
    @try {
        id lsm = ((id (*)(id, SEL))objc_msgSend)(objc_getClass("SBLockScreenManager"), NSSelectorFromString(@"sharedInstance"));
        return [ccKV(lsm, @"isUILocked") boolValue];
    } @catch (NSException *e) { return NO; }
}

- (void)longPressFull:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan || self.preview) return;
    self.forceFull = YES; self.dismissedFull = YES;
    QDCallCardRefreshSystemUI();
    id sb = UIApplication.sharedApplication;
    if (![self isLocked]) {
        SEL l = NSSelectorFromString(@"launchApplicationWithIdentifier:suspended:");
        if ([sb respondsToSelector:l]) ((BOOL (*)(id, SEL, id, BOOL))objc_msgSend)(sb, l, @"com.apple.InCallService", NO);
    }
}

// Đẩy màn hình cuộc gọi mặc định của iOS xuống (về app trước đó / màn hình chính), chỉ còn khung + Dynamic Island
- (void)maybeDismissFullScreen {
    if (self.preview || self.dismissedFull || self.forceFull || !cfgBool(@"hideDefault", YES)) return;
    if (self.incoming && !self.connected) return;           // cuộc gọi đến chưa nghe: để iOS xử lý
    if (![[self frontmostBundle] isEqualToString:@"com.apple.InCallService"] || [self isLocked]) { self.fullSince = nil; return; }
    if (!self.fullSince) { self.fullSince = [NSDate date]; return; }
    if (-self.fullSince.timeIntervalSinceNow < 0.2) return;  // màn hình gọi đã bị làm trong suốt, đẩy xuống ngay
    self.dismissedFull = YES;
    NSString *back = self.prevApp;
    id sb = UIApplication.sharedApplication;
    if (back.length && ![back isEqualToString:@"com.apple.InCallService"]) {
        SEL l = NSSelectorFromString(@"launchApplicationWithIdentifier:suspended:");
        if ([sb respondsToSelector:l]) { ((BOOL (*)(id, SEL, id, BOOL))objc_msgSend)(sb, l, back, NO); return; }
    }
    SEL home = NSSelectorFromString(@"_simulateHomeButtonPress");
    if ([sb respondsToSelector:home]) ((void (*)(id, SEL))objc_msgSend)(sb, home);
}

- (BOOL)shouldHideForSystemUI {
    if (self.preview) return NO;
    if ([self isLocked]) return !QDCallCardSuppressSystemUI();   // khoá máy: thu gọn như NiceCall (ẩn UI iOS) hoặc ẩn khung nếu tắt
    if (cfgBool(@"showOnFull", YES)) return NO;   // mặc định: hiện cả trên màn hình cuộc gọi đầy đủ
    @try {
        id sb = UIApplication.sharedApplication;
        SEL fm = NSSelectorFromString(@"_accessibilityFrontMostApplication");
        id app = [sb respondsToSelector:fm] ? ((id (*)(id, SEL))objc_msgSend)(sb, fm) : nil;
        NSString *bid = ccKV(app, @"bundleIdentifier");
        if ([bid isEqualToString:@"com.apple.InCallService"]) return YES;   // màn hình cuộc gọi đầy đủ đang mở
        id lsm = ((id (*)(id, SEL))objc_msgSend)(objc_getClass("SBLockScreenManager"), NSSelectorFromString(@"sharedInstance"));
        if ([ccKV(lsm, @"isUILocked") boolValue]) return YES;                 // đang khoá máy
    } @catch (NSException *e) {}
    return NO;
}

- (void)show {
    CFPreferencesAppSynchronize(CALL_DOMAIN);
    if (!cfgBool(@"card", YES)) return;
    [self ensureWindow];
    self.window.hidden = NO;
    self.card.hidden = NO;
    [self render];
    if (!self.tick) {
        __weak typeof(self) ws = self;
        self.tick = [NSTimer scheduledTimerWithTimeInterval:0.5 repeats:YES block:^(NSTimer *t) { [ws tickUpdate]; }];
    }
}

- (void)tickUpdate {
    QDCallCardRefreshSystemUI();
    if (self.uid && !self.preview && self.logTicks < 8) {
        self.logTicks++;
        QDLog(@"tick: suppress=%d locked=%d showing=%d dismissed=%d conn=%d in=%d front=%@", QDCallCardSuppressSystemUI(), [self isLocked],
              QDCallCardOverlayShowing(), self.dismissedFull, self.connected, self.incoming, [self frontmostBundle]);
    }
    // Màn hình gọi iOS (đã trong suốt) vẫn nằm trên cùng -> vuốt lần đầu chỉ để đóng nó. Đóng luôn cho vuốt 1 lần là được.
    if (self.uid && !self.preview && !self.dismissedFull && QDCallCardSuppressSystemUI() && (self.connected || !self.incoming)
        && ![self isLocked]) {
        if (!self.overlaySince) self.overlaySince = [NSDate date];
        else if (-self.overlaySince.timeIntervalSinceNow >= 0.4) { self.dismissedFull = YES; QDLog(@"tick: đóng overlay (connected=%d incoming=%d)", self.connected, self.incoming); QDCallCardDismissOverlay(); }
    }
    if (self.uid && !self.preview) [self maybeDismissFullScreen];
    BOOL hide = [self shouldHideForSystemUI];
    self.card.alpha = (hide || self.minimized) ? 0 : 1;
    self.card.userInteractionEnabled = !hide && !self.minimized;
    self.bubble.hidden = hide || !self.minimized;
    self.dock.alpha = self.card.alpha;
    self.panel.alpha = self.card.alpha;
    self.panel.userInteractionEnabled = self.card.userInteractionEnabled;
    self.dock.userInteractionEnabled = self.card.userInteractionEnabled;
    [self updateSub];
}

#pragma mark Kéo khung lên/xuống mép để ẩn

- (void)panCard:(UIPanGestureRecognizer *)g {
    if (self.preview) return;
    CGPoint t = [g translationInView:self.card.superview];
    BOOL horiz = fabs(t.x) > fabs(t.y);
    // Giữ nguyên tỉ lệ thu phóng của khung khi kéo (không bị to ra rồi thu lại)
    if (g.state == UIGestureRecognizerStateBegan) self.panBase = self.card.transform;
    CGAffineTransform base = self.panBase;
    if (g.state == UIGestureRecognizerStateChanged) {
        if (horiz) self.card.transform = CGAffineTransformConcat(base, CGAffineTransformMakeTranslation(t.x * 0.45, 0));
        else {
            self.card.transform = CGAffineTransformConcat(base, CGAffineTransformMakeTranslation(0, t.y));
            self.card.alpha = MAX(0.35, 1 - fabs(t.y) / 400);
        }
    } else if (g.state == UIGestureRecognizerStateEnded || g.state == UIGestureRecognizerStateCancelled) {
        CGRect f = self.card.frame;
        CGFloat H = UIScreen.mainScreen.bounds.size.height;
        CGPoint v = [g velocityInView:self.card.superview];
        void (^back)(void) = ^{
            [UIView animateWithDuration:0.3 delay:0 usingSpringWithDamping:0.75 initialSpringVelocity:0 options:0 animations:^{
                self.card.transform = base; self.card.alpha = 1;
            } completion:nil];
        };
        if (horiz && (fabs(t.x) > 50 || fabs(v.x) > 700)) {   // vuốt trái / phải
            back();
            [self doGesture:t.x > 0 ? @"swipeR" : @"swipeL" def:t.x > 0 ? 1 : 2];
            return;
        }
        BOOL toTop = CGRectGetMinY(f) < 12 || v.y < -1300;
        BOOL toBottom = CGRectGetMaxY(f) > H - 70 || v.y > 1800;
        if (toTop || toBottom) {
            self.bubbleBottom = toBottom && !toTop;
            [self minimize];
        } else if (!horiz && t.y > 40) {                       // vuốt xuống
            back();
            [self doGesture:@"swipeD" def:3];
        } else if (!horiz && t.y < -30 && self.expanded) {     // vuốt lên: đóng khung riêng
            back();
            [self closePanel];
        } else back();
    }
}

// Việc cho cử chỉ: 0 không, 1 loa ngoài, 2 tắt mic, 3 khung 8 icon, 4 bàn phím số, 5 giữ máy
- (void)doGesture:(NSString *)key def:(NSInteger)d {
    if (!self.connected && !(self.incoming == NO)) return;
    NSInteger a = (NSInteger)cfgNum(key, d, 0, 5);
    switch (a) {
        case 1: {
            [self toggleSpeaker];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 450 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
                [self toast:[self speakerOn] ? @"🔊 Loa: BẬT" : @"🔈 Loa: TẮT" color:UIColor.systemGreenColor];
            });
            break;
        }
        case 2: [self qMute]; [self toast:self.muted ? @"🎙 Mic: TẮT" : @"🎙 Mic: BẬT" color:[UIColor colorWithRed:0.75 green:0.35 blue:0.95 alpha:1]]; break;
        case 3: self.expanded = !self.expanded; if (!self.expanded) self.showPad = NO; [self render]; break;
        case 4: self.showPad = YES; self.expanded = YES; self.padLabel.text = @""; [self render]; break;
        case 5: [self toggleHold]; [self toast:self.held ? @"⏸ Đang giữ máy" : @"▶️ Tiếp tục" color:UIColor.systemOrangeColor]; break;
        default: break;
    }
    AudioServicesPlaySystemSound(1519);
}
- (void)closePanel {
    if (!self.expanded) return;
    self.expanded = NO; self.showPad = NO;
    [self render];
}
- (void)toast:(NSString *)txt color:(UIColor *)c {
    if (!self.toastLabel) {
        UILabel *l = [UILabel new];
        l.font = [UIFont systemFontOfSize:12 weight:UIFontWeightHeavy];
        l.textColor = UIColor.blackColor; l.textAlignment = NSTextAlignmentCenter;
        l.layer.cornerRadius = 11; l.clipsToBounds = YES;
        [self.card.superview addSubview:l];
        self.toastLabel = l;
    }
    UILabel *l = self.toastLabel;
    l.text = txt; l.backgroundColor = c;
    CGFloat w = [l sizeThatFits:CGSizeMake(300, 22)].width + 20;
    // Hiện ngay dưới khung (trên khung bị đảo Dynamic Island che)
    CGFloat ty = CGRectGetMaxY(self.card.frame) + 6;
    if (!self.panel.hidden && self.expanded) ty = CGRectGetMaxY(self.panel.frame) + 6;
    l.frame = CGRectMake(CGRectGetMidX(self.card.frame) - w / 2, ty, w, 22);
    [l.superview bringSubviewToFront:l];
    l.alpha = 1;
    [UIView animateWithDuration:0.3 delay:1.1 options:0 animations:^{ l.alpha = 0; } completion:nil];
}
- (void)toggleHold {
    id c = ccCenter();
    if (!self.call) return;
    SEL s = NSSelectorFromString(self.held ? @"unholdCall:" : @"holdCall:");
    @try { if ([c respondsToSelector:s]) { ((void (*)(id, SEL, id))objc_msgSend)(c, s, self.call); self.held = !self.held; } } @catch (NSException *e) {}
    [self render];
}

- (void)minimize {
    CGRect b = UIScreen.mainScreen.bounds;
    CGFloat top = self.window.safeAreaInsets.top; if (top < 20) top = 59;
    CGFloat bot = self.window.safeAreaInsets.bottom; if (bot < 10) bot = 34;
    BOOL island = (NSInteger)cfgNum(@"miniStyle", 0, 0, 1) == 0;   // 0 = gộp vào đảo, 1 = nút tròn xanh
    UIButton *bb = self.bubble;
    if (island) {
        // Vùng chạm trong suốt phủ lên Dynamic Island: không hiện gì, chạm đảo là mở lại khung
        bb.transform = CGAffineTransformIdentity;
        bb.frame = CGRectMake(round(b.size.width / 2 - 130), 0, 260, MAX(54, top - 4));
        bb.backgroundColor = UIColor.clearColor;
        [bb setImage:nil forState:UIControlStateNormal];
        bb.layer.shadowOpacity = 0;
        bb.layer.cornerRadius = 0;
        self.minimized = YES;
        bb.hidden = NO;
        [UIView animateWithDuration:0.25 animations:^{ self.card.alpha = 0; }
                         completion:^(BOOL d) { self.card.transform = CGAffineTransformIdentity; }];
        self.card.userInteractionEnabled = NO;
        self.panel.hidden = YES; self.expanded = NO;
        return;
    }
    bb.frame = CGRectMake(0, 0, 46, 46);
    bb.layer.cornerRadius = 23;
    bb.backgroundColor = UIColor.systemGreenColor;
    [bb setImage:[UIImage systemImageNamed:@"phone.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:19 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
    bb.layer.shadowOpacity = 0.8;
    self.bubble.center = CGPointMake(b.size.width - 36, self.bubbleBottom ? b.size.height - bot - 70 : top + 70);
    self.minimized = YES;
    self.bubble.hidden = NO;
    self.bubble.transform = CGAffineTransformMakeScale(0.3, 0.3);
    [UIView animateWithDuration:0.25 animations:^{
        self.card.alpha = 0;
        self.bubble.transform = CGAffineTransformIdentity;
    } completion:^(BOOL d) { self.card.transform = CGAffineTransformIdentity; }];
    self.card.userInteractionEnabled = NO;
}
- (void)restoreFromBubble {
    self.dismissedFull = NO; self.overlaySince = nil;   // màn hình gọi iOS bật lên (do chạm đảo) -> tự đóng lại cho vuốt 1 lần
    self.minimized = NO;
    self.bubble.hidden = YES;
    self.card.userInteractionEnabled = YES;
    self.card.transform = CGAffineTransformMakeScale(0.8, 0.8);
    [UIView animateWithDuration:0.3 delay:0 usingSpringWithDamping:0.7 initialSpringVelocity:0 options:0 animations:^{
        self.card.alpha = 1; self.card.transform = CGAffineTransformIdentity;
    } completion:nil];
}

#pragma mark Giao diện Mặc định / Sáng / Tối / Tự động

- (BOOL)lightMode {
    NSInteger t = (NSInteger)cfgNum(@"cardTheme", 0, 0, 3);
    if (t == 1) return YES;
    if (t == 3) return UIScreen.mainScreen.traitCollection.userInterfaceStyle == UIUserInterfaceStyleLight;
    return NO;
}
- (QDBGView *)applyBG:(NSString *)tg host:(UIView *)host view:(QDBGView *)v themeBG:(UIColor *)themeBG {
    if (!host) return v;
    NSString *k = [tg stringByAppendingString:@"BgMode"];
    id mv = CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)k, CALL_DOMAIN));
    NSString *src = tg;
    NSInteger mode;
    if ([tg isEqualToString:@"panel"] && (!mv || [mv integerValue] == 6)) {   // khung mở thêm: mặc định giống khung thu nhỏ
        src = @"card";
        mv = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("cardBgMode"), CALL_DOMAIN));
    }
    NSString *c1k = [src isEqualToString:@"card"] ? @"cardBg" : @"panelBg1";
    id h1 = CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)c1k, CALL_DOMAIN));
    id h2 = CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)[src stringByAppendingString:@"Bg2"], CALL_DOMAIN));
    mode = mv ? [mv integerValue] : ([h1 isKindOfClass:NSString.class] ? QDBGSolid : QDBGDefault);   // bản cũ chỉ có 1 màu
    if (mode <= QDBGDefault || mode > QDBGGlow) {
        v.hidden = YES;
        host.backgroundColor = themeBG;
        return v;
    }
    if (!v) { v = [[QDBGView alloc] initWithFrame:host.bounds]; v.layer.cornerCurve = kCACornerCurveContinuous; [host insertSubview:v atIndex:0]; }
    v.hidden = NO;
    host.backgroundColor = UIColor.clearColor;
    v.mode = mode;
    v.color1 = QDBGColorFromHex(h1, nil);
    v.color2 = QDBGColorFromHex(h2, nil);
    v.opacity = cfgNum([src stringByAppendingString:@"BgAlpha"], 97, 30, 100) / 100.0;
    v.dim = cfgNum([src stringByAppendingString:@"BgDim"], 40, 0, 90) / 100.0;
    if (mode == QDBGImage) {
        NSString *path = QDBGImagePath(src);
        NSDate *md = [[NSFileManager.defaultManager attributesOfItemAtPath:path error:nil] fileModificationDate];
        static NSMutableDictionary *cache; if (!cache) cache = [NSMutableDictionary dictionary];
        NSArray *c = cache[path];
        if (!c || ![c[0] isEqual:md ?: NSNull.null]) {
            UIImage *im = [UIImage imageWithContentsOfFile:path];
            c = @[md ?: NSNull.null, im ?: NSNull.null];
            cache[path] = c;
        }
        v.image = c[1] == NSNull.null ? nil : c[1];
    } else v.image = nil;
    [v refresh];
    return v;
}

- (void)applyTheme {
    NSInteger t = (NSInteger)cfgNum(@"cardTheme", 0, 0, 3);
    BOOL L = [self lightMode];
    self.window.overrideUserInterfaceStyle = L ? UIUserInterfaceStyleLight : UIUserInterfaceStyleDark;
    UIColor *bg = L ? [UIColor colorWithWhite:0.98 alpha:0.97]
                : ((t == 2 || t == 3) ? [UIColor colorWithWhite:0.05 alpha:0.97] : [UIColor colorWithRed:0.19 green:0.19 blue:0.2 alpha:0.97]);
    // Nền tuỳ chọn riêng cho khung thu nhỏ (card) và khung mở thêm (panel)
    self.cardBGV = [self applyBG:@"card" host:self.card view:self.cardBGV themeBG:bg];
    self.panelBGV = [self applyBG:@"panel" host:self.panel view:self.panelBGV themeBG:bg];
    self.card.layer.shadowOpacity = L ? 0.25 : 0.45;
    for (UIButton *e in @[self.earL, self.earR]) {
        e.backgroundColor = bg;
        e.layer.borderColor = (L ? [UIColor colorWithWhite:0 alpha:0.12] : [UIColor colorWithWhite:1 alpha:0.14]).CGColor;
    }
    UIColor *fg = L ? UIColor.blackColor : UIColor.whiteColor;
    self.nameLabel.textColor = fg;
    [self.more viewWithTag:77].backgroundColor = L ? [UIColor colorWithWhite:0 alpha:0.12] : [UIColor colorWithWhite:1 alpha:0.15];
    self.padLabel.textColor = fg;
    for (UIView *v in self.pad.subviews) {
        if (![v isKindOfClass:UIButton.class]) continue;
        UIButton *b = (UIButton *)v;
        [b setTitleColor:fg forState:UIControlStateNormal];
        [b setTitleColor:[fg colorWithAlphaComponent:0.4] forState:UIControlStateHighlighted];
        b.backgroundColor = [fg colorWithAlphaComponent:L ? 0.07 : 0.12];
    }
}

- (NSString *)mmss:(NSTimeInterval)t {
    long s = MAX(0, lround(t));
    return s >= 3600 ? [NSString stringWithFormat:@"%ld:%02ld:%02ld", s / 3600, (s / 60) % 60, s % 60]
                     : [NSString stringWithFormat:@"%02ld:%02ld", s / 60, s % 60];
}

- (void)updateSub {
    NSMutableAttributedString *a = [NSMutableAttributedString new];
    UIFont *f = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightMedium];
    UIColor *g = [UIColor colorWithWhite:[self lightMode] ? 0.35 : 0.82 alpha:1];
    if (!self.connected) {
        [a appendAttributedString:[[NSAttributedString alloc] initWithString:self.incoming ? @"Cuộc gọi đến" : @"Đang gọi…"
                                                                  attributes:@{NSFontAttributeName: f, NSForegroundColorAttributeName: g}]];
    } else {
        if (self.recStart) {
            BOOL blink = ((long)(NSDate.date.timeIntervalSince1970 * 2)) % 2 == 0;
            UIColor *red = [UIColor colorWithRed:1 green:0.27 blue:0.23 alpha:1];
            [a appendAttributedString:[[NSAttributedString alloc] initWithString:@"● " attributes:@{NSFontAttributeName: f,
                NSForegroundColorAttributeName: blink ? red : [red colorWithAlphaComponent:0.3]}]];
            [a appendAttributedString:[[NSAttributedString alloc] initWithString:@"REC  " attributes:@{
                NSFontAttributeName: [UIFont systemFontOfSize:13 weight:UIFontWeightHeavy], NSForegroundColorAttributeName: red}]];
        }
        NSTimeInterval secs = -self.connectDate.timeIntervalSinceNow;
        UIColor *tc = g;
        if (cfgBool(@"durColor", YES)) {   // < 1 phút xanh · > 5 phút cam · > 15 phút đỏ
            if (secs < 60) tc = [UIColor colorWithRed:0.19 green:0.82 blue:0.35 alpha:1];
            else if (secs >= 900) tc = [UIColor colorWithRed:1 green:0.27 blue:0.23 alpha:1];
            else if (secs >= 300) tc = [UIColor colorWithRed:1 green:0.62 blue:0.04 alpha:1];
        }
        UIFont *fb = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightBold];
        [a appendAttributedString:[[NSAttributedString alloc] initWithString:[self mmss:secs]
                                                                  attributes:@{NSFontAttributeName: fb, NSForegroundColorAttributeName: tc}]];
        UIColor *purple = [UIColor colorWithRed:0.75 green:0.35 blue:0.95 alpha:1];
        if (self.muted) [a appendAttributedString:[[NSAttributedString alloc] initWithString:@"  🎙 Tắt mic" attributes:@{NSFontAttributeName: f, NSForegroundColorAttributeName: purple}]];
        if (self.held) [a appendAttributedString:[[NSAttributedString alloc] initWithString:@"  ⏸ Giữ máy" attributes:@{NSFontAttributeName: f, NSForegroundColorAttributeName: UIColor.systemOrangeColor}]];
    }
    self.subLabel.attributedText = a;
}

// Bố trí 8 nút tách rời. Kích thước (btnSize) và bo góc (iconRadius) áp dụng cho mọi ô cùng lúc.
- (void)layoutDock:(NSInteger)bst size:(CGFloat)bsz cardWidth:(CGFloat)cw light:(BOOL)LM {
    BOOL show = bst != 0 && self.uid != nil;
    self.dock.hidden = !show;
    if (!show) {
        for (NSUInteger i = 0; i < self.quick.count; i++) {   // trả lại chữ cho kiểu trong khung
            UIButtonConfiguration *bc = self.quick[i].configuration;
            if (!bc.title.length) { bc.title = self.quickTitles[i]; self.quick[i].configuration = bc; }
        }
        return;
    }
    CGFloat ir = cfgNum(@"iconRadius", 9, 0, 22);
    CGFloat gap = 6;
    CGSize ds;
    if (bst == 1) {   // B: 1 hàng 8 nút tròn trong thanh
        CGFloat pad = 6, g = 4, maxW = UIScreen.mainScreen.bounds.size.width - 16;
        CGFloat d = MIN(round(32 * bsz), floor((maxW - 2 * pad - 7 * g) / 8));   // không tràn màn hình khi phóng to
        for (NSUInteger i = 0; i < self.quick.count; i++)
            self.quick[i].frame = CGRectMake(pad + i * (d + g), pad, d, d);
        ds = CGSizeMake(2 * pad + 8 * d + 7 * g, 2 * pad + d);
        self.dock.backgroundColor = LM ? [UIColor colorWithWhite:0.98 alpha:0.94] : [UIColor colorWithRed:0.12 green:0.12 blue:0.14 alpha:0.9];
        self.dock.layer.cornerRadius = MIN(ds.height / 2, ir * 1.6 + pad);
    } else {          // G: lưới 2 x 4 ô kính mờ tách rời
        CGFloat tw = round(MIN((cw - 3 * gap) / 4, 64) * bsz), th = round(50 * bsz);
        for (NSUInteger i = 0; i < self.quick.count; i++)
            self.quick[i].frame = CGRectMake((i % 4) * (tw + gap), (i / 4) * (th + gap), tw, th);
        ds = CGSizeMake(4 * tw + 3 * gap, 2 * th + gap);
        self.dock.backgroundColor = UIColor.clearColor;
        self.dock.layer.cornerRadius = 0;
    }
    self.dock.bounds = CGRectMake(0, 0, ds.width, ds.height);
    for (NSUInteger i = 0; i < self.quick.count; i++) {
        UIButton *b = self.quick[i];
        BOOL en = (i <= 1) ? self.connected : (i == 2 ? YES : self.number.length > 0);
        b.enabled = en; b.alpha = en ? 1 : 0.4;
        UIButtonConfiguration *bc = b.configuration;
        bc.title = bst == 1 ? nil : (i == 0 ? (self.muted ? @"Bật mic" : @"Tắt mic") : self.quickTitles[i]);
        if (i == 0) bc.image = [UIImage systemImageNamed:self.muted ? @"mic.fill" : @"mic.slash" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:14 * MAX(0.8, bsz) weight:UIImageSymbolWeightMedium]];
        bc.contentInsets = bst == 1 ? NSDirectionalEdgeInsetsZero : NSDirectionalEdgeInsetsMake(5, 2, 5, 2);
        CGFloat w = b.frame.size.width;
        bc.background.cornerRadius = bst == 1 ? MIN(w / 2, ir * 1.6) : ir * bsz;
        UIColor *fg = bc.baseForegroundColor ?: UIColor.whiteColor;
        if (bst == 2) {
            UIBlurEffectStyle st = LM ? UIBlurEffectStyleSystemThinMaterialLight : UIBlurEffectStyleSystemThinMaterialDark;
            UIVisualEffectView *fx = [bc.background.customView isKindOfClass:UIVisualEffectView.class] ? (UIVisualEffectView *)bc.background.customView : nil;
            if (!fx) { fx = [UIVisualEffectView new]; bc.background.customView = fx; }   // dùng lại, không tạo mới mỗi 0,5 giây
            fx.effect = [UIBlurEffect effectWithStyle:st];
            bc.background.backgroundColor = [fg colorWithAlphaComponent:0.14];
        } else {
            bc.background.customView = nil;
            bc.background.backgroundColor = LM ? [fg colorWithAlphaComponent:0.15] : [UIColor colorWithRed:0.2 green:0.2 blue:0.23 alpha:1];
        }
        if (i == 1 && self.showPad) bc.background.backgroundColor = [fg colorWithAlphaComponent:0.35];
        b.configuration = bc;
    }
}

- (void)render {
    if (!self.card) return;
    [self applyTheme];
    BOOL LM = [self lightMode];
    CGFloat W = UIScreen.mainScreen.bounds.size.width;
    CGFloat top = self.window.safeAreaInsets.top;
    if (top < 20) top = 59;
    CGFloat wp = cfgNum(@"cardWidth", 100, 60, 100) / 100.0;
    CGFloat cw = round((W - 24) * wp), x = round((W - cw) / 2) + cfgNum(@"cardX", 0, -120, 120);
    CGFloat y = top + 6 + cfgNum(@"cardY", 0, -60, 600);
    if (self.incoming && !self.connected && !self.preview && !QDCallCardSuppressSystemUI()) y += 90;   // để chỗ cho khung cuộc gọi đến của iOS

    NSString *tag = ccLabel(self.number);
    self.nameLabel.text = self.name ?: (self.number.length ? ccFormat(self.number) : @"Số ẩn");
    self.tagLabel.text = tag ? [@"🏷 " stringByAppendingString:tag] : nil;
    [self updateSub];

    // Nút trái/phải
    UIImageSymbolConfiguration *ic = [UIImageSymbolConfiguration configurationWithPointSize:19 weight:UIImageSymbolWeightSemibold];
    if (self.incoming && !self.connected) {
        self.leftBtn.backgroundColor = UIColor.systemRedColor;
        [self.leftBtn setImage:[UIImage systemImageNamed:@"phone.down.fill" withConfiguration:ic] forState:UIControlStateNormal];
        self.rightBtn.backgroundColor = UIColor.systemGreenColor;
        [self.rightBtn setImage:[UIImage systemImageNamed:@"phone.fill" withConfiguration:ic] forState:UIControlStateNormal];
    } else {
        BOOL spk = [self speakerOn];
        UIColor *fgc = LM ? UIColor.blackColor : UIColor.whiteColor, *bgc = LM ? UIColor.whiteColor : UIColor.blackColor;
        // Nút tròn bên trái tuỳ chọn: 0 loa, 1 tắt mic, 2 bàn phím số, 3 giữ máy, 4 nhắn tin
        NSInteger la = (NSInteger)cfgNum(@"leftAction", 0, 0, 4);
        NSArray *icons = @[@"speaker.wave.2.fill", self.muted ? @"mic.slash.fill" : @"mic.fill", @"circle.grid.3x3.fill", self.held ? @"play.fill" : @"pause.fill", @"message.fill"];
        BOOL act = la == 0 ? spk : (la == 1 ? self.muted : (la == 2 ? (self.showPad && self.expanded) : (la == 3 ? self.held : NO)));
        UIColor *actC = la == 1 ? [UIColor colorWithRed:0.75 green:0.35 blue:0.95 alpha:1] : (la == 3 ? UIColor.systemOrangeColor : fgc);
        self.leftBtn.backgroundColor = act ? actC : [fgc colorWithAlphaComponent:LM ? 0.08 : 0.15];
        self.leftBtn.tintColor = act ? (la == 0 ? bgc : UIColor.whiteColor) : fgc;
        [self.leftBtn setImage:[UIImage systemImageNamed:icons[la] withConfiguration:ic] forState:UIControlStateNormal];
        self.rightBtn.backgroundColor = UIColor.systemRedColor;
        self.rightBtn.tintColor = UIColor.whiteColor;
        [self.rightBtn setImage:[UIImage systemImageNamed:@"phone.down.fill" withConfiguration:ic] forState:UIControlStateNormal];
    }
    if (self.incoming && !self.connected) self.leftBtn.tintColor = UIColor.whiteColor;
    // Tai gấu Zalo · Lưu DB: ẩn khi đang đổ chuông, số ẩn / ID app, hoặc tắt trong Cài đặt
    BOOL earsOn = cfgBool(@"ears", YES) && !(self.incoming && !self.connected) && ccLooksLikePhone(self.number ?: @"");
    self.earL.hidden = self.earR.hidden = !earsOn;
    // Đã có trong danh bạ: dấu − (mở thông tin) · chưa có: dấu + (lưu) — luôn sáng
    BOOL saved = ccContactName(self.number) != nil;
    [self.earR setImage:[UIImage systemImageNamed:saved ? @"person.crop.circle.badge.minus" : @"person.crop.circle.badge.plus" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:19 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
    self.earR.alpha = 1;

    // ---- Bố cục khung trên: tên (+ ảnh) / nhãn / cảnh báo / thông tin / dòng chữ; 2 nút tròn luôn giữa theo chiều dọc ----
    CGFloat lx = 64, lw = cw - 128, yy = 9;
    BOOL ava = cfgBool(@"avatar", YES) && (self.avatarImg || self.name.length);   // số lạ không tên: không hiện chữ "#"
    self.avatarView.hidden = !ava;
    if (ava) {
        CGFloat nw = MAX([self.nameLabel sizeThatFits:CGSizeMake(999, 24)].width, [self.subLabel sizeThatFits:CGSizeMake(999, 18)].width);
        nw = MIN(nw, lw - 40);
        CGFloat gx = lx + round((lw - (40 + nw)) / 2);
        self.avatarView.frame = CGRectMake(gx, yy + 5, 32, 32);
        self.avatarView.image = self.avatarImg;
        self.avatarView.backgroundColor = self.avatarImg ? UIColor.clearColor : [UIColor colorWithRed:1 green:0.45 blue:0.53 alpha:1];
        NSString *nm = self.name ?: @"";
        NSMutableString *ini = [NSMutableString string];
        for (NSString *w in [[nm componentsSeparatedByString:@" · "].firstObject componentsSeparatedByString:@" "])
            if (w.length && ini.length < 2) [ini appendString:[[w substringToIndex:1] uppercaseString]];
        self.avatarInit.text = self.avatarImg ? @"" : (ini.length ? ini : @"#");
        self.nameLabel.textAlignment = self.subLabel.textAlignment = NSTextAlignmentLeft;
        self.nameLabel.frame = CGRectMake(gx + 40, yy, nw, 24);
        self.subLabel.frame = CGRectMake(gx + 40, yy + 24, nw, 18);
    } else {
        self.nameLabel.textAlignment = self.subLabel.textAlignment = NSTextAlignmentCenter;
        self.nameLabel.frame = CGRectMake(lx, yy, lw, 24);
        self.subLabel.frame = CGRectMake(lx, yy + 24, lw, 18);
    }
    yy += 44;
    self.tagLabel.hidden = !tag;
    if (tag) { self.tagLabel.frame = CGRectMake(lx, yy, lw, 17); yy += 17; }
    self.warnLabel.hidden = !self.spamText;
    if (self.spamText) {
        self.warnLabel.text = self.spamText;
        self.warnLabel.textColor = self.spamRed ? UIColor.systemRedColor : UIColor.systemOrangeColor;
        self.warnLabel.frame = CGRectMake(lx - 8, yy, lw + 16, 16); yy += 17;
    }
    // Thông tin: bật/tắt; vị trí 0 = khung thu nhỏ (trên), 1 = khung mở ra (dưới 8 icon)
    BOOL infoOn = cfgBool(@"infoShow", YES);
    NSInteger infoPos = (NSInteger)cfgNum(@"infoPos", 0, 0, 1);
    NSMutableArray *it = [NSMutableArray array];
    NSString *car0 = ccCarrier(self.number);
    if (car0) [it addObject:car0];
    if (self.history) [it addObject:self.history];
    NSString *note0 = ccNote(self.number);
    if (note0) [it addObject:[@"📝 " stringByAppendingString:note0]];
    BOOL infoTopOn = infoOn && infoPos == 0 && it.count;
    self.infoTop.hidden = !infoTopOn;
    if (infoTopOn) {
        self.infoTop.text = [it componentsJoinedByString:@" · "];
        self.infoTop.textColor = [UIColor colorWithWhite:LM ? 0.3 : 0.74 alpha:1];
        CGFloat ih = MIN(28, ceil([self.infoTop sizeThatFits:CGSizeMake(lw + 16, 40)].height));
        self.infoTop.frame = CGRectMake(lx - 8, yy + 1, lw + 16, ih); yy += ih + 3;
    }
    NSString *footer = ccFooter();
    BOOL footTop = footer && (NSInteger)cfgNum(@"footerPos", 0, 0, 1) == 0;
    self.footLabel.hidden = !footTop;
    self.footSep.hidden = YES;
    if (footTop) {
        self.footLabel.text = footer;
        self.footLabel.frame = CGRectMake(lx - 8, yy + 1, lw + 16, 16); yy += 18;
    }
    CGFloat h = MAX(64, yy + 8);
    self.leftBtn.frame = CGRectMake(12, round((h - 46) / 2), 46, 46);
    self.rightBtn.frame = CGRectMake(cw - 58, round((h - 46) / 2), 46, 46);
    // Viền cảnh báo số rác
    self.card.layer.borderWidth = self.spamRed ? 2 : 0;
    self.card.layer.borderColor = UIColor.systemRedColor.CGColor;
    self.card.layer.shadowColor = (self.spamRed ? UIColor.systemRedColor : UIColor.blackColor).CGColor;

    // Kiểu nút: 0 trong khung (mở rộng mới thấy), 1 thanh ngang dưới khung, 2 lưới kính mờ dưới khung
    NSInteger bst = (NSInteger)cfgNum(@"btnStyle", 0, 0, 2);
    CGFloat bsz = cfgNum(@"btnSize", 100, 60, 160) / 100.0;
    UIView *qparent = bst == 0 ? self.more : self.dock;
    for (UIButton *b in self.quick) if (b.superview != qparent) [qparent addSubview:b];
    // Phần mở rộng: 8 icon (2 hàng) ở trên, thông tin căn giữa bên dưới (ẩn nếu không có)
    CGFloat panelH = 0;
    BOOL showMore = self.expanded;
    self.more.hidden = !showMore;
    [self layoutDock:bst size:bsz cardWidth:cw light:LM];
    // Chiều ngang khung mở thêm: tự chỉnh riêng (% chiều ngang màn hình), mặc định bằng khung thu nhỏ
    CGFloat cardW = cw;
    CGFloat pcw = round((W - 24) * cfgNum(@"panelWidth", cfgNum(@"cardWidth", 100, 60, 100), 40, 100) / 100.0);
    if (self.expanded) {
        CGFloat cw = pcw;   // bố cục bên trong khung mở thêm theo chiều ngang riêng
        CGFloat ir = cfgNum(@"iconRadius", 9, 0, 22);
        // Lưới icon luôn căn giữa khung; chỉnh lề hai bên + khoảng cách trong Cài đặt
        CGFloat pad = cfgNum(@"iconPad", 14, 4, 40), gap = cfgNum(@"iconGap", 12, 2, 24);
        CGFloat bsc = cfgNum(@"btnSize", 100, 60, 160) / 100.0;
        BOOL round0 = (NSInteger)cfgNum(@"iconShape", 0, 0, 1) == 1;   // 0 chữ nhật, 1 tròn
        NSInteger cols = (NSInteger)cfgNum(@"iconRows", 0, 0, 1) == 1 ? 8 : 4;   // 1 dòng (8 ô) hoặc 2 dòng (4 ô)
        if (cols == 8) { gap = MIN(gap, 6); pad = MIN(pad, 10); }
        CGFloat maxW = floor((cw - 2 * pad - (cols - 1) * gap) / cols);
        CGFloat by = 2, bw = MIN(maxW, round(62 * bsc)), bh = round(44 * bsc);
        CGFloat dia = MIN(maxW, round(44 * bsc)), capH = round(13 * MAX(0.8, bsc));
        if (round0) { bw = MIN(maxW, MAX(dia, round(58 * bsc))); bh = dia + 2 + capH; }
        CGFloat gx = round((cw - (cols * bw + (cols - 1) * gap)) / 2);
        BOOL border = cfgBool(@"iconBorder", YES);
        if (bst != 0) for (UILabel *cl in self.quickCaps) cl.hidden = YES;
        for (NSUInteger i = 0; i < self.quick.count && bst == 0; i++) {
            UIButton *b = self.quick[i];
            CGFloat cx0 = gx + (i % cols) * (bw + gap), cy0 = by + (i / cols) * (bh + gap);
            UILabel *cap = self.quickCaps[i];
            cap.hidden = !round0;
            if (round0) {
                b.frame = CGRectMake(cx0 + round((bw - dia) / 2), cy0, dia, dia);
                cap.frame = CGRectMake(cx0 - 4, cy0 + dia + 2, bw + 8, capH);
                cap.font = [UIFont systemFontOfSize:round(10 * bsc * 2) / 2 weight:UIFontWeightSemibold];
                cap.text = i == 0 ? (self.muted ? @"Bật mic" : @"Tắt mic") : self.quickTitles[i];
            } else b.frame = CGRectMake(cx0, cy0, bw, bh);
            BOOL en = (i <= 1) ? self.connected : (i == 2 ? YES : self.number.length > 0);
            cap.alpha = en ? 1 : 0.4;
            b.enabled = en;
            b.alpha = en ? 1 : 0.4;
            UIButtonConfiguration *bc = b.configuration;
            bc.background.cornerRadius = ir;
            bc.background.customView = nil;
            UIColor *fg = bc.baseForegroundColor ?: UIColor.whiteColor;
            bc.background.backgroundColor = UIColor.clearColor;
            bc.background.strokeWidth = border ? 1.2 : 0;   // bật/tắt khung (viền) quanh icon
            // Icon + chữ nhỏ/to theo "Kích thước các ô nút", chữ luôn 1 dòng
            CGFloat fs = round(10 * bsc * 2) / 2;
            bc.image = [UIImage systemImageNamed:self.quickIcons[i] withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:round(13 * bsc) weight:UIImageSymbolWeightMedium]];
            bc.imagePadding = MAX(1, round(3 * bsc));
            bc.contentInsets = NSDirectionalEdgeInsetsMake(round(4 * bsc), 1, round(4 * bsc), 1);
            bc.titleLineBreakMode = NSLineBreakByClipping;
            bc.titleTextAttributesTransformer = ^NSDictionary *(NSDictionary *a) {
                NSMutableDictionary *x = [a mutableCopy]; x[NSFontAttributeName] = [UIFont systemFontOfSize:fs weight:UIFontWeightSemibold]; return x;
            };
            bc.title = self.quickTitles[i];
            if (i == 0) {
                bc.title = self.muted ? @"Bật mic" : @"Tắt mic";
                bc.image = [UIImage systemImageNamed:self.muted ? @"mic.fill" : @"mic.slash" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:round(13 * bsc) weight:UIImageSymbolWeightMedium]];
                if (self.muted) bc.background.backgroundColor = [fg colorWithAlphaComponent:0.25];   // đang tắt mic: sáng đậm
            }
            if (i == 1 && self.showPad) bc.background.backgroundColor = [fg colorWithAlphaComponent:0.25];
            if (round0) {   // icon tròn: chỉ hình, chữ nằm dưới
                bc.title = nil;
                bc.background.cornerRadius = dia / 2;
                bc.contentInsets = NSDirectionalEdgeInsetsZero;
                bc.image = [UIImage systemImageNamed:(i == 0 && self.muted) ? @"mic.fill" : self.quickIcons[i]
                                   withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:round(dia * 0.4) weight:UIImageSymbolWeightMedium]];
            }
            b.configuration = bc;
        }
        NSInteger rowsN = bst == 0 ? (8 / cols) : 0;
        CGFloat cy = bst == 0 ? by + rowsN * bh + (rowsN - 1) * gap + 12 : 6;
        if (self.showPad) {
            self.infoLabel.hidden = YES;
            [self.more viewWithTag:77].frame = CGRectMake(14, cy, cw - 28, 0.5);
            self.pad.hidden = NO;
            CGFloat kw = floor((cw - 28 - 2 * gap) / 3), kh = 36;
            self.padLabel.frame = CGRectMake(0, 6, cw - 28, 26);
            NSUInteger k = 0;
            for (UIView *v in self.pad.subviews) {
                if (![v isKindOfClass:UIButton.class]) continue;
                v.frame = CGRectMake((k % 3) * (kw + gap), 38 + (k / 3) * (kh + gap), kw, kh);
                v.layer.cornerRadius = MIN(kh / 2, ir * 2);
                k++;
            }
            CGFloat ph = 38 + 4 * kh + 3 * gap;
            self.pad.frame = CGRectMake(14, cy + 4, cw - 28, ph);
            cy += 4 + ph + 10;
        } else {
            self.pad.hidden = YES;
            NSMutableAttributedString *info = [NSMutableAttributedString new];
            NSMutableParagraphStyle *ps = [NSMutableParagraphStyle new];
            ps.alignment = NSTextAlignmentCenter;
            ps.lineSpacing = 3;
            void (^line)(NSString *, NSString *) = ^(NSString *k, NSString *v) {
                if (info.length) [info appendAttributedString:[[NSAttributedString alloc] initWithString:@"\n"]];
                [info appendAttributedString:[[NSAttributedString alloc] initWithString:[k stringByAppendingString:@": "]
                    attributes:@{NSForegroundColorAttributeName: [UIColor colorWithWhite:0.56 alpha:1]}]];
                [info appendAttributedString:[[NSAttributedString alloc] initWithString:v attributes:@{NSForegroundColorAttributeName: [UIColor colorWithWhite:LM ? 0.1 : 0.92 alpha:1]}]];
            };
            if (infoOn && infoPos == 1) {
                if (self.name && self.number.length) line(@"Số", ccFormat(self.number));
                NSString *car = ccCarrier(self.number);
                if (car) line(@"Nhà mạng", car);
                if (self.history) line(@"Đã gọi", self.history);
                NSString *note = ccNote(self.number);
                if (note) line(@"Ghi chú", note);
            }
            [info addAttribute:NSFontAttributeName value:[UIFont systemFontOfSize:12.5] range:NSMakeRange(0, info.length)];
            // Dòng chữ riêng luôn nằm cuối (sửa trong Cài đặt; để trống = ẩn)
            if (footer.length && !footTop) {
                if (info.length) [info appendAttributedString:[[NSAttributedString alloc] initWithString:@"\n"]];
                [info appendAttributedString:[[NSAttributedString alloc] initWithString:footer attributes:@{
                    NSForegroundColorAttributeName: [UIColor colorWithRed:0.25 green:0.9 blue:0.85 alpha:1],
                    NSFontAttributeName: [UIFont systemFontOfSize:11.5 weight:UIFontWeightSemibold]}]];
            }
            if (info.length) {
                [info addAttributes:@{NSParagraphStyleAttributeName: ps} range:NSMakeRange(0, info.length)];
                self.infoLabel.attributedText = info;
                self.infoLabel.hidden = NO;
                CGFloat iw = cw - 28;
                CGFloat ih = ceil([self.infoLabel sizeThatFits:CGSizeMake(iw, 400)].height);
                [self.more viewWithTag:77].frame = CGRectMake(14, cy, cw - 28, 0.5);
                self.infoLabel.frame = CGRectMake(14, cy + 8, iw, ih);
                cy += 8 + ih + 10;
            } else {
                self.infoLabel.hidden = YES;
                [self.more viewWithTag:77].frame = CGRectZero;
                cy -= 4;
            }
        }
        self.more.frame = CGRectMake(0, 10, cw, cy);
        panelH = cy + 12;
    }
    self.panel.hidden = !self.expanded || panelH < 24;
    self.card.layer.cornerRadius = MIN(h / 2, cfgNum(@"cardRadius", 26, 0, 100));
    CGFloat rr = MIN(23, cfgNum(@"iconRadius", 9, 0, 22) * 2.5);
    self.leftBtn.layer.cornerRadius = rr;
    self.rightBtn.layer.cornerRadius = rr;
    CGFloat sc = cfgNum(@"cardScale", 100, 70, 130) / 100.0;
    CGRect df = self.dock.bounds;
    CGFloat panelY = y + h * sc + 8;
    CGFloat dockY = panelY + (self.expanded ? panelH * sc + 8 : 0);
    self.panel.layer.cornerRadius = MIN(MAX(panelH, 2) / 2, cfgNum(@"panelRadius", cfgNum(@"cardRadius", 26, 0, 100), 0, 100));
    self.cardBGV.layer.cornerRadius = self.card.layer.cornerRadius;
    self.panelBGV.layer.cornerRadius = self.panel.layer.cornerRadius;
    [UIView animateWithDuration:0.18 animations:^{
        self.dock.frame = CGRectMake(round(x + (cw - df.size.width) / 2), dockY, df.size.width, df.size.height);
        // Khung riêng cùng chiều ngang + cùng tỉ lệ với khung trên
        self.panel.transform = CGAffineTransformIdentity;
        self.panel.frame = CGRectMake(round(x + (cardW - pcw) / 2), panelY, pcw, MAX(panelH, 1));
        if (sc != 1) self.panel.transform = CGAffineTransformConcat(CGAffineTransformMakeScale(sc, sc), CGAffineTransformMakeTranslation(0, MAX(panelH, 1) * (sc - 1) / 2));
        self.card.transform = CGAffineTransformIdentity;
        self.card.frame = CGRectMake(x, y, cw, h);
        // Tai gấu chéo ra ngoài 2 góc trên
        // Tai gấu kiểu C: to bằng nút loa / cúp, nằm ngoài 2 bên khung, tâm ngang mép trên (chỉnh được độ cao)
        CGFloat e = self.leftBtn.bounds.size.width > 10 ? self.leftBtn.bounds.size.width : 46;
        CGFloat ey = -cfgNum(@"earY", 3, -20, 30);
        CGFloat ox = x + cw / 2 * (1 - sc);                          // mép trái thật trên màn hình (khung có thu phóng)
        CGFloat lcx = MAX(-(e / 2 + 4), (e * sc / 2 + 2 - ox) / sc);  // không tràn khỏi mép màn hình
        CGFloat rcx = MIN(cw + e / 2 + 4, (W - e * sc / 2 - 2 - ox) / sc);
        for (UIButton *b in @[self.earL, self.earR]) b.layer.cornerRadius = e / 2;
        self.earL.frame = CGRectMake(lcx - e / 2, ey - e / 2, e, e);
        self.earR.frame = CGRectMake(rcx - e / 2, ey - e / 2, e, e);
        if (sc != 1) {   // thu phóng quanh mép trên để không trôi khỏi vị trí
            CGFloat dy = h * (sc - 1) / 2;
            self.card.transform = CGAffineTransformConcat(CGAffineTransformMakeScale(sc, sc), CGAffineTransformMakeTranslation(0, dy));
        }
    }];
}

// Xem thử khung (từ Cài đặt) — dữ liệu mẫu, tự tắt sau 6 giây
- (void)showPreview {
    if (self.uid && !self.preview) { [self render]; return; }   // đang có cuộc gọi thật
    if (self.preview) {   // đang xem thử: chỉ vẽ lại + gia hạn
        [self render];
    }
    self.preview = YES;
    self.uid = @"preview"; self.call = nil;
    self.incoming = NO; self.connected = YES; self.everConnected = NO; self.expanded = YES;   // xem thử: mở luôn khung icon
    self.number = @"0797806405"; self.name = nil; self.history = @"Lần thứ 4 · lần trước 12/12 19:11";
    self.connectDate = [NSDate dateWithTimeIntervalSinceNow:-84];
    self.recStart = [NSDate date];
    [self show];
    static NSInteger gen = 0;
    NSInteger my = ++gen;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 6 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if (my != gen || !self.preview) return;
        self.preview = NO; self.uid = nil; self.recStart = nil;
        [self.tick invalidate]; self.tick = nil;
        self.card.hidden = YES; self.window.hidden = YES;
    });
}

- (void)toggleExpand {
    self.expanded = !self.expanded;
    [self render];
}

#pragma mark Hành động

- (void)leftTapped {
    if (self.incoming && !self.connected) { [self endCall]; return; }
    switch ((NSInteger)cfgNum(@"leftAction", 0, 0, 4)) {
        case 1: [self qMute]; break;
        case 2: self.showPad = !(self.showPad && self.expanded); self.expanded = self.showPad || self.expanded; if (self.showPad) self.padLabel.text = @""; [self render]; break;
        case 3: [self toggleHold]; break;
        case 4: if (self.number.length) [UIApplication.sharedApplication openURL:[NSURL URLWithString:[@"sms:" stringByAppendingString:self.number]] options:@{} completionHandler:nil]; break;
        default: [self toggleSpeaker]; break;
    }
}
- (void)rightTapped {
    if (self.incoming && !self.connected) {
        id c = ccCenter();
        SEL ans = NSSelectorFromString(@"answerCall:");
        if (self.call && [c respondsToSelector:ans]) ((void (*)(id, SEL, id))objc_msgSend)(c, ans, self.call);
        return;
    }
    [self endCall];
}
- (void)endCall {
    id c = ccCenter();
    SEL d = NSSelectorFromString(@"disconnectCall:");
    if (self.call && [c respondsToSelector:d]) ((void (*)(id, SEL, id))objc_msgSend)(c, d, self.call);
}

- (id)routeController {
    id c = ccCenter();
    id rc = ccKV(c, @"routeController");
    if (!rc) rc = ccKV(c, @"audioRouteController");
    return rc;
}
- (BOOL)speakerOn {
    id picked = ccKV([self routeController], @"pickedRoute");
    return [ccKV(picked, @"isSpeaker") boolValue];
}
- (void)toggleSpeaker {
    @try {
        id rc = [self routeController];
        NSArray *routes = ccKV(rc, @"routes");
        BOOL on = [self speakerOn];
        id target = nil;
        for (id r in routes) {
            if (on ? [ccKV(r, @"isReceiver") boolValue] : [ccKV(r, @"isSpeaker") boolValue]) { target = r; break; }
        }
        if (on && !target) for (id r in routes) if (![ccKV(r, @"isSpeaker") boolValue]) { target = r; break; }
        SEL pick = NSSelectorFromString(@"pickRoute:");
        if (target && [rc respondsToSelector:pick]) ((void (*)(id, SEL, id))objc_msgSend)(rc, pick, target);
    } @catch (NSException *e) {}
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 300 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ [self render]; });
}

- (void)qPad {
    self.showPad = !self.showPad;
    if (self.showPad) { self.padLabel.text = @""; self.expanded = YES; }   // kiểu nút tách rời: mở khung để hiện bàn phím
    [self render];
}
- (void)padKey:(UIButton *)b {
    NSString *k = [b titleForState:UIControlStateNormal];
    self.padLabel.text = [[self.padLabel.text ?: @"" stringByAppendingString:k] substringFromIndex:MAX(0, (NSInteger)(self.padLabel.text.length + 1) - 16)];
    AudioServicesPlaySystemSound(1104);
    unsigned char ch = (unsigned char)[k characterAtIndex:0];
    SEL s = NSSelectorFromString(@"playDTMFToneForKey:");
    @try { if (self.call && [self.call respondsToSelector:s]) ((void (*)(id, SEL, unsigned char))objc_msgSend)(self.call, s, ch); } @catch (NSException *e) {}
}
- (void)openApp:(NSString *)bid {
    id sb = UIApplication.sharedApplication;
    SEL l = NSSelectorFromString(@"launchApplicationWithIdentifier:suspended:");
    if ([sb respondsToSelector:l]) { ((BOOL (*)(id, SEL, id, BOOL))objc_msgSend)(sb, l, bid, NO); return; }
    Class ws = objc_getClass("LSApplicationWorkspace");
    id w = ((id (*)(id, SEL))objc_msgSend)(ws, NSSelectorFromString(@"defaultWorkspace"));
    ((BOOL (*)(id, SEL, id))objc_msgSend)(w, NSSelectorFromString(@"openApplicationWithBundleID:"), bid);
}
- (void)qContacts { [self openApp:@"com.apple.MobileAddressBook"]; }
- (void)qAdd {
    if (!self.number.length) return;
    [UIApplication.sharedApplication openURL:[NSURL URLWithString:[@"phonemagic://save?n=" stringByAppendingString:self.number]] options:@{} completionHandler:nil];
}

- (void)earSave {
    if (!self.number.length) return;
    if (ccContactName(self.number)) {
        [UIApplication.sharedApplication openURL:[NSURL URLWithString:[@"phonemagic://info?n=" stringByAppendingString:self.number]] options:@{} completionHandler:nil];
        return;
    }
    [self qAdd];
}

- (void)qMute {
    if (!self.call) return;
    self.muted = !self.muted;
    SEL s = NSSelectorFromString(@"setUplinkMuted:");
    @try { if ([self.call respondsToSelector:s]) ((void (*)(id, SEL, BOOL))objc_msgSend)(self.call, s, self.muted); } @catch (NSException *e) {}
    [self render];
}
- (void)openZalo:(NSString *)n {
    if (!n.length) return;
    [UIApplication.sharedApplication openURL:[NSURL URLWithString:[@"https://zalo.me/" stringByAppendingString:n]] options:@{} completionHandler:nil];
}
- (void)qZalo { [self openZalo:self.number]; }
- (void)qCopy {
    if (!self.number.length) return;
    UIPasteboard.generalPasteboard.string = self.number;
    [self toast:[@"Đã chép " stringByAppendingString:ccFormat(self.number)]];
}
- (void)qLabel { [self askLabel:self.number]; }
- (void)qNote { [self askNote:self.number]; }

- (void)present:(UIViewController *)vc {
    [self ensureWindow];
    self.window.hidden = NO;
    [self.window makeKeyAndVisible];
    [self.host presentViewController:vc animated:YES completion:nil];
}

- (void)askLabel:(NSString *)n {
    if (!n.length) return;
    NSString *cur = ccLabel(n);
    UIAlertController *a = [UIAlertController alertControllerWithTitle:cur ? @"Sửa nhãn" : @"Gắn nhãn" message:ccFormat(n) preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.text = cur; tf.placeholder = @"Vd: Khách xem nhà K30"; tf.clearButtonMode = UITextFieldViewModeWhileEditing; }];
    __weak UIAlertController *wa = a;
    for (NSString *q in @[@"Khách xem nhà", @"Chủ nhà", @"Môi giới", @"Quảng cáo"]) {
        [a addAction:[UIAlertAction actionWithTitle:q style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { ccSetLabel(n, q); [self afterEdit]; }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:@"Lưu chữ đã gõ" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        ccSetLabel(n, wa.textFields.firstObject.text); [self afterEdit];
    }]];
    if (cur) [a addAction:[UIAlertAction actionWithTitle:@"Xoá nhãn" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) { ccSetLabel(n, nil); [self afterEdit]; }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:^(UIAlertAction *x) { [self afterEdit]; }]];
    [self present:a];
}

- (void)askNote:(NSString *)n {
    if (!n.length) return;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Ghi chú" message:ccFormat(n) preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.text = ccNote(n); tf.placeholder = @"Vd: cần 2PN, tầm 12tr, xem cuối tuần"; tf.clearButtonMode = UITextFieldViewModeWhileEditing; }];
    __weak UIAlertController *wa = a;
    [a addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:^(UIAlertAction *x) { [self afterEdit]; }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Lưu" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        ccSetNote(n, wa.textFields.firstObject.text); [self afterEdit];
    }]];
    [self present:a];
}

- (void)afterEdit {
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFSTR("com.tweak.quickdial/labels-changed"), NULL, NULL, true);
    if (self.uid) [self render];
    else if (self.sheet.hidden || !self.sheet) self.window.hidden = YES;
    else [self refreshSheet];
}

- (void)toast:(NSString *)msg {
    UILabel *l = [UILabel new];
    l.text = msg;
    l.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    l.textColor = UIColor.whiteColor;
    l.textAlignment = NSTextAlignmentCenter;
    l.backgroundColor = [UIColor colorWithWhite:0.15 alpha:0.95];
    l.layer.cornerRadius = 12;
    l.clipsToBounds = YES;
    CGFloat W = UIScreen.mainScreen.bounds.size.width;
    l.frame = CGRectMake(40, CGRectGetMaxY(self.card.frame) + 10, W - 80, 36);
    [self.host.view addSubview:l];
    [UIView animateWithDuration:0.3 delay:1.3 options:0 animations:^{ l.alpha = 0; } completion:^(BOOL f) { [l removeFromSuperview]; }];
}

#pragma mark Bảng nhanh sau cuộc gọi

- (void)showSheetFor:(NSString *)n duration:(NSTimeInterval)dur {
    [self ensureWindow];
    [self.sheet removeFromSuperview];
    CGFloat W = UIScreen.mainScreen.bounds.size.width, H = UIScreen.mainScreen.bounds.size.height;
    UIView *s = [UIView new];
    s.backgroundColor = [UIColor colorWithRed:0.11 green:0.11 blue:0.12 alpha:0.98];
    s.layer.cornerRadius = 22;
    s.layer.cornerCurve = kCACornerCurveContinuous;
    s.layer.shadowColor = UIColor.blackColor.CGColor; s.layer.shadowOpacity = 0.5; s.layer.shadowRadius = 16;
    s.accessibilityValue = n;
    UILabel *t = [UILabel new];
    t.text = dur > 0 ? [NSString stringWithFormat:@"Vừa gọi xong · %@", [self mmss:dur]] : @"Vừa gọi xong";
    t.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    t.textColor = UIColor.whiteColor; t.textAlignment = NSTextAlignmentCenter;
    t.frame = CGRectMake(16, 12, W - 48, 20);
    [s addSubview:t];
    UILabel *sub = [UILabel new];
    sub.tag = 88;
    sub.font = [UIFont systemFontOfSize:12.5];
    sub.textColor = [UIColor colorWithWhite:0.6 alpha:1]; sub.textAlignment = NSTextAlignmentCenter;
    sub.frame = CGRectMake(16, 34, W - 48, 18);
    [s addSubview:sub];
    NSArray *defs = @[@[@"tag", @"Gắn nhãn", @0xFF375F, @"sLabel"], @[@"person.crop.circle.badge.plus", @"Lưu DB", @0xFF9F0A, @"sSave"],
                      @[@"message.circle", @"Nhắn Zalo", @0x0A84FF, @"sZalo"], @[@"note.text", @"Ghi chú", @0x30D158, @"sNote"]];
    CGFloat bw = (W - 24 - 32 - 3 * 10) / 4;
    for (NSUInteger i = 0; i < defs.count; i++) {
        NSArray *d = defs[i];
        NSInteger hex = [d[2] integerValue];
        UIColor *col = [UIColor colorWithRed:((hex >> 16) & 255) / 255.0 green:((hex >> 8) & 255) / 255.0 blue:(hex & 255) / 255.0 alpha:1];
        UIButtonConfiguration *cfg = [UIButtonConfiguration plainButtonConfiguration];
        cfg.image = [UIImage systemImageNamed:d[0] withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:19 weight:UIImageSymbolWeightMedium]];
        cfg.title = d[1];
        cfg.imagePlacement = NSDirectionalRectEdgeTop;
        cfg.imagePadding = 5;
        cfg.baseForegroundColor = col;
        cfg.titleTextAttributesTransformer = ^NSDictionary *(NSDictionary *a) {
            NSMutableDictionary *x = [a mutableCopy]; x[NSFontAttributeName] = [UIFont systemFontOfSize:11.5 weight:UIFontWeightMedium]; return x;
        };
        cfg.background.cornerRadius = 12;
        cfg.background.strokeWidth = 1;
        cfg.background.strokeColor = [col colorWithAlphaComponent:0.55];
        cfg.background.backgroundColor = [col colorWithAlphaComponent:0.12];
        UIButton *b = [UIButton buttonWithConfiguration:cfg primaryAction:nil];
        [b addTarget:self action:NSSelectorFromString(d[3]) forControlEvents:UIControlEventTouchUpInside];
        b.frame = CGRectMake(16 + i * (bw + 10), 62, bw, 66);
        [s addSubview:b];
    }
    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    [close setTitle:@"Đóng" forState:UIControlStateNormal];
    close.tintColor = [UIColor colorWithWhite:0.6 alpha:1];
    close.frame = CGRectMake(16, 134, W - 56, 34);
    [close addTarget:self action:@selector(hideSheet) forControlEvents:UIControlEventTouchUpInside];
    [s addSubview:close];
    CGFloat bottom = self.window.safeAreaInsets.bottom ?: 34;
    s.frame = CGRectMake(12, H, W - 24, 176);
    [self.host.view addSubview:s];
    self.sheet = s;
    self.window.hidden = NO;
    [self refreshSheet];
    [UIView animateWithDuration:0.25 animations:^{ s.frame = CGRectMake(12, H - bottom - 176 - 8, W - 24, 176); }];
    [self.sheetTimer invalidate];
    self.sheetTimer = [NSTimer scheduledTimerWithTimeInterval:20 repeats:NO block:^(NSTimer *x) {
        if (!self.host.presentedViewController) [self hideSheet];
    }];
}

- (void)refreshSheet {
    NSString *n = self.sheet.accessibilityValue;
    UILabel *sub = [self.sheet viewWithTag:88];
    NSMutableArray *p = [NSMutableArray arrayWithObject:ccFormat(n)];
    NSString *car = ccCarrier(n);
    if (car) [p addObject:car];
    NSString *tag = ccLabel(n);
    if (tag) [p addObject:[@"🏷 " stringByAppendingString:tag]];
    sub.text = [p componentsJoinedByString:@" · "];
}

- (void)hideSheet {
    [self.sheetTimer invalidate]; self.sheetTimer = nil;
    UIView *s = self.sheet;
    self.sheet = nil;
    if (!s) return;
    CGFloat H = UIScreen.mainScreen.bounds.size.height;
    [UIView animateWithDuration:0.2 animations:^{ s.frame = CGRectOffset(s.frame, 0, H - s.frame.origin.y); }
                     completion:^(BOOL f) { [s removeFromSuperview]; if (!self.uid) self.window.hidden = YES; }];
}

- (void)sLabel { [self.sheetTimer invalidate]; [self askLabel:self.sheet.accessibilityValue]; }
- (void)sNote  { [self.sheetTimer invalidate]; [self askNote:self.sheet.accessibilityValue]; }
- (void)sZalo  { NSString *n = self.sheet.accessibilityValue; [self hideSheet]; [self openZalo:n]; }
- (void)sSave  {
    NSString *n = self.sheet.accessibilityValue;
    [self hideSheet];
    NSURL *u = [NSURL URLWithString:[@"phonemagic://save?n=" stringByAppendingString:n]];
    [UIApplication.sharedApplication openURL:u options:@{} completionHandler:nil];
}

#pragma mark Ghi âm XS báo bắt đầu / dừng ghi

static void ccPreview(CFNotificationCenterRef c, void *o, CFStringRef n, const void *obj, CFDictionaryRef info) {
    dispatch_async(dispatch_get_main_queue(), ^{ CFPreferencesAppSynchronize(CALL_DOMAIN); [QDCallCard.shared showPreview]; });
}
static void ccChanged(CFNotificationCenterRef c, void *o, CFStringRef n, const void *obj, CFDictionaryRef info) {
    dispatch_async(dispatch_get_main_queue(), ^{
        CFPreferencesAppSynchronize(CALL_DOMAIN);
        if (QDCallCard.shared.preview) [QDCallCard.shared showPreview];   // đang xem thử: giữ thêm 6 giây
        else if (QDCallCard.shared.uid) [QDCallCard.shared render];
    });
}

static void ccRecStart(CFNotificationCenterRef c, void *o, CFStringRef n, const void *obj, CFDictionaryRef info) {
    dispatch_async(dispatch_get_main_queue(), ^{ QDCallCard.shared.recStart = [NSDate date]; [QDCallCard.shared updateSub]; });
}
static void ccRecStop(CFNotificationCenterRef c, void *o, CFStringRef n, const void *obj, CFDictionaryRef info) {
    dispatch_async(dispatch_get_main_queue(), ^{ QDCallCard.shared.recStart = nil; [QDCallCard.shared updateSub]; });
}

@end

void QDCallCardSetup(void) {
    [NSNotificationCenter.defaultCenter addObserverForName:@"TUCallCenterCallStatusChangedNotification" object:nil
                                                     queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
        @try { [QDCallCard.shared callChanged:note.object]; } @catch (NSException *e) {}
    }];
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, ccPreview,
                                    CFSTR("com.tweak.quickdial/card-preview"), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, ccChanged,
                                    CFSTR("com.tweak.quickdial/card-changed"), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, ccRecStart,
                                    CFSTR("com.htpn.crxs.start.telephony"), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, ccRecStop,
                                    CFSTR("com.htpn.crxs.stop"), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
}


// ===== Thu gọn giao diện cuộc gọi iOS (kể cả màn hình khoá / cuộc gọi đến), kiểu NiceCall =====
static NSHashTable *qdOverlays;
BOOL QDCallCardSuppressSystemUI(void) {
    QDCallCard *c = QDCallCard.shared;
    return c.uid != nil && !c.preview && !c.forceFull && cfgBool(@"card", YES) && cfgBool(@"hideDefault", YES);
}
// Màn hình gọi iOS sắp hiện mà khung chưa biết cuộc gọi -> lấy ngay từ TUCallCenter để ẩn từ khung hình đầu tiên
static void QDCallCardCatchUp(void) {
    QDCallCard *c = QDCallCard.shared;
    if (c.uid || c.preview) return;
    @try {
        id cc = ((id (*)(id, SEL))objc_msgSend)(objc_getClass("TUCallCenter"), NSSelectorFromString(@"sharedInstance"));
        NSArray *calls = ccKV(cc, @"currentCalls");
        if (![calls isKindOfClass:NSArray.class]) return;
        for (id call in calls) { [c callChanged:call]; if (c.uid) break; }
    } @catch (NSException *e) {}
}
void QDCallCardApplyOverlay(UIViewController *vc) {
    if (!vc) return;
    if (![qdOverlays containsObject:vc]) QDLog(@"overlay mới: %@ suppress=%d", NSStringFromClass(vc.class), QDCallCardSuppressSystemUI());
    QDCallCardCatchUp();
    if (!qdOverlays) qdOverlays = [NSHashTable weakObjectsHashTable];
    [qdOverlays addObject:vc];
    BOOL h = QDCallCardSuppressSystemUI();
    if (!vc.isViewLoaded) return;
    vc.view.alpha = h ? 0 : 1;
    vc.view.userInteractionEnabled = !h;

}
void QDCallCardRefreshSystemUI(void) {
    for (UIViewController *vc in qdOverlays.allObjects) QDCallCardApplyOverlay(vc);
}

// Cửa sổ chứa màn hình gọi iOS có đang bị ẩn không (để chạm xuyên qua, kiểu NiceCall)
BOOL QDCallCardWindowIsHiddenOverlay(UIWindow *w) {
    if (!w || !QDCallCardSuppressSystemUI()) return NO;
    for (UIViewController *vc in qdOverlays.allObjects) if (vc.isViewLoaded && vc.view.window == w) return YES;
    return NO;
}

// Người dùng muốn thu gọn màn hình gọi iOS (không cần biết đã có cuộc gọi chưa)
BOOL QDCallCardWantsCompact(void) {
    CFPreferencesAppSynchronize(CALL_DOMAIN);
    return cfgBool(@"card", YES) && cfgBool(@"hideDefault", YES) && !QDCallCard.shared.forceFull;
}

// Phiên trình bày màn hình gọi của SpringBoard (ghi lại khi khởi tạo, xem QuickDialClip.x)
static NSHashTable *qdSessions;
void QDCallCardAddSession(id s) {
    if (!s) return;
    if (!qdSessions) qdSessions = [NSHashTable weakObjectsHashTable];
    [qdSessions addObject:s];
}

// Tìm bộ quản lý overlay của SpringBoard ở nhiều chỗ
static id qdOverlayManager(id presenter) {
    NSString *k = @"transientOverlayPresentationManager";
    NSMutableArray *srcs = [NSMutableArray array];
    if (presenter) [srcs addObject:presenter];
    [srcs addObject:UIApplication.sharedApplication];
    Class mw = objc_getClass("SBMainWorkspace");
    for (NSString *cm in @[@"sharedInstance", @"mainWorkspace"]) {
        SEL sl = NSSelectorFromString(cm);
        if (mw && [mw respondsToSelector:sl]) { id w = ((id (*)(id, SEL))objc_msgSend)(mw, sl); if (w) [srcs addObject:w]; }
    }
    Class wk = objc_getClass("SBWorkspace");
    if (wk && [wk respondsToSelector:NSSelectorFromString(@"mainWorkspace")]) { id w = ((id (*)(id, SEL))objc_msgSend)(wk, NSSelectorFromString(@"mainWorkspace")); if (w) [srcs addObject:w]; }
    for (id o in srcs) {
        for (NSString *key in @[k, @"_transientOverlayPresentationManager", @"presentationManager", @"_presentationManager"]) {
            id m = nil;
            @try { m = [o valueForKey:key]; } @catch (NSException *e) {}
            if (m) { QDLog(@"mgr: tìm thấy %@ qua %@.%@", NSStringFromClass([m class]), NSStringFromClass([o class]), key); return m; }
        }
    }
    return nil;
}
static void qdDumpMethods(Class c, NSString *tag) {
    NSMutableArray *out = [NSMutableArray array];
    for (Class k = c; k && k != NSObject.class && out.count < 60; k = class_getSuperclass(k)) {
        unsigned int n = 0; Method *ms = class_copyMethodList(k, &n);
        for (unsigned int i = 0; i < n; i++) {
            NSString *nm = NSStringFromSelector(method_getName(ms[i]));
            NSString *l = nm.lowercaseString;
            if ([l containsString:@"dismiss"] || [l containsString:@"manager"] || [l containsString:@"deactivat"]) [out addObject:[NSString stringWithFormat:@"%s:%@", class_getName(k), nm]];
        }
        free(ms);
    }
    QDLog(@"methods %@: %@", tag, [out componentsJoinedByString:@" | "]);
}
BOOL QDCallCardOverlayShowing(void) {
    for (UIViewController *vc in qdOverlays.allObjects) if (vc.isViewLoaded && vc.view.window && !vc.view.window.hidden) return YES;
    return NO;
}
void QDCallCardDismissOverlay(void) {
    @try {
        SEL s1 = NSSelectorFromString(@"_performTransientOverlayDismissalTransitionAnimated:shouldInsertIntoSwitcherModel:analyticsSource:completion:");
        NSUInteger hit = 0;
        for (id ses in qdSessions.allObjects) {
            BOOL r = [ses respondsToSelector:s1];
            QDLog(@"dismiss: session %@ responds=%d", NSStringFromClass([ses class]), r);
            if (r) { ((void (*)(id, SEL, BOOL, BOOL, long, id))objc_msgSend)(ses, s1, YES, NO, 0, nil); hit++; }
        }
        QDLog(@"dismiss: sessions=%lu hit=%lu overlays=%lu", (unsigned long)qdSessions.count, (unsigned long)hit, (unsigned long)qdOverlays.count);
        // Kiểm tra lại sau 0,8 giây, còn thì thử cách khác
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            QDLog(@"dismiss: sau 0,8s overlay showing=%d", QDCallCardOverlayShowing());
            QDLog(@"dismiss: overlay vẫn còn, thử cách 2");
            // Cách NiceCall: bộ quản lý overlay -> _dismissEntity: cho entity màn hình gọi
            @try {
                id dl = nil;
                for (UIViewController *ov in qdOverlays.allObjects) { @try { dl = [ov valueForKey:@"transientOverlayDelegate"]; } @catch (NSException *x) {} if (dl) break; }
                id mg = qdOverlayManager(dl);
                NSMutableArray *ents = [NSMutableArray array];
                @try { id es = [mg valueForKey:@"_entities"]; if ([es isKindOfClass:NSArray.class]) [ents addObjectsFromArray:es]; } @catch (NSException *x) {}
                SEL top = NSSelectorFromString(@"_topmostPresentedEntity");
                if ([mg respondsToSelector:top]) { id t = ((id (*)(id, SEL))objc_msgSend)(mg, top); if (t && ![ents containsObject:t]) [ents addObject:t]; }
                SEL de = NSSelectorFromString(@"_dismissEntity:animated:completion:");
                QDLog(@"dismiss3: mgr=%@ entities=%lu canDismiss=%d", NSStringFromClass([mg class]), (unsigned long)ents.count, [mg respondsToSelector:de]);
                for (id e in ents) {
                    id evc = nil;
                    @try { evc = [e valueForKey:@"viewController"]; } @catch (NSException *x) {}
                    BOOL inCall = NO;
                    for (Class c = object_getClass(evc); c; c = class_getSuperclass(c)) if (strstr(class_getName(c), "InCall")) { inCall = YES; break; }
                    QDLog(@"dismiss3: entity %@ vc=%@ inCall=%d", NSStringFromClass([e class]), NSStringFromClass([evc class]), inCall);
                    if (inCall && [mg respondsToSelector:de]) { ((void (*)(id, SEL, id, BOOL, id))objc_msgSend)(mg, de, e, YES, nil); QDLog(@"dismiss3: đã đóng entity"); }
                }
            } @catch (NSException *x) { QDLog(@"dismiss3: lỗi %@", x); }
            if (!QDCallCardOverlayShowing()) return;
            for (UIViewController *vc in qdOverlays.allObjects) {
                if (!vc.isViewLoaded || !vc.view.window) continue;
                // các phương thức đóng overlay có thể có trên VC / người trình bày
                NSArray *cands = @[@"_performTransientOverlayDismissalTransitionAnimated:shouldInsertIntoSwitcherModel:analyticsSource:completion:"];
                id del = nil;
                @try { del = [vc valueForKey:@"transientOverlayDelegate"]; } @catch (NSException *e) {}
                QDLog(@"dismiss2: vc=%@ delegate=%@", NSStringFromClass(vc.class), NSStringFromClass([del class]));
                for (NSString *nm in cands) {
                    SEL sx = NSSelectorFromString(nm);
                    if (del && [del respondsToSelector:sx]) { ((void (*)(id, SEL, BOOL, BOOL, long, id))objc_msgSend)(del, sx, YES, NO, 0, nil); QDLog(@"dismiss2: delegate ok"); }
                }
                SEL rq = NSSelectorFromString(@"transientOverlayViewControllerRequestsDismissal:");
                if (del && [del respondsToSelector:rq]) { ((void (*)(id, SEL, id))objc_msgSend)(del, rq, vc); QDLog(@"dismiss2: requestsDismissal ok"); }
                id mgr = nil;
                mgr = qdOverlayManager(del);
                static BOOL dumped; if (!dumped) { dumped = YES; qdDumpMethods([del class], @"presenter"); qdDumpMethods(vc.class, @"vc"); for (id ses in qdSessions.allObjects) qdDumpMethods([ses class], @"session"); }
                SEL s2 = NSSelectorFromString(@"dismissTransientOverlayViewController:animated:completion:");
                QDLog(@"dismiss2: mgr=%@ responds=%d", NSStringFromClass([mgr class]), [mgr respondsToSelector:s2]);
                if (mgr && [mgr respondsToSelector:s2]) ((void (*)(id, SEL, id, BOOL, id))objc_msgSend)(mgr, s2, vc, YES, nil);
            }
        });
    } @catch (NSException *e) { QDLog(@"dismiss: lỗi %@", e); }
}

// Cấm đảo Linh Động: khi đang có khung cuộc gọi, không cho cuộc gọi hiện lên Dynamic Island
BOOL QDCallCardBlockIsland(void) {
    QDCallCard *c = QDCallCard.shared;
    return c.uid != nil && !c.preview && !c.forceFull && cfgBool(@"card", YES) && cfgBool(@"noIsland", NO);
}

// Chạm Dynamic Island khi khung đang ẩn: iOS mở màn hình gọi -> hiện lại khung Phone Magic thay vào đó
void QDCallCardOverlayWillAppear(void) {
    QDCallCard *c = QDCallCard.shared;
    if (!c.uid || !c.minimized) return;
    QDLog(@"đảo: màn hình gọi bật lên khi khung đang ẩn -> hiện lại khung");
    dispatch_async(dispatch_get_main_queue(), ^{ [c restoreFromBubble]; });
}
