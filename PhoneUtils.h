#import <UIKit/UIKit.h>

NSString *QDCleanNumber(NSString *s);      // giữ số, * # và dấu + ở đầu
NSString *QDNormalizeVN(NSString *raw);    // +84 → 0
NSString *QDCarrierFor(NSString *phone);   // Viettel, Vinaphone, ...
NSString *QDFormatNumber(NSString *s);     // 0912 345 678
void QDDial(NSString *number);             // máy 2 SIM: hiện bảng chọn SIM
void QDDialPlain(NSString *number);        // gọi thẳng bằng SIM mặc định
void QDOpenZalo(NSString *number);
// Tìm căn: chép số rồi mở app Facebook chính, tìm theo số đó
void QDSearchFacebook(NSString *number);
void QDReloadLabels(void);
NSString *QDLabelFor(NSString *number);    // nhãn gắn bên PhoneTurbo
NSString *QDDurationText(NSTimeInterval secs);
void QDPresentNumberMenu(UIViewController *from, NSString *title, NSString *number, UIView *source);
// Như trên, thêm một mục đứng đầu (vd. "Thông tin") khi extraTitle khác nil
void QDPresentNumberMenuEx(UIViewController *from, NSString *title, NSString *number, UIView *source, NSString *extraTitle, void (^extra)(void));
// Màu chữ nhà mạng / app: Viettel đỏ, Zalo xanh Zalo, Vinaphone xanh nhạt, MobiFone xanh đậm…; nil = giữ màu xám
UIColor *QDCarrierColor(NSString *carrier);
void QDSetLabel(NSString *number, NSString *label);   // ghi nhãn dùng chung với PhoneTurbo
void QDFlash(UIViewController *from, NSString *msg);
void QDAskReminder(UIViewController *from, NSString *number, NSString *name, UIView *source);
/// Bảng gắn nhãn (chọn nhanh / tự gõ / xoá). Lưu xong gửi QDLabelsChangedNotification.
void QDAskLabel(UIViewController *from, NSString *number, void (^done)(void));
extern NSString *const QDLabelsChangedNotification;
void QDDialVia(NSString *handle, NSString *providerId, NSInteger handleType);   // gọi lại qua Zalo/Messenger… như app Điện thoại
BOOL QDLooksLikePhone(NSString *raw);       // có phải số điện thoại VN không (khác ID Zalo…)
void QDOpenAppBundle(NSString *bundleId);
