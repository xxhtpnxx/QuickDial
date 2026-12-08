// Sao lưu / khôi phục: toàn bộ cài đặt của app (10 số yêu thích, gộp, cài đặt…) + nhãn số lạ.
#import <Foundation/Foundation.h>

NSString *QDBackupFolder(void);
/// Tạo file sao lưu mới, trả về đường dẫn (nil nếu lỗi).
NSString *QDBackupCreate(NSString **error);
/// Các file sao lưu trong thư mục, mới nhất trước.
NSArray<NSString *> *QDBackupList(void);
/// Mô tả ngắn một file (ngày giờ + số mục) để hiện trong menu.
NSString *QDBackupDescribe(NSString *path);
/// Khôi phục từ file. Trả về YES nếu thành công; summary mô tả đã khôi phục gì.
BOOL QDBackupRestore(NSString *path, NSString **summary);
