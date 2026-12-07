#import "AppDelegate.h"
#import "DialViewController.h"

@implementation AppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.rootViewController = [DialViewController new];
    [self.window makeKeyAndVisible];
    return YES;
}

@end
