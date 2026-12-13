#import <UIKit/UIKit.h>

@interface SettingsViewController : UITableViewController
@property (nonatomic, strong) NSIndexSet *onlySections;   // nil = tất cả
@end

// Trang Cài đặt chính kiểu CopyHTPN: banner + danh mục tính năng
@interface QDSettingsHome : UITableViewController
@end
