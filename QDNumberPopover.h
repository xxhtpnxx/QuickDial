#import <UIKit/UIKit.h>

// Khung thông tin nổi ngay dưới ô số gần đây khi chạm vào số thứ tự:
// số thứ tự, tên, số, giờ gọi, nguồn / nhà mạng và 4 nút Gọi · Zalo · Sao chép · Sửa.
@interface QDNumberPopover : UIView
@property (nonatomic, copy) NSString *order;       // "1"…"9"
@property (nonatomic, copy) NSString *title;       // tên hoặc số đã định dạng
@property (nonatomic, copy) NSString *phoneText;   // số đã định dạng, nil nếu title đã là số
@property (nonatomic, copy) NSString *kindText;    // "↗ Gọi đi 13:03"
@property (nonatomic, copy) NSString *source;      // "Zalo" / "Viettel"… có thể nil
@property (nonatomic, copy) NSString *network;     // nhà mạng khi gọi qua app, có thể nil
@property (nonatomic, strong) UIColor *color;      // màu loại cuộc gọi
@property (nonatomic, copy) NSString *clipText;    // chuỗi chép vào bộ nhớ tạm
@property (nonatomic, copy) void (^onCall)(void);   // dùng khi không có 2 SIM
@property (nonatomic, strong) NSArray<NSDictionary *> *sims;     // ≥ 2 mục (QDSimList) → hiện nút SIM 1 / SIM 2
@property (nonatomic, copy) void (^onSim)(NSDictionary *sim);
@property (nonatomic, copy) void (^onZalo)(void);  // nil = ẩn nút Zalo mờ đi
@property (nonatomic, copy) void (^onFacebook)(void); // Tìm căn (nil = mờ)
@property (nonatomic, copy) void (^onEdit)(void);
@property (nonatomic, copy) void (^onDetail)(void); // nút Thông tin, hoặc chạm phần đầu khung
// Hiện trong root (thường là view của màn hình), canh theo anchor (ô vừa chạm) và band (cả lưới ô)
- (void)showInView:(UIView *)root anchor:(UIView *)anchor band:(UIView *)band;
- (void)dismiss;
@end
