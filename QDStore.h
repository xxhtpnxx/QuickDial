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
@property (nonatomic, assign) NSInteger count;     // số cuộc gộp liên tiếp
@end

@interface QDStore : NSObject
+ (instancetype)shared;
@property (nonatomic, readonly) NSArray<QDCall *> *calls;      // đã gộp, mới nhất trước
@property (nonatomic, readonly) NSString *historyError;        // nil nếu đọc được
@property (nonatomic, readonly) NSString *monthStats;          // dòng thống kê tháng
- (void)reloadWithCompletion:(void (^)(void))done;
- (NSString *)nameForNumber:(NSString *)number;
- (NSArray<NSString *> *)bestSuggestionForDigits:(NSString *)digits;   // @[tên, số] hoặc nil
@end
