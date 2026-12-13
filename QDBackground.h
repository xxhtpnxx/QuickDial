// Nền tuỳ chọn dùng chung cho app Phone Magic và khung cuộc gọi (SpringBoard)
#import <UIKit/UIKit.h>

// Kiểu nền: 0 mặc định, 1 một màu, 2 chuyển màu 2 tông, 3 neon (tím → xanh ngọc), 4 ảnh, 5 quầng sáng
typedef NS_ENUM(NSInteger, QDBGMode) { QDBGDefault = 0, QDBGSolid, QDBGGradient, QDBGNeon, QDBGImage, QDBGGlow };

@interface QDBGView : UIView
@property (nonatomic) NSInteger mode;
@property (nonatomic, strong) UIColor *color1, *color2;
@property (nonatomic, strong) UIImage *image;
@property (nonatomic) CGFloat dim;        // 0..0.9 lớp tối phủ trên ảnh
@property (nonatomic) CGFloat opacity;    // 0.3..1 độ đậm toàn nền
- (void)refresh;
@end

UIColor *QDBGColorFromHex(NSString *hex, UIColor *fallback);
NSString *QDBGHexFromColor(UIColor *c);
NSString *QDBGImagePath(NSString *target);   // /var/mobile/Library/PhoneMagic/<target>.jpg
NSArray<NSString *> *QDBGModeNames(void);

// App: gắn nền cho màn hình (tự cập nhật khi đổi cài đặt)
void QDApplyAppBackground(UIViewController *vc);
BOOL QDAppBackgroundActive(void);                 // đang dùng nền tuỳ chọn cho app
UIColor *QDAppPanelColor(UIColor *original);      // nền ô/thanh: mờ trong suốt khi có nền tuỳ chọn
void QDAppStyleHeader(UIView *headerView);        // tiêu đề nhóm của bảng trong suốt
