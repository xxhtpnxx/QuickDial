// QDRecordings — tra bản ghi âm của Ghi âm XS (CallRecorderXS) cho từng cuộc gọi + phát nhanh.
// Chỉ đọc index.plist khi file thay đổi, trên luồng nền; tra cứu theo số trong bộ nhớ.
#import <UIKit/UIKit.h>
@class QDCall;

extern NSString *const QDRecordingsChangedNotification;   // kho ghi âm vừa nạp lại
extern NSString *const QDRecPlaybackNotification;          // trạng thái phát thay đổi (mỗi 0.2s khi đang phát)

@interface QDRecordings : NSObject
+ (instancetype)shared;
// Bản ghi khớp cuộc gọi (cùng số / cùng ID app, lệch giờ ≤ 3 phút). nil nếu không có.
- (NSDictionary *)recordForCall:(QDCall *)call;
- (void)refreshIfNeeded;
// Tất cả bản ghi của 1 số, mới nhất trước
- (NSArray<NSDictionary *> *)recordsForNumber:(NSString *)number;

// Phát
- (void)togglePlay:(NSDictionary *)record from:(UIViewController *)host;
- (void)stop;
@property (nonatomic, readonly) NSString *playingID;   // id bản ghi đang phát/tạm dừng
@property (nonatomic, readonly) BOOL isPlaying;
@property (nonatomic, readonly) double currentTime, duration;
@end

// Bảng danh sách ghi âm của 1 số: chạm để nghe / tạm dừng, nút mở trong Ghi âm XS
void QDPresentRecordingsForNumber(UIViewController *from, NSString *number, NSString *title);
// Mở bản ghi trong app Ghi âm XS
void QDOpenRecordingInApp(NSDictionary *record);
// Nút ▶ dùng chung (accessory), cập nhật theo trạng thái phát
UIButton *QDRecPlayButton(CGFloat size);
void QDRecUpdatePlayButton(UIButton *b, NSDictionary *record);
