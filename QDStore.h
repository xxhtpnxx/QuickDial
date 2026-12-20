#import <UIKit/UIKit.h>

typedef NS_ENUM(NSInteger, QDCallKind) {
    QDCallOut,         // gọi đi, có nghe máy
    QDCallCancelled,   // gọi đi, không bắt máy
    QDCallIn,          // gọi đến, đã nghe
    QDCallMissed,      // gọi nhỡ
};

@interface QDCall : NSObject
@property (nonatomic, copy) NSString *number;      // dạng 0xxxxxxxxx nếu là số VN
@property (nonatomic, copy) NSString *name;        // tên danh bạ / tên app gửi, có thể nil
@property (nonatomic, strong) NSDate *date;
@property (nonatomic, assign) double duration;
@property (nonatomic, assign) QDCallKind kind;
@property (nonatomic, copy) NSString *app;         // "Zalo", "Messenger", "FaceTime"... nil = điện thoại thường
@property (nonatomic, copy) NSString *dialHandle;  // mã gọi thật qua app (vd "ZIDF…" của Zalo), nil = dùng number
@property (nonatomic, assign) NSInteger handleType;  // kiểu mã: 1 chung, 2 số điện thoại, 3 email
@property (nonatomic, copy) NSString *providerId;  // mã nhà cung cấp gọi (vd com.vng.zingalo), dùng để gọi lại qua app
@property (nonatomic, assign) NSInteger count;     // số cuộc gộp
@property (nonatomic, assign) double totalDuration;
@end

@interface QDStore : NSObject
+ (instancetype)shared;
@property (nonatomic, readonly) NSArray<QDCall *> *calls;      // gộp cuộc liên tiếp, mới nhất trước
@property (nonatomic, readonly) NSArray<QDCall *> *mergedCalls; // gộp theo số: mỗi số một dòng
@property (nonatomic, readonly) NSArray<QDCall *> *rawCalls;    // từng cuộc gọi
@property (nonatomic, readonly) NSString *historyError;        // nil nếu đọc được
@property (nonatomic, readonly) NSString *monthStats;          // dòng thống kê tháng
- (void)reloadWithCompletion:(void (^)(void))done;
- (NSString *)nameForNumber:(NSString *)number;
// Cuộc gọi của một ngày (đọc thẳng, không giới hạn theo Cài đặt)
- (void)loadDay:(NSDate *)day completion:(void (^)(NSArray<QDCall *> *raw, NSArray<QDCall *> *grouped, NSArray<QDCall *> *merged))done;
- (NSArray<NSString *> *)bestSuggestionForDigits:(NSString *)digits;   // @[tên, số] hoặc nil
@end

NSString *QDHandleSource(void);
NSInteger QDArchiveLimit(void);   // số cuộc gọi lưu riêng tối đa (mặc định 5000, tối đa 10000)
void QDArchiveClear(void);   // thông tin chẩn đoán: mã gọi qua app lấy từ đâu
