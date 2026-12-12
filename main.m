#import <UIKit/UIKit.h>
#import "AppDelegate.h"
#include <dlfcn.h>

// Nạp các tweak "phần thêm" cho màn hình danh bạ (vd. CopyHTPN) vào Phone Magic,
// vì bộ lọc của chúng thường chỉ nhắm app Danh bạ / Điện thoại gốc.
static void QDLoadContactAddons(void) {
    NSArray *dirs = @[@"/var/jb/Library/MobileSubstrate/DynamicLibraries", @"/var/jb/usr/lib/TweakInject",
                      @"/Library/MobileSubstrate/DynamicLibraries"];
    NSMutableArray *loaded = [NSMutableArray array];
    for (NSString *d in dirs) {
        for (NSString *f in [NSFileManager.defaultManager contentsOfDirectoryAtPath:d error:nil] ?: @[]) {
            if (![f.pathExtension.lowercaseString isEqualToString:@"dylib"]) continue;
            if ([f.lowercaseString rangeOfString:@"copyhtpn"].location == NSNotFound) continue;
            NSString *path = [d stringByAppendingPathComponent:f];
            if (dlopen(path.fileSystemRepresentation, RTLD_NOW | RTLD_GLOBAL)) [loaded addObject:f];
            else NSLog(@"[PhoneMagic] dlopen %@ lỗi: %s", path, dlerror());
        }
        if (loaded.count) break;
    }
    [NSUserDefaults.standardUserDefaults setObject:loaded forKey:@"addonsLoaded"];
}

int main(int argc, char *argv[]) {
    @autoreleasepool {
        QDLoadContactAddons();
        return UIApplicationMain(argc, argv, nil, NSStringFromClass(AppDelegate.class));
    }
}
