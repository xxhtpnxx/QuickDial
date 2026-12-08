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
    for (NSString *k in @[@"set.keyTheme", @"set.keySound", @"set.keyHaptic", @"set.keySize", @"set.recentsFont", @"set.chipFont", @"set.historyLimit", @"set.chipWidth", @"set.chipHeight", @"set.chipAlpha", @"set.chipRadius", @"set.recentCount", @"set.summaryRadius", @"set.offFavs", @"set.offSummary", @"set.offRecents"])
        [NSUserDefaults.standardUserDefaults removeObjectForKey:k];
    [NSNotificationCenter.defaultCenter postNotificationName:QDSettingsChangedNotification object:nil];
}
