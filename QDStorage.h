// Dung lượng: lịch sử cuộc gọi (iOS), ghi âm (Ghi âm XS), bản sao lưu, cài đặt + dọn dẹp.
#import <Foundation/Foundation.h>

@interface QDStorageInfo : NSObject
@property (nonatomic) unsigned long long historyBytes, recBytes, rawBytes, backupBytes, prefsBytes;
@property (nonatomic) NSUInteger recCount, backupCount;
@end

/// Đo dung lượng trên luồng nền, gọi done trên luồng chính.
void QDStorageMeasure(void (^done)(QDStorageInfo *info));
/// Số bản ghi âm & dung lượng sẽ bị xoá nếu xoá cũ hơn `days` ngày (bỏ qua bản gắn ★).
void QDStoragePreviewOldRecordings(NSInteger days, NSUInteger *count, unsigned long long *bytes);
/// Xoá ghi âm cũ hơn `days` ngày (giữ bản gắn ★), cập nhật index của Ghi âm XS. Trả về số bản đã xoá.
NSUInteger QDStorageDeleteOldRecordings(NSInteger days, unsigned long long *freed);
/// Xoá bản sao lưu cũ, chỉ giữ `keep` bản mới nhất. Trả về số file đã xoá.
NSUInteger QDStoragePruneBackups(NSUInteger keep, unsigned long long *freed);
/// "1,2 GB" / "35,4 MB" / "12 KB"
NSString *QDBytesText(unsigned long long b);
