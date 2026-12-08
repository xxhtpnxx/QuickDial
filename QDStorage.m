#import "QDStorage.h"
#import "QDBackup.h"

#define CRXS_ROOT   @"/var/mobile/Library/CallRecorderXS"
#define CRXS_REC    CRXS_ROOT @"/Recordings"
#define CRXS_RAW    CRXS_ROOT @"/Raw"
#define CRXS_INDEX  CRXS_REC @"/index.plist"
#define CRXS_N_UPDATED "com.htpn.crxs.updated"
#define CH_DIR      @"/var/mobile/Library/CallHistoryDB"

@implementation QDStorageInfo
@end

static unsigned long long QDDirSize(NSString *dir, NSUInteger *files) {
    unsigned long long total = 0;
    NSUInteger n = 0;
    NSDirectoryEnumerator *en = [NSFileManager.defaultManager enumeratorAtURL:[NSURL fileURLWithPath:dir]
        includingPropertiesForKeys:@[NSURLFileSizeKey, NSURLIsRegularFileKey] options:0 errorHandler:nil];
    for (NSURL *u in en) {
        NSNumber *reg = nil, *size = nil;
        [u getResourceValue:&reg forKey:NSURLIsRegularFileKey error:nil];
        if (!reg.boolValue) continue;
        [u getResourceValue:&size forKey:NSURLFileSizeKey error:nil];
        total += size.unsignedLongLongValue;
        n++;
    }
    if (files) *files = n;
    return total;
}

static unsigned long long QDFileSize(NSString *p) {
    return [[NSFileManager.defaultManager attributesOfItemAtPath:p error:nil] fileSize];
}

NSString *QDBytesText(unsigned long long b) {
    NSByteCountFormatter *f = [NSByteCountFormatter new];
    f.countStyle = NSByteCountFormatterCountStyleFile;
    f.allowsNonnumericFormatting = NO;
    return [f stringFromByteCount:(long long)b];
}

void QDStorageMeasure(void (^done)(QDStorageInfo *)) {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        QDStorageInfo *i = [QDStorageInfo new];
        i.historyBytes = QDDirSize(CH_DIR, NULL);
        NSUInteger n = 0;
        i.recBytes = QDDirSize(CRXS_REC, &n);
        NSArray *idx = [NSArray arrayWithContentsOfFile:CRXS_INDEX];
        i.recCount = idx ? idx.count : n;
        i.rawBytes = QDDirSize(CRXS_RAW, NULL);
        NSArray *bk = QDBackupList();
        i.backupCount = bk.count;
        for (NSString *p in bk) i.backupBytes += QDFileSize(p);
        NSString *bid = NSBundle.mainBundle.bundleIdentifier ?: @"com.tweak.quickdial";
        i.prefsBytes = QDFileSize([NSString stringWithFormat:@"/var/mobile/Library/Preferences/%@.plist", bid]);
        dispatch_async(dispatch_get_main_queue(), ^{ done(i); });
    });
}

static BOOL QDRecIsOld(NSDictionary *r, NSInteger days) {
    if (![r isKindOfClass:NSDictionary.class] || [r[@"starred"] boolValue]) return NO;
    NSDate *d = r[@"date"];
    return [d isKindOfClass:NSDate.class] && -d.timeIntervalSinceNow > days * 86400.0;
}

static unsigned long long QDRecSize(NSDictionary *r) {
    unsigned long long s = [r[@"size"] unsignedLongLongValue];
    if (!s && [r[@"file"] length]) s = QDFileSize([CRXS_REC stringByAppendingPathComponent:r[@"file"]]);
    return s;
}

void QDStoragePreviewOldRecordings(NSInteger days, NSUInteger *count, unsigned long long *bytes) {
    NSUInteger c = 0; unsigned long long b = 0;
    for (NSDictionary *r in [NSArray arrayWithContentsOfFile:CRXS_INDEX] ?: @[]) {
        if (!QDRecIsOld(r, days)) continue;
        c++; b += QDRecSize(r);
    }
    if (count) *count = c;
    if (bytes) *bytes = b;
}

NSUInteger QDStorageDeleteOldRecordings(NSInteger days, unsigned long long *freed) {
    NSMutableArray *idx = [[NSArray arrayWithContentsOfFile:CRXS_INDEX] mutableCopy];
    if (!idx) { if (freed) *freed = 0; return 0; }
    NSUInteger removed = 0; unsigned long long f = 0;
    for (NSInteger i = (NSInteger)idx.count - 1; i >= 0; i--) {
        NSDictionary *r = idx[i];
        if (!QDRecIsOld(r, days)) continue;
        f += QDRecSize(r);
        if ([r[@"file"] length]) [NSFileManager.defaultManager removeItemAtPath:[CRXS_REC stringByAppendingPathComponent:r[@"file"]] error:nil];
        [idx removeObjectAtIndex:i];
        removed++;
    }
    if (removed) {
        [idx writeToFile:CRXS_INDEX atomically:YES];
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFSTR(CRXS_N_UPDATED), NULL, NULL, YES);
    }
    if (freed) *freed = f;
    return removed;
}

NSUInteger QDStoragePruneBackups(NSUInteger keep, unsigned long long *freed) {
    NSArray *list = QDBackupList();   // mới nhất trước
    NSUInteger removed = 0; unsigned long long f = 0;
    for (NSUInteger i = keep; i < list.count; i++) {
        unsigned long long s = QDFileSize(list[i]);
        if ([NSFileManager.defaultManager removeItemAtPath:list[i] error:nil]) { removed++; f += s; }
    }
    if (freed) *freed = f;
    return removed;
}
