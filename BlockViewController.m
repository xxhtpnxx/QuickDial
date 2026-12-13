// Trang "Chặn cuộc gọi": bật/tắt, các tuỳ chọn, danh sách đầu số + gợi ý đầu số rác.
// Lưu vào domain com.tweak.quickdial.block; QuickDialClip (SpringBoard) đọc và tự ngắt cuộc gọi.
#import "QDBackground.h"
#import "QDBlock.h"
#import "PhoneUtils.h"

#define PT_DOMAIN  CFSTR("com.tweak.quickdial.block")
#define PT_CHANGED CFSTR("com.tweak.quickdial/block-changed")

static id PTGet(NSString *k) {
    CFPreferencesAppSynchronize(PT_DOMAIN);
    return CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)k, PT_DOMAIN));
}
static void PTSet(NSString *k, id v) {
    CFPreferencesSetAppValue((__bridge CFStringRef)k, (__bridge CFPropertyListRef)v, PT_DOMAIN);
    CFPreferencesAppSynchronize(PT_DOMAIN);
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), PT_CHANGED, NULL, NULL, true);
}
static BOOL PTBool(NSString *k, BOOL d) { id v = PTGet(k); return v ? [v boolValue] : d; }

typedef NS_ENUM(NSInteger, QDBSec) { QDBSecMain, QDBSecList, QDBSecIntl, QDBSecLocal, QDBSecCount };

@interface BlockViewController ()
@property (nonatomic, strong) NSMutableArray<NSString *> *prefixes;
@property (nonatomic, strong) NSArray<NSArray *> *intl, *local;   // @[đầu số, tên, ghi chú]
@end

@implementation BlockViewController

- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }

- (void)viewDidLoad {
    [super viewDidLoad];
    QDApplyAppBackground(self);
    self.title = @"Chặn cuộc gọi";
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    // Đầu số quốc tế hay "nháy máy" câu cước (theo cảnh báo của VNPT, MobiFone, Cục Viễn thông)
    self.intl = @[@[@"+373", @"Moldova", @""], @[@"+216", @"Tunisia", @""], @[@"+240", @"Guinea Xích Đạo", @""],
                  @[@"+226", @"Burkina Faso", @""], @[@"+224", @"Guinea", @""], @[@"+232", @"Sierra Leone", @""],
                  @[@"+231", @"Liberia", @""], @[@"+252", @"Somalia", @""], @[@"+247", @"Đảo Ascension", @""],
                  @[@"+255", @"Tanzania", @""], @[@"+222", @"Mauritania", @""], @[@"+882", @"Mạng quốc tế / vệ tinh", @""],
                  @[@"+883", @"Mạng quốc tế", @""], @[@"+881", @"Điện thoại vệ tinh", @""]];
    // Trong nước: hay bị dùng cho quảng cáo/lừa đảo nhưng cũng có số thật → cân nhắc
    self.local = @[@[@"1900", @"Tổng đài thu phí", @"Có cả tổng đài thật của doanh nghiệp"],
                   @[@"02888", @"Tổng đài ảo HCM", @"Từng bị lạm dụng để gọi rác"],
                   @[@"02488", @"Tổng đài ảo Hà Nội", @"Hay gặp gọi quảng cáo"],
                   @[@"024", @"Máy bàn Hà Nội", @"Chặn cả số máy bàn thật (khách, công ty)"],
                   @[@"028", @"Máy bàn TP.HCM", @"Chặn cả số máy bàn thật (khách, công ty)"]];
    [self loadList];
}

- (void)loadList {
    id v = PTGet(@"blockPrefixes");
    NSMutableArray *a = [NSMutableArray array];
    if ([v isKindOfClass:NSString.class]) {
        NSCharacterSet *sep = [NSCharacterSet characterSetWithCharactersInString:@",; \n\t"];
        for (NSString *p in [v componentsSeparatedByCharactersInSet:sep]) if (p.length && ![a containsObject:p]) [a addObject:p];
    }
    self.prefixes = a;
}

- (void)saveList {
    PTSet(@"blockPrefixes", [self.prefixes componentsJoinedByString:@", "]);
}

// So khớp không phân biệt cách viết (+84 / 0, dấu cách)
- (NSString *)key:(NSString *)p {
    BOOL plus = [p hasPrefix:@"+"];
    NSString *d = QDCleanNumber(p);
    d = [d stringByReplacingOccurrencesOfString:@"+" withString:@""];
    if (plus && [d hasPrefix:@"84"]) d = [@"0" stringByAppendingString:[d substringFromIndex:2]];
    return d;
}
- (NSInteger)indexOf:(NSString *)p {
    NSString *k = [self key:p];
    for (NSUInteger i = 0; i < self.prefixes.count; i++) if ([[self key:self.prefixes[i]] isEqualToString:k]) return i;
    return NSNotFound;
}

#pragma mark - Bảng

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return QDBSecCount; }

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    switch (s) {
        case QDBSecMain:  return 4;
        case QDBSecList:  return self.prefixes.count + 1;
        case QDBSecIntl:  return self.intl.count + 1;
        default:          return self.local.count;
    }
}

- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s {
    switch (s) {
        case QDBSecMain: return nil;
        case QDBSecList: return [NSString stringWithFormat:@"Đang chặn (%lu)", (unsigned long)self.prefixes.count];
        case QDBSecIntl: return @"Gợi ý · đầu số quốc tế nháy máy";
        default:         return @"Gợi ý · trong nước (cân nhắc)";
    }
}

- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    switch (s) {
        case QDBSecMain:
            return @"Cuộc gọi bị chặn sẽ tự ngắt khi vừa đổ chuông. Số khẩn cấp (112, 113, 114, 115) không bao giờ bị chặn.";
        case QDBSecList:
            return @"Gõ đầu số (vd. 1900, 02888, +373) hoặc cả số để chặn đúng 1 số. Vuốt trái để bỏ chặn.";
        case QDBSecIntl:
            return @"Các số này thường gọi lúc đêm khuya, đổ 1–2 hồi rồi tắt để dụ gọi lại tính cước quốc tế. Nếu có người thân ở nước nào thì đừng chặn mã nước đó.";
        default:
            return @"Các đầu số này cũng có số thật (tổng đài ngân hàng, công ty, khách gọi máy bàn). Nên bật \"Chỉ chặn số lạ\" để người trong danh bạ vẫn gọi được.";
    }
}

- (UITableViewCell *)switchCell:(NSString *)title sub:(NSString *)sub key:(NSString *)key def:(BOOL)def {
    UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    c.selectionStyle = UITableViewCellSelectionStyleNone;
    c.textLabel.text = title;
    c.detailTextLabel.text = sub;
    c.detailTextLabel.textColor = UIColor.secondaryLabelColor;
    UISwitch *sw = [UISwitch new];
    sw.on = PTBool(key, def);
    sw.onTintColor = [key isEqualToString:@"blockEnabled"] ? UIColor.systemRedColor : UIColor.systemGreenColor;
    [sw addAction:[UIAction actionWithHandler:^(UIAction *a) {
        PTSet(key, @(((UISwitch *)a.sender).isOn));
    }] forControlEvents:UIControlEventValueChanged];
    c.accessoryView = sw;
    return c;
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    if (ip.section == QDBSecMain) {
        switch (ip.row) {
            case 0: return [self switchCell:@"Bật chặn cuộc gọi" sub:nil key:@"blockEnabled" def:NO];
            case 1: return [self switchCell:@"Chỉ chặn số lạ" sub:@"Người trong danh bạ luôn gọi được" key:@"blockOnlyUnknown" def:YES];
            case 2: return [self switchCell:@"Chặn số gắn nhãn xấu" sub:@"Nhãn có chữ Lừa đảo, Quảng cáo, Spam" key:@"blockScam" def:YES];
            default: return [self switchCell:@"Chặn số ẩn" sub:@"Cuộc gọi không hiện số" key:@"blockHidden" def:NO];
        }
    }
    UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    c.detailTextLabel.textColor = UIColor.secondaryLabelColor;
    if (ip.section == QDBSecList) {
        if (ip.row == (NSInteger)self.prefixes.count) {
            c.textLabel.text = @"Thêm đầu số hoặc số…";
            c.textLabel.textColor = UIColor.systemGreenColor;
            c.imageView.image = [UIImage systemImageNamed:@"plus.circle.fill"];
            c.imageView.tintColor = UIColor.systemGreenColor;
            return c;
        }
        NSString *p = self.prefixes[ip.row];
        c.textLabel.text = p;
        c.textLabel.font = [UIFont monospacedDigitSystemFontOfSize:17 weight:UIFontWeightMedium];
        c.imageView.image = [UIImage systemImageNamed:@"nosign"];
        c.imageView.tintColor = UIColor.systemRedColor;
        for (NSArray *e in [self.intl arrayByAddingObjectsFromArray:self.local])
            if ([[self key:e[0]] isEqualToString:[self key:p]]) c.detailTextLabel.text = e[1];
        c.selectionStyle = UITableViewCellSelectionStyleNone;
        return c;
    }
    if (ip.section == QDBSecIntl && ip.row == (NSInteger)self.intl.count) {
        BOOL all = YES;
        for (NSArray *e in self.intl) if ([self indexOf:e[0]] == NSNotFound) { all = NO; break; }
        c.textLabel.text = all ? @"Bỏ chặn tất cả đầu số quốc tế ở trên" : @"Chặn tất cả đầu số quốc tế ở trên";
        c.textLabel.textColor = all ? UIColor.systemOrangeColor : UIColor.systemRedColor;
        return c;
    }
    NSArray *e = ip.section == QDBSecIntl ? self.intl[ip.row] : self.local[ip.row];
    BOOL on = [self indexOf:e[0]] != NSNotFound;
    c.textLabel.text = [NSString stringWithFormat:@"%@  ·  %@", e[0], e[1]];
    c.detailTextLabel.text = [e[2] length] ? e[2] : nil;
    c.imageView.image = [UIImage systemImageNamed:on ? @"checkmark.circle.fill" : @"circle"];
    c.imageView.tintColor = on ? UIColor.systemRedColor : UIColor.tertiaryLabelColor;
    return c;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (ip.section == QDBSecList && ip.row == (NSInteger)self.prefixes.count) { [self askAdd]; return; }
    if (ip.section == QDBSecIntl && ip.row == (NSInteger)self.intl.count) {
        BOOL all = YES;
        for (NSArray *e in self.intl) if ([self indexOf:e[0]] == NSNotFound) { all = NO; break; }
        for (NSArray *e in self.intl) {
            NSInteger i = [self indexOf:e[0]];
            if (all && i != NSNotFound) [self.prefixes removeObjectAtIndex:i];
            if (!all && i == NSNotFound) [self.prefixes addObject:e[0]];
        }
        [self commit];
        return;
    }
    if (ip.section == QDBSecIntl || ip.section == QDBSecLocal) {
        NSArray *e = ip.section == QDBSecIntl ? self.intl[ip.row] : self.local[ip.row];
        NSInteger i = [self indexOf:e[0]];
        if (i == NSNotFound) [self.prefixes addObject:e[0]]; else [self.prefixes removeObjectAtIndex:i];
        [[[UISelectionFeedbackGenerator alloc] init] selectionChanged];
        [self commit];
    }
}

- (void)commit {
    [self saveList];
    // Thêm đầu số thì bật luôn chặn cho tiện
    if (self.prefixes.count && !PTBool(@"blockEnabled", NO)) PTSet(@"blockEnabled", @YES);
    [self.tableView reloadData];
}

- (void)askAdd {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Thêm vào danh sách chặn"
        message:@"Gõ đầu số (vd. 1900, 02888, +373) hoặc cả số điện thoại" preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.keyboardType = UIKeyboardTypePhonePad;
        tf.placeholder = @"Đầu số / số";
    }];
    __weak UIAlertController *wa = a;
    [a addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"Chặn" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) {
        NSString *t = [wa.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        t = [t stringByReplacingOccurrencesOfString:@" " withString:@""];
        if ([self key:t].length < 2) return;
        if ([self indexOf:t] == NSNotFound) [self.prefixes addObject:t];
        [self commit];
    }]];
    [self presentViewController:a animated:YES completion:nil];
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)tv trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)ip {
    if (ip.section != QDBSecList || ip.row >= (NSInteger)self.prefixes.count) return nil;
    UIContextualAction *del = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive title:@"Bỏ chặn"
        handler:^(UIContextualAction *a, UIView *v, void (^done)(BOOL)) {
            [self.prefixes removeObjectAtIndex:ip.row];
            [self commit];
            done(YES);
        }];
    return [UISwipeActionsConfiguration configurationWithActions:@[del]];
}
@end
