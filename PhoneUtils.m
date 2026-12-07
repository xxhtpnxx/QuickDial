#import "PhoneUtils.h"
#import <objc/message.h>
#import <objc/runtime.h>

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

