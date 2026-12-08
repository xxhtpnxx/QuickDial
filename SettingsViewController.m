// Tab Cài đặt: bộ phím, âm/rung, cỡ phím, cỡ chữ.

#import "SettingsViewController.h"
#import "QDSettings.h"
#import "QDBackup.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

typedef NS_ENUM(NSInteger, QDSection) { QDSecTheme, QDSecKeys, QDSecFonts, QDSecChips, QDSecLayout, QDSecHistory, QDSecBackup, QDSecReset, QDSecCount };

@interface SettingsViewController () <UIDocumentPickerDelegate>
@property (nonatomic, strong) NSArray<NSString *> *themeNames;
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
    self.navigationController.navigationBar.prefersLargeTitles = YES;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return QDSecCount; }

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    switch (s) {
        case QDSecTheme: return self.themeNames.count;
        case QDSecKeys:  return 3;
        case QDSecFonts: return 2;
        case QDSecChips: return 5;
        case QDSecLayout: return 4;
        case QDSecBackup: return 2;
        default:         return 1;
    }
}

- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s {
    switch (s) {
        case QDSecTheme: return @"Bộ phím";
        case QDSecKeys:  return @"Bàn phím";
        case QDSecFonts: return @"Cỡ chữ";
        case QDSecChips: return @"Số gần đây ở bàn phím";
        case QDSecLayout: return @"Vị trí phía trên bàn phím";
        case QDSecHistory: return @"Lịch sử gần đây";
        case QDSecBackup: return @"Sao lưu & khôi phục";
        default:         return nil;
    }
}

- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    if (s == QDSecKeys) return @"Cỡ phím lớn quá có thể đẩy phần số gần đây lên sát mép trên.";
    if (s == QDSecChips) return @"Ngang: % bề rộng màn hình (thu vào giữa). Dọc: % chiều cao mỗi ô. Độ đậm nền: 0 = trong suốt, 100 = nền xám đậm. Bo tròn: 0 = góc vuông, 16 = bo tròn nhiều.";
    if (s == QDSecLayout) return @"Kéo sang trái để đưa cụm lên, sang phải để đưa xuống (đơn vị điểm, 0 = vị trí mặc định).";
    if (s == QDSecHistory) return @"Số cuộc gọi gần nhất được tải vào tab Gần đây, 8 số gần đây và thống kê. Số càng lớn mở càng lâu.";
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
            return [self sliderCell:@"Bo tròn nền" key:@"set.chipRadius" value:QDSettingChipRadius() min:0 max:16];
        case QDSecLayout:
            if (ip.row == 0) return [self sliderCell:@"Bo tròn ô \"Hôm nay\"" key:@"set.summaryRadius" value:QDSettingSummaryRadius() min:0 max:12];
            if (ip.row == 1) return [self sliderCell:@"10 số yêu thích ↕" key:@"set.offFavs" value:QDSettingOffsetFavs() min:-60 max:60];
            if (ip.row == 2) return [self sliderCell:@"Ô \"Hôm nay\" ↕" key:@"set.offSummary" value:QDSettingOffsetSummary() min:-60 max:60];
            return [self sliderCell:@"Số gần đây ↕" key:@"set.offRecents" value:QDSettingOffsetRecents() min:-60 max:60];
        case QDSecHistory: {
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
        case QDSecBackup: {
            UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
            cell.textLabel.text = ip.row == 0 ? @"Sao lưu ngay" : @"Khôi phục…";
            cell.textLabel.textColor = UIColor.systemGreenColor;
            cell.imageView.image = [UIImage systemImageNamed:ip.row == 0 ? @"square.and.arrow.down" : @"arrow.counterclockwise"];
            cell.imageView.tintColor = UIColor.systemGreenColor;
            return cell;
        }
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
    if (ip.section == QDSecTheme) {
        QDSettingSet(@"set.keyTheme", @(ip.row));
        [tv reloadSections:[NSIndexSet indexSetWithIndex:QDSecTheme] withRowAnimation:UITableViewRowAnimationNone];
    } else if (ip.section == QDSecBackup) {
        if (ip.row == 0) [self doBackupFrom:[tv cellForRowAtIndexPath:ip]];
        else [self chooseRestoreFrom:[tv cellForRowAtIndexPath:ip]];
    } else if (ip.section == QDSecReset) {
        QDSettingsReset();
        [tv reloadData];
    }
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
