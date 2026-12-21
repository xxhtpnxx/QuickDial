#import "QDRecColors.h"
#import "QDBackground.h"
#import "QDSettings.h"

@interface QDRecColorsVC () <UIColorPickerViewControllerDelegate>
@property (nonatomic, copy) NSString *editingKey;
@end

@implementation QDRecColorsVC
static NSArray *kinds(void) { return @[@"out", @"in", @"miss", @"app"]; }
static NSArray *kindNames(void) { return @[@"Gọi đi", @"Gọi đến", @"Nhỡ", @"Qua app"]; }

- (instancetype)initWithStyle:(UITableViewStyle)s {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) self.title = @"Màu tên & số";
    return self;
}
- (void)viewDidLoad { [super viewDidLoad]; QDApplyAppBackground(self); }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return 3; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return s == 2 ? 1 : 4; }
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s { return @[@"Màu tên (cả icon tròn)", @"Màu số điện thoại", @""][s]; }
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    return s == 1 ? @"Số chưa chỉnh màu sẽ dùng màu tên, nhạt hơn một chút." : nil;
}
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    if (ip.section == 2) {
        cell.textLabel.text = @"Dùng lại màu mặc định";
        cell.textLabel.textColor = UIColor.systemRedColor;
        return cell;
    }
    NSString *k = kinds()[ip.row];
    BOOL num = ip.section == 1;
    UIColor *c = QDRecKindColor(k, num);
    cell.textLabel.text = kindNames()[ip.row];
    cell.textLabel.textColor = c;
    BOOL custom = [NSUserDefaults.standardUserDefaults stringForKey:[(num ? @"set.cNum." : @"set.cName.") stringByAppendingString:k]].length > 0;
    cell.detailTextLabel.text = (num && !custom) ? @"Theo màu tên" : nil;
    UIView *sw = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 26, 26)];
    sw.layer.cornerRadius = 13; sw.backgroundColor = c;
    sw.layer.borderWidth = 1; sw.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.25].CGColor;
    sw.layer.shadowColor = c.CGColor; sw.layer.shadowOpacity = 0.7; sw.layer.shadowRadius = 4; sw.layer.shadowOffset = CGSizeZero;
    cell.accessoryView = sw;
    return cell;
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (ip.section == 2) {
        for (NSString *k in kinds()) {
            [NSUserDefaults.standardUserDefaults removeObjectForKey:[@"set.cName." stringByAppendingString:k]];
            [NSUserDefaults.standardUserDefaults removeObjectForKey:[@"set.cNum." stringByAppendingString:k]];
        }
        QDSettingSet(@"set.cReset", @(NSDate.date.timeIntervalSince1970));
        [tv reloadData];
        return;
    }
    NSString *k = kinds()[ip.row];
    BOOL num = ip.section == 1;
    self.editingKey = [(num ? @"set.cNum." : @"set.cName.") stringByAppendingString:k];
    UIColorPickerViewController *cp = [UIColorPickerViewController new];
    cp.delegate = self; cp.supportsAlpha = NO;
    cp.selectedColor = QDRecKindColor(k, num);
    cp.title = [NSString stringWithFormat:@"%@ · %@", num ? @"Màu số" : @"Màu tên", kindNames()[ip.row]];
    [self presentViewController:cp animated:YES completion:nil];
}
- (void)saveColor:(UIColorPickerViewController *)vc {
    if (!self.editingKey) return;
    QDSettingSet(self.editingKey, QDBGHexFromColor(vc.selectedColor));
    [self.tableView reloadData];
}
- (void)colorPickerViewControllerDidSelectColor:(UIColorPickerViewController *)vc { [self saveColor:vc]; }
- (void)colorPickerViewControllerDidFinish:(UIColorPickerViewController *)vc { [self saveColor:vc]; }
@end
