#import "AppDelegate.h"
#import "DialViewController.h"
#import "ContactsViewController.h"

@implementation AppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    UITabBarController *tabs = [UITabBarController new];
    UINavigationController *contacts = [[UINavigationController alloc] initWithRootViewController:[ContactsViewController new]];
    contacts.tabBarItem = contacts.viewControllers.firstObject.tabBarItem;
    tabs.viewControllers = @[[DialViewController new], contacts];
    tabs.tabBar.tintColor = UIColor.systemGreenColor;

    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.rootViewController = tabs;
    [self.window makeKeyAndVisible];
    return YES;
}

@end
