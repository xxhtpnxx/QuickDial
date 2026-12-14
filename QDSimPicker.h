// Bảng chọn SIM khi gọi (kiểu NiceCall, viền neon)
#import <UIKit/UIKit.h>

/// Danh sách SIM đang có: mỗi mục @{uuid, acc, short, name, number, carrier}
NSArray<NSDictionary *> *QDSimList(void);
/// Có nên hiện bảng chọn SIM cho số này không (đang bật + máy có ≥ 2 SIM)
BOOL QDSimShouldAsk(NSString *number);
/// Hiện bảng chọn SIM; chạm SIM nào thì gọi bằng SIM đó
void QDSimPresent(NSString *number);
/// Gọi số bằng SIM chỉ định (sim = 1 mục của QDSimList)
void QDDialWithSim(NSString *number, NSDictionary *sim);

@interface QDSimSettingsVC : UITableViewController
@end
