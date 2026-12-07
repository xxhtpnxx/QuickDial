// Tweak nhỏ chạy trong SpringBoard: khi app Phone Magic bấm "Dán",
// đọc bộ nhớ tạm (SpringBoard luôn có quyền) và gửi lại cho app.

#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <dlfcn.h>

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

%ctor {
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, onDialRequest,
                                    CFSTR("com.tweak.quickdial/dial-request"), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, onClipRequest,
                                    CLIP_REQUEST, NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
}
