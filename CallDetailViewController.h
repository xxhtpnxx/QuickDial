#import <UIKit/UIKit.h>

@interface CallDetailViewController : UITableViewController
@property (nonatomic, copy) NSString *providerId;   // gọi qua app (Zalo…)
@property (nonatomic, copy) NSString *app;
@property (nonatomic, copy) NSString *dialHandle;   // mã gọi thật qua app
@property (nonatomic, assign) NSInteger handleType;
@property (nonatomic, copy) void (^onAddFavorite)(NSString *name, NSString *number);
- (instancetype)initWithNumber:(NSString *)number name:(NSString *)name;
@end
