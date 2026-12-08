// Bảng gắn nhãn kiểu mới: nhãn chọn nhanh dạng ô viền màu + ô tự gõ + Xoá / Huỷ / Lưu.
#import <UIKit/UIKit.h>
#import "PhoneUtils.h"

NSString *const QDLabelsChangedNotification = @"QDLabelsChanged";

@interface QDLabelSheet : UIViewController <UITextFieldDelegate>
@property (nonatomic, copy) NSString *number;
@property (nonatomic, copy) void (^done)(void);
@property (nonatomic, strong) UITextField *field;
@property (nonatomic, strong) NSArray<UIButton *> *chips;
@end

@implementation QDLabelSheet

+ (NSArray *)quick {
    return @[@[@"Khách", @0x30D158], @[@"Khách xem nhà", @0x30D158], @[@"Chủ nhà", @0xFFD60A], @[@"Môi giới", @0x0A84FF],
             @[@"Giao hàng", @0xFF9F0A], @[@"Ngân hàng", @0x64D2FF], @[@"Quảng cáo", @0xFF453A], @[@"Lừa đảo", @0xFF453A]];
}

static UIColor *QDHex(NSInteger v) {
    return [UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0 green:((v >> 8) & 0xFF) / 255.0 blue:(v & 0xFF) / 255.0 alpha:1];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithWhite:0.11 alpha:1];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    NSString *current = QDLabelFor(self.number);

    UILabel *t = [UILabel new];
    t.text = current ? @"Sửa nhãn" : @"Gắn nhãn";
    t.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    t.textAlignment = NSTextAlignmentCenter;
    UILabel *sub = [UILabel new];
    NSString *carrier = QDCarrierFor(self.number);
    sub.text = carrier ? [NSString stringWithFormat:@"%@ · %@", QDFormatNumber(QDNormalizeVN(self.number)), carrier] : QDFormatNumber(QDNormalizeVN(self.number));
    sub.font = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightRegular];
    sub.textColor = UIColor.secondaryLabelColor;
    sub.textAlignment = NSTextAlignmentCenter;

    // Ô chọn nhanh: 2 hàng × 4
    NSMutableArray *chips = [NSMutableArray array];
    NSMutableArray *rows = [NSMutableArray array];
    NSArray *q = [QDLabelSheet quick];
    for (NSUInteger r = 0; r < 2; r++) {
        NSMutableArray *rc = [NSMutableArray array];
        for (NSUInteger c = 0; c < 4; c++) {
            NSArray *e = q[r * 4 + c];
            UIColor *col = QDHex([e[1] integerValue]);
            UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
            [b setTitle:e[0] forState:UIControlStateNormal];
            [b setTitleColor:col forState:UIControlStateNormal];
            b.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
            b.titleLabel.adjustsFontSizeToFitWidth = YES;
            b.titleLabel.minimumScaleFactor = 0.7;
            b.layer.cornerRadius = 6;
            b.layer.borderWidth = 1;
            b.layer.borderColor = [col colorWithAlphaComponent:0.6].CGColor;
            b.accessibilityValue = e[0];
            [b addTarget:self action:@selector(chipTapped:) forControlEvents:UIControlEventTouchUpInside];
            [b.heightAnchor constraintEqualToConstant:34].active = YES;
            [rc addObject:b];
            [chips addObject:b];
        }
        UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:rc];
        row.distribution = UIStackViewDistributionFillEqually;
        row.spacing = 6;
        [rows addObject:row];
    }
    self.chips = chips;
    UIStackView *grid = [[UIStackView alloc] initWithArrangedSubviews:rows];
    grid.axis = UILayoutConstraintAxisVertical;
    grid.spacing = 6;

    self.field = [UITextField new];
    self.field.placeholder = @"Hoặc tự gõ, ví dụ: Khách xem nhà K30";
    self.field.text = current;
    self.field.borderStyle = UITextBorderStyleRoundedRect;
    self.field.clearButtonMode = UITextFieldViewModeWhileEditing;
    self.field.returnKeyType = UIReturnKeyDone;
    self.field.delegate = self;
    [self.field addTarget:self action:@selector(syncChips) forControlEvents:UIControlEventEditingChanged];
    [self.field.heightAnchor constraintEqualToConstant:40].active = YES;

    UIButton *(^btn)(NSString *, UIColor *, UIColor *, SEL) = ^UIButton *(NSString *title, UIColor *bg, UIColor *fg, SEL sel) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        [b setTitle:title forState:UIControlStateNormal];
        [b setTitleColor:fg forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
        b.backgroundColor = bg;
        b.layer.cornerRadius = 10;
        [b addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
        [b.heightAnchor constraintEqualToConstant:44].active = YES;
        return b;
    };
    NSMutableArray *bs = [NSMutableArray array];
    if (current) [bs addObject:btn(@"Xoá nhãn", [UIColor colorWithRed:0.23 green:0.11 blue:0.11 alpha:1], UIColor.systemRedColor, @selector(removeTapped))];
    [bs addObject:btn(@"Huỷ", [UIColor colorWithWhite:0.17 alpha:1], UIColor.lightGrayColor, @selector(cancelTapped))];
    [bs addObject:btn(@"Lưu", UIColor.systemPinkColor, UIColor.blackColor, @selector(saveTapped))];
    UIStackView *buttons = [[UIStackView alloc] initWithArrangedSubviews:bs];
    buttons.distribution = UIStackViewDistributionFillEqually;
    buttons.spacing = 8;

    UIStackView *st = [[UIStackView alloc] initWithArrangedSubviews:@[t, sub, grid, self.field, buttons]];
    st.axis = UILayoutConstraintAxisVertical;
    st.spacing = 12;
    [st setCustomSpacing:4 afterView:t];
    st.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:st];
    UILayoutGuide *m = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [st.topAnchor constraintEqualToAnchor:m.topAnchor constant:20],
        [st.leadingAnchor constraintEqualToAnchor:m.leadingAnchor constant:16],
        [st.trailingAnchor constraintEqualToAnchor:m.trailingAnchor constant:-16],
    ]];
    [self syncChips];
}

- (void)syncChips {
    NSString *cur = [self.field.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    for (UIButton *b in self.chips) {
        BOOL on = [b.accessibilityValue isEqualToString:cur];
        UIColor *col = [b titleColorForState:UIControlStateNormal];
        b.backgroundColor = on ? [col colorWithAlphaComponent:0.25] : UIColor.clearColor;
        b.layer.borderColor = [col colorWithAlphaComponent:on ? 1 : 0.6].CGColor;
    }
}

- (void)chipTapped:(UIButton *)b {
    [[[UISelectionFeedbackGenerator alloc] init] selectionChanged];
    self.field.text = b.accessibilityValue;
    [self syncChips];
}

- (BOOL)textFieldShouldReturn:(UITextField *)tf { [self saveTapped]; return NO; }

- (void)finish:(NSString *)label {
    QDSetLabel(self.number, label);
    [NSNotificationCenter.defaultCenter postNotificationName:QDLabelsChangedNotification object:nil];
    void (^d)(void) = self.done;
    [self dismissViewControllerAnimated:YES completion:^{ if (d) d(); }];
}
- (void)saveTapped   { [self finish:self.field.text]; }
- (void)removeTapped { [self finish:nil]; }
- (void)cancelTapped { [self dismissViewControllerAnimated:YES completion:nil]; }
@end

void QDAskLabel(UIViewController *from, NSString *number, void (^done)(void)) {
    if (!from || !number.length) return;
    QDLabelSheet *s = [QDLabelSheet new];
    s.number = number;
    s.done = done;
    UISheetPresentationController *sp = s.sheetPresentationController;
    sp.detents = @[UISheetPresentationControllerDetent.mediumDetent, UISheetPresentationControllerDetent.largeDetent];
    sp.prefersGrabberVisible = YES;
    [from presentViewController:s animated:YES completion:nil];
}
