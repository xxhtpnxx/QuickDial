#import "AppDelegate.h"
#import "DialViewController.h"
#import "RecentsViewController.h"
#import "ContactsViewController.h"
#import "SettingsViewController.h"
#import "PhoneUtils.h"

@implementation AppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    UNUserNotificationCenter.currentNotificationCenter.delegate = self;

    UINavigationController *recents = [[UINavigationController alloc] initWithRootViewController:[RecentsViewController new]];
    recents.tabBarItem = recents.viewControllers.firstObject.tabBarItem;
    UINavigationController *contacts = [[UINavigationController alloc] initWithRootViewController:[ContactsViewController new]];
    contacts.tabBarItem = contacts.viewControllers.firstObject.tabBarItem;

    UITabBarController *tabs = [UITabBarController new];
    UINavigationController *settings = [[UINavigationController alloc] initWithRootViewController:[SettingsViewController new]];
    settings.tabBarItem = settings.viewControllers.firstObject.tabBarItem;
    tabs.viewControllers = @[[DialViewController new], recents, contacts, settings];
    tabs.tabBar.tintColor = UIColor.systemGreenColor;
    tabs.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;

    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.window.rootViewController = tabs;
    [self.window makeKeyAndVisible];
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

@end
