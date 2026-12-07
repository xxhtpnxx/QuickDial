#import <UIKit/UIKit.h>

NSString *QDCleanNumber(NSString *s);      // giữ số, * # và dấu + ở đầu
NSString *QDNormalizeVN(NSString *raw);    // +84 → 0
NSString *QDCarrierFor(NSString *phone);   // Viettel, Vinaphone, ...
NSString *QDFormatNumber(NSString *s);     // 0912 345 678
void QDDial(NSString *number);
void QDOpenZalo(NSString *number);
void QDReloadLabels(void);
NSString *QDLabelFor(NSString *number);    // nhãn gắn bên PhoneTurbo
NSString *QDDurationText(NSTimeInterval secs);
void QDPresentNumberMenu(UIViewController *from, NSString *title, NSString *number, UIView *source);
