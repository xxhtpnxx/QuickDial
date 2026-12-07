// Tweak nhỏ chạy trong SpringBoard: khi app Phone Magic bấm "Dán",
// đọc bộ nhớ tạm (SpringBoard luôn có quyền) và gửi lại cho app.

#import <UIKit/UIKit.h>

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

%ctor {
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, onClipRequest,
                                    CLIP_REQUEST, NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
}
