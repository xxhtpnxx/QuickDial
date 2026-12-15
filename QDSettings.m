#import "QDSettings.h"

NSString *const QDSettingsChangedNotification = @"QDSettingsChanged";

static id get(NSString *k) { return [NSUserDefaults.standardUserDefaults objectForKey:k]; }
static CGFloat clampF(id v, CGFloat def, CGFloat lo, CGFloat hi) {
    CGFloat x = v ? [v doubleValue] : def;
    return MAX(lo, MIN(hi, x));
}

QDKeyTheme QDSettingKeyTheme(void) { id v = get(@"set.keyTheme"); return v ? (QDKeyTheme)[v integerValue] : QDKeyThemeImage; }
BOOL QDSettingKeySound(void)       { id v = get(@"set.keySound"); return v ? [v boolValue] : YES; }
BOOL QDSettingKeyHaptic(void)      { id v = get(@"set.keyHaptic"); return v ? [v boolValue] : YES; }
CGFloat QDSettingKeySize(void)     { return round(clampF(get(@"set.keySize"), 78, 60, 86)); }
CGFloat QDSettingRecentsFont(void) { return round(clampF(get(@"set.recentsFont"), 17, 13, 22)); }
CGFloat QDSettingChipFont(void)    { return round(clampF(get(@"set.chipFont"), 13, 10, 16)); }
CGFloat QDSettingChipWidth(void)   { return round(clampF(get(@"set.chipWidth"), 100, 60, 100)); }
CGFloat QDSettingChipHeight(void)  { return round(clampF(get(@"set.chipHeight"), 100, 80, 130)); }
CGFloat QDSettingChipAlpha(void)   { return round(clampF(get(@"set.chipAlpha"), 100, 0, 100)); }
CGFloat QDSettingChipRadius(void)  { return round(clampF(get(@"set.chipRadius"), 10, 0, 16)); }
NSInteger QDSettingRecentCount(void) {
    NSInteger v = [get(@"set.recentCount") integerValue];
    return (v == 4 || v == 6 || v == 8) ? v : 6;
}
CGFloat QDSettingSummaryRadius(void) { return round(clampF(get(@"set.summaryRadius"), 12, 0, 12)); }
CGFloat QDSettingOffsetFavs(void)    { return round(clampF(get(@"set.offFavs"), 0, -60, 60)); }
CGFloat QDSettingOffsetSummary(void) { return round(clampF(get(@"set.offSummary"), 0, -60, 60)); }
CGFloat QDSettingOffsetRecents(void) { return round(clampF(get(@"set.offRecents"), 0, -60, 60)); }
static UIColor *QDColorFromHex(NSString *h, UIColor *def) {
    if (![h isKindOfClass:NSString.class] || h.length != 7 || ![h hasPrefix:@"#"]) return def;
    unsigned v = 0;
    [[NSScanner scannerWithString:[h substringFromIndex:1]] scanHexInt:&v];
    return [UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0 green:((v >> 8) & 0xFF) / 255.0 blue:(v & 0xFF) / 255.0 alpha:1];
}
NSString *QDHexFromColor(UIColor *c) {
    CGFloat r = 0, g = 0, b = 0, a = 0;
    [c getRed:&r green:&g blue:&b alpha:&a];
    return [NSString stringWithFormat:@"#%02X%02X%02X", (int)round(MAX(0, MIN(1, r)) * 255), (int)round(MAX(0, MIN(1, g)) * 255), (int)round(MAX(0, MIN(1, b)) * 255)];
}
UIColor *QDSettingColorAll(void)   { return QDColorFromHex(get(@"set.colorAll"), [UIColor colorWithRed:1 green:0.839 blue:0.039 alpha:1]); }
UIColor *QDSettingColorToday(void) { return QDColorFromHex(get(@"set.colorToday"), [UIColor colorWithRed:0.169 green:0.851 blue:0.788 alpha:1]); }
CGFloat QDSettingSearchHeight(void) { return round(clampF(get(@"set.searchHeight"), 28, 20, 40)); }
CGFloat QDSettingSearchWidth(void)  { return round(clampF(get(@"set.searchWidth"), 100, 50, 100)); }
CGFloat QDSettingSearchRadius(void) { return round(clampF(get(@"set.searchRadius"), 7, 0, 20)); }
NSInteger QDSettingChipLayout(void) { id v = get(@"set.chipLayout"); return (v && [v integerValue] == 0) ? 0 : 1; }
NSInteger QDSettingChipOrderStyle(void) { NSInteger x = [get(@"set.chipOrder") integerValue]; return (x >= 0 && x <= 3) ? x : 0; }
NSInteger QDSettingSearchLine(void) { id v = get(@"set.searchLine"); NSInteger x = v ? [v integerValue] : 2; return (x >= 0 && x <= 3) ? x : 2; }

NSInteger QDSettingHistoryLimit(void) {
    NSInteger v = [get(@"set.historyLimit") integerValue];
    if (v < 500 || v > 5000) return 1000;
    return (v / 500) * 500;
}

void QDSettingSet(NSString *key, id value) {
    [NSUserDefaults.standardUserDefaults setObject:value forKey:key];
    [NSNotificationCenter.defaultCenter postNotificationName:QDSettingsChangedNotification object:key];
}

void QDSettingsReset(void) {
    for (NSString *k in @[@"set.keyTheme", @"set.keySound", @"set.keyHaptic", @"set.keySize", @"set.recentsFont", @"set.chipFont", @"set.historyLimit", @"set.chipWidth", @"set.chipHeight", @"set.chipAlpha", @"set.chipRadius", @"set.recentCount", @"set.chipLayout", @"set.summaryRadius", @"set.offFavs", @"set.offSummary", @"set.offRecents", @"set.colorAll", @"set.colorToday", @"set.searchHeight", @"set.searchWidth", @"set.searchRadius", @"set.searchLine"])
        [NSUserDefaults.standardUserDefaults removeObjectForKey:k];
    [NSNotificationCenter.defaultCenter postNotificationName:QDSettingsChangedNotification object:nil];
}
