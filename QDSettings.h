#import <UIKit/UIKit.h>

extern NSString *const QDSettingsChangedNotification;

typedef NS_ENUM(NSInteger, QDKeyTheme) {
    QDKeyThemeImage = 0,    // bộ ảnh phím của người dùng
    QDKeyThemeCyan = 1,     // xanh ngọc vẽ bằng code
    QDKeyThemeClassic = 2,  // xám kiểu iOS
};

QDKeyTheme QDSettingKeyTheme(void);
BOOL QDSettingKeySound(void);
BOOL QDSettingKeyHaptic(void);
CGFloat QDSettingKeySize(void);          // 60–86, mặc định 78
CGFloat QDSettingRecentsFont(void);      // 13–22, mặc định 17
CGFloat QDSettingChipFont(void);         // 10–16, mặc định 13
CGFloat QDSettingChipWidth(void);        // % chiều ngang 8 số gần đây: 60–100, mặc định 100
CGFloat QDSettingChipHeight(void);       // % chiều dọc: 80–130, mặc định 100
CGFloat QDSettingChipAlpha(void);        // % độ đậm nền: 0–100, mặc định 100
CGFloat QDSettingChipRadius(void);       // bo tròn nền ô: 0–16, mặc định 10
NSInteger QDSettingRecentCount(void);    // số ô gần đây ở bàn phím: 4 / 6 / 8, mặc định 6
CGFloat QDSettingSummaryRadius(void);    // bo tròn ô "Hôm nay": 0–12, mặc định 12
CGFloat QDSettingOffsetFavs(void);       // dịch lên/xuống (pt, âm = lên): -60…60
CGFloat QDSettingOffsetSummary(void);
CGFloat QDSettingOffsetRecents(void);
UIColor *QDSettingColorAll(void);       // màu mục "Tất cả" (mặc định vàng)
UIColor *QDSettingColorToday(void);     // màu nút "Hôm nay" (mặc định xanh ngọc)
NSString *QDHexFromColor(UIColor *c);
CGFloat QDSettingSearchHeight(void);     // ô tìm kiếm tab Gần đây: 20–40pt, mặc định 28
CGFloat QDSettingSearchWidth(void);      // % bề ngang: 50–100, mặc định 100
CGFloat QDSettingSearchRadius(void);     // bo góc ô tìm kiếm: 0–20, mặc định 7
NSInteger QDSettingChipLayout(void);     // kiểu ô gần đây: 1 lưới 3 cột gọn (mặc định, STT trước tên, không ⓘ), 0 lưới 2 cột cũ
NSInteger QDSettingChipOrderStyle(void); // STT ô gần đây: 0 viên neon (A, mặc định), 1 huy hiệu góc ⓘ (B), 2 viên ghép số+ⓘ (D), 3 trước tên
NSInteger QDSettingSearchLine(void);     // dòng kẻ trên/dưới: 0 không, 1 xám, 2 neon xanh ngọc (mặc định), 3 cầu vồng
NSInteger QDSettingHistoryLimit(void);   // 500–5000 (bước 500), mặc định 1000
void QDSettingSet(NSString *key, id value);
void QDSettingsReset(void);
