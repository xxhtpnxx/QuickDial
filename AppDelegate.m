#import "AppDelegate.h"
#import "DialViewController.h"
#import "RecentsViewController.h"
#import "ContactsViewController.h"
#import "SettingsViewController.h"
#import "PhoneUtils.h"
#import "CallDetailViewController.h"

// Biểu tượng tab: ký hiệu nằm trong vòng tròn cùng cỡ.
// Chưa chọn: vòng viền + ký hiệu. Đang chọn: vòng tô kín, ký hiệu khoét rỗng.
static CGFloat QDTabNum(NSString *k, CGFloat def) { id v = [NSUserDefaults.standardUserDefaults objectForKey:k]; return v ? [v doubleValue] : def; }
static UIImage *QDTabIcon(NSString *symbol, BOOL selected) {
    CGFloat size = QDTabNum(@"set.tabIcon", 30);          // cỡ vòng tròn icon thanh dưới
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:QDTabNum(@"set.tabGlyph", 13) weight:UIImageSymbolWeightSemibold];
    UIImage *glyph = [[UIImage systemImageNamed:symbol withConfiguration:cfg] imageWithTintColor:UIColor.blackColor renderingMode:UIImageRenderingModeAlwaysOriginal];
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(size, size) format:fmt];
    UIImage *img = [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGRect circle = CGRectInset(CGRectMake(0, 0, size, size), 1.5, 1.5);
        CGSize gs = glyph.size;
        CGRect gr = CGRectMake((size - gs.width) / 2, (size - gs.height) / 2, gs.width, gs.height);
        if (selected) {
            [UIColor.blackColor setFill];
            [[UIBezierPath bezierPathWithOvalInRect:circle] fill];
            [glyph drawInRect:gr blendMode:kCGBlendModeDestinationOut alpha:1];
        } else {
            [UIColor.blackColor setStroke];
            UIBezierPath *p = [UIBezierPath bezierPathWithOvalInRect:circle];
            p.lineWidth = 1.5;
            [p stroke];
            [glyph drawInRect:gr];
        }
    }];
    return [img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

static void QDStyleTab(UIViewController *vc, NSString *title, NSString *symbol) {
    CGFloat fs = QDTabNum(@"set.tabFont", 10);           // 0 = ẩn chữ
    vc.tabBarItem = [[UITabBarItem alloc] initWithTitle:fs > 0 ? title : nil image:QDTabIcon(symbol, NO) selectedImage:QDTabIcon(symbol, YES)];
    if (fs > 0) {
        [vc.tabBarItem setTitleTextAttributes:@{NSFontAttributeName: [UIFont systemFontOfSize:fs weight:UIFontWeightMedium]} forState:UIControlStateNormal];
        [vc.tabBarItem setTitleTextAttributes:@{NSFontAttributeName: [UIFont systemFontOfSize:fs weight:UIFontWeightSemibold]} forState:UIControlStateSelected];
    } else vc.tabBarItem.imageInsets = UIEdgeInsetsMake(6, 0, -6, 0);
}
static void QDStyleAllTabs(UITabBarController *tabs) {
    NSArray *t = @[@"Cài đặt", @"Danh bạ", @"Bàn phím", @"Gần đây"], *sy = @[@"gearshape.fill", @"person.fill", @"circle.grid.3x3.fill", @"clock.fill"];
    for (NSUInteger i = 0; i < tabs.viewControllers.count && i < 4; i++) QDStyleTab(tabs.viewControllers[i], t[i], sy[i]);
}

static void QDLabelsChangedFromSB(CFNotificationCenterRef c, void *o, CFStringRef n, const void *obj, CFDictionaryRef info);

@implementation AppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    UNUserNotificationCenter.currentNotificationCenter.delegate = self;

    UINavigationController *recents = [[UINavigationController alloc] initWithRootViewController:[RecentsViewController new]];
    recents.tabBarItem = recents.viewControllers.firstObject.tabBarItem;
    UINavigationController *contacts = [[UINavigationController alloc] initWithRootViewController:[ContactsViewController new]];
    contacts.tabBarItem = contacts.viewControllers.firstObject.tabBarItem;

    UITabBarController *tabs = [UITabBarController new];
    UINavigationController *settings = [[UINavigationController alloc] initWithRootViewController:[QDSettingsHome new]];
    settings.tabBarItem = settings.viewControllers.firstObject.tabBarItem;
    // Thứ tự: Cài đặt – Danh bạ – Bàn phím – Gần đây; mở app vào Bàn phím
    DialViewController *dial = [DialViewController new];
    QDStyleTab(settings, @"Cài đặt", @"gearshape.fill");
    QDStyleTab(contacts, @"Danh bạ", @"person.fill");
    QDStyleTab(dial, @"Bàn phím", @"circle.grid.3x3.fill");
    QDStyleTab(recents, @"Gần đây", @"clock.fill");
    tabs.viewControllers = @[settings, contacts, dial, recents];
    tabs.selectedViewController = dial;
    __weak UITabBarController *wt = tabs;
    [NSNotificationCenter.defaultCenter addObserverForName:@"QDSettingsChanged" object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) {
        if (!n.object || [n.object hasPrefix:@"set.tab"]) QDStyleAllTabs(wt);   // đổi cỡ icon / chữ thanh dưới ngay
    }];
    [self applyStartTab:tabs];
    tabs.tabBar.tintColor = UIColor.systemGreenColor;
    tabs.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;

    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.window.rootViewController = tabs;
    [self.window makeKeyAndVisible];
    // REC đã nằm trong khung cuộc gọi → tắt viên REC lơ lửng của Ghi âm XS (1 lần; bật lại được trong Cài đặt)
    if (![NSUserDefaults.standardUserDefaults boolForKey:@"crxsBadgeAutoOff"]) {
        NSString *path = @"/var/mobile/Library/Preferences/com.htpn.crxs.plist";
        NSMutableDictionary *d = [[NSDictionary dictionaryWithContentsOfFile:path] mutableCopy];
        if (d) {
            d[@"recBadge"] = @NO;
            [d writeToFile:path atomically:YES];
            CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFSTR("com.htpn.crxs.prefs"), NULL, NULL, true);
        }
        [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"crxsBadgeAutoOff"];
    }
    // Khung cuộc gọi (SpringBoard) sửa nhãn / ghi chú → app tải lại
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, QDLabelsChangedFromSB,
                                    CFSTR("com.tweak.quickdial/labels-changed"), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
    return YES;
}

static void QDLabelsChangedFromSB(CFNotificationCenterRef c, void *o, CFStringRef n, const void *obj, CFDictionaryRef info) {
    dispatch_async(dispatch_get_main_queue(), ^{
        QDReloadLabels();
        [NSNotificationCenter.defaultCenter postNotificationName:QDLabelsChangedNotification object:nil];
    });
}

// phonemagic://save?n=0912…  (bảng nhanh sau cuộc gọi → Lưu DB)
- (BOOL)application:(UIApplication *)app openURL:(NSURL *)url options:(NSDictionary *)options {
    if (![url.scheme isEqualToString:@"phonemagic"]) return NO;
    NSString *n = nil;
    for (NSURLQueryItem *q in [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO].queryItems)
        if ([q.name isEqualToString:@"n"]) n = q.value;
    UITabBarController *tabs = (UITabBarController *)self.window.rootViewController;
    // phonemagic://info?n=… → mở màn Thông tin của số (từ nút tai gấu "−" trên khung gọi)
    if ([url.host isEqualToString:@"info"] && n.length) {
        for (UIViewController *vc in tabs.viewControllers) {
            if (![vc isKindOfClass:UINavigationController.class]) continue;
            UINavigationController *nav = (UINavigationController *)vc;
            if (![nav.viewControllers.firstObject isKindOfClass:ContactsViewController.class]) continue;
            tabs.selectedViewController = nav;
            [nav popToRootViewControllerAnimated:NO];
            [nav pushViewController:[[CallDetailViewController alloc] initWithNumber:n name:nil] animated:NO];
            return YES;
        }
    }
    for (UIViewController *vc in tabs.viewControllers) {
        if ([vc isKindOfClass:DialViewController.class]) {
            tabs.selectedViewController = vc;
            if ([url.host isEqualToString:@"save"] && n.length) [(DialViewController *)vc openSaveForNumber:n];
            else if (n.length) [(DialViewController *)vc setNumberString:n];
        }
    }
    return YES;
}

// Chạm thông báo "Gọi lại cho ..." → gọi luôn
- (void)userNotificationCenter:(UNUserNotificationCenter *)center didReceiveNotificationResponse:(UNNotificationResponse *)response
         withCompletionHandler:(void (^)(void))completionHandler {
    NSString *n = response.notification.request.content.userInfo[@"qdCallback"];
    if ([n isKindOfClass:NSString.class] && [response.actionIdentifier isEqualToString:UNNotificationDefaultActionIdentifier]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ QDDial(n); });
    }
    completionHandler();
}

- (void)userNotificationCenter:(UNUserNotificationCenter *)center willPresentNotification:(UNNotification *)notification
         withCompletionHandler:(void (^)(UNNotificationPresentationOptions))completionHandler {
    completionHandler(UNNotificationPresentationOptionBanner | UNNotificationPresentationOptionList | UNNotificationPresentationOptionSound);
}


// Mở app vào tab: 0 Bàn phím, 1 Gần đây, 2 Danh bạ, 3 Cài đặt, 4 Tab lần trước
- (void)applyStartTab:(UITabBarController *)tabs {
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    NSInteger m = [ud integerForKey:@"set.startTab"];
    NSInteger idx = 2;   // thứ tự tab: Cài đặt 0, Danh bạ 1, Bàn phím 2, Gần đây 3
    if (m == 1) idx = 3; else if (m == 2) idx = 1; else if (m == 3) idx = 0;
    else if (m == 4 && [ud objectForKey:@"lastTab"]) idx = MAX(0, MIN(3, [ud integerForKey:@"lastTab"]));
    if ((NSInteger)tabs.viewControllers.count > idx) tabs.selectedIndex = idx;
}
- (void)applicationDidEnterBackground:(UIApplication *)app {
    UITabBarController *tabs = (UITabBarController *)self.window.rootViewController;
    if ([tabs isKindOfClass:UITabBarController.class]) [NSUserDefaults.standardUserDefaults setInteger:tabs.selectedIndex forKey:@"lastTab"];
    self.bgSince = [NSDate date];
}
- (void)applicationWillEnterForeground:(UIApplication *)app {
    // Mở lại sau hơn 1 phút ở nền: coi như mở app mới -> vào tab đã chọn
    if (!self.bgSince || -self.bgSince.timeIntervalSinceNow < 60) return;
    UITabBarController *tabs = (UITabBarController *)self.window.rootViewController;
    if ([tabs isKindOfClass:UITabBarController.class] && !tabs.presentedViewController) [self applyStartTab:tabs];
}
@end
