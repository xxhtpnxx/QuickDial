#import "QDNumberPopover.h"
#import "PhoneUtils.h"
#import "QDSimPicker.h"

// View có lớp nền là gradient (nền đầu khung, quả cầu số thứ tự)
@interface QDGradView : UIView
@end
@implementation QDGradView
+ (Class)layerClass { return CAGradientLayer.class; }
- (CAGradientLayer *)grad { return (CAGradientLayer *)self.layer; }
@end

// Nút có nền gradient
@interface QDGradButton : UIButton
@end
@implementation QDGradButton
+ (Class)layerClass { return CAGradientLayer.class; }
- (void)setHighlighted:(BOOL)h {
    [super setHighlighted:h];
    [UIView animateWithDuration:0.12 animations:^{
        self.transform = h ? CGAffineTransformMakeScale(0.94, 0.94) : CGAffineTransformIdentity;
    }];
}
@end

// Nhãn viên thuốc có lề trong
@interface QDPillLabel : UILabel
@end
@implementation QDPillLabel
- (CGSize)intrinsicContentSize {
    CGSize s = [super intrinsicContentSize];
    return CGSizeMake(s.width + 16, s.height + 4);
}
- (void)drawTextInRect:(CGRect)r { [super drawTextInRect:UIEdgeInsetsInsetRect(r, UIEdgeInsetsMake(2, 8, 2, 8))]; }
@end

static UIColor *QDMix(UIColor *a, UIColor *b, CGFloat t) {
    CGFloat r1, g1, b1, a1, r2, g2, b2, a2;
    [a getRed:&r1 green:&g1 blue:&b1 alpha:&a1];
    [b getRed:&r2 green:&g2 blue:&b2 alpha:&a2];
    return [UIColor colorWithRed:r1 + (r2 - r1) * t green:g1 + (g2 - g1) * t blue:b1 + (b2 - b1) * t alpha:1];
}

static UIColor *QDHex(unsigned v) {
    return [UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0 green:((v >> 8) & 0xFF) / 255.0 blue:(v & 0xFF) / 255.0 alpha:1];
}

@interface QDNumberPopover ()
@property (nonatomic, strong) UIControl *backdrop;
@property (nonatomic, strong) UIView *card, *arrow;
@property (nonatomic, strong) QDPillLabel *toast;
@end

@implementation QDNumberPopover

- (QDPillLabel *)pill:(NSString *)text fg:(UIColor *)fg bg:(UIColor *)bg {
    QDPillLabel *p = [QDPillLabel new];
    p.text = text;
    p.font = [UIFont systemFontOfSize:11 weight:UIFontWeightHeavy];
    p.textColor = fg;
    p.backgroundColor = bg;
    p.layer.cornerRadius = 9;
    p.layer.masksToBounds = YES;
    [p setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    return p;
}

- (QDGradButton *)action:(NSString *)title symbol:(NSString *)sym from:(unsigned)c1 to:(unsigned)c2 fg:(UIColor *)fg sel:(SEL)sel {
    QDGradButton *b = [QDGradButton buttonWithType:UIButtonTypeCustom];
    UIButtonConfiguration *cfg = [UIButtonConfiguration plainButtonConfiguration];
    cfg.image = [UIImage systemImageNamed:sym withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:19 weight:UIImageSymbolWeightSemibold]];
    cfg.imagePlacement = NSDirectionalRectEdgeTop;
    cfg.imagePadding = 4;
    cfg.baseForegroundColor = fg;
    cfg.contentInsets = NSDirectionalEdgeInsetsMake(6, 2, 6, 2);
    cfg.attributedTitle = [[NSAttributedString alloc] initWithString:title attributes:@{
        NSFontAttributeName: [UIFont systemFontOfSize:12 weight:UIFontWeightHeavy]}];
    b.configuration = cfg;
    CAGradientLayer *g = (CAGradientLayer *)b.layer;
    g.colors = @[(id)QDHex(c1).CGColor, (id)QDHex(c2).CGColor];
    g.startPoint = CGPointMake(0.2, 0); g.endPoint = CGPointMake(0.8, 1);
    g.cornerRadius = 16;
    g.shadowColor = QDHex(c2).CGColor; g.shadowOpacity = 0.45; g.shadowRadius = 7; g.shadowOffset = CGSizeMake(0, 3);
    [b.heightAnchor constraintEqualToConstant:58].active = YES;
    [b addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (void)build {
    UIColor *col = self.color ?: UIColor.systemBlueColor;
    UIColor *cardBg = [UIColor colorWithRed:0.137 green:0.141 blue:0.157 alpha:1];

    self.backdrop = [UIControl new];
    self.backdrop.backgroundColor = [UIColor colorWithWhite:0 alpha:0.55];
    [self.backdrop addTarget:self action:@selector(dismiss) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:self.backdrop];

    self.card = [UIView new];
    self.card.backgroundColor = cardBg;
    self.card.layer.cornerRadius = 20;
    self.card.layer.borderWidth = 1.5;
    self.card.layer.borderColor = col.CGColor;
    self.card.layer.shadowColor = col.CGColor;
    self.card.layer.shadowOpacity = 0.55;
    self.card.layer.shadowRadius = 14;
    self.card.layer.shadowOffset = CGSizeZero;

    self.arrow = [UIView new];
    self.arrow.backgroundColor = QDMix(cardBg, col, 0.3);
    self.arrow.layer.borderColor = col.CGColor;
    self.arrow.layer.borderWidth = 1.5;
    self.arrow.layer.cornerRadius = 3;
    self.arrow.bounds = CGRectMake(0, 0, 16, 16);
    self.arrow.transform = CGAffineTransformMakeRotation(M_PI_4);
    [self addSubview:self.arrow];
    [self addSubview:self.card];

    UIView *clip = [UIView new];           // nội dung bo góc, tách khỏi bóng của card
    clip.translatesAutoresizingMaskIntoConstraints = NO;
    clip.layer.cornerRadius = 20;
    clip.clipsToBounds = YES;
    [self.card addSubview:clip];

    // Phần đầu: nền chuyển từ màu loại cuộc gọi sang nền khung
    QDGradView *head = [QDGradView new];
    head.translatesAutoresizingMaskIntoConstraints = NO;
    CAGradientLayer *hg = (CAGradientLayer *)head.layer;
    hg.colors = @[(id)QDMix(cardBg, col, 0.38).CGColor, (id)cardBg.CGColor];
    hg.startPoint = CGPointMake(0, 0); hg.endPoint = CGPointMake(0.9, 1);
    [head addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapDetail)]];

    QDGradView *ball = [QDGradView new];   // quả cầu số thứ tự
    ball.translatesAutoresizingMaskIntoConstraints = NO;
    CAGradientLayer *bg = (CAGradientLayer *)ball.layer;
    bg.type = kCAGradientLayerRadial;
    bg.colors = @[(id)UIColor.whiteColor.CGColor, (id)col.CGColor, (id)QDMix(col, UIColor.blackColor, 0.45).CGColor];
    bg.locations = @[@0, @0.45, @1];
    bg.startPoint = CGPointMake(0.35, 0.3); bg.endPoint = CGPointMake(1.05, 1.05);
    bg.cornerRadius = 23;
    bg.shadowColor = col.CGColor; bg.shadowOpacity = 0.9; bg.shadowRadius = 8; bg.shadowOffset = CGSizeZero;
    UILabel *num = [UILabel new];
    num.translatesAutoresizingMaskIntoConstraints = NO;
    num.text = self.order;
    num.font = [UIFont monospacedDigitSystemFontOfSize:21 weight:UIFontWeightHeavy];
    num.textColor = [UIColor colorWithWhite:0.05 alpha:1];
    [ball addSubview:num];

    UILabel *name = [UILabel new];
    name.text = self.title;
    name.font = [UIFont systemFontOfSize:18 weight:UIFontWeightHeavy];
    name.textColor = UIColor.whiteColor;
    name.lineBreakMode = NSLineBreakByTruncatingTail;

    UIStackView *pills = [[UIStackView alloc] init];
    pills.axis = UILayoutConstraintAxisHorizontal;
    pills.spacing = 5;
    pills.alignment = UIStackViewAlignmentCenter;
    if (self.kindText.length) [pills addArrangedSubview:[self pill:self.kindText fg:col bg:[col colorWithAlphaComponent:0.2]]];
    UIColor *sc = QDCarrierColor(self.source);
    if (self.source.length) [pills addArrangedSubview:[self pill:self.source fg:UIColor.whiteColor bg:sc ?: [UIColor colorWithWhite:0.35 alpha:1]]];
    UIColor *nc = QDCarrierColor(self.network);
    if (self.network.length) [pills addArrangedSubview:[self pill:self.network fg:UIColor.whiteColor bg:nc ?: [UIColor colorWithWhite:0.35 alpha:1]]];
    [pills addArrangedSubview:[UIView new]];

    UIStackView *texts = [[UIStackView alloc] init];
    texts.axis = UILayoutConstraintAxisVertical;
    texts.spacing = 4;
    texts.alignment = UIStackViewAlignmentFill;
    [texts addArrangedSubview:name];
    if (self.phoneText.length) {
        UILabel *ph = [UILabel new];
        ph.text = self.phoneText;
        ph.font = [UIFont monospacedDigitSystemFontOfSize:14 weight:UIFontWeightMedium];
        ph.textColor = [UIColor colorWithWhite:0.9 alpha:1];
        [texts addArrangedSubview:ph];
    }
    [texts addArrangedSubview:pills];

    UIImageView *chev = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"]];
    chev.tintColor = [UIColor colorWithWhite:0.6 alpha:1];
    [chev setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [chev setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    UIStackView *headRow = [[UIStackView alloc] initWithArrangedSubviews:@[ball, texts, chev]];
    headRow.translatesAutoresizingMaskIntoConstraints = NO;
    headRow.axis = UILayoutConstraintAxisHorizontal;
    headRow.spacing = 12;
    headRow.alignment = UIStackViewAlignmentCenter;
    [head addSubview:headRow];

    // Hàng trên, ở giữa: icon vuông SIM 1 / SIM 2 (máy 2 SIM) hoặc một nút Gọi
    UIStackView *callRow = [[UIStackView alloc] init];
    callRow.axis = UILayoutConstraintAxisHorizontal;
    callRow.spacing = 14;
    callRow.alignment = UIStackViewAlignmentCenter;
    if (self.sims.count >= 2 && self.onSim) {
        UIColor *ac = QDSimAccentColor();
        for (NSInteger i = 0; i < 2; i++) {
            UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
            b.tag = i;
            b.accessibilityLabel = [NSString stringWithFormat:@"Gọi bằng SIM %ld", (long)i + 1];
            [b setImage:QDSimIcon(i + 1) forState:UIControlStateNormal];
            b.imageView.contentMode = UIViewContentModeScaleAspectFill;
            b.contentHorizontalAlignment = UIControlContentHorizontalAlignmentFill;
            b.contentVerticalAlignment = UIControlContentVerticalAlignmentFill;
            b.imageView.layer.cornerRadius = 17;
            b.imageView.layer.cornerCurve = kCACornerCurveContinuous;
            b.imageView.clipsToBounds = YES;
            b.layer.cornerRadius = 18;
            b.layer.cornerCurve = kCACornerCurveContinuous;
            b.layer.borderWidth = 1.5;
            b.layer.borderColor = ac.CGColor;
            b.layer.shadowColor = ac.CGColor;
            b.layer.shadowOpacity = 0.75;
            b.layer.shadowRadius = 9;
            b.layer.shadowOffset = CGSizeZero;
            [b.widthAnchor constraintEqualToConstant:74].active = YES;
            [b.heightAnchor constraintEqualToConstant:74].active = YES;
            [b addTarget:self action:@selector(tapSim:) forControlEvents:UIControlEventTouchUpInside];
            [b addTarget:self action:@selector(simDown:) forControlEvents:UIControlEventTouchDown | UIControlEventTouchDragEnter];
            [b addTarget:self action:@selector(simUp:) forControlEvents:UIControlEventTouchUpOutside | UIControlEventTouchCancel | UIControlEventTouchDragExit];
            [callRow addArrangedSubview:b];
        }
    } else {
        QDGradButton *call = [self action:@"Gọi" symbol:@"phone.fill" from:0x4ADE80 to:0x16A34A fg:UIColor.whiteColor sel:@selector(tapCall)];
        [call.widthAnchor constraintEqualToConstant:160].active = YES;
        [callRow addArrangedSubview:call];
    }
    UIStackView *callWrap = [[UIStackView alloc] initWithArrangedSubviews:@[callRow]];
    callWrap.axis = UILayoutConstraintAxisVertical;
    callWrap.alignment = UIStackViewAlignmentCenter;

    UIStackView *acts = [[UIStackView alloc] initWithArrangedSubviews:@[
        [self action:@"Zalo" symbol:@"message.fill" from:0x4AA8FF to:0x0062E6 fg:UIColor.whiteColor sel:@selector(tapZalo)],
        [self action:@"Tìm căn" symbol:@"magnifyingglass" from:0x5B9DFF to:0x1877F2 fg:UIColor.whiteColor sel:@selector(tapFacebook)],
        [self action:@"Sao chép" symbol:@"doc.on.doc.fill" from:0xFFE45C to:0xF5A300 fg:QDHex(0x2A1F00) sel:@selector(tapCopy)],
        [self action:@"Thông tin" symbol:@"info.circle.fill" from:0xC084FC to:0x7C3AED fg:UIColor.whiteColor sel:@selector(tapDetail)],
        [self action:@"Sửa" symbol:@"pencil" from:0xFF9F43 to:0xFF4F6D fg:UIColor.whiteColor sel:@selector(tapEdit)]]];
    acts.axis = UILayoutConstraintAxisHorizontal;
    acts.spacing = 8;
    acts.distribution = UIStackViewDistributionFillEqually;
    if (!self.onZalo) {
        UIButton *z = (UIButton *)acts.arrangedSubviews[0];
        z.alpha = 0.35;
        z.enabled = NO;
    }
    if (!self.onFacebook) {
        UIButton *f = (UIButton *)acts.arrangedSubviews[1];
        f.alpha = 0.35;
        f.enabled = NO;
    }
    acts.spacing = 6;

    self.toast = [self pill:@"" fg:QDHex(0xFFD60A) bg:[QDHex(0xFFD60A) colorWithAlphaComponent:0.16]];
    self.toast.font = [UIFont systemFontOfSize:12 weight:UIFontWeightBold];
    self.toast.hidden = YES;
    UIStackView *toastRow = [[UIStackView alloc] initWithArrangedSubviews:@[self.toast]];
    toastRow.alignment = UIStackViewAlignmentCenter;
    toastRow.axis = UILayoutConstraintAxisVertical;

    UIStackView *body = [[UIStackView alloc] initWithArrangedSubviews:@[callWrap, acts, toastRow]];
    body.translatesAutoresizingMaskIntoConstraints = NO;
    body.axis = UILayoutConstraintAxisVertical;
    body.spacing = 10;
    [clip addSubview:head];
    [clip addSubview:body];

    [NSLayoutConstraint activateConstraints:@[
        [clip.topAnchor constraintEqualToAnchor:self.card.topAnchor],
        [clip.bottomAnchor constraintEqualToAnchor:self.card.bottomAnchor],
        [clip.leadingAnchor constraintEqualToAnchor:self.card.leadingAnchor],
        [clip.trailingAnchor constraintEqualToAnchor:self.card.trailingAnchor],
        [head.topAnchor constraintEqualToAnchor:clip.topAnchor],
        [head.leadingAnchor constraintEqualToAnchor:clip.leadingAnchor],
        [head.trailingAnchor constraintEqualToAnchor:clip.trailingAnchor],
        [headRow.topAnchor constraintEqualToAnchor:head.topAnchor constant:14],
        [headRow.bottomAnchor constraintEqualToAnchor:head.bottomAnchor constant:-10],
        [headRow.leadingAnchor constraintEqualToAnchor:head.leadingAnchor constant:14],
        [headRow.trailingAnchor constraintEqualToAnchor:head.trailingAnchor constant:-12],
        [ball.widthAnchor constraintEqualToConstant:46],
        [ball.heightAnchor constraintEqualToConstant:46],
        [num.centerXAnchor constraintEqualToAnchor:ball.centerXAnchor],
        [num.centerYAnchor constraintEqualToAnchor:ball.centerYAnchor],
        [body.topAnchor constraintEqualToAnchor:head.bottomAnchor constant:4],
        [body.leadingAnchor constraintEqualToAnchor:clip.leadingAnchor constant:12],
        [body.trailingAnchor constraintEqualToAnchor:clip.trailingAnchor constant:-12],
        [body.bottomAnchor constraintEqualToAnchor:clip.bottomAnchor constant:-12],
    ]];
}

- (void)showInView:(UIView *)root anchor:(UIView *)anchor band:(UIView *)band {
    [self build];
    self.frame = root.bounds;
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.backdrop.frame = self.bounds;
    self.backdrop.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [root addSubview:self];

    CGRect a = [anchor convertRect:anchor.bounds toView:root];
    CGRect bandR = [band convertRect:band.bounds toView:root];
    CGFloat w = MIN(root.bounds.size.width - 16, MAX(bandR.size.width + 8, 320));
    CGFloat x = MAX(8, MIN(CGRectGetMidX(bandR) - w / 2, root.bounds.size.width - 8 - w));
    CGSize fit = [self.card systemLayoutSizeFittingSize:CGSizeMake(w, UILayoutFittingCompressedSize.height)
                         withHorizontalFittingPriority:UILayoutPriorityRequired verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
    CGFloat h = fit.height;
    CGFloat bottomLimit = root.bounds.size.height - root.safeAreaInsets.bottom - 8;
    BOOL below = CGRectGetMaxY(a) + 10 + h <= bottomLimit || CGRectGetMinY(a) - 10 - h < root.safeAreaInsets.top;
    CGFloat y = below ? CGRectGetMaxY(a) + 10 : CGRectGetMinY(a) - 10 - h;
    self.card.frame = CGRectMake(x, y, w, h);
    self.arrow.center = CGPointMake(MAX(x + 26, MIN(CGRectGetMidX(a), x + w - 26)), below ? y + 0.5 : y + h - 0.5);

    // Ô vừa chạm nổi lên trên lớp tối, viền sáng
    UIView *ring = [[UIView alloc] initWithFrame:CGRectInset(a, -2, -2)];
    ring.userInteractionEnabled = NO;
    ring.layer.cornerRadius = anchor.layer.cornerRadius + 2;
    ring.layer.borderWidth = 2;
    ring.layer.borderColor = (self.color ?: UIColor.whiteColor).CGColor;
    ring.layer.shadowColor = ring.layer.borderColor;
    ring.layer.shadowOpacity = 0.8;
    ring.layer.shadowRadius = 8;
    ring.layer.shadowOffset = CGSizeZero;
    [self insertSubview:ring aboveSubview:self.backdrop];
    UIView *snap = [anchor snapshotViewAfterScreenUpdates:NO];
    if (snap) { snap.frame = a; snap.userInteractionEnabled = NO; [self insertSubview:snap belowSubview:ring]; }

    self.alpha = 0;
    CGPoint anchorPt = CGPointMake((self.arrow.center.x - x) / w, below ? 0 : 1);
    self.card.layer.anchorPoint = anchorPt;
    self.card.frame = CGRectMake(x, y, w, h);
    self.card.transform = CGAffineTransformMakeScale(0.85, 0.85);
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
    [UIView animateWithDuration:0.32 delay:0 usingSpringWithDamping:0.78 initialSpringVelocity:0.6 options:0 animations:^{
        self.alpha = 1;
        self.card.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (void)dismiss {
    [UIView animateWithDuration:0.16 animations:^{
        self.alpha = 0;
        self.card.transform = CGAffineTransformMakeScale(0.92, 0.92);
    } completion:^(BOOL f) { [self removeFromSuperview]; }];
}

- (void)finish:(void (^)(void))block {
    void (^b)(void) = [block copy];
    [self dismiss];
    if (b) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.18 * NSEC_PER_SEC)), dispatch_get_main_queue(), b);
}

- (void)tapCall { [self finish:self.onCall]; }
- (void)tapSim:(UIButton *)b {
    NSDictionary *sim = b.tag < (NSInteger)self.sims.count ? self.sims[b.tag] : nil;
    void (^cb)(NSDictionary *) = self.onSim;
    if (!sim || !cb) return;
    [self finish:^{ cb(sim); }];
}
- (void)simDown:(UIButton *)b { [UIView animateWithDuration:0.1 animations:^{ b.transform = CGAffineTransformMakeScale(0.92, 0.92); }]; }
- (void)simUp:(UIButton *)b { [UIView animateWithDuration:0.12 animations:^{ b.transform = CGAffineTransformIdentity; }]; }
- (void)tapZalo { [self finish:self.onZalo]; }
- (void)tapFacebook { [self finish:self.onFacebook]; }
- (void)tapEdit { [self finish:self.onEdit]; }
- (void)tapDetail { [self finish:self.onDetail]; }

- (void)tapCopy {
    if (self.clipText.length) UIPasteboard.generalPasteboard.string = self.clipText;
    [[[UINotificationFeedbackGenerator alloc] init] notificationOccurred:UINotificationFeedbackTypeSuccess];
    self.toast.text = [@"✓ Đã chép " stringByAppendingString:self.phoneText ?: self.title ?: @""];
    if (self.toast.hidden) {
        self.toast.hidden = NO;
        CGRect f = self.card.frame;
        CGSize fit = [self.card systemLayoutSizeFittingSize:CGSizeMake(f.size.width, UILayoutFittingCompressedSize.height)
                             withHorizontalFittingPriority:UILayoutPriorityRequired verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
        BOOL above = self.arrow.center.y > CGRectGetMidY(f);
        if (above) f.origin.y -= fit.height - f.size.height;
        f.size.height = fit.height;
        [UIView animateWithDuration:0.2 animations:^{
            self.card.bounds = CGRectMake(0, 0, f.size.width, f.size.height);
            self.card.center = CGPointMake(f.origin.x + f.size.width * self.card.layer.anchorPoint.x,
                                           f.origin.y + f.size.height * self.card.layer.anchorPoint.y);
            [self.card layoutIfNeeded];
        }];
    }
    __weak typeof(self) ws = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (ws.superview) [ws dismiss];
    });
}

@end
