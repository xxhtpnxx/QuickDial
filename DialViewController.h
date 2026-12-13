#import <UIKit/UIKit.h>

@interface DialViewController : UIViewController
- (void)setNumberString:(NSString *)number;
/// Mở thẻ "Thêm vào danh bạ" cho số (gọi từ bảng nhanh sau cuộc gọi)
- (void)openSaveForNumber:(NSString *)number;
@end
