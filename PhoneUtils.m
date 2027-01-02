#import "PhoneUtils.h"
#import "QDSimPicker.h"
#import <objc/message.h>
#import <objc/runtime.h>
#import <dlfcn.h>
#import <UserNotifications/UserNotifications.h>

NSString *QDCleanNumber(NSString *s) {
    NSMutableString *out = [NSMutableString string];
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        if ((c >= '0' && c <= '9') || c == '*' || c == '#' || (c == '+' && out.length == 0)) [out appendFormat:@"%C", c];
    }
    return out;
}


static NSString *QDDigitsOnly(NSString *s) {
    NSMutableString *d = [NSMutableString string];
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        if (c >= '0' && c <= '9') [d appendFormat:@"%C", c];
    }
    return d;
}

NSString *QDNormalizeVN(NSString *raw) {
    NSString *d = QDDigitsOnly(raw);
    if ([raw hasPrefix:@"+84"] || ([d hasPrefix:@"84"] && (d.length == 11 || d.length == 12)))
        return [@"0" stringByAppendingString:[d substringFromIndex:2]];
    return d;
}

NSString *QDCarrierFor(NSString *phone) {
    NSString *p = QDNormalizeVN(phone);
    if ([p hasPrefix:@"02"] && p.length == 11) return @"Máy bàn";
    if (p.length < 3 || ![p hasPrefix:@"0"]) return nil;
    static NSDictionary<NSString *, NSString *> *map;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableDictionary *m = [NSMutableDictionary dictionary];
        NSDictionary *groups = @{
            @"Viettel":      @[@"032", @"033", @"034", @"035", @"036", @"037", @"038", @"039", @"086", @"096", @"097", @"098"],
            @"Vinaphone":    @[@"081", @"082", @"083", @"084", @"085", @"088", @"091", @"094"],
            @"MobiFone":     @[@"070", @"076", @"077", @"078", @"079", @"089", @"090", @"093"],
            @"Vietnamobile": @[@"052", @"056", @"058", @"092"],
            @"Gmobile":      @[@"059", @"099"],
            @"iTel":         @[@"087"],
            @"Wintel":       @[@"055"],
        };
        [groups enumerateKeysAndObjectsUsingBlock:^(NSString *name, NSArray *prefixes, BOOL *stop) {
            for (NSString *pre in prefixes) m[pre] = name;
        }];
        map = m;
    });
    return map[[p substringToIndex:3]];
}

// 0912 345 678 / 024 1234 5678
NSString *QDFormatNumber(NSString *s) {
    if ([s rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"+*#"]].location != NSNotFound) return s;
    if (s.length == 10 && [s hasPrefix:@"0"])
        return [NSString stringWithFormat:@"%@ %@ %@", [s substringToIndex:4], [s substringWithRange:NSMakeRange(4, 3)], [s substringFromIndex:7]];
    if (s.length == 11 && [s hasPrefix:@"02"])
        return [NSString stringWithFormat:@"%@ %@ %@", [s substringToIndex:3], [s substringWithRange:NSMakeRange(3, 4)], [s substringFromIndex:7]];
    return s;
}

void QDDial(NSString *number) {
    // Máy 2 SIM: hiện bảng chọn SIM trước (tắt được trong Cài đặt)
    if (QDSimShouldAsk(number)) { QDSimPresent(number); return; }
    QDDialPlain(number);
}

void QDDialPlain(NSString *number) {
    NSString *enc = [[number stringByReplacingOccurrencesOfString:@"#" withString:@"%23"]
                     stringByReplacingOccurrencesOfString:@"+" withString:@"%2B"];
    NSURL *url = [NSURL URLWithString:[@"tel:" stringByAppendingString:enc]];
    if (!url) return;

    // Máy đã jailbreak: mở thẳng, không hiện hộp hỏi "Gọi ...?" của iOS
    Class ws = objc_getClass("LSApplicationWorkspace");
    SEL defSel = NSSelectorFromString(@"defaultWorkspace");
    SEL openSel = NSSelectorFromString(@"openSensitiveURL:withOptions:");
    if (ws && [ws respondsToSelector:defSel]) {
        id w = ((id (*)(id, SEL))objc_msgSend)(ws, defSel);
        if ([w respondsToSelector:openSel]) {
            BOOL ok = ((BOOL (*)(id, SEL, id, id))objc_msgSend)(w, openSel, url, nil);
            if (ok) return;
        }
    }
    [UIApplication.sharedApplication openURL:url options:@{} completionHandler:nil];
}

void QDOpenZalo(NSString *number) {
    NSString *n = QDNormalizeVN(number);
    if (n.length < 8) return;
    NSURL *u = [NSURL URLWithString:[@"https://zalo.me/" stringByAppendingString:n]];
    [UIApplication.sharedApplication openURL:u options:@{} completionHandler:nil];
}

void QDSearchFacebook(NSString *number) {
    NSString *n = QDNormalizeVN(number).length ? QDNormalizeVN(number) : number;
    if (!n.length) return;
    UIPasteboard.generalPasteboard.string = n;   // chép sẵn: nếu Facebook không tự điền thì chỉ cần dán
    NSString *q = [n stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLQueryAllowedCharacterSet];
    NSString *web = [@"https://m.facebook.com/search/top/?q=" stringByAppendingString:q];
    NSString *inner = [web stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.alphanumericCharacterSet];
    NSURL *app = [NSURL URLWithString:[@"fb://facewebmodal/f?href=" stringByAppendingString:inner]];
    [UIApplication.sharedApplication openURL:app options:@{} completionHandler:^(BOOL ok) {
        if (!ok) [UIApplication.sharedApplication openURL:[NSURL URLWithString:web] options:@{} completionHandler:nil];
    }];
}

// Nhãn số do PhoneTurbo lưu trong defaults của app Điện thoại
static NSDictionary *gLabels = nil;

void QDReloadLabels(void) {
    CFPreferencesAppSynchronize(CFSTR("com.apple.mobilephone"));
    NSDictionary *d = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("PTNumberLabels"), CFSTR("com.apple.mobilephone")));
    gLabels = [d isKindOfClass:NSDictionary.class] ? d : @{};
}

NSString *QDLabelFor(NSString *number) {
    if (!gLabels) QDReloadLabels();
    NSString *l = gLabels[QDNormalizeVN(number)];
    return ([l isKindOfClass:NSString.class] && l.length) ? l : nil;
}

NSString *QDDurationText(NSTimeInterval secs) {
    long s = lround(secs);
    if (s < 60) return [NSString stringWithFormat:@"%ld giây", s];
    if (s < 3600) return (s % 60) ? [NSString stringWithFormat:@"%ld phút %02ld", s / 60, s % 60]
                                  : [NSString stringWithFormat:@"%ld phút", s / 60];
    return [NSString stringWithFormat:@"%ld giờ %02ld", s / 3600, (s % 3600) / 60];
}

UIColor *QDCarrierColor(NSString *carrier) {
    if (!carrier.length) return nil;
    static NSDictionary<NSString *, UIColor *> *map;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        UIColor *(^rgb)(unsigned) = ^UIColor *(unsigned v) {
            return [UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0 green:((v >> 8) & 0xFF) / 255.0 blue:(v & 0xFF) / 255.0 alpha:1];
        };
        map = @{
            @"viettel":      rgb(0xFF3B30),
            @"zalo":         rgb(0x0A8CFF),
            @"vinaphone":    rgb(0x5AC8FA),
            @"mobifone":     rgb(0x3D7BFF),
            @"vietnamobile": rgb(0xFF9F0A),
            @"gmobile":      rgb(0xBF5AF2),
            @"itel":         rgb(0xFF6482),
            @"wintel":       rgb(0x30D158),
        };
    });
    return map[carrier.lowercaseString];
}

void QDPresentNumberMenu(UIViewController *from, NSString *title, NSString *number, UIView *source) {
    QDPresentNumberMenuEx(from, title, number, source, nil, nil);
}

void QDPresentNumberMenuEx(UIViewController *from, NSString *title, NSString *number, UIView *source, NSString *extraTitle, void (^extra)(void)) {
    NSString *n = number;
    NSMutableArray *info = [NSMutableArray arrayWithObject:QDFormatNumber(QDNormalizeVN(n))];
    NSString *c = QDCarrierFor(n);
    if (c) [info addObject:c];
    NSString *tag = QDLabelFor(n);
    if (tag) [info addObject:[@"#" stringByAppendingString:tag]];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:[info componentsJoinedByString:@" · "]
                                                        preferredStyle:UIAlertControllerStyleActionSheet];
    if (extraTitle.length && extra)
        [a addAction:[UIAlertAction actionWithTitle:extraTitle style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { extra(); }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Gọi" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { QDDial(n); }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Tìm trên Zalo" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { QDOpenZalo(n); }]];
    [a addAction:[UIAlertAction actionWithTitle:@"🔍 Tìm căn" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { QDSearchFacebook(n); }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Sao chép số" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        UIPasteboard.generalPasteboard.string = QDNormalizeVN(n);
    }]];
    [a addAction:[UIAlertAction actionWithTitle:tag ? @"Sửa nhãn" : @"Gắn nhãn" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        QDAskLabel(from, n, nil);
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
    UIView *sv = source ?: from.view;
    a.popoverPresentationController.sourceView = sv;
    a.popoverPresentationController.sourceRect = sv.bounds;
    [from presentViewController:a animated:YES completion:nil];
}

void QDSetLabel(NSString *number, NSString *label) {
    QDReloadLabels();
    NSMutableDictionary *d = [gLabels mutableCopy] ?: [NSMutableDictionary dictionary];
    NSString *n = QDNormalizeVN(number);
    if (!n.length) return;
    label = [label stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (label.length) d[n] = label; else [d removeObjectForKey:n];
    CFPreferencesSetAppValue(CFSTR("PTNumberLabels"), (__bridge CFPropertyListRef)d, CFSTR("com.apple.mobilephone"));
    CFPreferencesAppSynchronize(CFSTR("com.apple.mobilephone"));
    gLabels = d;
}

void QDFlash(UIViewController *from, NSString *msg) {
    if (!from) return;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:msg message:nil preferredStyle:UIAlertControllerStyleAlert];
    [from presentViewController:a animated:YES completion:^{
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [a dismissViewControllerAnimated:YES completion:nil];
        });
    }];
}

static void QDScheduleCallback(UIViewController *from, NSString *number, NSString *name, NSDate *when) {
    UNUserNotificationCenter *center = UNUserNotificationCenter.currentNotificationCenter;
    [center requestAuthorizationWithOptions:UNAuthorizationOptionAlert | UNAuthorizationOptionSound completionHandler:^(BOOL granted, NSError *e) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!granted) { QDFlash(from, @"Chưa cho phép thông báo cho Phone Magic"); return; }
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
                    QDFlash(from, err ? @"Không hẹn được" : [NSString stringWithFormat:@"Đã hẹn gọi lại lúc %@", [f stringFromDate:when]]);
                });
            }];
        });
    }];
}

void QDAskReminder(UIViewController *from, NSString *number, NSString *name, UIView *source) {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"Nhắc gọi lại %@", name] message:nil
                                                        preferredStyle:UIAlertControllerStyleActionSheet];
    void (^add)(NSString *, NSDate *) = ^(NSString *t, NSDate *d) {
        [a addAction:[UIAlertAction actionWithTitle:t style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
            QDScheduleCallback(from, number, name, d);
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
    UIView *sv = source ?: from.view;
    a.popoverPresentationController.sourceView = sv;
    a.popoverPresentationController.sourceRect = sv.bounds;
    [from presentViewController:a animated:YES completion:nil];
}

// QDAskLabel: xem QDLabelSheet.m (bảng gắn nhãn kiểu mới)

void QDOpenAppBundle(NSString *bundleId);
static UIViewController *QDTopVC(void);

// Gửi yêu cầu gọi qua app tới TelephonyUtilities (giống app Điện thoại).
// done(nil) nếu đã gửi được, done(@"lý do") nếu không.
static void QDTUDial(NSString *handle, NSString *providerId, NSInteger handleType, void (^done)(NSString *err)) {
    dlopen("/System/Library/PrivateFrameworks/TelephonyUtilities.framework/TelephonyUtilities", RTLD_LAZY);
    Class CC = objc_getClass("TUCallCenter"), DR = objc_getClass("TUDialRequest"), H = objc_getClass("TUHandle");
    if (!CC || !DR || !H) { done(@"thiếu TelephonyUtilities"); return; }
    @try {
        id center = ((id (*)(id, SEL))objc_msgSend)(CC, NSSelectorFromString(@"sharedInstance"));
        id pm = [center valueForKey:@"providerManager"];
        id provider = nil;
        SEL byId = NSSelectorFromString(@"providerWithIdentifier:");
        if ([pm respondsToSelector:byId]) provider = ((id (*)(id, SEL, id))objc_msgSend)(pm, byId, providerId);
        if (!provider) {
            id dict = [pm valueForKey:@"providersByIdentifier"];
            if ([dict isKindOfClass:NSDictionary.class]) provider = dict[providerId];
        }
        if (!provider) { done(@"không thấy nhà cung cấp gọi"); return; }

        // Kiểu mã đúng như lịch sử: ID Zalo là "mã chung", không phải số điện thoại
        NSInteger type = handleType > 0 ? handleType : (QDLooksLikePhone(handle) ? 2 : 1);
        id h = nil;
        SEL initTV = NSSelectorFromString(@"initWithType:value:");
        if ([H instancesRespondToSelector:initTV]) h = ((id (*)(id, SEL, NSInteger, id))objc_msgSend)([H alloc], initTV, type, handle);
        if (!h) h = ((id (*)(id, SEL, id))objc_msgSend)(H, NSSelectorFromString(@"handleWithDestinationID:"), handle);

        id req = ((id (*)(id, SEL, id))objc_msgSend)([DR alloc], NSSelectorFromString(@"initWithProvider:"), provider);
        [req setValue:h forKey:@"handle"];
        SEL launch = NSSelectorFromString(@"launchAppForDialRequest:completion:");
        if ([center respondsToSelector:launch]) {
            void (^cb)(id) = ^(id err) {
                dispatch_async(dispatch_get_main_queue(), ^{ done(err ? [err description] : nil); });
            };
            ((void (*)(id, SEL, id, id))objc_msgSend)(center, launch, req, cb);
            return;
        }
        SEL dial = NSSelectorFromString(@"dialWithRequest:");
        if ([center respondsToSelector:dial]) {
            id call = ((id (*)(id, SEL, id))objc_msgSend)(center, dial, req);
            done(call ? nil : @"dialWithRequest trả về rỗng");
            return;
        }
        done(@"TUCallCenter không hỗ trợ");
    } @catch (NSException *e) {
        done(e.reason ?: @"lỗi không rõ");
    }
}

// Nhờ tweak trong SpringBoard gọi thay (SpringBoard có quyền cao hơn app)
static void QDSpringBoardDial(NSString *handle, NSString *providerId, NSInteger handleType, void (^done)(NSString *err)) {
    static void (^pending)(NSString *) = nil;
    CFStringRef domain = CFSTR("com.tweak.quickdial.clip");
    pending = [done copy];
    CFPreferencesSetAppValue(CFSTR("dialHandle"), (__bridge CFStringRef)handle, domain);
    CFPreferencesSetAppValue(CFSTR("dialProvider"), (__bridge CFStringRef)providerId, domain);
    CFPreferencesSetAppValue(CFSTR("dialType"), (__bridge CFNumberRef)@(handleType), domain);
    CFPreferencesSetAppValue(CFSTR("dialResult"), NULL, domain);
    CFPreferencesAppSynchronize(domain);
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFSTR("com.tweak.quickdial/dial-request"), NULL, NULL, true);

    // Đọc kết quả sau 2 giây
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        CFPreferencesAppSynchronize(domain);
        NSString *r = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("dialResult"), domain));
        void (^cb)(NSString *) = pending;
        pending = nil;
        if (!cb) return;
        if (![r isKindOfClass:NSString.class]) { cb(@"SpringBoard không trả lời (đã respring chưa?)"); return; }
        cb([r isEqualToString:@"ok"] ? nil : r);
    });
}

// Gọi lại qua app (Zalo, Messenger...) giống app Điện thoại
void QDDialVia(NSString *handle, NSString *providerId, NSInteger handleType) {
    if (!handle.length) return;
    if (!providerId.length || [providerId.lowercaseString containsString:@"telephony"]) { QDDial(handle); return; }
    NSString *h = [handle copy], *p = [providerId copy];
    QDTUDial(h, p, handleType, ^(NSString *err1) {
        if (!err1) return;                                   // đã gửi yêu cầu gọi
        QDSpringBoardDial(h, p, handleType, ^(NSString *err2) {
            if (!err2) return;
            QDOpenAppBundle(p);                              // cuối cùng: mở app
            QDFlash(QDTopVC(), [NSString stringWithFormat:@"Chưa gọi thẳng được, đã mở app.\nLỗi: %@ / %@", err1, err2]);
        });
    });
}

static UIViewController *QDTopVC(void) {
    UIWindow *key = nil;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes)
        if ([s isKindOfClass:UIWindowScene.class])
            for (UIWindow *w in ((UIWindowScene *)s).windows) if (w.isKeyWindow) key = w;
    UIViewController *vc = key.rootViewController;
    while (vc.presentedViewController) vc = vc.presentedViewController;
    return vc;
}

// Số điện thoại VN: 0xxxxxxxxx (10 số) / 02xxxxxxxxx (11 số) hoặc bắt đầu bằng +
BOOL QDLooksLikePhone(NSString *raw) {
    NSString *t = [raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    if ([t hasPrefix:@"+"]) return YES;
    NSString *n = QDNormalizeVN(t);
    return [n hasPrefix:@"0"] && (n.length == 10 || n.length == 11);
}

void QDOpenAppBundle(NSString *bundleId) {
    if (!bundleId.length) return;
    Class ws = objc_getClass("LSApplicationWorkspace");
    id w = ((id (*)(id, SEL))objc_msgSend)(ws, NSSelectorFromString(@"defaultWorkspace"));
    SEL openApp = NSSelectorFromString(@"openApplicationWithBundleID:");
    if ([w respondsToSelector:openApp]) ((BOOL (*)(id, SEL, id))objc_msgSend)(w, openApp, bundleId);
}
