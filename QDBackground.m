#import "QDBackground.h"
#import <objc/runtime.h>

UIColor *QDBGColorFromHex(NSString *hex, UIColor *fallback) {
    if (![hex isKindOfClass:NSString.class] || hex.length < 7) return fallback;
    unsigned v = 0;
    [[NSScanner scannerWithString:[hex substringFromIndex:1]] scanHexInt:&v];
    return [UIColor colorWithRed:((v >> 16) & 255) / 255.0 green:((v >> 8) & 255) / 255.0 blue:(v & 255) / 255.0 alpha:1];
}
NSString *QDBGHexFromColor(UIColor *c) {
    CGFloat r = 0, g = 0, b = 0, a = 0;
    [c getRed:&r green:&g blue:&b alpha:&a];
    return [NSString stringWithFormat:@"#%02X%02X%02X", (int)lround(MAX(0, MIN(1, r)) * 255),
            (int)lround(MAX(0, MIN(1, g)) * 255), (int)lround(MAX(0, MIN(1, b)) * 255)];
}
NSString *QDBGImagePath(NSString *target) {
    return [NSString stringWithFormat:@"/var/mobile/Library/PhoneMagic/%@.jpg", target];
}
NSArray<NSString *> *QDBGModeNames(void) {
    return @[@"Mặc định", @"Một màu", @"Chuyển màu 2 tông", @"Neon tím → xanh ngọc", @"Ảnh nền", @"Quầng sáng"];
}

@implementation QDBGView {
    CAGradientLayer *_grad, *_glow1, *_glow2;
    UIImageView *_img;
    UIView *_shade;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.userInteractionEnabled = NO;
        self.clipsToBounds = YES;
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _img = [[UIImageView alloc] initWithFrame:self.bounds];
        _img.contentMode = UIViewContentModeScaleAspectFill;
        _img.clipsToBounds = YES;
        [self addSubview:_img];
        _shade = [[UIView alloc] initWithFrame:self.bounds];
        _shade.backgroundColor = UIColor.blackColor;
        [self addSubview:_shade];
        _grad = [CAGradientLayer layer];
        _glow1 = [CAGradientLayer layer]; _glow1.type = kCAGradientLayerRadial;
        _glow2 = [CAGradientLayer layer]; _glow2.type = kCAGradientLayerRadial;
        [self.layer insertSublayer:_grad atIndex:0];
        [self.layer addSublayer:_glow1];
        [self.layer addSublayer:_glow2];
        _opacity = 1;
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _grad.frame = self.bounds;
    _img.frame = self.bounds;
    _shade.frame = self.bounds;
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height, s = MAX(w, h) * 0.9;
    _glow1.frame = CGRectMake(-s * 0.3, -s * 0.35, s, s);
    _glow2.frame = CGRectMake(w - s * 0.7, h - s * 0.65, s, s);
    [CATransaction commit];
}
- (void)refresh {
    UIColor *c1 = self.color1 ?: [UIColor colorWithRed:0.16 green:0.08 blue:0.27 alpha:1];
    UIColor *c2 = self.color2 ?: [UIColor colorWithRed:0.04 green:0.23 blue:0.23 alpha:1];
    self.backgroundColor = UIColor.clearColor;
    _grad.hidden = _glow1.hidden = _glow2.hidden = YES;
    _img.hidden = _shade.hidden = YES;
    switch (self.mode) {
        case QDBGSolid: self.backgroundColor = c1; break;
        case QDBGGradient:
            _grad.hidden = NO;
            _grad.colors = @[(id)c1.CGColor, (id)c2.CGColor];
            _grad.startPoint = CGPointMake(0, 0); _grad.endPoint = CGPointMake(1, 1);
            break;
        case QDBGNeon:
            _grad.hidden = NO;
            _grad.colors = @[(id)[UIColor colorWithRed:0.106 green:0.043 blue:0.18 alpha:1].CGColor,
                             (id)[UIColor colorWithRed:0.07 green:0.07 blue:0.227 alpha:1].CGColor,
                             (id)[UIColor colorWithRed:0.024 green:0.173 blue:0.173 alpha:1].CGColor];
            _grad.startPoint = CGPointMake(0.3, 0); _grad.endPoint = CGPointMake(0.7, 1);
            break;
        case QDBGImage:
            self.backgroundColor = UIColor.blackColor;
            _img.hidden = !self.image; _img.image = self.image;
            _shade.hidden = NO; _shade.alpha = self.dim;
            break;
        case QDBGGlow: {
            self.backgroundColor = [UIColor colorWithRed:0.027 green:0.027 blue:0.047 alpha:1];
            _glow1.hidden = _glow2.hidden = NO;
            for (int i = 0; i < 2; i++) {
                CAGradientLayer *g = i ? _glow2 : _glow1;
                UIColor *c = i ? c2 : c1;
                g.colors = @[(id)[c colorWithAlphaComponent:0.55].CGColor, (id)[c colorWithAlphaComponent:0].CGColor];
                g.startPoint = CGPointMake(0.5, 0.5); g.endPoint = CGPointMake(1, 1);
            }
            break;
        }
        default: break;
    }
    self.alpha = self.opacity;
    [self setNeedsLayout];
}
@end

#pragma mark - Nền app

BOOL QDAppBackgroundActive(void) { return [NSUserDefaults.standardUserDefaults integerForKey:@"set.appBgMode"] != QDBGDefault; }
UIColor *QDAppPanelColor(UIColor *original) { return QDAppBackgroundActive() ? [UIColor colorWithWhite:1 alpha:0.08] : original; }   // lớp kính sáng nhẹ, đồng bộ với nền
void QDAppStyleHeader(UIView *v) {
    if (![v isKindOfClass:UITableViewHeaderFooterView.class]) return;
    UITableViewHeaderFooterView *h = (UITableViewHeaderFooterView *)v;
    UIBackgroundConfiguration *bc = [UIBackgroundConfiguration listPlainHeaderFooterConfiguration];
    if (QDAppBackgroundActive()) bc.backgroundColor = [UIColor colorWithWhite:1 alpha:0.06];
    h.backgroundConfiguration = bc;
}

static const void *kBGKey = &kBGKey, *kObsKey = &kObsKey;

static void qdApply(UIViewController *vc) {
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    NSInteger mode = [ud integerForKey:@"set.appBgMode"];
    QDBGView *bg = objc_getAssociatedObject(vc, kBGKey);
    UITableView *tv = [vc isKindOfClass:UITableViewController.class] ? ((UITableViewController *)vc).tableView : nil;
    if (mode == QDBGDefault) {
        [bg removeFromSuperview];
        if (tv) tv.backgroundView = nil;
        else if (vc.isViewLoaded && [vc.view.backgroundColor isEqual:UIColor.clearColor]) vc.view.backgroundColor = UIColor.systemBackgroundColor;
        objc_setAssociatedObject(vc, kBGKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    if (!bg) {
        bg = [[QDBGView alloc] initWithFrame:vc.view.bounds];
        objc_setAssociatedObject(vc, kBGKey, bg, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    bg.mode = mode;
    bg.color1 = QDBGColorFromHex([ud stringForKey:@"set.appBg1"], nil);
    bg.color2 = QDBGColorFromHex([ud stringForKey:@"set.appBg2"], nil);
    bg.dim = [ud objectForKey:@"set.appBgDim"] ? [ud doubleForKey:@"set.appBgDim"] / 100.0 : 0.45;
    bg.opacity = 1;
    bg.image = mode == QDBGImage ? [UIImage imageWithContentsOfFile:QDBGImagePath(@"app")] : nil;
    [bg refresh];
    if (tv) {
        tv.backgroundView = bg;
    } else {
        vc.view.backgroundColor = UIColor.clearColor;
        bg.frame = vc.view.bounds;
        if (bg.superview != vc.view) [vc.view insertSubview:bg atIndex:0];
        else [vc.view sendSubviewToBack:bg];
        for (UIView *v in vc.view.subviews)   // bảng/lưới con trong suốt để thấy nền
            if (([v isKindOfClass:UITableView.class] || [v isKindOfClass:UICollectionView.class]) && v != bg) v.backgroundColor = UIColor.clearColor;
    }
}

void QDApplyAppBackground(UIViewController *vc) {
    if (!vc) return;
    qdApply(vc);
    __weak UIViewController *w0 = vc;
    dispatch_async(dispatch_get_main_queue(), ^{ if (w0) qdApply(w0); });   // sau khi viewDidLoad dựng xong bảng/lưới
    if (!objc_getAssociatedObject(vc, kObsKey)) {
        __weak UIViewController *w = vc;
        id o = [NSNotificationCenter.defaultCenter addObserverForName:@"QDSettingsChanged" object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) {
            if (w) qdApply(w);
        }];
        objc_setAssociatedObject(vc, kObsKey, o, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}
