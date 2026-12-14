// Tweak nhỏ chạy trong SpringBoard: khi app Phone Magic bấm "Dán",
// đọc bộ nhớ tạm (SpringBoard luôn có quyền) và gửi lại cho app.

#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <dlfcn.h>
#import <Contacts/Contacts.h>

#define CLIP_DOMAIN  CFSTR("com.tweak.quickdial.clip")
#define CLIP_REQUEST CFSTR("com.tweak.quickdial/clip-request")
#define CLIP_READY   CFSTR("com.tweak.quickdial/clip-ready")

static void onClipRequest(CFNotificationCenterRef c, void *o, CFStringRef n, const void *obj, CFDictionaryRef info) {
    dispatch_async(dispatch_get_main_queue(), ^{
        NSString *s = nil;
        @try {
            UIPasteboard *pb = UIPasteboard.generalPasteboard;
            s = pb.string;
            if (!s.length) for (NSString *x in pb.strings) if (x.length) { s = x; break; }
            if (!s.length && pb.URL) s = pb.URL.absoluteString;
        } @catch (NSException *e) {}
        CFPreferencesSetAppValue(CFSTR("clip"), (__bridge CFStringRef)(s ?: @""), CLIP_DOMAIN);
        CFPreferencesSetAppValue(CFSTR("time"), (__bridge CFNumberRef)@(NSDate.date.timeIntervalSince1970), CLIP_DOMAIN);
        CFPreferencesAppSynchronize(CLIP_DOMAIN);
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CLIP_READY, NULL, NULL, true);
    });
}

static void writeDialResult(NSString *r) {
    CFPreferencesSetAppValue(CFSTR("dialResult"), (__bridge CFStringRef)r, CLIP_DOMAIN);
    CFPreferencesAppSynchronize(CLIP_DOMAIN);
}

// Gọi qua app (Zalo…) thay cho Phone Magic: SpringBoard có quyền gửi yêu cầu gọi
static void onDialRequest(CFNotificationCenterRef c, void *o, CFStringRef n, const void *obj, CFDictionaryRef info) {
    dispatch_async(dispatch_get_main_queue(), ^{
        CFPreferencesAppSynchronize(CLIP_DOMAIN);
        NSString *handle = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("dialHandle"), CLIP_DOMAIN));
        NSString *pid = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("dialProvider"), CLIP_DOMAIN));
        NSNumber *typeN = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("dialType"), CLIP_DOMAIN));
        if (![handle isKindOfClass:NSString.class] || ![pid isKindOfClass:NSString.class]) { writeDialResult(@"SB: thiếu dữ liệu"); return; }

        dlopen("/System/Library/PrivateFrameworks/TelephonyUtilities.framework/TelephonyUtilities", RTLD_LAZY);
        Class CC = objc_getClass("TUCallCenter"), DR = objc_getClass("TUDialRequest"), H = objc_getClass("TUHandle");
        if (!CC || !DR || !H) { writeDialResult(@"SB: thiếu TelephonyUtilities"); return; }
        @try {
            id center = ((id (*)(id, SEL))objc_msgSend)(CC, NSSelectorFromString(@"sharedInstance"));
            id pm = [center valueForKey:@"providerManager"];
            id provider = nil;
            SEL byId = NSSelectorFromString(@"providerWithIdentifier:");
            if ([pm respondsToSelector:byId]) provider = ((id (*)(id, SEL, id))objc_msgSend)(pm, byId, pid);
            if (!provider) {
                id dict = [pm valueForKey:@"providersByIdentifier"];
                if ([dict isKindOfClass:NSDictionary.class]) provider = dict[pid];
            }
            if (!provider) { writeDialResult(@"SB: không thấy nhà cung cấp gọi"); return; }
            NSInteger type = [typeN isKindOfClass:NSNumber.class] && typeN.integerValue > 0 ? typeN.integerValue : 1;
            id h = ((id (*)(id, SEL, NSInteger, id))objc_msgSend)([H alloc], NSSelectorFromString(@"initWithType:value:"), type, handle);
            id req = ((id (*)(id, SEL, id))objc_msgSend)([DR alloc], NSSelectorFromString(@"initWithProvider:"), provider);
            [req setValue:h forKey:@"handle"];
            SEL launch = NSSelectorFromString(@"launchAppForDialRequest:completion:");
            if ([center respondsToSelector:launch]) {
                void (^cb)(id) = ^(id err) { writeDialResult(err ? [NSString stringWithFormat:@"SB: %@", err] : @"ok"); };
                ((void (*)(id, SEL, id, id))objc_msgSend)(center, launch, req, cb);
            } else {
                writeDialResult(@"SB: không hỗ trợ launchAppForDialRequest");
            }
        } @catch (NSException *e) {
            writeDialResult([NSString stringWithFormat:@"SB: %@", e.reason]);
        }
    });
}

#pragma mark - Chặn cuộc gọi đến (cài đặt từ app Phone Magic → Cài đặt → Chặn cuộc gọi)

#define BLOCK_DOMAIN CFSTR("com.tweak.quickdial.block")

static id blkGet(NSString *k) { return CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)k, BLOCK_DOMAIN)); }
static BOOL blkBool(NSString *k, BOOL d) { id v = blkGet(k); return [v respondsToSelector:@selector(boolValue)] ? [v boolValue] : d; }

static NSString *blkNorm(NSString *raw) {
    if (![raw isKindOfClass:NSString.class] || !raw.length) return @"";
    NSMutableString *d = [NSMutableString string];
    for (NSUInteger i = 0; i < raw.length; i++) { unichar c = [raw characterAtIndex:i]; if (c >= '0' && c <= '9') [d appendFormat:@"%C", c]; }
    NSString *t = [raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    BOOL plus = [t hasPrefix:@"+"];
    if ([d hasPrefix:@"00"]) { d = [[d substringFromIndex:2] mutableCopy]; plus = YES; }   // 00373… = +373…
    if ([d hasPrefix:@"84"] && (plus || d.length == 11 || d.length == 12)) return [@"0" stringByAppendingString:[d substringFromIndex:2]];
    return d;
}

static BOOL blkEmergency(NSString *n) {
    return [@[@"112", @"113", @"114", @"115", @"111", @"911"] containsObject:n];
}

static BOOL blkInContacts(NSString *n) {
    if ([CNContactStore authorizationStatusForEntityType:CNEntityTypeContacts] != CNAuthorizationStatusAuthorized) return NO;
    @try {
        NSPredicate *p = [CNContact predicateForContactsMatchingPhoneNumber:[CNPhoneNumber phoneNumberWithStringValue:n]];
        return [[CNContactStore new] unifiedContactsMatchingPredicate:p keysToFetch:@[CNContactIdentifierKey] error:nil].count > 0;
    } @catch (NSException *e) { return NO; }
}

static BOOL blkScamLabel(NSString *n) {
    NSDictionary *labels = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("PTNumberLabels"), CFSTR("com.apple.mobilephone")));
    NSString *l = [labels isKindOfClass:NSDictionary.class] ? labels[n] : nil;
    if (![l isKindOfClass:NSString.class]) return NO;
    for (NSString *k in @[@"lừa đảo", @"lua dao", @"scam", @"spam", @"quảng cáo", @"quang cao"])
        if ([l rangeOfString:k options:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch].location != NSNotFound) return YES;
    return NO;
}

static BOOL blkShouldBlock(NSString *raw) {
    CFPreferencesAppSynchronize(BLOCK_DOMAIN);
    if (!blkBool(@"blockEnabled", NO)) return NO;
    NSString *n = blkNorm(raw);
    if (!n.length) return blkBool(@"blockHidden", NO);
    if (n.length < 3 || blkEmergency(n)) return NO;
    BOOL match = NO;
    id pv = blkGet(@"blockPrefixes");
    if ([pv isKindOfClass:NSString.class]) {
        NSCharacterSet *sep = [NSCharacterSet characterSetWithCharactersInString:@",; \n\t"];
        for (NSString *part in [pv componentsSeparatedByCharactersInSet:sep]) {
            NSString *p = blkNorm(part);
            if (p.length >= 2 && [n hasPrefix:p]) { match = YES; break; }
        }
    }
    if (!match && blkBool(@"blockScam", YES) && blkScamLabel(n)) match = YES;
    if (!match) return NO;
    if (blkBool(@"blockOnlyUnknown", YES) && blkInContacts(n)) return NO;
    return YES;
}

static NSString *blkNumberOfCall(id call) {
    NSString *n = nil;
    @try { n = [[call valueForKey:@"handle"] valueForKey:@"value"]; } @catch (NSException *e) {}
    if (![n isKindOfClass:NSString.class]) @try { n = [call valueForKey:@"destinationID"]; } @catch (NSException *e) {}
    return [n isKindOfClass:NSString.class] ? n : nil;
}

static void blkSetup(void) {
    dlopen("/System/Library/PrivateFrameworks/TelephonyUtilities.framework/TelephonyUtilities", RTLD_LAZY);
    static NSMutableSet *done;
    done = [NSMutableSet set];
    [NSNotificationCenter.defaultCenter addObserverForName:@"TUCallCenterCallStatusChangedNotification" object:nil
                                                     queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
        id call = note.object;
        int status = 0; BOOL outgoing = NO; NSString *uid = nil;
        @try {
            status = [[call valueForKey:@"status"] intValue];
            outgoing = [[call valueForKey:@"outgoing"] boolValue];
            uid = [call valueForKey:@"uniqueProxyIdentifier"];
        } @catch (NSException *e) { return; }
        if (![uid isKindOfClass:NSString.class]) uid = [NSString stringWithFormat:@"%p", call];
        // TUCallStatus 4 = cuộc gọi đến đang đổ chuông
        if (status != 4 || outgoing || [done containsObject:uid]) return;
        if (!blkShouldBlock(blkNumberOfCall(call))) return;
        [done addObject:uid];
        id center = ((id (*)(id, SEL))objc_msgSend)(objc_getClass("TUCallCenter"), NSSelectorFromString(@"sharedInstance"));
        SEL disc = NSSelectorFromString(@"disconnectCall:");
        if ([center respondsToSelector:disc]) ((void (*)(id, SEL, id))objc_msgSend)(center, disc, call);
    }];
    dispatch_async(dispatch_get_main_queue(), ^{
        Class cc = objc_getClass("TUCallCenter");
        if (cc) ((id (*)(id, SEL))objc_msgSend)(cc, NSSelectorFromString(@"sharedInstance"));
    });
}

extern void QDCallCardSetup(void);
extern void QDLog(NSString *fmt, ...);
extern BOOL QDCallCardBlockIsland(void);

// Cấm đảo Linh Động (theo NiceCall: hook supportsSystemAperture của các lớp cuộc gọi)
static NSMutableDictionary<NSString *, NSValue *> *qdIslandOrig;
static BOOL qdSupportsAperture(id self, SEL _cmd) {
    if (QDCallCardBlockIsland()) return NO;
    Class c = object_getClass(self);
    while (c) {
        NSValue *v = qdIslandOrig[NSStringFromClass(c)];
        if (v) return ((BOOL (*)(id, SEL))v.pointerValue)(self, _cmd);
        c = class_getSuperclass(c);
    }
    return YES;
}
static void qdHookIsland(void) {
    qdIslandOrig = [NSMutableDictionary dictionary];
    SEL sel = NSSelectorFromString(@"supportsSystemAperture");
    unsigned int n = 0;
    Class *list = objc_copyClassList(&n);
    for (unsigned int i = 0; i < n; i++) {
        Class c = list[i];
        const char *nm = class_getName(c);
        if (!nm || (!strstr(nm, "Call") && !strstr(nm, "call"))) continue;
        // chỉ lớp tự định nghĩa phương thức này (không tính kế thừa)
        unsigned int mc = 0; Method *ms = class_copyMethodList(c, &mc);
        for (unsigned int k = 0; k < mc; k++) if (method_getName(ms[k]) == sel) {
            IMP old = method_setImplementation(ms[k], (IMP)qdSupportsAperture);
            qdIslandOrig[NSStringFromClass(c)] = [NSValue valueWithPointer:(const void *)old];
        }
        free(ms);
    }
    free(list);
}
extern void QDCallCardApplyOverlay(UIViewController *vc);
extern void QDCallCardOverlayWillAppear(void);

// Màn hình cuộc gọi đầy đủ của iOS (khoá máy / cuộc gọi đến) -> ẩn, chỉ còn khung Phone Magic
extern BOOL QDCallCardWindowIsHiddenOverlay(UIWindow *w);
extern BOOL QDCallCardSuppressSystemUI(void);

extern BOOL QDCallCardWantsCompact(void);

// Cách của NiceCall: luôn trình bày màn hình gọi iOS dạng overlay (kể cả khi mở khoá, gọi đi)
// thay vì mở hẳn app InCallService -> overlay bị làm trong suốt ngay, không hiện rồi mới ẩn
extern void QDCallCardAddSession(id s);
%hook SBInCallPresentationSession
- (id)initWithReference:(id)r sceneIdentityProvider:(id)p presentationBinder:(id)b {
    id x = %orig;
    QDLog(@"session init %@", NSStringFromClass([x class]));
    QDCallCardAddSession(x);
    return x;
}
// Như NiceCall: khi đóng màn hình gọi thì KHÔNG đưa thẻ "Điện thoại" vào đa nhiệm
- (void)_performTransientOverlayDismissalTransitionAnimated:(BOOL)a shouldInsertIntoSwitcherModel:(BOOL)ins analyticsSource:(long long)src completion:(id)c {
    QDLog(@"session dismiss: insertSwitcher=%d -> %d", ins, QDCallCardWantsCompact() ? 0 : ins);
    if (QDCallCardWantsCompact()) ins = NO;
    %orig(a, ins, src, c);
}
- (BOOL)_shouldUseTransientOverlayForFullScreenPresentation {
    QDLog(@"shouldUseTransientOverlay? compact=%d", QDCallCardWantsCompact());
    QDCallCardAddSession(self);   // log cho thấy init không bắt được -> ghi lại phiên ở đây
    if (QDCallCardWantsCompact()) return YES;
    return %orig;
}
%end

// Cửa sổ overlay đang chứa màn hình gọi đã ẩn -> trả chạm xuống app/màn hình chính bên dưới
%hook SBTransientOverlayWindow
- (UIView *)hitTest:(CGPoint)p withEvent:(UIEvent *)e {
    if (QDCallCardWindowIsHiddenOverlay((UIWindow *)self)) return nil;
    return %orig;
}
%end

// Nền mờ phía sau màn hình gọi
%hook _SBInCallProxySceneBackgroundView
- (void)layoutSubviews { %orig; ((UIView *)self).alpha = QDCallCardSuppressSystemUI() ? 0 : 1; }
- (void)didMoveToWindow { %orig; ((UIView *)self).alpha = QDCallCardSuppressSystemUI() ? 0 : 1; }
%end

%hook SBInCallTransientOverlayViewController
- (void)viewWillAppear:(BOOL)a { %orig; QDCallCardApplyOverlay((UIViewController *)self); QDCallCardOverlayWillAppear(); }
- (void)viewDidAppear:(BOOL)a { %orig; QDCallCardApplyOverlay((UIViewController *)self); }
- (void)viewDidLayoutSubviews { %orig; QDCallCardApplyOverlay((UIViewController *)self); }
%end


// Như NiceCall: không để thẻ "Điện thoại" (InCallService) chen vào đa nhiệm khi đang dùng khung thu gọn
static BOOL qdIsInCallLayout(id layout) {
    if (!layout) return NO;
    SEL c = NSSelectorFromString(@"containsItemWithBundleIdentifier:");
    if ([layout respondsToSelector:c]) return ((BOOL (*)(id, SEL, id))objc_msgSend)(layout, c, @"com.apple.InCallService");
    return [[layout description] containsString:@"com.apple.InCallService"];
}
static IMP qdOrigAdd1, qdOrigAdd2;
static void qdAdd1(id self, SEL _cmd, id layout) {
    if (QDCallCardSuppressSystemUI() && qdIsInCallLayout(layout)) { QDLog(@"switcher: chặn thẻ InCallService (addToFront:)"); return; }
    ((void (*)(id, SEL, id))qdOrigAdd1)(self, _cmd, layout);
}
static void qdAdd2(id self, SEL _cmd, id layout, long long role) {
    if (QDCallCardSuppressSystemUI() && qdIsInCallLayout(layout)) { QDLog(@"switcher: chặn thẻ InCallService (addToFront:role:)"); return; }
    ((void (*)(id, SEL, id, long long))qdOrigAdd2)(self, _cmd, layout, role);
}
static void qdHookSwitcher(void) {
    Class m = objc_getClass("SBAppSwitcherModel");
    if (!m) { QDLog(@"switcher: không có SBAppSwitcherModel"); return; }
    Method a1 = class_getInstanceMethod(m, NSSelectorFromString(@"addToFront:"));
    Method a2 = class_getInstanceMethod(m, NSSelectorFromString(@"addToFront:role:"));
    if (a1) qdOrigAdd1 = method_setImplementation(a1, (IMP)qdAdd1);
    if (a2) qdOrigAdd2 = method_setImplementation(a2, (IMP)qdAdd2);
    NSMutableArray *names = [NSMutableArray array];
    unsigned int n = 0; Method *ms = class_copyMethodList(m, &n);
    for (unsigned int i = 0; i < n; i++) {
        NSString *nm = NSStringFromSelector(method_getName(ms[i]));
        if ([nm.lowercaseString containsString:@"add"] || [nm.lowercaseString containsString:@"remove"]) [names addObject:nm];
    }
    free(ms);
    QDLog(@"switcher: hook addToFront:=%d addToFront:role:=%d; methods=%@", a1 != NULL, a2 != NULL, [names componentsJoinedByString:@" | "]);
}

%ctor {
    blkSetup();
    QDCallCardSetup();
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        qdHookIsland();
        qdHookSwitcher();
        QDLog(@"khởi động: session=%d overlayVC=%d overlayWin=%d island-hooks=%@",
              objc_getClass("SBInCallPresentationSession") != nil, objc_getClass("SBInCallTransientOverlayViewController") != nil,
              objc_getClass("SBTransientOverlayWindow") != nil, qdIslandOrig.allKeys);
    });
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, onDialRequest,
                                    CFSTR("com.tweak.quickdial/dial-request"), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, onClipRequest,
                                    CLIP_REQUEST, NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
}
