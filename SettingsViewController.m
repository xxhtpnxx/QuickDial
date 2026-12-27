// Tab Cài đặt: bộ phím, âm/rung, cỡ phím, cỡ chữ.

#import "QDBackground.h"
#import "SettingsViewController.h"
#import "QDSimPicker.h"
#import "QDSettings.h"
#import "QDBackup.h"
#import "QDBlock.h"
#import "PhoneUtils.h"
#import "QDStorage.h"
#import "QDStore.h"
#import "QDRecColors.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

typedef NS_ENUM(NSInteger, QDSection) { QDSecBlock, QDSecCall, QDSecTheme, QDSecKeys, QDSecFonts, QDSecChips, QDSecColors, QDSecSearch, QDSecLayout, QDSecHistory, QDSecStorage, QDSecBackup, QDSecReset, QDSecCount };

@interface SettingsViewController () <UIDocumentPickerDelegate, UIColorPickerViewControllerDelegate>
@property (nonatomic, strong) NSArray<NSString *> *themeNames;
@property (nonatomic, strong) QDStorageInfo *storage;
@end

@interface QDBGSettingsVC : UITableViewController
@property (nonatomic, copy) NSString *target;
@end

@implementation SettingsViewController

- (instancetype)init {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        self.title = @"Cài đặt";
        self.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"Cài đặt"
                                                        image:[UIImage systemImageNamed:@"gearshape"]
                                                selectedImage:[UIImage systemImageNamed:@"gearshape.fill"]];
        _themeNames = @[@"Ảnh phím (bộ bạn gửi)", @"Xanh ngọc (vẽ)", @"Cổ điển iOS (xám)"];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    QDApplyAppBackground(self);
    if (self.onlySections) self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    else self.navigationController.navigationBar.prefersLargeTitles = YES;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return QDSecCount; }

- (BOOL)hiddenSection:(NSInteger)s { return self.onlySections && ![self.onlySections containsIndex:s]; }
- (CGFloat)tableView:(UITableView *)tv heightForHeaderInSection:(NSInteger)s { return [self hiddenSection:s] ? CGFLOAT_MIN : UITableViewAutomaticDimension; }
- (CGFloat)tableView:(UITableView *)tv heightForFooterInSection:(NSInteger)s { return [self hiddenSection:s] ? CGFLOAT_MIN : UITableViewAutomaticDimension; }

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    if ([self hiddenSection:s]) return 0;
    switch (s) {
        case QDSecTheme: return self.themeNames.count;
        case QDSecKeys:  return 3;
        case QDSecFonts: return 2;
        case QDSecChips: return 7;
        case QDSecLayout: return 10;
        case QDSecColors: return 2;
        case QDSecSearch: return 4;
        case QDSecBackup: return 2;
        case QDSecBlock: return 1;
        case QDSecCall: return 43;
        case QDSecStorage: return 6;
        case QDSecReset: return 3;
        case QDSecHistory: return 3;
        default:         return 1;
    }
}

- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s {
    if ([self hiddenSection:s]) return nil;
    switch (s) {
        case QDSecTheme: return @"Bộ phím";
        case QDSecKeys:  return @"Bàn phím";
        case QDSecFonts: return @"Cỡ chữ";
        case QDSecChips: return @"Số gần đây ở bàn phím";
        case QDSecLayout: return @"Vị trí phía trên bàn phím";
        case QDSecColors: return @"Màu thanh lọc (tab Gần đây)";
        case QDSecSearch: return @"Ô tìm kiếm (tab Gần đây)";
        case QDSecHistory: return @"Lịch sử gần đây";
        case QDSecBackup: return @"Sao lưu & khôi phục";
        case QDSecCall: return @"Khung cuộc gọi";
        case QDSecStorage: return @"Dung lượng";
        default:         return nil;
    }
}

- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    if ([self hiddenSection:s]) return nil;
    if (s == QDSecKeys) return @"Cỡ phím lớn quá có thể đẩy phần số gần đây lên sát mép trên.";
    if (s == QDSecChips) return @"Ngang: % bề rộng màn hình (thu vào giữa). Dọc: % chiều cao mỗi ô. Độ đậm nền: 0 = trong suốt, 100 = nền xám đậm. Bo tròn: 0 = góc vuông, 16 = bo tròn nhiều. Kiểu ô 3 cột gọn: số thứ tự đứng trước tên, xếp theo hàng ngang; giữ lâu một ô để xem Thông tin. Kiểu số thứ tự chỉ dùng cho 2 cột.";
    if (s == QDSecLayout) return @"Kéo sang trái để đưa cụm lên, sang phải để đưa xuống (đơn vị điểm, 0 = vị trí mặc định).";
    if (s == QDSecHistory) return @"iOS tự xoá bớt cuộc gọi cũ. Phone Magic lưu riêng một bản (mỗi lần mở app) để giữ tối đa số cuộc đã chọn, giống CallLog. Bản lưu nằm ở /var/mobile/Library/PhoneMagic/CallArchive.plist.";
    if (s == QDSecCall)
        return @"Khung nhỏ dưới Dynamic Island khi đang gọi: số/tên, ● REC + giờ, nhãn. Chạm để mở rộng (nhà mạng, số lần gọi, ghi chú, Tắt mic, Zalo, Chép, Nhãn, Ghi chú). Bảng nhanh chỉ hiện với số lạ. Bấm \"Xem thử khung\" rồi kéo các thanh để chỉnh vị trí – khung mẫu đổi ngay.\n1. Chạm khung để mở rộng.\n2. Giữ lâu khung để mở lại màn hình gọi của iOS.\n3. Vuốt khung lên trên cùng để ẩn (gộp vào Dynamic Island), chạm đảo để hiện lại.";
    if (s == QDSecStorage)
        return @"Lịch sử cuộc gọi là của iOS, Phone Magic chỉ đọc và chỉ tải số cuộc đã chọn ở trên, nên lịch sử nhiều lên không làm app chậm. Xoá ghi âm luôn giữ lại các bản đã gắn ★ trong Ghi âm XS.";
    if (s == QDSecBackup) {
        NSString *last = QDBackupList().firstObject;
        return [NSString stringWithFormat:@"Lưu 10 số yêu thích, nhãn số lạ và toàn bộ cài đặt vào thư mục %@ (xem được bằng Filza).%@",
                QDBackupFolder(), last ? [@"\nBản gần nhất: " stringByAppendingString:QDBackupDescribe(last)] : @""];
    }
    if (s == QDSecReset) {
        NSString *v = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
        return [NSString stringWithFormat:@"Phone Magic %@", v ?: @""];
    }
    return nil;
}

- (UITableViewCell *)sliderCell:(NSString *)title key:(NSString *)key value:(CGFloat)value min:(CGFloat)min max:(CGFloat)max {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    UILabel *t = [UILabel new];
    t.text = title;
    UILabel *v = [UILabel new];
    v.text = [NSString stringWithFormat:@"%.0f", value];
    v.textColor = UIColor.secondaryLabelColor;
    v.font = [UIFont monospacedDigitSystemFontOfSize:17 weight:UIFontWeightRegular];
    UISlider *sl = [UISlider new];
    sl.minimumValue = min;
    sl.maximumValue = max;
    sl.value = value;
    sl.minimumTrackTintColor = UIColor.systemGreenColor;
    sl.accessibilityIdentifier = key;
    __weak UILabel *wv = v;
    [sl addAction:[UIAction actionWithHandler:^(UIAction *a) {
        UISlider *s = (UISlider *)a.sender;
        CGFloat x = round(s.value);
        wv.text = [NSString stringWithFormat:@"%.0f", x];
        if ([[NSUserDefaults.standardUserDefaults objectForKey:key] doubleValue] != x || ![NSUserDefaults.standardUserDefaults objectForKey:key])
            QDSettingSet(key, @(x));
    }] forControlEvents:UIControlEventValueChanged];

    for (UIView *x in @[t, v, sl]) { x.translatesAutoresizingMaskIntoConstraints = NO; [cell.contentView addSubview:x]; }
    UILayoutGuide *m = cell.contentView.layoutMarginsGuide;
    [NSLayoutConstraint activateConstraints:@[
        [t.leadingAnchor constraintEqualToAnchor:m.leadingAnchor],
        [t.topAnchor constraintEqualToAnchor:m.topAnchor],
        [v.trailingAnchor constraintEqualToAnchor:m.trailingAnchor],
        [v.firstBaselineAnchor constraintEqualToAnchor:t.firstBaselineAnchor],
        [sl.leadingAnchor constraintEqualToAnchor:m.leadingAnchor],
        [sl.trailingAnchor constraintEqualToAnchor:m.trailingAnchor],
        [sl.topAnchor constraintEqualToAnchor:t.bottomAnchor constant:8],
        [sl.bottomAnchor constraintEqualToAnchor:m.bottomAnchor],
    ]];
    return cell;
}

- (UITableViewCell *)switchCell:(NSString *)title key:(NSString *)key on:(BOOL)on {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.textLabel.text = title;
    UISwitch *sw = [UISwitch new];
    sw.on = on;
    sw.onTintColor = UIColor.systemGreenColor;
    [sw addAction:[UIAction actionWithHandler:^(UIAction *a) {
        QDSettingSet(key, @(((UISwitch *)a.sender).on));
    }] forControlEvents:UIControlEventValueChanged];
    cell.accessoryView = sw;
    return cell;
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    switch (ip.section) {
        case QDSecTheme: {
            UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
            cell.textLabel.text = self.themeNames[ip.row];
            cell.accessoryType = (ip.row == QDSettingKeyTheme()) ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
            cell.tintColor = UIColor.systemGreenColor;
            return cell;
        }
        case QDSecKeys:
            if (ip.row == 0) return [self sliderCell:@"Cỡ phím" key:@"set.keySize" value:QDSettingKeySize() min:60 max:86];
            if (ip.row == 1) return [self switchCell:@"Âm khi bấm phím" key:@"set.keySound" on:QDSettingKeySound()];
            return [self switchCell:@"Rung khi bấm phím" key:@"set.keyHaptic" on:QDSettingKeyHaptic()];
        case QDSecFonts:
            if (ip.row == 0) return [self sliderCell:@"Tab Gần đây" key:@"set.recentsFont" value:QDSettingRecentsFont() min:13 max:22];
            return [self sliderCell:@"Số gần đây (bàn phím)" key:@"set.chipFont" value:QDSettingChipFont() min:10 max:16];
        case QDSecChips:
            if (ip.row == 0) {
                UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
                cell.selectionStyle = UITableViewCellSelectionStyleNone;
                cell.textLabel.text = @"Số ô hiển thị";
                NSInteger cur = QDSettingRecentCount();
                NSMutableArray *items = [NSMutableArray array];
                for (NSNumber *n in @[@4, @6, @8]) {
                    UIAction *a = [UIAction actionWithTitle:[NSString stringWithFormat:@"%@ số", n] image:nil identifier:nil handler:^(UIAction *x) {
                        QDSettingSet(@"set.recentCount", n);
                        [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:QDSecChips] withRowAnimation:UITableViewRowAnimationNone];
                    }];
                    a.state = (n.integerValue == cur) ? UIMenuElementStateOn : UIMenuElementStateOff;
                    [items addObject:a];
                }
                UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
                [b setTitle:[NSString stringWithFormat:@"%ld số ▾", (long)cur] forState:UIControlStateNormal];
                b.tintColor = UIColor.systemGreenColor;
                b.menu = [UIMenu menuWithTitle:@"Số ô gần đây" children:items];
                b.showsMenuAsPrimaryAction = YES;
                [b sizeToFit];
                cell.accessoryView = b;
                return cell;
            }
            if (ip.row == 1) return [self sliderCell:@"Chiều ngang (%)" key:@"set.chipWidth" value:QDSettingChipWidth() min:60 max:100];
            if (ip.row == 2) return [self sliderCell:@"Chiều dọc (%)" key:@"set.chipHeight" value:QDSettingChipHeight() min:80 max:130];
            if (ip.row == 3) return [self sliderCell:@"Độ đậm nền (%)" key:@"set.chipAlpha" value:QDSettingChipAlpha() min:0 max:100];
            if (ip.row == 4) return [self sliderCell:@"Bo tròn nền" key:@"set.chipRadius" value:QDSettingChipRadius() min:0 max:16];
            if (ip.row == 6) {
                UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
                cell.selectionStyle = UITableViewCellSelectionStyleNone;
                cell.textLabel.text = @"Kiểu ô";
                NSArray *names = @[@"2 cột (có ⓘ)", @"3 cột gọn"];
                NSInteger cur = QDSettingChipLayout();
                NSMutableArray *items = [NSMutableArray array];
                for (NSInteger k = 0; k < (NSInteger)names.count; k++) {
                    UIAction *a = [UIAction actionWithTitle:names[k] image:nil identifier:nil handler:^(UIAction *x) {
                        QDSettingSet(@"set.chipLayout", @(k));
                        [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:QDSecChips] withRowAnimation:UITableViewRowAnimationNone];
                    }];
                    a.state = k == cur ? UIMenuElementStateOn : UIMenuElementStateOff;
                    [items addObject:a];
                }
                UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
                [b setTitle:[names[cur] stringByAppendingString:@" ▾"] forState:UIControlStateNormal];
                b.tintColor = UIColor.systemGreenColor;
                b.menu = [UIMenu menuWithTitle:@"Kiểu ô gần đây" children:items];
                b.showsMenuAsPrimaryAction = YES;
                [b sizeToFit];
                cell.accessoryView = b;
                return cell;
            }
            {
                UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
                cell.selectionStyle = UITableViewCellSelectionStyleNone;
                cell.textLabel.text = @"Kiểu số thứ tự";
                NSArray *names = @[@"Viên neon", @"Huy hiệu góc ⓘ", @"Viên ghép số + ⓘ", @"Trước tên"];
                NSInteger cur = QDSettingChipOrderStyle();
                NSMutableArray *items = [NSMutableArray array];
                for (NSInteger k = 0; k < (NSInteger)names.count; k++) {
                    UIAction *a = [UIAction actionWithTitle:names[k] image:nil identifier:nil handler:^(UIAction *x) {
                        QDSettingSet(@"set.chipOrder", @(k));
                        [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:QDSecChips] withRowAnimation:UITableViewRowAnimationNone];
                    }];
                    a.state = k == cur ? UIMenuElementStateOn : UIMenuElementStateOff;
                    [items addObject:a];
                }
                UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
                [b setTitle:[names[cur] stringByAppendingString:@" ▾"] forState:UIControlStateNormal];
                b.tintColor = UIColor.systemGreenColor;
                b.menu = [UIMenu menuWithTitle:@"Số thứ tự" children:items];
                b.showsMenuAsPrimaryAction = YES;
                [b sizeToFit];
                cell.accessoryView = b;
                return cell;
            }
        case QDSecSearch:
            if (ip.row == 0) return [self sliderCell:@"Chiều cao (pt)" key:@"set.searchHeight" value:QDSettingSearchHeight() min:20 max:40];
            if (ip.row == 1) return [self sliderCell:@"Chiều ngang (%)" key:@"set.searchWidth" value:QDSettingSearchWidth() min:50 max:100];
            if (ip.row == 2) return [self sliderCell:@"Bo góc" key:@"set.searchRadius" value:QDSettingSearchRadius() min:0 max:20];
            {
                UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
                cell.selectionStyle = UITableViewCellSelectionStyleNone;
                cell.textLabel.text = @"Dòng kẻ trên / dưới";
                NSArray *names = @[@"Không kẻ", @"Xám mảnh", @"Neon xanh ngọc", @"Cầu vồng 5 màu"];
                NSInteger cur = QDSettingSearchLine();
                NSMutableArray *items = [NSMutableArray array];
                for (NSInteger k = 0; k < (NSInteger)names.count; k++) {
                    UIAction *a = [UIAction actionWithTitle:names[k] image:nil identifier:nil handler:^(UIAction *x) {
                        QDSettingSet(@"set.searchLine", @(k));
                        [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:QDSecSearch] withRowAnimation:UITableViewRowAnimationNone];
                    }];
                    a.state = k == cur ? UIMenuElementStateOn : UIMenuElementStateOff;
                    [items addObject:a];
                }
                UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
                [b setTitle:[names[cur] stringByAppendingString:@" ▾"] forState:UIControlStateNormal];
                b.tintColor = UIColor.systemGreenColor;
                b.menu = [UIMenu menuWithTitle:@"Dòng kẻ" children:items];
                b.showsMenuAsPrimaryAction = YES;
                [b sizeToFit];
                cell.accessoryView = b;
                return cell;
            }
        case QDSecColors: {
            UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            cell.textLabel.text = ip.row == 0 ? @"Mục \"Tất cả\"" : @"Nút \"Hôm nay\"";
            UIColorWell *well = [[UIColorWell alloc] initWithFrame:CGRectMake(0, 0, 32, 32)];
            well.supportsAlpha = NO;
            well.selectedColor = ip.row == 0 ? QDSettingColorAll() : QDSettingColorToday();
            NSString *key = ip.row == 0 ? @"set.colorAll" : @"set.colorToday";
            [well addAction:[UIAction actionWithHandler:^(UIAction *a) {
                UIColor *c = ((UIColorWell *)a.sender).selectedColor;
                if (c) QDSettingSet(key, QDHexFromColor(c));
            }] forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = well;
            return cell;
        }
        case QDSecLayout:
            if (ip.row == 9) {
                UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
                cell.textLabel.text = @"Màu tên & số tab Gần đây (đi / đến / nhỡ / app)";
                cell.textLabel.numberOfLines = 0;
                cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
                return cell;
            }
            if (ip.row == 8) {
                UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
                cell.selectionStyle = UITableViewCellSelectionStyleNone;
                cell.textLabel.text = @"Icon chiều gọi ở tab Gần đây";
                NSArray *names = @[@"Nền mờ", @"Viền neon", @"Đặc 3D"];
                id v = [NSUserDefaults.standardUserDefaults objectForKey:@"set.recIcon"];
                NSInteger cur = v ? MAX(0, MIN(2, [v integerValue])) : 0;
                NSMutableArray *items = [NSMutableArray array];
                for (NSInteger k = 0; k < 3; k++) {
                    UIAction *a = [UIAction actionWithTitle:names[k] image:nil identifier:nil handler:^(UIAction *x) {
                        QDSettingSet(@"set.recIcon", @(k));
                        [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:QDSecLayout] withRowAnimation:UITableViewRowAnimationNone];
                    }];
                    a.state = k == cur ? UIMenuElementStateOn : UIMenuElementStateOff;
                    [items addObject:a];
                }
                UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
                [b setTitle:[names[cur] stringByAppendingString:@" ▾"] forState:UIControlStateNormal];
                b.menu = [UIMenu menuWithTitle:@"Icon chiều gọi" children:items];
                b.showsMenuAsPrimaryAction = YES;
                [b sizeToFit];
                cell.accessoryView = b;
                return cell;
            }
            if (ip.row == 7) {
                id v = [NSUserDefaults.standardUserDefaults objectForKey:@"set.dialLayout"];
                return [self switchCell:@"Bàn phím bố cục mới (Yêu thích vòng sáng, 9 số gần đây)" key:@"set.dialLayout" on:v ? [v boolValue] : YES];
            }
            if (ip.row == 0) return [self sliderCell:@"Bo tròn ô \"Hôm nay\"" key:@"set.summaryRadius" value:QDSettingSummaryRadius() min:0 max:12];
            if (ip.row == 1) return [self sliderCell:@"10 số yêu thích ↕" key:@"set.offFavs" value:QDSettingOffsetFavs() min:-60 max:60];
            if (ip.row == 2) return [self sliderCell:@"Ô \"Hôm nay\" ↕" key:@"set.offSummary" value:QDSettingOffsetSummary() min:-60 max:60];
            if (ip.row == 3) return [self sliderCell:@"Số gần đây ↕" key:@"set.offRecents" value:QDSettingOffsetRecents() min:-60 max:60];
            {
                NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
                if (ip.row == 4) return [self sliderCell:@"Thanh dưới: cỡ vòng icon" key:@"set.tabIcon" value:([ud objectForKey:@"set.tabIcon"] ? [ud doubleForKey:@"set.tabIcon"] : 30) min:22 max:44];
                if (ip.row == 5) return [self sliderCell:@"Thanh dưới: cỡ ký hiệu" key:@"set.tabGlyph" value:([ud objectForKey:@"set.tabGlyph"] ? [ud doubleForKey:@"set.tabGlyph"] : 13) min:8 max:22];
                return [self sliderCell:@"Thanh dưới: cỡ chữ (0 = ẩn)" key:@"set.tabFont" value:([ud objectForKey:@"set.tabFont"] ? [ud doubleForKey:@"set.tabFont"] : 10) min:0 max:14];
            }
        case QDSecHistory: {
            if (ip.row == 1) {
                UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
                cell.selectionStyle = UITableViewCellSelectionStyleNone;
                cell.textLabel.text = @"Lưu lịch sử tối đa";
                NSInteger cur = QDArchiveLimit();
                NSMutableArray *items = [NSMutableArray array];
                for (NSNumber *nn in @[@1000, @2000, @5000, @7500, @10000]) {
                    NSInteger n = nn.integerValue;
                    UIAction *a = [UIAction actionWithTitle:[NSString stringWithFormat:@"%ld cuộc", (long)n] image:nil identifier:nil handler:^(UIAction *x) {
                        QDSettingSet(@"set.archiveLimit", @(n));
                        [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:QDSecHistory] withRowAnimation:UITableViewRowAnimationNone];
                    }];
                    a.state = (n == cur) ? UIMenuElementStateOn : UIMenuElementStateOff;
                    [items addObject:a];
                }
                UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
                [b setTitle:[NSString stringWithFormat:@"%ld cuộc ▾", (long)cur] forState:UIControlStateNormal];
                b.tintColor = UIColor.systemGreenColor;
                b.menu = [UIMenu menuWithTitle:@"Lưu lịch sử tối đa" children:items];
                b.showsMenuAsPrimaryAction = YES;
                [b sizeToFit];
                cell.accessoryView = b;
                return cell;
            }
            if (ip.row == 2) {
                UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
                cell.textLabel.text = @"Xoá bản lưu lịch sử riêng";
                cell.textLabel.textColor = UIColor.systemRedColor;
                return cell;
            }
            UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            cell.textLabel.text = @"Số cuộc gọi tải";
            NSInteger cur = QDSettingHistoryLimit();
            NSMutableArray *items = [NSMutableArray array];
            for (NSInteger n = 500; n <= 5000; n += 500) {
                UIAction *a = [UIAction actionWithTitle:[NSString stringWithFormat:@"%ld cuộc", (long)n] image:nil identifier:nil handler:^(UIAction *x) {
                    QDSettingSet(@"set.historyLimit", @(n));
                    [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:QDSecHistory] withRowAnimation:UITableViewRowAnimationNone];
                }];
                a.state = (n == cur) ? UIMenuElementStateOn : UIMenuElementStateOff;
                [items addObject:a];
            }
            UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
            [b setTitle:[NSString stringWithFormat:@"%ld cuộc ▾", (long)cur] forState:UIControlStateNormal];
            b.tintColor = UIColor.systemGreenColor;
            b.menu = [UIMenu menuWithTitle:@"Số cuộc gọi tải" children:items];
            b.showsMenuAsPrimaryAction = YES;
            [b sizeToFit];
            cell.accessoryView = b;
            return cell;
        }
        case QDSecStorage: {
            QDStorageInfo *i = self.storage;
            if (ip.row <= 3) {
                UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
                cell.selectionStyle = UITableViewCellSelectionStyleNone;
                NSArray *titles = @[@"Lịch sử cuộc gọi (iOS)", @"Ghi âm (Ghi âm XS)", @"Bản sao lưu", @"Cài đặt Phone Magic"];
                NSArray *icons = @[@"phone.arrow.up.right", @"waveform", @"archivebox", @"gearshape"];
                cell.textLabel.text = titles[ip.row];
                cell.imageView.image = [UIImage systemImageNamed:icons[ip.row]];
                cell.imageView.tintColor = UIColor.secondaryLabelColor;
                NSString *v = @"Đang đo…";
                if (i) switch (ip.row) {
                    case 0: v = QDBytesText(i.historyBytes); break;
                    case 1: v = [NSString stringWithFormat:@"%@ · %lu bản", QDBytesText(i.recBytes + i.rawBytes), (unsigned long)i.recCount]; break;
                    case 2: v = [NSString stringWithFormat:@"%@ · %lu bản", QDBytesText(i.backupBytes), (unsigned long)i.backupCount]; break;
                    default: v = QDBytesText(i.prefsBytes); break;
                }
                cell.detailTextLabel.text = v;
                cell.detailTextLabel.font = [UIFont monospacedDigitSystemFontOfSize:15 weight:UIFontWeightRegular];
                return cell;
            }
            UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
            cell.textLabel.text = ip.row == 4 ? @"Xoá ghi âm cũ…" : @"Xoá bản sao lưu cũ (giữ 3 bản mới nhất)";
            cell.textLabel.textColor = UIColor.systemRedColor;
            cell.imageView.image = [UIImage systemImageNamed:@"trash"];
            cell.imageView.tintColor = UIColor.systemRedColor;
            return cell;
        }
        case QDSecCall: {
            if (ip.row >= 6 && ip.row <= 11) {
                NSArray *sl = @[@[@"Vị trí dọc (pt)", @"cardY", @0, @-60, @600], @[@"Vị trí ngang (pt)", @"cardX", @0, @-120, @120],
                                @[@"Chiều ngang (%)", @"cardWidth", @100, @60, @100], @[@"Cỡ khung (%)", @"cardScale", @100, @70, @130],
                                @[@"Bo góc khung", @"cardRadius", @26, @0, @100], @[@"Bo góc các ô nút / icon", @"iconRadius", @9, @0, @22]];
                NSArray *d = sl[ip.row - 6];
                return [self callSlider:d[0] key:d[1] def:[d[2] doubleValue] min:[d[3] doubleValue] max:[d[4] doubleValue]];
            }
            if (ip.row == 17 || ip.row == 18) {
                NSString *key = ip.row == 17 ? @"noIsland" : @"backAfter";
                UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
                cell.selectionStyle = UITableViewCellSelectionStyleNone;
                cell.textLabel.text = ip.row == 17 ? @"Cấm đảo Linh Động" : @"Quay lại màn hình sau khi gọi";
                cell.detailTextLabel.text = ip.row == 17 ? @"Ẩn Dynamic Island khi đang có khung cuộc gọi" : @"Cúp máy xong tự về app đang dùng trước đó";
                cell.detailTextLabel.textColor = UIColor.secondaryLabelColor;
                UISwitch *sw = [UISwitch new];
                sw.onTintColor = UIColor.systemGreenColor;
                CFPreferencesAppSynchronize(CFSTR("com.tweak.quickdial.call"));
                NSNumber *v = CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)key, CFSTR("com.tweak.quickdial.call")));
                sw.on = v.boolValue;
                [sw addAction:[UIAction actionWithHandler:^(UIAction *a) {
                    CFPreferencesSetAppValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)@(((UISwitch *)a.sender).isOn), CFSTR("com.tweak.quickdial.call"));
                    CFPreferencesAppSynchronize(CFSTR("com.tweak.quickdial.call"));
                    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFSTR("com.tweak.quickdial/card-changed"), NULL, NULL, true);
                }] forControlEvents:UIControlEventValueChanged];
                cell.accessoryView = sw;
                return cell;
            }
            if (ip.row == 20) return [self callSlider:@"Kích thước icon / ô nút (%)" key:@"btnSize" def:100 min:60 max:160];
            if (ip.row == 21) {
                UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
                cell.selectionStyle = UITableViewCellSelectionStyleNone;
                cell.textLabel.text = @"Kiểu 8 nút";
                cell.detailTextLabel.text = @"Chỉnh cỡ + bo góc mọi ô cùng lúc bằng 2 thanh \"Kích thước các ô nút\" và \"Bo góc các ô nút\"";
                cell.detailTextLabel.textColor = UIColor.secondaryLabelColor;
                CFPreferencesAppSynchronize(CFSTR("com.tweak.quickdial.call"));
                NSNumber *v = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("btnStyle"), CFSTR("com.tweak.quickdial.call")));
                NSArray *names = @[@"Trong khung", @"Thanh ngang", @"Lưới kính mờ"];
                NSInteger cur = MAX(0, MIN(2, v.integerValue));
                NSMutableArray *items = [NSMutableArray array];
                for (NSInteger k = 0; k < 3; k++) {
                    UIAction *a = [UIAction actionWithTitle:names[k] image:nil identifier:nil handler:^(UIAction *x) {
                        CFPreferencesSetAppValue(CFSTR("btnStyle"), (__bridge CFPropertyListRef)@(k), CFSTR("com.tweak.quickdial.call"));
                        CFPreferencesAppSynchronize(CFSTR("com.tweak.quickdial.call"));
                        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFSTR("com.tweak.quickdial/card-preview"), NULL, NULL, true);
                        [self.tableView reloadRowsAtIndexPaths:@[[NSIndexPath indexPathForRow:21 inSection:QDSecCall]] withRowAnimation:UITableViewRowAnimationNone];
                    }];
                    a.state = k == cur ? UIMenuElementStateOn : UIMenuElementStateOff;
                    [items addObject:a];
                }
                UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
                [b setTitle:[names[cur] stringByAppendingString:@" ▾"] forState:UIControlStateNormal];
                b.tintColor = UIColor.systemGreenColor;
                b.menu = [UIMenu menuWithTitle:@"Kiểu 8 nút" children:items];
                b.showsMenuAsPrimaryAction = YES;
                [b sizeToFit];
                cell.accessoryView = b;
                return cell;
            }
            if (ip.row == 19) {
                UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
                cell.selectionStyle = UITableViewCellSelectionStyleNone;
                CFPreferencesAppSynchronize(CFSTR("com.tweak.quickdial.call"));
                NSNumber *v = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("cardTheme"), CFSTR("com.tweak.quickdial.call")));
                UISegmentedControl *sg = [[UISegmentedControl alloc] initWithItems:@[@"Mặc định", @"Sáng", @"Tối", @"Tự động"]];
                sg.selectedSegmentIndex = MAX(0, MIN(3, v.integerValue));
                sg.translatesAutoresizingMaskIntoConstraints = NO;
                [sg addAction:[UIAction actionWithHandler:^(UIAction *a) {
                    CFPreferencesSetAppValue(CFSTR("cardTheme"), (__bridge CFPropertyListRef)@(((UISegmentedControl *)a.sender).selectedSegmentIndex), CFSTR("com.tweak.quickdial.call"));
                    CFPreferencesAppSynchronize(CFSTR("com.tweak.quickdial.call"));
                    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFSTR("com.tweak.quickdial/card-preview"), NULL, NULL, true);
                }] forControlEvents:UIControlEventValueChanged];
                [cell.contentView addSubview:sg];
                [NSLayoutConstraint activateConstraints:@[
                    [sg.leadingAnchor constraintEqualToAnchor:cell.contentView.layoutMarginsGuide.leadingAnchor],
                    [sg.trailingAnchor constraintEqualToAnchor:cell.contentView.layoutMarginsGuide.trailingAnchor],
                    [sg.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:10],
                    [sg.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-10]]];
                return cell;
            }
            if (ip.row == 14) return [self callSlider:@"Lề icon hai bên (căn giữa)" key:@"iconPad" def:14 min:4 max:40];
            if (ip.row == 15) return [self callSlider:@"Khoảng cách giữa icon" key:@"iconGap" def:12 min:2 max:24];
            if (ip.row == 16) {
                UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
                cell.textLabel.text = @"Căn giữa khung (đưa vị trí ngang về 0)";
                cell.textLabel.textColor = UIColor.systemGreenColor;
                cell.imageView.image = [UIImage systemImageNamed:@"align.horizontal.center"];
                cell.imageView.tintColor = UIColor.systemGreenColor;
                return cell;
            }
            if (ip.row >= 23) return [self callExtraCell:ip.row];
            if (ip.row == 22) {
                UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
                cell.selectionStyle = UITableViewCellSelectionStyleNone;
                CFPreferencesAppSynchronize(CFSTR("com.tweak.quickdial.call"));
                NSNumber *v = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("footerPos"), CFSTR("com.tweak.quickdial.call")));
                UISegmentedControl *sg = [[UISegmentedControl alloc] initWithItems:@[@"Dòng chữ: dưới tên", @"Cuối thông tin"]];
                sg.selectedSegmentIndex = MAX(0, MIN(1, v.integerValue));
                sg.translatesAutoresizingMaskIntoConstraints = NO;
                [sg addAction:[UIAction actionWithHandler:^(UIAction *a) {
                    CFPreferencesSetAppValue(CFSTR("footerPos"), (__bridge CFPropertyListRef)@(((UISegmentedControl *)a.sender).selectedSegmentIndex), CFSTR("com.tweak.quickdial.call"));
                    CFPreferencesAppSynchronize(CFSTR("com.tweak.quickdial.call"));
                    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFSTR("com.tweak.quickdial/card-preview"), NULL, NULL, true);
                }] forControlEvents:UIControlEventValueChanged];
                [cell.contentView addSubview:sg];
                [NSLayoutConstraint activateConstraints:@[
                    [sg.leadingAnchor constraintEqualToAnchor:cell.contentView.layoutMarginsGuide.leadingAnchor],
                    [sg.trailingAnchor constraintEqualToAnchor:cell.contentView.layoutMarginsGuide.trailingAnchor],
                    [sg.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:10],
                    [sg.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-10]]];
                return cell;
            }
            if (ip.row == 13) {
                UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
                cell.textLabel.text = @"Dòng chữ cuối phần thông tin";
                id ft = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("footerText"), CFSTR("com.tweak.quickdial.call")));
                NSString *cur = [ft isKindOfClass:NSString.class] ? ft : @"iPhone 14 Pro Max 1TB - iOS 16.5 Jailbreak";
                cell.detailTextLabel.text = cur.length ? cur : @"(đang ẩn)";
                cell.detailTextLabel.textColor = [UIColor colorWithRed:0.25 green:0.9 blue:0.85 alpha:1];
                cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
                return cell;
            }
            if (ip.row == 12) {
                UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
                cell.textLabel.text = @"Xem thử khung (6 giây)";
                cell.textLabel.textColor = UIColor.systemGreenColor;
                cell.imageView.image = [UIImage systemImageNamed:@"eye"];
                cell.imageView.tintColor = UIColor.systemGreenColor;
                return cell;
            }
            NSArray *rows = @[@[@"Hiện khung cuộc gọi", @"card"], @[@"Thu gọn màn hình gọi iOS, kể cả khoá máy (giữ lâu khung để mở lại)", @"hideDefault"],
                              @[@"Hiện cả trên màn hình cuộc gọi đầy đủ", @"showOnFull"],
                              @[@"Rung khi bắt máy / cúp máy", @"vibrate"],
                              @[@"Bảng nhanh sau cuộc gọi", @"afterSheet"], @[@"Ẩn chấm REC riêng của Ghi âm XS", @"hideCRXS"]];
            NSString *key = rows[ip.row][1];
            UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            cell.textLabel.text = rows[ip.row][0];
            UISwitch *sw = [UISwitch new];
            sw.onTintColor = UIColor.systemGreenColor;
            CFPreferencesAppSynchronize(CFSTR("com.tweak.quickdial.call"));
            NSNumber *v = CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)key, CFSTR("com.tweak.quickdial.call")));
            if ([key isEqualToString:@"hideCRXS"]) {
                NSDictionary *crxs = [NSDictionary dictionaryWithContentsOfFile:@"/var/mobile/Library/Preferences/com.htpn.crxs.plist"];
                sw.on = crxs[@"recBadge"] && ![crxs[@"recBadge"] boolValue];
            } else sw.on = v ? v.boolValue : YES;
            [sw addAction:[UIAction actionWithHandler:^(UIAction *a) {
                BOOL on = ((UISwitch *)a.sender).isOn;
                if ([key isEqualToString:@"hideCRXS"]) {
                    // Tắt / bật lại viên REC lơ lửng của Ghi âm XS (REC đã nằm trong khung cuộc gọi)
                    NSString *path = @"/var/mobile/Library/Preferences/com.htpn.crxs.plist";
                    NSMutableDictionary *d = [[NSDictionary dictionaryWithContentsOfFile:path] mutableCopy] ?: [NSMutableDictionary dictionary];
                    d[@"recBadge"] = @(!on);
                    [d writeToFile:path atomically:YES];
                    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFSTR("com.htpn.crxs.prefs"), NULL, NULL, true);
                    return;
                }
                CFPreferencesSetAppValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)@(on), CFSTR("com.tweak.quickdial.call"));
                CFPreferencesAppSynchronize(CFSTR("com.tweak.quickdial.call"));
                CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFSTR("com.tweak.quickdial/card-changed"), NULL, NULL, true);
            }] forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = sw;
            return cell;
        }
        case QDSecBlock: {
            UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
            cell.textLabel.text = @"Chặn cuộc gọi";
            cell.imageView.image = [UIImage systemImageNamed:@"hand.raised.fill"];
            cell.imageView.tintColor = UIColor.systemRedColor;
            CFPreferencesAppSynchronize(CFSTR("com.tweak.quickdial.block"));
            NSNumber *on = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("blockEnabled"), CFSTR("com.tweak.quickdial.block")));
            cell.detailTextLabel.text = on.boolValue ? @"Đang bật" : @"Tắt";
            cell.detailTextLabel.textColor = on.boolValue ? UIColor.systemRedColor : UIColor.secondaryLabelColor;
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
            return cell;
        }
        case QDSecBackup: {
            UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
            cell.textLabel.text = ip.row == 0 ? @"Sao lưu ngay" : @"Khôi phục…";
            cell.textLabel.textColor = UIColor.systemGreenColor;
            cell.imageView.image = [UIImage systemImageNamed:ip.row == 0 ? @"square.and.arrow.down" : @"arrow.counterclockwise"];
            cell.imageView.tintColor = UIColor.systemGreenColor;
            return cell;
        }
        case QDSecReset:
            if (ip.row < 2) {
                UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
                NSDictionary *sv = [NSUserDefaults.standardUserDefaults dictionaryForKey:@"savedSettings"];
                NSDate *d = sv[@"date"];
                if (ip.row == 0) {
                    cell.textLabel.text = @"Lưu cài đặt hiện tại";
                    cell.imageView.image = [UIImage systemImageNamed:@"square.and.arrow.down"];
                    cell.textLabel.textColor = cell.imageView.tintColor = UIColor.systemGreenColor;
                    cell.detailTextLabel.text = @"Ghi nhớ toàn bộ cài đặt (bàn phím, khung cuộc gọi, chặn số…)";
                } else {
                    cell.textLabel.text = @"Khôi phục cài đặt đã lưu";
                    cell.imageView.image = [UIImage systemImageNamed:@"arrow.uturn.backward"];
                    cell.textLabel.textColor = cell.imageView.tintColor = d ? UIColor.systemTealColor : UIColor.secondaryLabelColor;
                    cell.detailTextLabel.text = d ? [@"Đã lưu lúc " stringByAppendingString:[NSDateFormatter localizedStringFromDate:d dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterShortStyle]] : @"Chưa lưu lần nào";
                }
                cell.detailTextLabel.textColor = UIColor.secondaryLabelColor;
                return cell;
            }
            __attribute__((fallthrough));   // Đặt lại mặc định
        default: {
            UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
            cell.textLabel.text = @"Đặt lại mặc định";
            cell.textLabel.textColor = UIColor.systemRedColor;
            cell.textLabel.textAlignment = NSTextAlignmentCenter;
            return cell;
        }
    }
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (ip.section == QDSecLayout && ip.row == 9) {
        [self.navigationController pushViewController:[QDRecColorsVC new] animated:YES];
        return;
    }
    if (ip.section == QDSecHistory && ip.row == 2) {
        UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Xoá bản lưu lịch sử riêng?" message:@"Chỉ còn các cuộc gọi iOS đang giữ." preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
        [a addAction:[UIAlertAction actionWithTitle:@"Xoá" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) {
            QDArchiveClear();
            [[QDStore shared] reloadWithCompletion:nil];
        }]];
        [self presentViewController:a animated:YES completion:nil];
        return;
    }
    if (ip.section == QDSecTheme) {
        QDSettingSet(@"set.keyTheme", @(ip.row));
        [tv reloadSections:[NSIndexSet indexSetWithIndex:QDSecTheme] withRowAnimation:UITableViewRowAnimationNone];
    } else if (ip.section == QDSecCall && (ip.row == 32 || ip.row == 34)) {
        QDBGSettingsVC *b = [[QDBGSettingsVC alloc] initWithStyle:UITableViewStyleInsetGrouped];
        b.target = ip.row == 32 ? @"card" : @"panel";
        [self.navigationController pushViewController:b animated:YES];
    } else if (ip.section == QDSecCall && ip.row == 16) {
        CFPreferencesSetAppValue(CFSTR("cardX"), (__bridge CFNumberRef)@0, CFSTR("com.tweak.quickdial.call"));
        CFPreferencesAppSynchronize(CFSTR("com.tweak.quickdial.call"));
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFSTR("com.tweak.quickdial/card-preview"), NULL, NULL, true);
        [tv reloadSections:[NSIndexSet indexSetWithIndex:QDSecCall] withRowAnimation:UITableViewRowAnimationNone];
        QDFlash(self, @"Đã căn giữa khung. Khung mẫu hiện ở trên cùng để bạn xem.");
    } else if (ip.section == QDSecCall && ip.row == 13) {
        id ft = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("footerText"), CFSTR("com.tweak.quickdial.call")));
        NSString *cur = [ft isKindOfClass:NSString.class] ? ft : @"iPhone 14 Pro Max 1TB - iOS 16.5 Jailbreak";
        UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Dòng chữ cuối" message:@"Luôn hiện ở cuối phần thông tin khi mở rộng khung cuộc gọi. Để trống = ẩn." preferredStyle:UIAlertControllerStyleAlert];
        [a addTextFieldWithConfigurationHandler:^(UITextField *t) { t.text = cur; t.clearButtonMode = UITextFieldViewModeAlways; }];
        [a addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
        [a addAction:[UIAlertAction actionWithTitle:@"Mặc định" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
            CFPreferencesSetAppValue(CFSTR("footerText"), NULL, CFSTR("com.tweak.quickdial.call"));
            CFPreferencesAppSynchronize(CFSTR("com.tweak.quickdial.call"));
            CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFSTR("com.tweak.quickdial/card-changed"), NULL, NULL, true);
            [tv reloadRowsAtIndexPaths:@[ip] withRowAnimation:UITableViewRowAnimationNone];
        }]];
        [a addAction:[UIAlertAction actionWithTitle:@"Lưu" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
            NSString *v = a.textFields.firstObject.text ?: @"";
            CFPreferencesSetAppValue(CFSTR("footerText"), (__bridge CFStringRef)v, CFSTR("com.tweak.quickdial.call"));
            CFPreferencesAppSynchronize(CFSTR("com.tweak.quickdial.call"));
            CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFSTR("com.tweak.quickdial/card-changed"), NULL, NULL, true);
            [tv reloadRowsAtIndexPaths:@[ip] withRowAnimation:UITableViewRowAnimationNone];
        }]];
        [self presentViewController:a animated:YES completion:nil];
    } else if (ip.section == QDSecCall && ip.row == 12) {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFSTR("com.tweak.quickdial/card-preview"), NULL, NULL, true);
        QDFlash(self, @"Khung mẫu hiện ở trên cùng. Kéo các thanh để chỉnh, khung đổi ngay (tự tắt sau 6 giây không chỉnh).");
    } else if (ip.section == QDSecBlock) {
        BlockViewController *b = [BlockViewController new];
        if (self.navigationController) [self.navigationController pushViewController:b animated:YES];
        else {
            UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:b];
            b.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose target:self action:@selector(dismissBlock)];
            [self presentViewController:nav animated:YES completion:nil];
        }
    } else if (ip.section == QDSecStorage) {
        if (ip.row == 4) [self chooseDeleteRecordingsFrom:[tv cellForRowAtIndexPath:ip]];
        else if (ip.row == 5) [self pruneBackups];
    } else if (ip.section == QDSecBackup) {
        if (ip.row == 0) [self doBackupFrom:[tv cellForRowAtIndexPath:ip]];
        else [self chooseRestoreFrom:[tv cellForRowAtIndexPath:ip]];
    } else if (ip.section == QDSecReset) {
        if (ip.row == 0) { [self saveCurrentSettings]; [tv reloadData]; QDFlash(self, @"Đã lưu cài đặt hiện tại."); }
        else if (ip.row == 1) {
            if (![self restoreSavedSettings]) QDFlash(self, @"Chưa có cài đặt nào được lưu.");
            else { [tv reloadData]; QDFlash(self, @"Đã khôi phục cài đặt đã lưu."); }
        } else { QDSettingsReset(); [tv reloadData]; }
    }
}

// Lưu / khôi phục ảnh chụp toàn bộ cài đặt: set.* của app + khung cuộc gọi + chặn số
static NSArray<NSString *> *QDSharedDomains(void) { return @[@"com.tweak.quickdial.call", @"com.tweak.quickdial.block"]; }
static NSDictionary *QDDomainDump(NSString *dom) {
    CFStringRef d = (__bridge CFStringRef)dom;
    CFPreferencesAppSynchronize(d);
    NSArray *keys = CFBridgingRelease(CFPreferencesCopyKeyList(d, kCFPreferencesCurrentUser, kCFPreferencesAnyHost));
    if (!keys.count) return @{};
    return CFBridgingRelease(CFPreferencesCopyMultiple((__bridge CFArrayRef)keys, d, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)) ?: @{};
}
- (void)saveCurrentSettings {
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    NSMutableDictionary *app = [NSMutableDictionary dictionary];
    [ud.dictionaryRepresentation enumerateKeysAndObjectsUsingBlock:^(NSString *k, id v, BOOL *stop) { if ([k hasPrefix:@"set."]) app[k] = v; }];
    NSMutableDictionary *doms = [NSMutableDictionary dictionary];
    for (NSString *d in QDSharedDomains()) doms[d] = QDDomainDump(d);
    [ud setObject:@{@"date": [NSDate date], @"app": app, @"domains": doms} forKey:@"savedSettings"];
}
- (BOOL)restoreSavedSettings {
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    NSDictionary *sv = [ud dictionaryForKey:@"savedSettings"];
    if (!sv) return NO;
    for (NSString *k in ud.dictionaryRepresentation.allKeys) if ([k hasPrefix:@"set."]) [ud removeObjectForKey:k];
    [sv[@"app"] enumerateKeysAndObjectsUsingBlock:^(NSString *k, id v, BOOL *stop) { [ud setObject:v forKey:k]; }];
    [sv[@"domains"] enumerateKeysAndObjectsUsingBlock:^(NSString *dom, NSDictionary *vals, BOOL *stop) {
        CFStringRef d = (__bridge CFStringRef)dom;
        NSArray *old = CFBridgingRelease(CFPreferencesCopyKeyList(d, kCFPreferencesCurrentUser, kCFPreferencesAnyHost));
        for (NSString *k in old) CFPreferencesSetAppValue((__bridge CFStringRef)k, NULL, d);
        [vals enumerateKeysAndObjectsUsingBlock:^(NSString *k, id v, BOOL *s2) { CFPreferencesSetAppValue((__bridge CFStringRef)k, (__bridge CFPropertyListRef)v, d); }];
        CFPreferencesAppSynchronize(d);
    }];
    CFNotificationCenterRef c = CFNotificationCenterGetDarwinNotifyCenter();
    CFNotificationCenterPostNotification(c, CFSTR("com.tweak.quickdial/card-changed"), NULL, NULL, true);
    CFNotificationCenterPostNotification(c, CFSTR("com.tweak.quickdial/block-changed"), NULL, NULL, true);
    [NSNotificationCenter.defaultCenter postNotificationName:QDSettingsChangedNotification object:nil];
    return YES;
}

// Thanh kéo lưu vào com.tweak.quickdial.call, kéo tới đâu khung mẫu đổi theo tới đó
#pragma mark Khung gọi: nút trái, cử chỉ, thông tin, màu nền

static NSNumber *qdCallVal(NSString *k) {
    CFPreferencesAppSynchronize(CFSTR("com.tweak.quickdial.call"));
    return CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)k, CFSTR("com.tweak.quickdial.call")));
}
static void qdCallSet(NSString *k, id v, BOOL preview) {
    CFPreferencesSetAppValue((__bridge CFStringRef)k, (__bridge CFPropertyListRef)v, CFSTR("com.tweak.quickdial.call"));
    CFPreferencesAppSynchronize(CFSTR("com.tweak.quickdial.call"));
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
        preview ? CFSTR("com.tweak.quickdial/card-preview") : CFSTR("com.tweak.quickdial/card-changed"), NULL, NULL, true);
}
- (UITableViewCell *)callMenu:(NSString *)title key:(NSString *)key options:(NSArray<NSString *> *)opts def:(NSInteger)d {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.textLabel.text = title;
    NSNumber *v = qdCallVal(key);
    NSInteger cur = v ? MAX(0, MIN((NSInteger)opts.count - 1, v.integerValue)) : d;
    NSMutableArray *items = [NSMutableArray array];
    for (NSInteger k = 0; k < (NSInteger)opts.count; k++) {
        UIAction *a = [UIAction actionWithTitle:opts[k] image:nil identifier:nil handler:^(UIAction *x) {
            qdCallSet(key, @(k), YES);
            [self.tableView reloadData];
        }];
        a.state = k == cur ? UIMenuElementStateOn : UIMenuElementStateOff;
        [items addObject:a];
    }
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:[opts[cur] stringByAppendingString:@" ▾"] forState:UIControlStateNormal];
    b.tintColor = UIColor.systemGreenColor;
    b.menu = [UIMenu menuWithTitle:title children:items];
    b.showsMenuAsPrimaryAction = YES;
    [b sizeToFit];
    cell.accessoryView = b;
    return cell;
}
- (UITableViewCell *)callToggle:(NSString *)title sub:(NSString *)sub key:(NSString *)key def:(BOOL)d {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.textLabel.text = title;
    cell.detailTextLabel.text = sub;
    cell.detailTextLabel.textColor = UIColor.secondaryLabelColor;
    UISwitch *sw = [UISwitch new];
    sw.onTintColor = UIColor.systemGreenColor;
    NSNumber *v = qdCallVal(key);
    sw.on = v ? v.boolValue : d;
    [sw addAction:[UIAction actionWithHandler:^(UIAction *a) { qdCallSet(key, @(((UISwitch *)a.sender).isOn), YES); }] forControlEvents:UIControlEventValueChanged];
    cell.accessoryView = sw;
    return cell;
}
- (UITableViewCell *)callExtraCell:(NSInteger)row {
    NSArray *gest = @[@"Không", @"Loa ngoài", @"Tắt mic", @"Khung 8 icon", @"Bàn phím số", @"Giữ máy"];
    switch (row) {
        case 23: return [self callMenu:@"Nút tròn bên trái" key:@"leftAction" options:@[@"Loa ngoài", @"Tắt mic", @"Bàn phím số", @"Giữ máy", @"Nhắn tin"] def:0];
        case 24: return [self callMenu:@"Vuốt phải" key:@"swipeR" options:gest def:1];
        case 25: return [self callMenu:@"Vuốt trái" key:@"swipeL" options:gest def:2];
        case 26: return [self callMenu:@"Vuốt xuống" key:@"swipeD" options:gest def:3];
        case 27: return [self callToggle:@"Hiện thông tin cuộc gọi" sub:@"Nhà mạng · số lần gọi · ghi chú" key:@"infoShow" def:YES];
        case 28: return [self callMenu:@"Vị trí thông tin" key:@"infoPos" options:@[@"Khung thu nhỏ", @"Khung mở ra"] def:0];
        case 29: return [self callToggle:@"Ảnh đại diện" sub:@"Ảnh danh bạ, không có thì chữ cái đầu" key:@"avatar" def:YES];
        case 30: return [self callToggle:@"Cảnh báo số rác" sub:@"Trùng đầu số chặn: viền đỏ · số quốc tế: nhắc cam" key:@"spamWarn" def:YES];
        case 31: return [self callToggle:@"Thời lượng có màu" sub:@"< 1 phút xanh · > 5 phút cam · > 15 phút đỏ" key:@"durColor" def:YES];
        case 32: case 34: {
            UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
            cell.textLabel.text = row == 32 ? @"Nền khung thu nhỏ" : @"Nền khung mở thêm";
            cell.detailTextLabel.text = @"Màu · chuyển màu · ảnh";
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
            return cell;
        }
        case 33: return [self callSlider:@"Độ đậm màu nền (%)" key:@"cardBgAlpha" def:97 min:30 max:100];
        case 35: return [self callMenu:@"Kiểu icon khung mở thêm" key:@"iconShape" options:@[@"Chữ nhật", @"Tròn"] def:0];
        case 36: return [self callSlider:@"Bo góc khung mở thêm" key:@"panelRadius" def:26 min:0 max:100];
        case 37: return [self callToggle:@"Khung (viền) quanh icon" sub:@"Tắt để chỉ còn icon + chữ màu" key:@"iconBorder" def:YES];
        case 38: return [self callMenu:@"Số dòng icon" key:@"iconRows" options:@[@"2 dòng", @"1 dòng"] def:0];
        case 42: return [self callSlider:@"Độ cao nút tai gấu" key:@"earY" def:3 min:-20 max:30];
        case 41: return [self callToggle:@"Nút tai gấu Zalo · Lưu DB" sub:@"2 nút tròn chéo ở 2 góc trên khung khi đang gọi" key:@"ears" def:YES];
        case 40: return [self callMenu:@"Khi vuốt ẩn khung" key:@"miniStyle" options:@[@"Gộp vào đảo (chạm đảo để mở)", @"Nút tròn xanh"] def:0];
        case 39: return [self callSlider:@"Chiều ngang khung mở thêm (%)" key:@"panelWidth" def:(qdCallVal(@"cardWidth") ? qdCallVal(@"cardWidth").doubleValue : 100) min:40 max:100];
        default: return [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    }
}
- (UIColor *)colorFromHex:(NSString *)hx {
    unsigned v = 0; [[NSScanner scannerWithString:[hx substringFromIndex:1]] scanHexInt:&v];
    return [UIColor colorWithRed:((v >> 16) & 255) / 255.0 green:((v >> 8) & 255) / 255.0 blue:(v & 255) / 255.0 alpha:1];
}
- (void)pickCardColor {
    UIColorPickerViewController *cp = [UIColorPickerViewController new];
    cp.delegate = self;
    cp.supportsAlpha = NO;
    cp.title = @"Màu nền khung gọi";
    NSString *hx = (NSString *)qdCallVal(@"cardBg");
    cp.selectedColor = [hx isKindOfClass:NSString.class] ? [self colorFromHex:hx] : [UIColor colorWithRed:0.19 green:0.19 blue:0.2 alpha:1];
    [self presentViewController:cp animated:YES completion:nil];
}
- (void)saveCardColor:(UIColor *)c {
    CGFloat r = 0, g = 0, b = 0, a = 0;
    [c getRed:&r green:&g blue:&b alpha:&a];
    NSString *hx = [NSString stringWithFormat:@"#%02X%02X%02X", (int)lround(MAX(0, MIN(1, r)) * 255), (int)lround(MAX(0, MIN(1, g)) * 255), (int)lround(MAX(0, MIN(1, b)) * 255)];
    qdCallSet(@"cardBg", hx, YES);
}
- (void)colorPickerViewControllerDidSelectColor:(UIColorPickerViewController *)vc { [self saveCardColor:vc.selectedColor]; }
- (void)colorPickerViewControllerDidFinish:(UIColorPickerViewController *)vc { [self saveCardColor:vc.selectedColor]; [self.tableView reloadData]; }

- (UITableViewCell *)callSlider:(NSString *)title key:(NSString *)key def:(double)def min:(double)lo max:(double)hi {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    CFPreferencesAppSynchronize(CFSTR("com.tweak.quickdial.call"));
    NSNumber *v = CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)key, CFSTR("com.tweak.quickdial.call")));
    double cur = [v respondsToSelector:@selector(doubleValue)] ? v.doubleValue : def;
    UILabel *t = [UILabel new];
    t.font = [UIFont systemFontOfSize:15];
    t.text = [NSString stringWithFormat:@"%@: %.0f", title, cur];
    UISlider *sl = [UISlider new];
    sl.minimumValue = lo; sl.maximumValue = hi; sl.value = cur;
    sl.minimumTrackTintColor = UIColor.systemGreenColor;
    __block NSInteger last = lround(cur);
    [sl addAction:[UIAction actionWithHandler:^(UIAction *a) {
        NSInteger x = lround(((UISlider *)a.sender).value);
        t.text = [NSString stringWithFormat:@"%@: %ld", title, (long)x];
        if (x == last) return;
        last = x;
        CFPreferencesSetAppValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)@(x), CFSTR("com.tweak.quickdial.call"));
        CFPreferencesAppSynchronize(CFSTR("com.tweak.quickdial.call"));
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFSTR("com.tweak.quickdial/card-changed"), NULL, NULL, true);
    }] forControlEvents:UIControlEventValueChanged];
    UIStackView *st = [[UIStackView alloc] initWithArrangedSubviews:@[t, sl]];
    st.axis = UILayoutConstraintAxisVertical;
    st.spacing = 6;
    st.translatesAutoresizingMaskIntoConstraints = NO;
    [cell.contentView addSubview:st];
    [NSLayoutConstraint activateConstraints:@[
        [st.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:10],
        [st.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-10],
        [st.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:16],
        [st.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor constant:-16],
    ]];
    return cell;
}

- (void)dismissBlock { [self dismissViewControllerAnimated:YES completion:nil]; }

#pragma mark - Dung lượng

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self measureStorage];
    [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:QDSecBlock] withRowAnimation:UITableViewRowAnimationNone];
}

- (void)measureStorage {
    QDStorageMeasure(^(QDStorageInfo *info) {
        self.storage = info;
        if (self.isViewLoaded)
            [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:QDSecStorage] withRowAnimation:UITableViewRowAnimationNone];
    });
}

- (void)chooseDeleteRecordingsFrom:(UIView *)source {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Xoá ghi âm cũ"
        message:@"Bản đã gắn ★ trong Ghi âm XS luôn được giữ lại." preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSNumber *d in @[@30, @60, @90, @180, @365]) {
        NSUInteger n = 0; unsigned long long b = 0;
        QDStoragePreviewOldRecordings(d.integerValue, &n, &b);
        NSString *t = n ? [NSString stringWithFormat:@"Cũ hơn %@ ngày — %lu bản, %@", d, (unsigned long)n, QDBytesText(b)]
                        : [NSString stringWithFormat:@"Cũ hơn %@ ngày — không có", d];
        UIAlertAction *a = [UIAlertAction actionWithTitle:t style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) {
            [self confirmDeleteRecordings:d.integerValue count:n bytes:b];
        }];
        a.enabled = n > 0;
        [sheet addAction:a];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = source ?: self.view;
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)confirmDeleteRecordings:(NSInteger)days count:(NSUInteger)n bytes:(unsigned long long)b {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Xoá vĩnh viễn?"
        message:[NSString stringWithFormat:@"%lu bản ghi âm cũ hơn %ld ngày (%@). Không khôi phục lại được.", (unsigned long)n, (long)days, QDBytesText(b)]
        preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"Xoá" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) {
        unsigned long long freed = 0;
        NSUInteger removed = QDStorageDeleteOldRecordings(days, &freed);
        [self measureStorage];
        [self alert:@"Đã xoá" msg:[NSString stringWithFormat:@"%lu bản ghi âm, giải phóng %@.", (unsigned long)removed, QDBytesText(freed)]];
    }]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)pruneBackups {
    unsigned long long freed = 0;
    NSUInteger removed = QDStoragePruneBackups(3, &freed);
    [self measureStorage];
    [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:QDSecBackup] withRowAnimation:UITableViewRowAnimationNone];
    [self alert:removed ? @"Đã xoá" : @"Không có gì để xoá"
            msg:removed ? [NSString stringWithFormat:@"%lu bản sao lưu cũ (%@). Giữ lại 3 bản mới nhất.", (unsigned long)removed, QDBytesText(freed)]
                        : @"Hiện có không quá 3 bản sao lưu."];
}

#pragma mark - Sao lưu / khôi phục

- (void)alert:(NSString *)title msg:(NSString *)msg {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:msg preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)doBackupFrom:(UIView *)source {
    NSString *err = nil;
    NSString *path = QDBackupCreate(&err);
    [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:QDSecBackup] withRowAnimation:UITableViewRowAnimationNone];
    if (!path) { [self alert:@"Sao lưu lỗi" msg:err]; return; }
    [self measureStorage];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Đã sao lưu"
        message:[NSString stringWithFormat:@"%@\n\n%@", QDBackupDescribe(path), path] preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"Gửi / lưu file ra ngoài…" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        UIActivityViewController *av = [[UIActivityViewController alloc] initWithActivityItems:@[[NSURL fileURLWithPath:path]] applicationActivities:nil];
        av.popoverPresentationController.sourceView = source ?: self.view;
        [self presentViewController:av animated:YES completion:nil];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Xong" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)chooseRestoreFrom:(UIView *)source {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Khôi phục từ bản sao lưu"
        message:@"Cài đặt hiện tại sẽ được thay bằng bản bạn chọn." preferredStyle:UIAlertControllerStyleActionSheet];
    NSArray *list = QDBackupList();
    for (NSUInteger i = 0; i < MIN(list.count, (NSUInteger)6); i++) {
        NSString *p = list[i];
        [sheet addAction:[UIAlertAction actionWithTitle:QDBackupDescribe(p) style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
            [self confirmRestore:p];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"Chọn file khác (Tệp)…" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        UIDocumentPickerViewController *pk = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypePropertyList, UTTypeData] asCopy:YES];
        pk.delegate = self;
        [self presentViewController:pk animated:YES completion:nil];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = source ?: self.view;
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)confirmRestore:(NSString *)path {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Khôi phục?"
        message:QDBackupDescribe(path) preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"Khôi phục" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) {
        NSString *msg = nil;
        BOOL ok = QDBackupRestore(path, &msg);
        [self.tableView reloadData];
        [self alert:ok ? @"Xong" : @"Không khôi phục được" msg:msg];
    }]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)c didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *u = urls.firstObject;
    if (!u) return;
    BOOL scoped = [u startAccessingSecurityScopedResource];
    NSString *tmp = [NSTemporaryDirectory() stringByAppendingPathComponent:@"restore.plist"];
    [NSFileManager.defaultManager removeItemAtPath:tmp error:nil];
    [NSFileManager.defaultManager copyItemAtURL:u toURL:[NSURL fileURLWithPath:tmp] error:nil];
    if (scoped) [u stopAccessingSecurityScopedResource];
    dispatch_async(dispatch_get_main_queue(), ^{ [self confirmRestore:tmp]; });
}


@end


#pragma mark - Trang chính kiểu CopyHTPN

@implementation QDSettingsHome {
    NSArray<NSArray *> *_items;   // tên, icon, màu hex, các mục (NSIndexSet) / nil = chặn cuộc gọi
}

- (instancetype)init {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        self.title = @"Cài đặt";
        NSMutableIndexSet *keys = [NSMutableIndexSet indexSet];
        [keys addIndex:QDSecTheme]; [keys addIndex:QDSecKeys]; [keys addIndex:QDSecFonts];
        NSMutableIndexSet *rec = [NSMutableIndexSet indexSet];
        [rec addIndex:QDSecChips]; [rec addIndex:QDSecColors]; [rec addIndex:QDSecSearch];
        NSMutableIndexSet *hist = [NSMutableIndexSet indexSet];
        [hist addIndex:QDSecHistory]; [hist addIndex:QDSecStorage];
        NSMutableIndexSet *bak = [NSMutableIndexSet indexSet];
        [bak addIndex:QDSecBackup]; [bak addIndex:QDSecReset];
        _items = @[
            @[@"Khung cuộc gọi", @"phone.bubble.left.fill", @0x34C759, [NSIndexSet indexSetWithIndex:QDSecCall]],
            @[@"Chặn cuộc gọi", @"hand.raised.fill", @0xFF3B30, NSNull.null],
            @[@"Chọn SIM khi gọi", @"simcard.2.fill", @0x2DD4BF, @"sim"],
            @[@"Bàn phím & bộ phím", @"circle.grid.3x3.fill", @0xAF52DE, keys],
            @[@"Số gần đây & tìm kiếm", @"clock.fill", @0xFF9500, rec],
            @[@"Bố cục & thanh tab dưới", @"rectangle.3.group.fill", @0x007AFF, [NSIndexSet indexSetWithIndex:QDSecLayout]],
            @[@"Lịch sử & dung lượng", @"internaldrive.fill", @0x5AC8FA, hist],
            @[@"Sao lưu & dữ liệu", @"externaldrive.fill.badge.timemachine", @0x64D2FF, bak],
            @[@"Nền ứng dụng", @"paintpalette.fill", @0xFF2D55, @"bg"],
        ];
    }
    return self;
}

static UIColor *qdHex(NSInteger h) { return [UIColor colorWithRed:((h >> 16) & 255) / 255.0 green:((h >> 8) & 255) / 255.0 blue:(h & 255) / 255.0 alpha:1]; }

- (void)viewDidLoad {
    [super viewDidLoad];
    QDApplyAppBackground(self);
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.tableView.tableHeaderView = [self banner];
}

- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; [self.tableView reloadData]; }

- (UIView *)banner {
    CGFloat W = UIScreen.mainScreen.bounds.size.width;
    UIView *wrap = [[UIView alloc] initWithFrame:CGRectMake(0, 0, W, 166)];
    UIView *b = [[UIView alloc] initWithFrame:CGRectMake(16, 12, W - 32, 146)];
    b.layer.cornerRadius = 18; b.layer.cornerCurve = kCACornerCurveContinuous; b.clipsToBounds = YES;
    CAGradientLayer *g = [CAGradientLayer layer];
    g.frame = b.bounds;
    g.colors = @[(id)qdHex(0x2A1FD6).CGColor, (id)qdHex(0x4B2BE0).CGColor, (id)qdHex(0x00B3A6).CGColor];
    g.startPoint = CGPointMake(0, 0); g.endPoint = CGPointMake(1, 1);
    [b.layer addSublayer:g];
    UIView *ic = [[UIView alloc] initWithFrame:CGRectMake(16, 18, 64, 64)];
    ic.backgroundColor = qdHex(0x34C759); ic.layer.cornerRadius = 15; ic.layer.cornerCurve = kCACornerCurveContinuous;
    UIImageView *iv = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"phone.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:30 weight:UIImageSymbolWeightSemibold]]];
    iv.tintColor = UIColor.whiteColor; iv.center = CGPointMake(32, 32);
    [ic addSubview:iv];
    UIImage *appIcon = [UIImage imageNamed:@"AppIcon60x60"];
    if (appIcon) { UIImageView *ai = [[UIImageView alloc] initWithImage:appIcon]; ai.frame = ic.bounds; ai.layer.cornerRadius = 15; ai.clipsToBounds = YES; [ic addSubview:ai]; }
    [b addSubview:ic];
    UILabel *t = [[UILabel alloc] initWithFrame:CGRectMake(92, 20, W - 32 - 104, 36)];
    t.text = @"Phone Magic"; t.font = [UIFont systemFontOfSize:30 weight:UIFontWeightHeavy]; t.textColor = UIColor.whiteColor;
    t.adjustsFontSizeToFitWidth = YES;
    [b addSubview:t];
    UILabel *st = [[UILabel alloc] initWithFrame:CGRectMake(92, 56, W - 32 - 104, 36)];
    st.text = @"Bàn phím · Gần đây · Khung gọi · Chặn số"; st.numberOfLines = 2;
    st.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium]; st.textColor = [UIColor colorWithWhite:1 alpha:0.85];
    [b addSubview:st];
    UILabel *dv = [[UILabel alloc] initWithFrame:CGRectMake(16, 112, W - 64, 20)];
    NSString *ver = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"";
    dv.text = [NSString stringWithFormat:@"%@ · iOS %@ · v%@", UIDevice.currentDevice.model, UIDevice.currentDevice.systemVersion, ver];
    dv.font = [UIFont monospacedSystemFontOfSize:13 weight:UIFontWeightRegular]; dv.textColor = [UIColor colorWithWhite:1 alpha:0.8];
    [b addSubview:dv];
    [wrap addSubview:b];
    return wrap;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return 3; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return s == 0 ? 2 : (s == 1 ? _items.count : 2); }
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s { return s == 1 ? @"Tính năng" : (s == 2 ? @"Thông tin" : nil); }

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    if (ip.section == 0 && ip.row == 1) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.textLabel.text = @"Mở app vào";
        NSArray *names = @[@"Bàn phím", @"Gần đây", @"Danh bạ", @"Cài đặt", @"Tab lần trước"];
        NSInteger cur = MAX(0, MIN(4, [NSUserDefaults.standardUserDefaults integerForKey:@"set.startTab"]));
        NSMutableArray *items = [NSMutableArray array];
        for (NSInteger k = 0; k < 5; k++) {
            UIAction *a = [UIAction actionWithTitle:names[k] image:nil identifier:nil handler:^(UIAction *x) {
                [NSUserDefaults.standardUserDefaults setInteger:k forKey:@"set.startTab"];
                [tv reloadData];
            }];
            a.state = k == cur ? UIMenuElementStateOn : UIMenuElementStateOff;
            [items addObject:a];
        }
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        [b setTitle:[names[cur] stringByAppendingString:@" ▾"] forState:UIControlStateNormal];
        b.tintColor = UIColor.systemGreenColor;
        b.menu = [UIMenu menuWithTitle:@"Mở app vào" children:items];
        b.showsMenuAsPrimaryAction = YES;
        [b sizeToFit];
        cell.accessoryView = b;
        return cell;
    }
    if (ip.section == 0) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.textLabel.text = @"Bật / Tắt khung cuộc gọi Phone Magic";
        UISwitch *sw = [UISwitch new]; sw.onTintColor = UIColor.systemGreenColor;
        CFPreferencesAppSynchronize(CFSTR("com.tweak.quickdial.call"));
        NSNumber *v = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("card"), CFSTR("com.tweak.quickdial.call")));
        sw.on = v ? v.boolValue : YES;
        [sw addAction:[UIAction actionWithHandler:^(UIAction *a) {
            CFPreferencesSetAppValue(CFSTR("card"), (__bridge CFPropertyListRef)@(((UISwitch *)a.sender).isOn), CFSTR("com.tweak.quickdial.call"));
            CFPreferencesAppSynchronize(CFSTR("com.tweak.quickdial.call"));
            CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFSTR("com.tweak.quickdial/card-changed"), NULL, NULL, true);
        }] forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = sw;
        return cell;
    }
    if (ip.section == 2) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        if (ip.row == 0) {
            cell.textLabel.text = @"Phiên bản";
            cell.detailTextLabel.text = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
        } else {
            cell.textLabel.text = @"Thiết bị";
            cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ · iOS %@", UIDevice.currentDevice.model, UIDevice.currentDevice.systemVersion];
        }
        return cell;
    }
    NSArray *it = _items[ip.row];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    cell.textLabel.text = it[0];
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(30, 30)];
    UIImage *sym = [[UIImage systemImageNamed:it[1] withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightSemibold]] imageWithTintColor:UIColor.whiteColor renderingMode:UIImageRenderingModeAlwaysOriginal];
    cell.imageView.image = [r imageWithActions:^(UIGraphicsImageRendererContext *c) {
        [qdHex([it[2] integerValue]) setFill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, 30, 30) cornerRadius:7] fill];
        CGSize z = sym.size;
        [sym drawInRect:CGRectMake((30 - z.width) / 2, (30 - z.height) / 2, z.width, z.height)];
    }];
    if (it[3] == NSNull.null) {
        CFPreferencesAppSynchronize(CFSTR("com.tweak.quickdial.block"));
        NSNumber *on = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("blockEnabled"), CFSTR("com.tweak.quickdial.block")));
        cell.detailTextLabel.text = on.boolValue ? @"Đang bật" : @"Tắt";
    }
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (ip.section != 1) return;
    NSArray *it = _items[ip.row];
    UIViewController *vc;
    if ([it[3] isEqual:@"sim"]) {
        vc = [QDSimSettingsVC new];
    } else if ([it[3] isEqual:@"bg"]) {
        QDBGSettingsVC *b = [[QDBGSettingsVC alloc] initWithStyle:UITableViewStyleInsetGrouped];
        b.target = @"app";
        vc = b;
    } else if (it[3] == NSNull.null) vc = [BlockViewController new];
    else {
        SettingsViewController *s = [SettingsViewController new];
        s.onlySections = it[3];
        s.title = it[0];
        vc = s;
    }
    [self.navigationController pushViewController:vc animated:YES];
}
@end

#pragma mark - Cài đặt nền (app / khung thu nhỏ / khung mở thêm)

@interface QDBGSettingsVC () <UIColorPickerViewControllerDelegate, UIImagePickerControllerDelegate, UINavigationControllerDelegate>
@property (nonatomic, copy) NSString *editingKey;
@property (nonatomic, strong) QDBGView *preview;
@end

@implementation QDBGSettingsVC
- (BOOL)isApp { return [self.target isEqualToString:@"app"]; }
- (NSString *)k:(NSString *)name {
    if ([self isApp]) return [@"set.appBg" stringByAppendingString:name];          // set.appBgMode / 1 / 2 / Dim
    if ([self.target isEqualToString:@"card"] && [name isEqualToString:@"1"]) return @"cardBg";   // tương thích bản cũ
    return [NSString stringWithFormat:@"%@Bg%@", self.target, name];
}
- (id)get:(NSString *)name {
    NSString *key = [self k:name];
    if ([self isApp]) return [NSUserDefaults.standardUserDefaults objectForKey:key];
    CFPreferencesAppSynchronize(CFSTR("com.tweak.quickdial.call"));
    return CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)key, CFSTR("com.tweak.quickdial.call")));
}
- (void)set:(NSString *)name value:(id)v {
    NSString *key = [self k:name];
    if ([self isApp]) {
        if (v) [NSUserDefaults.standardUserDefaults setObject:v forKey:key]; else [NSUserDefaults.standardUserDefaults removeObjectForKey:key];
        [NSNotificationCenter.defaultCenter postNotificationName:QDSettingsChangedNotification object:nil];
    } else {
        CFPreferencesSetAppValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)v, CFSTR("com.tweak.quickdial.call"));
        CFPreferencesAppSynchronize(CFSTR("com.tweak.quickdial.call"));
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFSTR("com.tweak.quickdial/card-preview"), NULL, NULL, true);
    }
    [self updatePreview];
    [self.tableView reloadData];
}
- (NSArray *)modeNames {
    NSMutableArray *a = [QDBGModeNames() mutableCopy];
    if ([self.target isEqualToString:@"panel"]) [a addObject:@"Giống khung thu nhỏ"];
    if (![self isApp]) a[0] = @"Theo giao diện";
    return a;
}
- (NSInteger)mode {
    id v = [self get:@"Mode"];
    if (!v) {
        if ([self.target isEqualToString:@"panel"]) return 6;
        if ([self.target isEqualToString:@"card"] && [[self get:@"1"] isKindOfClass:NSString.class]) return 1;
        return 0;
    }
    return [v integerValue];
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = [self isApp] ? @"Nền ứng dụng" : ([self.target isEqualToString:@"card"] ? @"Nền khung thu nhỏ" : @"Nền khung mở thêm");
    UIView *hd = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 150)];
    QDBGView *pv = [[QDBGView alloc] initWithFrame:CGRectMake(16, 12, self.view.bounds.size.width - 32, 126)];
    pv.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    pv.layer.cornerRadius = 20; pv.layer.borderWidth = 1; pv.layer.borderColor = UIColor.separatorColor.CGColor;
    UILabel *l = [[UILabel alloc] initWithFrame:pv.bounds];
    l.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    l.text = @"Xem trước"; l.textAlignment = NSTextAlignmentCenter; l.textColor = [UIColor colorWithWhite:1 alpha:0.85];
    l.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    [hd addSubview:pv]; [hd addSubview:l]; l.frame = pv.frame;
    self.preview = pv;
    self.tableView.tableHeaderView = hd;
    [self updatePreview];
    QDApplyAppBackground(self);
}
- (void)updatePreview {
    NSInteger m = [self mode];
    NSString *save = self.target;
    if (m == 6) self.target = @"card", m = [self mode];
    QDBGView *pv = self.preview;
    pv.mode = m == 0 ? QDBGSolid : m;
    pv.color1 = m == 0 ? ([self isApp] ? UIColor.blackColor : [UIColor colorWithRed:0.19 green:0.19 blue:0.2 alpha:1]) : QDBGColorFromHex([self get:@"1"], nil);
    pv.color2 = QDBGColorFromHex([self get:@"2"], nil);
    id d = [self get:@"Dim"];
    pv.dim = d ? [d doubleValue] / 100.0 : ([self isApp] ? 0.45 : 0.4);
    id a = [self isApp] ? nil : [self get:@"Alpha"];
    pv.opacity = a ? [a doubleValue] / 100.0 : 1;
    pv.image = m == QDBGImage ? [UIImage imageWithContentsOfFile:QDBGImagePath(self.target)] : nil;
    self.target = save;
    [pv refresh];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return 1; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return [self isApp] ? 6 : 7; }
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    return @"Màu 1, Màu 2 dùng cho Một màu / Chuyển màu / Quầng sáng (2 đốm). Ảnh nền: chọn từ Thư viện ảnh, chỉnh Độ tối để chữ dễ đọc.";
}
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    NSInteger m = [self mode];
    switch (ip.row) {
        case 0: {
            cell.textLabel.text = @"Kiểu nền";
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            NSArray *names = [self modeNames];
            NSMutableArray *items = [NSMutableArray array];
            for (NSInteger k = 0; k < (NSInteger)names.count; k++) {
                UIAction *a = [UIAction actionWithTitle:names[k] image:nil identifier:nil handler:^(UIAction *x) { [self set:@"Mode" value:@(k)]; }];
                a.state = k == m ? UIMenuElementStateOn : UIMenuElementStateOff;
                [items addObject:a];
            }
            UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
            [b setTitle:[names[MIN(m, (NSInteger)names.count - 1)] stringByAppendingString:@" ▾"] forState:UIControlStateNormal];
            b.tintColor = UIColor.systemGreenColor;
            b.menu = [UIMenu menuWithTitle:@"Kiểu nền" children:items];
            b.showsMenuAsPrimaryAction = YES;
            [b sizeToFit];
            cell.accessoryView = b;
            break;
        }
        case 1: case 2: {
            NSString *n = ip.row == 1 ? @"1" : @"2";
            cell.textLabel.text = ip.row == 1 ? @"Màu 1" : @"Màu 2";
            NSString *hx = [self get:n];
            cell.detailTextLabel.text = [hx isKindOfClass:NSString.class] ? hx : @"Mặc định";
            UIView *sw = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 26, 26)];
            sw.layer.cornerRadius = 13; sw.layer.borderWidth = 1; sw.layer.borderColor = UIColor.separatorColor.CGColor;
            sw.backgroundColor = QDBGColorFromHex(hx, ip.row == 1 ? [UIColor colorWithRed:0.16 green:0.08 blue:0.27 alpha:1] : [UIColor colorWithRed:0.04 green:0.23 blue:0.23 alpha:1]);
            cell.accessoryView = sw;
            break;
        }
        case 3:
            cell.textLabel.text = @"Chọn ảnh nền từ Thư viện";
            cell.textLabel.textColor = UIColor.systemBlueColor;
            cell.detailTextLabel.text = [NSFileManager.defaultManager fileExistsAtPath:QDBGImagePath(self.target)] ? @"Đã có ảnh" : nil;
            break;
        case 4: case 5: {
            BOOL dimRow = ip.row == 4;
            if (!dimRow && [self isApp]) {
                cell.textLabel.text = @"Dùng lại nền mặc định";
                cell.textLabel.textColor = UIColor.systemRedColor;
                break;
            }
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            cell.textLabel.text = dimRow ? @"Độ tối ảnh" : @"Độ đậm nền";
            UISlider *sl = [[UISlider alloc] initWithFrame:CGRectMake(0, 0, 170, 30)];
            sl.minimumValue = dimRow ? 0 : 30; sl.maximumValue = dimRow ? 90 : 100;
            id v = [self get:dimRow ? @"Dim" : @"Alpha"];
            sl.value = v ? [v floatValue] : (dimRow ? ([self isApp] ? 45 : 40) : 97);
            sl.minimumTrackTintColor = UIColor.systemGreenColor;
            [sl addAction:[UIAction actionWithHandler:^(UIAction *a) {
                [self set:dimRow ? @"Dim" : @"Alpha" value:@(round(((UISlider *)a.sender).value))];
            }] forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside];
            cell.accessoryView = sl;
            break;
        }
        default:
            cell.textLabel.text = @"Dùng lại nền mặc định";
            cell.textLabel.textColor = UIColor.systemRedColor;
            break;
    }
    return cell;
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (ip.row == 1 || ip.row == 2) {
        self.editingKey = ip.row == 1 ? @"1" : @"2";
        UIColorPickerViewController *cp = [UIColorPickerViewController new];
        cp.delegate = self; cp.supportsAlpha = NO;
        cp.selectedColor = QDBGColorFromHex([self get:self.editingKey], UIColor.systemPurpleColor);
        [self presentViewController:cp animated:YES completion:nil];
    } else if (ip.row == 3) {
        UIImagePickerController *ipc = [UIImagePickerController new];
        ipc.sourceType = UIImagePickerControllerSourceTypePhotoLibrary;
        ipc.delegate = self;
        [self presentViewController:ipc animated:YES completion:nil];
    } else if ((ip.row == 5 && [self isApp]) || ip.row == 6) {
        for (NSString *n in @[@"Mode", @"1", @"2", @"Dim", @"Alpha"]) {
            NSString *key = [self k:n];
            if ([self isApp]) [NSUserDefaults.standardUserDefaults removeObjectForKey:key];
            else CFPreferencesSetAppValue((__bridge CFStringRef)key, NULL, CFSTR("com.tweak.quickdial.call"));
        }
        [self set:@"Mode" value:@0];
    }
}
- (void)colorPickerViewControllerDidSelectColor:(UIColorPickerViewController *)vc { [self set:self.editingKey value:QDBGHexFromColor(vc.selectedColor)]; }
- (void)colorPickerViewControllerDidFinish:(UIColorPickerViewController *)vc { [self set:self.editingKey value:QDBGHexFromColor(vc.selectedColor)]; }
- (void)imagePickerController:(UIImagePickerController *)picker didFinishPickingMediaWithInfo:(NSDictionary *)info {
    UIImage *im = info[UIImagePickerControllerOriginalImage];
    [picker dismissViewControllerAnimated:YES completion:nil];
    if (!im) return;
    CGFloat maxS = 1400, sc = MIN(1, maxS / MAX(im.size.width, im.size.height));
    CGSize sz = CGSizeMake(round(im.size.width * sc), round(im.size.height * sc));
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:sz];
    UIImage *small = [r imageWithActions:^(UIGraphicsImageRendererContext *c) { [im drawInRect:CGRectMake(0, 0, sz.width, sz.height)]; }];
    NSString *path = QDBGImagePath(self.target);
    [NSFileManager.defaultManager createDirectoryAtPath:path.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
    [UIImageJPEGRepresentation(small, 0.85) writeToFile:path atomically:YES];
    [self set:@"Mode" value:@(QDBGImage)];
}
- (void)imagePickerControllerDidCancel:(UIImagePickerController *)picker { [picker dismissViewControllerAnimated:YES completion:nil]; }
@end
