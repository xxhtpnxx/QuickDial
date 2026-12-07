// Gọi nhanh — bàn phím số tối giản, mở lên là gọi.

#import "DialViewController.h"
#import <AudioToolbox/AudioToolbox.h>
#import <Contacts/Contacts.h>
#import <objc/message.h>
#import <objc/runtime.h>

static NSString *const kLastNumberKey = @"lastNumber";
static const CGFloat kKey = 78;

#pragma mark - Tiện ích số điện thoại

static NSString *digitsOnly(NSString *s) {
    NSMutableString *d = [NSMutableString string];
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        if (c >= '0' && c <= '9') [d appendFormat:@"%C", c];
    }
    return d;
}

static NSString *normalizeVN(NSString *raw) {
    NSString *d = digitsOnly(raw);
    if ([raw hasPrefix:@"+84"] || ([d hasPrefix:@"84"] && (d.length == 11 || d.length == 12)))
        return [@"0" stringByAppendingString:[d substringFromIndex:2]];
    return d;
}

static NSString *carrierFor(NSString *phone) {
    NSString *p = normalizeVN(phone);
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
static NSString *formatForDisplay(NSString *s) {
    if ([s rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"+*#"]].location != NSNotFound) return s;
    if (s.length == 10 && [s hasPrefix:@"0"])
        return [NSString stringWithFormat:@"%@ %@ %@", [s substringToIndex:4], [s substringWithRange:NSMakeRange(4, 3)], [s substringFromIndex:7]];
    if (s.length == 11 && [s hasPrefix:@"02"])
        return [NSString stringWithFormat:@"%@ %@ %@", [s substringToIndex:3], [s substringWithRange:NSMakeRange(3, 4)], [s substringFromIndex:7]];
    return s;
}

static void dialNumber(NSString *number) {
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

#pragma mark - Nút phím

static UIColor *keyColor(void) {
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *t) {
        return t.userInterfaceStyle == UIUserInterfaceStyleDark
            ? [UIColor colorWithWhite:0.20 alpha:1] : [UIColor colorWithWhite:0.90 alpha:1];
    }];
}

static UIColor *keyHighlightColor(void) {
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *t) {
        return t.userInterfaceStyle == UIUserInterfaceStyleDark
            ? [UIColor colorWithWhite:0.45 alpha:1] : [UIColor colorWithWhite:0.72 alpha:1];
    }];
}

@interface QDKeyButton : UIButton
@property (nonatomic, copy) NSString *key;
@end

@implementation QDKeyButton

+ (instancetype)keyWithDigit:(NSString *)digit letters:(NSString *)letters {
    QDKeyButton *b = [self buttonWithType:UIButtonTypeCustom];
    b.key = digit;
    b.backgroundColor = keyColor();
    b.layer.cornerRadius = kKey / 2;
    b.translatesAutoresizingMaskIntoConstraints = NO;
    [b.widthAnchor constraintEqualToConstant:kKey].active = YES;
    [b.heightAnchor constraintEqualToConstant:kKey].active = YES;

    UILabel *d = [UILabel new];
    d.text = digit;
    d.font = [UIFont systemFontOfSize:([digit isEqualToString:@"*"] ? 44 : 36) weight:UIFontWeightRegular];
    d.textColor = UIColor.labelColor;
    d.textAlignment = NSTextAlignmentCenter;

    UILabel *l = [UILabel new];
    l.attributedText = [[NSAttributedString alloc] initWithString:letters ?: @" " attributes:@{
        NSFontAttributeName: [UIFont systemFontOfSize:10 weight:UIFontWeightBold],
        NSKernAttributeName: @2,
        NSForegroundColorAttributeName: UIColor.labelColor,
    }];
    l.textAlignment = NSTextAlignmentCenter;

    UIStackView *st = [[UIStackView alloc] initWithArrangedSubviews:letters.length ? @[d, l] : @[d]];
    st.axis = UILayoutConstraintAxisVertical;
    st.alignment = UIStackViewAlignmentCenter;
    st.spacing = -4;
    st.userInteractionEnabled = NO;
    st.translatesAutoresizingMaskIntoConstraints = NO;
    [b addSubview:st];
    [st.centerXAnchor constraintEqualToAnchor:b.centerXAnchor].active = YES;
    [st.centerYAnchor constraintEqualToAnchor:b.centerYAnchor constant:letters.length ? 0 : -2].active = YES;
    return b;
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    if (highlighted) {
        self.backgroundColor = keyHighlightColor();
    } else {
        [UIView animateWithDuration:0.3 animations:^{ self.backgroundColor = keyColor(); }];
    }
}

@end

#pragma mark - Màn hình chính

@interface DialViewController ()
@property (nonatomic, strong) NSMutableString *number;
@property (nonatomic, strong) UILabel *numberLabel;
@property (nonatomic, strong) UILabel *infoLabel;
@property (nonatomic, strong) UIButton *deleteButton;
@property (nonatomic, strong) CNContactStore *store;
@property (nonatomic, assign) NSUInteger lookupToken;
@end

@implementation DialViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    self.number = [NSMutableString string];
    self.store = [CNContactStore new];

    // Số đang gõ
    self.numberLabel = [UILabel new];
    self.numberLabel.font = [UIFont systemFontOfSize:40 weight:UIFontWeightRegular];
    self.numberLabel.textAlignment = NSTextAlignmentCenter;
    self.numberLabel.adjustsFontSizeToFitWidth = YES;
    self.numberLabel.minimumScaleFactor = 0.5;
    self.numberLabel.lineBreakMode = NSLineBreakByTruncatingHead;
    self.numberLabel.userInteractionEnabled = YES;
    [self.numberLabel addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(numberLongPress:)]];

    // Nhà mạng / tên danh bạ
    self.infoLabel = [UILabel new];
    self.infoLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightMedium];
    self.infoLabel.textColor = UIColor.secondaryLabelColor;
    self.infoLabel.textAlignment = NSTextAlignmentCenter;

    UIStackView *display = [[UIStackView alloc] initWithArrangedSubviews:@[self.numberLabel, self.infoLabel]];
    display.axis = UILayoutConstraintAxisVertical;
    display.spacing = 6;
    display.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:display];
    [self.numberLabel.heightAnchor constraintEqualToConstant:50].active = YES;
    [self.infoLabel.heightAnchor constraintEqualToConstant:22].active = YES;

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
        row.spacing = 26;
        [rows addObject:row];
    }

    // Hàng dưới: (trống) – Gọi – Xoá
    UIView *spacer = [UIView new];
    spacer.translatesAutoresizingMaskIntoConstraints = NO;
    [spacer.widthAnchor constraintEqualToConstant:kKey].active = YES;
    [spacer.heightAnchor constraintEqualToConstant:kKey].active = YES;

    UIButton *call = [UIButton buttonWithType:UIButtonTypeCustom];
    call.backgroundColor = UIColor.systemGreenColor;
    call.layer.cornerRadius = kKey / 2;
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
    pad.spacing = 16;
    pad.alignment = UIStackViewAlignmentCenter;
    pad.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:pad];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [pad.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [pad.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-36],
        [display.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:24],
        [display.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-24],
        [display.bottomAnchor constraintEqualToAnchor:pad.topAnchor constant:-36],
    ]];

    [self refresh];

    if ([CNContactStore authorizationStatusForEntityType:CNEntityTypeContacts] == CNAuthorizationStatusNotDetermined) {
        [self.store requestAccessForEntityType:CNEntityTypeContacts completionHandler:^(BOOL granted, NSError *e) {}];
    }
}

#pragma mark - Nhập số

- (void)keyDown:(QDKeyButton *)b {
    if (self.number.length >= 32) return;
    [self.number appendString:b.key];

    NSDictionary *tones = @{@"*": @1210, @"#": @1211};
    SystemSoundID tone = tones[b.key] ? [tones[b.key] unsignedIntValue] : 1200 + (SystemSoundID)[b.key intValue];
    AudioServicesPlaySystemSound(tone);
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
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

- (void)numberLongPress:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:nil message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:@"Dán số" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        NSString *s = UIPasteboard.generalPasteboard.string ?: @"";
        NSMutableString *clean = [NSMutableString string];
        for (NSUInteger i = 0; i < s.length; i++) {
            unichar c = [s characterAtIndex:i];
            if ((c >= '0' && c <= '9') || c == '*' || c == '#' || (c == '+' && clean.length == 0)) [clean appendFormat:@"%C", c];
        }
        if (clean.length) { [self.number setString:clean]; [self refresh]; }
    }]];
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
    dialNumber(self.number);
}

#pragma mark - Hiển thị

- (void)refresh {
    self.numberLabel.text = self.number.length ? formatForDisplay(self.number) : @" ";
    self.deleteButton.hidden = (self.number.length == 0);

    NSString *carrier = carrierFor(self.number);
    self.infoLabel.text = carrier ?: @" ";

    NSUInteger token = ++self.lookupToken;
    NSString *n = normalizeVN(self.number);
    if (n.length < 8 || [CNContactStore authorizationStatusForEntityType:CNEntityTypeContacts] != CNAuthorizationStatusAuthorized) return;

    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSPredicate *pred = [CNContact predicateForContactsMatchingPhoneNumber:[CNPhoneNumber phoneNumberWithStringValue:n]];
        NSArray *keys = @[[CNContactFormatter descriptorForRequiredKeysForStyle:CNContactFormatterStyleFullName]];
        CNContact *c = [[self.store unifiedContactsMatchingPredicate:pred keysToFetch:keys error:nil] firstObject];
        NSString *name = c ? [CNContactFormatter stringFromContact:c style:CNContactFormatterStyleFullName] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (token != self.lookupToken || !name.length) return;
            self.infoLabel.text = carrier ? [NSString stringWithFormat:@"%@ · %@", name, carrier] : name;
        });
    });
}

@end
