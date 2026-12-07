// Tab Danh bạ: tìm kiếm, nhóm A–Z, bấm để gọi.

#import "ContactsViewController.h"
#import "DialViewController.h"
#import "PhoneUtils.h"
#import <Contacts/Contacts.h>

@interface QDContact : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *initials;
@property (nonatomic, copy) NSString *section;
@property (nonatomic, copy) NSString *searchKey;
@property (nonatomic, copy) NSArray<NSString *> *numbers;
@end
@implementation QDContact
@end

static NSString *foldVN(NSString *s) {
    s = [s stringByReplacingOccurrencesOfString:@"Đ" withString:@"D"];
    s = [s stringByReplacingOccurrencesOfString:@"đ" withString:@"d"];
    return [s stringByFoldingWithOptions:NSDiacriticInsensitiveSearch | NSCaseInsensitiveSearch locale:nil];
}

static UIImage *initialsImage(NSString *initials, CGFloat size) {
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(size, size)];
    return [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        [[UIColor colorWithWhite:0.45 alpha:1] setFill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(0, 0, size, size)] fill];
        NSDictionary *attr = @{ NSFontAttributeName: [UIFont systemFontOfSize:size * 0.4 weight:UIFontWeightMedium],
                                NSForegroundColorAttributeName: UIColor.whiteColor };
        CGSize ts = [initials sizeWithAttributes:attr];
        [initials drawAtPoint:CGPointMake((size - ts.width) / 2, (size - ts.height) / 2) withAttributes:attr];
    }];
}

@interface ContactsViewController () <UISearchResultsUpdating>
@property (nonatomic, strong) CNContactStore *store;
@property (nonatomic, strong) NSArray<QDContact *> *all;
@property (nonatomic, strong) NSArray<NSString *> *sectionTitles;
@property (nonatomic, strong) NSDictionary<NSString *, NSArray<QDContact *> *> *sections;
@property (nonatomic, strong) NSArray<QDContact *> *filtered;
@property (nonatomic, strong) UISearchController *search;
@property (nonatomic, strong) NSCache *avatarCache;
@end

@implementation ContactsViewController

- (instancetype)init {
    if ((self = [super initWithStyle:UITableViewStylePlain])) {
        self.title = @"Danh bạ";
        self.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"Danh bạ"
                                                        image:[UIImage systemImageNamed:@"person.crop.circle"]
                                                selectedImage:[UIImage systemImageNamed:@"person.crop.circle.fill"]];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.store = [CNContactStore new];
    self.avatarCache = [NSCache new];
    self.navigationController.navigationBar.prefersLargeTitles = YES;
    self.tableView.rowHeight = 60;
    self.tableView.sectionIndexColor = UIColor.systemGreenColor;

    self.search = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.search.searchResultsUpdater = self;
    self.search.obscuresBackgroundDuringPresentation = NO;
    self.search.searchBar.placeholder = @"Tìm tên hoặc số";
    self.navigationItem.searchController = self.search;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    self.definesPresentationContext = YES;

    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(reload)
                                               name:CNContactStoreDidChangeNotification object:nil];
    [self requestAndLoad];
}

- (void)requestAndLoad {
    CNAuthorizationStatus st = [CNContactStore authorizationStatusForEntityType:CNEntityTypeContacts];
    if (st == CNAuthorizationStatusNotDetermined) {
        [self.store requestAccessForEntityType:CNEntityTypeContacts completionHandler:^(BOOL granted, NSError *e) {
            dispatch_async(dispatch_get_main_queue(), ^{ [self reload]; });
        }];
        return;
    }
    [self reload];
}

- (void)reload {
    if ([CNContactStore authorizationStatusForEntityType:CNEntityTypeContacts] != CNAuthorizationStatusAuthorized) {
        [self showDenied];
        return;
    }
    self.tableView.backgroundView = nil;

    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSArray *keys = @[CNContactPhoneNumbersKey, CNContactGivenNameKey, CNContactFamilyNameKey,
                          [CNContactFormatter descriptorForRequiredKeysForStyle:CNContactFormatterStyleFullName]];
        CNContactFetchRequest *req = [[CNContactFetchRequest alloc] initWithKeysToFetch:keys];
        req.sortOrder = CNContactSortOrderUserDefault;

        NSMutableArray<QDContact *> *list = [NSMutableArray array];
        [self.store enumerateContactsWithFetchRequest:req error:nil usingBlock:^(CNContact *c, BOOL *stop) {
            if (!c.phoneNumbers.count) return;
            NSMutableOrderedSet *nums = [NSMutableOrderedSet orderedSet];
            for (CNLabeledValue<CNPhoneNumber *> *lv in c.phoneNumbers) {
                NSString *n = QDCleanNumber(lv.value.stringValue);
                if (n.length) [nums addObject:n];
            }
            if (!nums.count) return;

            QDContact *q = [QDContact new];
            q.name = [CNContactFormatter stringFromContact:c style:CNContactFormatterStyleFullName] ?: nums.firstObject;
            q.numbers = nums.array;

            NSMutableString *ini = [NSMutableString string];
            for (NSString *part in [q.name componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceCharacterSet]) {
                if (part.length && ini.length < 2)
                    [ini appendString:[[part substringWithRange:[part rangeOfComposedCharacterSequenceAtIndex:0]] uppercaseString]];
            }
            q.initials = ini.length ? ini : @"#";

            NSString *folded = foldVN(q.name);
            NSString *first = folded.length ? [[folded substringWithRange:[folded rangeOfComposedCharacterSequenceAtIndex:0]] uppercaseString] : @"#";
            unichar ch = first.length ? [first characterAtIndex:0] : '#';
            q.section = (ch >= 'A' && ch <= 'Z') ? first : @"#";
            NSMutableArray *normNums = [NSMutableArray array];
            for (NSString *n in q.numbers) [normNums addObject:QDNormalizeVN(n)];
            q.searchKey = [[folded lowercaseString] stringByAppendingFormat:@" %@ %@",
                           [q.numbers componentsJoinedByString:@" "], [normNums componentsJoinedByString:@" "]];
            [list addObject:q];
        }];

        NSMutableDictionary<NSString *, NSMutableArray *> *groups = [NSMutableDictionary dictionary];
        for (QDContact *q in list) {
            if (!groups[q.section]) groups[q.section] = [NSMutableArray array];
            [groups[q.section] addObject:q];
        }
        NSArray *titles = [groups.allKeys sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
            if ([a isEqualToString:@"#"]) return NSOrderedDescending;
            if ([b isEqualToString:@"#"]) return NSOrderedAscending;
            return [a compare:b];
        }];

        dispatch_async(dispatch_get_main_queue(), ^{
            self.all = list;
            self.sections = groups;
            self.sectionTitles = titles;
            [self updateSearchResultsForSearchController:self.search];
            if (!list.count) [self showMessage:@"Danh bạ chưa có số điện thoại nào" button:nil];
        });
    });
}

- (void)showDenied {
    self.all = @[];
    self.sections = @{};
    self.sectionTitles = @[];
    [self.tableView reloadData];
    [self showMessage:@"Chưa có quyền xem danh bạ.\nVào Cài đặt → Phone Magic → bật Danh bạ." button:@"Mở Cài đặt"];
}

- (void)showMessage:(NSString *)msg button:(NSString *)buttonTitle {
    UIView *bg = [UIView new];
    UILabel *l = [UILabel new];
    l.text = msg;
    l.numberOfLines = 0;
    l.textAlignment = NSTextAlignmentCenter;
    l.textColor = UIColor.secondaryLabelColor;
    UIStackView *st = [[UIStackView alloc] initWithArrangedSubviews:@[l]];
    st.axis = UILayoutConstraintAxisVertical;
    st.spacing = 12;
    st.alignment = UIStackViewAlignmentCenter;
    if (buttonTitle) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        [b setTitle:buttonTitle forState:UIControlStateNormal];
        [b addTarget:self action:@selector(openSettings) forControlEvents:UIControlEventTouchUpInside];
        [st addArrangedSubview:b];
    }
    st.translatesAutoresizingMaskIntoConstraints = NO;
    [bg addSubview:st];
    [st.centerYAnchor constraintEqualToAnchor:bg.centerYAnchor].active = YES;
    [st.leadingAnchor constraintEqualToAnchor:bg.leadingAnchor constant:32].active = YES;
    [st.trailingAnchor constraintEqualToAnchor:bg.trailingAnchor constant:-32].active = YES;
    self.tableView.backgroundView = bg;
}

- (void)openSettings {
    [UIApplication.sharedApplication openURL:[NSURL URLWithString:UIApplicationOpenSettingsURLString] options:@{} completionHandler:nil];
}

#pragma mark - Tìm kiếm

- (BOOL)isSearching {
    return self.search.searchBar.text.length > 0;
}

- (void)updateSearchResultsForSearchController:(UISearchController *)sc {
    NSString *q = [foldVN(sc.searchBar.text ?: @"") lowercaseString];
    q = [q stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    if (q.length) {
        NSString *digits = QDCleanNumber(q);
        NSMutableArray *out = [NSMutableArray array];
        for (QDContact *c in self.all) {
            if ([c.searchKey containsString:q] || (digits.length >= 3 && [c.searchKey containsString:digits])) [out addObject:c];
        }
        self.filtered = out;
    } else {
        self.filtered = nil;
    }
    [self.tableView reloadData];
}

#pragma mark - Bảng

- (QDContact *)contactAt:(NSIndexPath *)ip {
    if ([self isSearching]) return self.filtered[ip.row];
    return self.sections[self.sectionTitles[ip.section]][ip.row];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv {
    return [self isSearching] ? 1 : self.sectionTitles.count;
}

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    return [self isSearching] ? self.filtered.count : self.sections[self.sectionTitles[s]].count;
}

- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s {
    return [self isSearching] ? nil : self.sectionTitles[s];
}

- (NSArray<NSString *> *)sectionIndexTitlesForTableView:(UITableView *)tv {
    return [self isSearching] ? nil : self.sectionTitles;
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *cell = [tv dequeueReusableCellWithIdentifier:@"c"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"c"];
    QDContact *c = [self contactAt:ip];

    cell.textLabel.text = c.name;
    cell.textLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightMedium];

    NSString *first = c.numbers.firstObject;
    NSMutableArray *parts = [NSMutableArray arrayWithObject:QDFormatNumber(first)];
    NSString *carrier = QDCarrierFor(first);
    if (carrier) [parts addObject:carrier];
    if (c.numbers.count > 1) [parts addObject:[NSString stringWithFormat:@"+%lu số", (unsigned long)c.numbers.count - 1]];
    cell.detailTextLabel.text = [parts componentsJoinedByString:@" · "];
    cell.detailTextLabel.textColor = UIColor.secondaryLabelColor;

    UIImage *img = [self.avatarCache objectForKey:c.initials];
    if (!img) {
        img = initialsImage(c.initials, 40);
        [self.avatarCache setObject:img forKey:c.initials];
    }
    cell.imageView.image = img;

    UIImageView *phone = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"phone.fill"]];
    phone.tintColor = UIColor.systemGreenColor;
    cell.accessoryView = phone;
    return cell;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    QDContact *c = [self contactAt:ip];
    UITableViewCell *cell = [tv cellForRowAtIndexPath:ip];

    UIAlertController *a = [UIAlertController alertControllerWithTitle:c.name message:nil
                                                        preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSString *n in c.numbers) {
        NSString *carrier = QDCarrierFor(n);
        NSString *t = carrier ? [NSString stringWithFormat:@"Gọi %@ (%@)", QDFormatNumber(n), carrier]
                              : [NSString stringWithFormat:@"Gọi %@", QDFormatNumber(n)];
        [a addAction:[UIAlertAction actionWithTitle:t style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
            [NSUserDefaults.standardUserDefaults setObject:n forKey:@"lastNumber"];
            QDDial(n);
        }]];
    }
    for (NSString *n in c.numbers) {
        if (QDNormalizeVN(n).length < 8) continue;
        NSString *t = c.numbers.count > 1 ? [NSString stringWithFormat:@"Tìm trên Zalo: %@", QDFormatNumber(QDNormalizeVN(n))] : @"Tìm trên Zalo";
        [a addAction:[UIAlertAction actionWithTitle:t style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { QDOpenZalo(n); }]];
    }
    if (c.numbers.count == 1) {
        NSString *n = c.numbers.firstObject;
        [a addAction:[UIAlertAction actionWithTitle:@"Chép vào bàn phím" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
            UITabBarController *tbc = self.tabBarController;
            for (UIViewController *vc in tbc.viewControllers) {
                if ([vc isKindOfClass:DialViewController.class]) {
                    [(DialViewController *)vc setNumberString:n];
                    tbc.selectedViewController = vc;
                    break;
                }
            }
        }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = cell ?: tv;
    a.popoverPresentationController.sourceRect = (cell ?: tv).bounds;
    [self presentViewController:a animated:YES completion:nil];
}

@end
