// Chọn liên hệ / thêm liên hệ ngay trong app (không dùng màn hình hệ thống chạy ngoài app,
// để bàn phím tuỳ biến như CopyHTPN hoạt động được)
#import <UIKit/UIKit.h>
#import <Contacts/Contacts.h>

/// Chọn 1 số điện thoại từ danh bạ (liên hệ nhiều số thì hỏi chọn số)
void QDPickContactNumber(UIViewController *from, void (^done)(NSString *name, NSString *number));
/// Chọn 1 liên hệ (không hỏi số)
void QDPickContact(UIViewController *from, void (^done)(CNContact *contact));
/// Form "Liên hệ mới" có điền sẵn số; done(YES) khi đã lưu
void QDPresentNewContact(UIViewController *from, NSString *number, NSString *name, void (^done)(BOOL saved));
/// Sửa Họ / Tên / Công ty của liên hệ có số này; chưa có trong danh bạ thì mở form Liên hệ mới. done(YES) khi đã lưu
void QDPresentEditContact(UIViewController *from, NSString *number, NSString *name, void (^done)(BOOL saved));
