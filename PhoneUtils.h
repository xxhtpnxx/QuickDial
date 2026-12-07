#import <UIKit/UIKit.h>

NSString *QDCleanNumber(NSString *s);      // giữ số, * # và dấu + ở đầu
NSString *QDNormalizeVN(NSString *raw);    // +84 → 0
NSString *QDCarrierFor(NSString *phone);   // Viettel, Vinaphone, ...
NSString *QDFormatNumber(NSString *s);     // 0912 345 678
void QDDial(NSString *number);
