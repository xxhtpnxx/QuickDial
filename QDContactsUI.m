// Chọn liên hệ / thêm liên hệ ngay trong app Phone Magic
#import "QDContactsUI.h"
#import "PhoneUtils.h"
#import "QDBackground.h"

static NSString *QDFold(NSString *s) {
    return [[s stringByFoldingWithOptions:NSDiacriticInsensitiveSearch | NSCaseInsensitiveSearch locale:nil]
               stringByReplacingOccurrencesOfString:@"đ" withString:@"d"];
}
static NSString *QDDigits(NSString *s) {
    return [[s componentsSeparatedByCharactersInSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet] componentsJoinedByString:@""];
}
static NSString *QDContactName(CNContact *c) {
    NSString *n = [CNContactFormatter stringFromContact:c style:CNContactFormatterStyleFullName];
    if (!n.length) n = c.organizationName;
    if (!n.length && c.phoneNumbers.count) n = c.phoneNumbers.firstObject.value.stringValue;
    return n ?: @"";
}
static void QDStyleNav(UINavigationController *nav) {
    nav.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
}

#pragma mark - Chọn liên hệ

@interface QDContactPickVC : UITableViewController <UISearchResultsUpdating>
@property (nonatomic, copy) void (^doneNumber)(NSString *name, NSString *number);
@property (nonatomic, copy) void (^doneContact)(CNContact *contact);
@property (nonatomic, strong) NSArray<CNContact *> *all;
@property (nonatomic, strong) NSArray<NSString *> *titles;
@property (nonatomic, strong) NSArray<NSArray<CNContact *> *> *sections;
@property (nonatomic, strong) UISearchController *search;
@property (nonatomic, strong) NSArray<CNContact *> *found;   // nil = không tìm kiếm
@end

@implementation QDContactPickVC

- (void)viewDidLoad {
    [super viewDidLoad];
    QDApplyAppBackground(self);
    self.title = self.doneContact ? @"Chọn liên hệ có sẵn" : @"Danh bạ";
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Huỷ" style:UIBarButtonItemStylePlain target:self action:@selector(cancel)];
    self.tableView.rowHeight = 56;
    self.tableView.sectionIndexColor = UIColor.systemGreenColor;
    self.search = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.search.searchResultsUpdater = self;
    self.search.obscuresBackgroundDuringPresentation = NO;
    self.search.searchBar.placeholder = @"Tìm tên hoặc số";
    self.navigationItem.searchController = self.search;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    self.definesPresentationContext = YES;

    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        CNContactStore *st = [CNContactStore new];
        NSArray *keys = @[CNContactGivenNameKey, CNContactFamilyNameKey, CNContactMiddleNameKey, CNContactOrganizationNameKey,
                          CNContactPhoneNumbersKey, [CNContactFormatter descriptorForRequiredKeysForStyle:CNContactFormatterStyleFullName]];
        CNContactFetchRequest *rq = [[CNContactFetchRequest alloc] initWithKeysToFetch:keys];
        NSMutableArray *list = [NSMutableArray array];
        BOOL needPhone = self.doneNumber != nil;
        [st enumerateContactsWithFetchRequest:rq error:nil usingBlock:^(CNContact *c, BOOL *stop) {
            if (!needPhone || c.phoneNumbers.count) [list addObject:c];
        }];
        [list sortUsingComparator:^NSComparisonResult(CNContact *a, CNContact *b) {
            return [QDContactName(a) localizedCaseInsensitiveCompare:QDContactName(b)];
        }];
        NSMutableArray *titles = [NSMutableArray array], *secs = [NSMutableArray array];
        for (CNContact *c in list) {
            NSString *n = QDFold(QDContactName(c)).uppercaseString;
            NSString *t = n.length ? [n substringToIndex:1] : @"#";
            if (![NSCharacterSet.uppercaseLetterCharacterSet characterIsMember:[t characterAtIndex:0]]) t = @"#";
            if (![titles.lastObject isEqualToString:t]) {
                NSUInteger idx = [titles indexOfObject:t];
                if (idx == NSNotFound) { [titles addObject:t]; [secs addObject:[NSMutableArray array]]; idx = titles.count - 1; }
                [secs[idx] addObject:c];
            } else [secs.lastObject addObject:c];
        }
        // "#" xuống cuối
        NSUInteger h = [titles indexOfObject:@"#"];
        if (h != NSNotFound && h != titles.count - 1) {
            id s = secs[h]; [titles removeObjectAtIndex:h]; [secs removeObjectAtIndex:h];
            [titles addObject:@"#"]; [secs addObject:s];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            self.all = list; self.titles = titles; self.sections = secs;
            [self.tableView reloadData];
        });
    });
}

- (void)cancel { [self dismissViewControllerAnimated:YES completion:nil]; }

- (void)updateSearchResultsForSearchController:(UISearchController *)sc {
    NSString *q = [sc.searchBar.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    if (!q.length) { self.found = nil; [self.tableView reloadData]; return; }
    NSString *fq = QDFold(q), *dq = QDDigits(q);
    NSMutableArray *r = [NSMutableArray array];
    for (CNContact *c in self.all) {
        BOOL hit = [QDFold(QDContactName(c)) containsString:fq];
        if (!hit && dq.length >= 3)
            for (CNLabeledValue *v in c.phoneNumbers) {
                NSString *d = QDDigits(((CNPhoneNumber *)v.value).stringValue);
                if ([d containsString:dq] || [QDNormalizeVN(d) containsString:dq]) { hit = YES; break; }
            }
        if (hit) [r addObject:c];
    }
    self.found = r;
    [self.tableView reloadData];
}

- (CNContact *)contactAt:(NSIndexPath *)ip { return self.found ? self.found[ip.row] : self.sections[ip.section][ip.row]; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return self.found ? 1 : self.sections.count; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return self.found ? self.found.count : self.sections[s].count; }
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s { return self.found ? nil : self.titles[s]; }
- (NSArray<NSString *> *)sectionIndexTitlesForTableView:(UITableView *)tv { return self.found ? nil : self.titles; }

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *cell = [tv dequeueReusableCellWithIdentifier:@"c"] ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"c"];
    CNContact *c = [self contactAt:ip];
    cell.backgroundColor = UIColor.clearColor;
    cell.textLabel.text = QDContactName(c);
    cell.textLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    NSString *first = c.phoneNumbers.firstObject.value.stringValue;
    NSString *sub = first ? QDFormatNumber(QDNormalizeVN(QDCleanNumber(first))) : @"";
    if (c.phoneNumbers.count > 1) sub = [sub stringByAppendingFormat:@"  ·  +%lu số", (unsigned long)c.phoneNumbers.count - 1];
    cell.detailTextLabel.text = sub;
    cell.detailTextLabel.textColor = UIColor.secondaryLabelColor;
    return cell;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    CNContact *c = [self contactAt:ip];
    NSString *name = QDContactName(c);
    if (self.doneContact) {
        void (^d)(CNContact *) = self.doneContact;
        [self.presentingViewController dismissViewControllerAnimated:YES completion:^{ d(c); }];
        return;
    }
    void (^finish)(NSString *) = ^(NSString *num) {
        void (^d)(NSString *, NSString *) = self.doneNumber;
        [self.presentingViewController dismissViewControllerAnimated:YES completion:^{ d(name, num); }];
    };
    if (c.phoneNumbers.count == 1) { finish(c.phoneNumbers.firstObject.value.stringValue); return; }
    UIAlertController *a = [UIAlertController alertControllerWithTitle:name message:@"Chọn số" preferredStyle:UIAlertControllerStyleActionSheet];
    for (CNLabeledValue<CNPhoneNumber *> *v in c.phoneNumbers) {
        NSString *lb = v.label ? [CNLabeledValue localizedStringForLabel:v.label] : @"";
        NSString *num = v.value.stringValue;
        [a addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"%@%@", lb.length ? [lb stringByAppendingString:@": "] : @"", QDFormatNumber(QDNormalizeVN(QDCleanNumber(num)))]
                                              style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { finish(num); }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
    UITableViewCell *cell = [tv cellForRowAtIndexPath:ip];
    a.popoverPresentationController.sourceView = cell ?: tv;
    a.popoverPresentationController.sourceRect = cell ? cell.bounds : CGRectZero;
    [self presentViewController:a animated:YES completion:nil];
}
@end

static void QDShowPicker(UIViewController *from, QDContactPickVC *vc) {
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    QDStyleNav(nav);
    [from presentViewController:nav animated:YES completion:nil];
}

void QDPickContactNumber(UIViewController *from, void (^done)(NSString *name, NSString *number)) {
    QDContactPickVC *vc = [[QDContactPickVC alloc] initWithStyle:UITableViewStylePlain];
    vc.doneNumber = done;
    QDShowPicker(from, vc);
}

void QDPickContact(UIViewController *from, void (^done)(CNContact *contact)) {
    QDContactPickVC *vc = [[QDContactPickVC alloc] initWithStyle:UITableViewStylePlain];
    vc.doneContact = done;
    QDShowPicker(from, vc);
}

#pragma mark - Liên hệ mới

@interface QDNewContactVC : UITableViewController <UITextFieldDelegate>
@property (nonatomic, copy) NSString *number, *name;
@property (nonatomic, copy) void (^done)(BOOL saved);
@property (nonatomic, strong) NSArray<UITextField *> *fields;   // Họ, Tên, Công ty, Số
@property (nonatomic, strong) CNContact *existing;              // có = sửa tên liên hệ này thay vì tạo mới
@end

@implementation QDNewContactVC

- (UITextField *)field:(NSString *)ph text:(NSString *)t {
    UITextField *f = [UITextField new];
    f.placeholder = ph; f.text = t;
    f.font = [UIFont systemFontOfSize:17];
    f.clearButtonMode = UITextFieldViewModeWhileEditing;
    f.autocapitalizationType = UITextAutocapitalizationTypeWords;
    f.autocorrectionType = UITextAutocorrectionTypeNo;
    f.returnKeyType = UIReturnKeyNext;
    f.delegate = self;
    return f;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    QDApplyAppBackground(self);
    self.title = self.existing ? @"Sửa tên liên hệ" : @"Liên hệ mới";
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Huỷ" style:UIBarButtonItemStylePlain target:self action:@selector(cancel)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Lưu" style:UIBarButtonItemStyleDone target:self action:@selector(save)];
    UITextField *num = [self field:@"Số điện thoại" text:QDFormatNumber(self.number)];
    num.keyboardType = UIKeyboardTypePhonePad;
    if (self.existing) {
        self.fields = @[[self field:@"Họ" text:self.existing.familyName], [self field:@"Tên" text:self.existing.givenName],
                        [self field:@"Công ty" text:self.existing.organizationName], num];
        num.enabled = NO;   // chỉ sửa tên; số giữ nguyên
        num.textColor = UIColor.secondaryLabelColor;
    } else {
        self.fields = @[[self field:@"Họ" text:nil], [self field:@"Tên" text:self.name], [self field:@"Công ty" text:nil], num];
    }
    self.fields[2].returnKeyType = UIReturnKeyDone;
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    UITextField *f = self.fields[1].text.length ? self.fields[0] : self.fields[1];
    if (!self.fields[0].text.length && !self.fields[1].text.length) f = self.fields[0];
    if (self.existing) f = self.fields[1];
    [f becomeFirstResponder];
}

- (BOOL)textFieldShouldReturn:(UITextField *)tf {
    NSUInteger i = [self.fields indexOfObject:tf];
    if (i < 2) [self.fields[i + 1] becomeFirstResponder];
    else [self save];
    return NO;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return self.existing ? 2 : 3; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return s == 0 ? 3 : 1; }
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s { return s == 1 ? @"Di động" : nil; }

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    if (ip.section == 2) {
        cell.textLabel.text = @"Thêm số vào liên hệ có sẵn…";
        cell.textLabel.textColor = UIColor.systemBlueColor;
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
        return cell;
    }
    UITextField *f = self.fields[ip.section == 0 ? ip.row : 3];
    f.translatesAutoresizingMaskIntoConstraints = NO;
    [cell.contentView addSubview:f];
    [NSLayoutConstraint activateConstraints:@[
        [f.leadingAnchor constraintEqualToAnchor:cell.contentView.layoutMarginsGuide.leadingAnchor],
        [f.trailingAnchor constraintEqualToAnchor:cell.contentView.layoutMarginsGuide.trailingAnchor],
        [f.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor],
        [f.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor],
        [f.heightAnchor constraintGreaterThanOrEqualToConstant:48],
    ]];
    return cell;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (ip.section != 2) { [self.fields[ip.section == 0 ? ip.row : 3] becomeFirstResponder]; return; }
    [self.view endEditing:YES];
    NSString *num = [self cleanNumber];
    if (!num.length) { QDFlash(self, @"Chưa có số điện thoại"); return; }
    __weak typeof(self) ws = self;
    QDPickContact(self, ^(CNContact *c) { [ws addNumber:num toContact:c]; });
}

- (NSString *)cleanNumber {
    NSString *n = QDCleanNumber(self.fields[3].text ?: @"");
    return QDNormalizeVN(n).length ? QDNormalizeVN(n) : n;
}

- (void)addNumber:(NSString *)num toContact:(CNContact *)c {
    CNContactStore *st = [CNContactStore new];
    CNContact *full = [st unifiedContactWithIdentifier:c.identifier keysToFetch:@[CNContactPhoneNumbersKey, [CNContactFormatter descriptorForRequiredKeysForStyle:CNContactFormatterStyleFullName]] error:nil];
    if (!full) { QDFlash(self, @"Không mở được liên hệ"); return; }
    CNMutableContact *m = [full mutableCopy];
    m.phoneNumbers = [m.phoneNumbers arrayByAddingObject:[CNLabeledValue labeledValueWithLabel:CNLabelPhoneNumberMobile value:[CNPhoneNumber phoneNumberWithStringValue:num]]];
    CNSaveRequest *rq = [CNSaveRequest new];
    [rq updateContact:m];
    NSError *e = nil;
    if (![st executeSaveRequest:rq error:&e]) { QDFlash(self, [NSString stringWithFormat:@"Lỗi lưu: %@", e.localizedDescription]); return; }
    [self finish:YES];
}

- (void)save {
    NSString *fam = [self.fields[0].text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet] ?: @"";
    NSString *giv = [self.fields[1].text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet] ?: @"";
    NSString *org = [self.fields[2].text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet] ?: @"";
    NSString *num = [self cleanNumber];
    if (!fam.length && !giv.length && !org.length) { QDFlash(self, @"Nhập tên trước đã"); [self.fields[0] becomeFirstResponder]; return; }
    if (self.existing) {
        CNContactStore *st = [CNContactStore new];
        CNContact *full = [st unifiedContactWithIdentifier:self.existing.identifier
            keysToFetch:@[CNContactGivenNameKey, CNContactFamilyNameKey, CNContactOrganizationNameKey] error:nil];
        if (!full) { QDFlash(self, @"Không mở được liên hệ"); return; }
        CNMutableContact *m = [full mutableCopy];
        m.familyName = fam; m.givenName = giv; m.organizationName = org;
        CNSaveRequest *rq = [CNSaveRequest new];
        [rq updateContact:m];
        NSError *e = nil;
        if (![st executeSaveRequest:rq error:&e]) { QDFlash(self, [NSString stringWithFormat:@"Lỗi lưu: %@", e.localizedDescription]); return; }
        [self finish:YES];
        return;
    }
    CNMutableContact *c = [CNMutableContact new];
    c.familyName = fam; c.givenName = giv; c.organizationName = org;
    if (num.length) c.phoneNumbers = @[[CNLabeledValue labeledValueWithLabel:CNLabelPhoneNumberMobile value:[CNPhoneNumber phoneNumberWithStringValue:num]]];
    CNSaveRequest *rq = [CNSaveRequest new];
    [rq addContact:c toContainerWithIdentifier:nil];
    NSError *e = nil;
    if (![[CNContactStore new] executeSaveRequest:rq error:&e]) { QDFlash(self, [NSString stringWithFormat:@"Lỗi lưu: %@", e.localizedDescription]); return; }
    [self finish:YES];
}

- (void)cancel { [self finish:NO]; }

- (void)finish:(BOOL)saved {
    [self.view endEditing:YES];
    void (^d)(BOOL) = self.done;
    UIViewController *p = self.presentingViewController;
    [p dismissViewControllerAnimated:YES completion:^{
        if (saved) QDFlash(p, @"Đã lưu vào danh bạ");
        if (d) d(saved);
    }];
}
@end

void QDPresentNewContact(UIViewController *from, NSString *number, NSString *name, void (^done)(BOOL saved)) {
    QDNewContactVC *vc = [[QDNewContactVC alloc] initWithStyle:UITableViewStyleInsetGrouped];
    vc.number = number; vc.name = name; vc.done = done;
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    QDStyleNav(nav);
    [from presentViewController:nav animated:YES completion:nil];
}

void QDPresentEditContact(UIViewController *from, NSString *number, NSString *name, void (^done)(BOOL saved)) {
    // Tìm liên hệ có số này: có thì sửa tên, chưa có thì mở form Liên hệ mới điền sẵn số
    CNContactStore *st = [CNContactStore new];
    NSPredicate *p = [CNContact predicateForContactsMatchingPhoneNumber:[CNPhoneNumber phoneNumberWithStringValue:number]];
    CNContact *c = [[st unifiedContactsMatchingPredicate:p
        keysToFetch:@[CNContactGivenNameKey, CNContactFamilyNameKey, CNContactOrganizationNameKey] error:nil] firstObject];
    QDNewContactVC *vc = [[QDNewContactVC alloc] initWithStyle:UITableViewStyleInsetGrouped];
    vc.number = number; vc.name = name; vc.done = done; vc.existing = c;
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    QDStyleNav(nav);
    [from presentViewController:nav animated:YES completion:nil];
}
