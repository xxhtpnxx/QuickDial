#import "QDBackup.h"
#import "QDSettings.h"
#import "PhoneUtils.h"

static NSString *const kFormat = @"PhoneMagicBackup";

NSString *QDBackupFolder(void) {
    NSString *dir = @"/var/mobile/Documents/PhoneMagic";
    if (![NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil]) {
        dir = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"PhoneMagic"];
        [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    }
    return dir;
}

NSString *QDBackupCreate(NSString **error) {
    NSString *bid = NSBundle.mainBundle.bundleIdentifier ?: @"com.tweak.quickdial";
    NSDictionary *app = [NSUserDefaults.standardUserDefaults persistentDomainForName:bid] ?: @{};
    NSDictionary *labels = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("PTNumberLabels"), CFSTR("com.apple.mobilephone"))) ?: @{};
    NSDictionary *root = @{
        @"format": kFormat,
        @"version": [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"",
        @"date": [NSDate date],
        @"app": app,
        @"labels": [labels isKindOfClass:NSDictionary.class] ? labels : @{},
    };
    NSError *e = nil;
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:root format:NSPropertyListXMLFormat_v1_0 options:0 error:&e];
    if (!data) { if (error) *error = e.localizedDescription ?: @"Không tạo được dữ liệu"; return nil; }
    NSDateFormatter *f = [NSDateFormatter new];
    f.dateFormat = @"yyyyMMdd-HHmmss";
    NSString *path = [QDBackupFolder() stringByAppendingPathComponent:
                      [NSString stringWithFormat:@"PhoneMagic-%@.plist", [f stringFromDate:[NSDate date]]]];
    if (![data writeToFile:path options:NSDataWritingAtomic error:&e]) {
        if (error) *error = e.localizedDescription ?: @"Không ghi được file";
        return nil;
    }
    return path;
}

NSArray<NSString *> *QDBackupList(void) {
    NSString *dir = QDBackupFolder();
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *n in [NSFileManager.defaultManager contentsOfDirectoryAtPath:dir error:nil] ?: @[])
        if ([n.pathExtension.lowercaseString isEqualToString:@"plist"]) [out addObject:[dir stringByAppendingPathComponent:n]];
    [out sortUsingComparator:^NSComparisonResult(NSString *a, NSString *b) { return [b compare:a]; }];
    return out;
}

static NSDictionary *QDBackupRead(NSString *path) {
    NSData *d = [NSData dataWithContentsOfFile:path];
    if (!d) return nil;
    id root = [NSPropertyListSerialization propertyListWithData:d options:NSPropertyListImmutable format:nil error:nil];
    if (![root isKindOfClass:NSDictionary.class] || ![root[@"format"] isEqual:kFormat]) return nil;
    return root;
}

NSString *QDBackupDescribe(NSString *path) {
    NSDictionary *r = QDBackupRead(path);
    if (!r) return path.lastPathComponent;
    NSDateFormatter *f = [NSDateFormatter new];
    f.dateFormat = @"dd/MM/yyyy HH:mm";
    NSUInteger favs = 0;
    for (NSDictionary *x in r[@"app"][@"favorites"] ?: @[]) if ([x isKindOfClass:NSDictionary.class] && [x[@"number"] length]) favs++;
    return [NSString stringWithFormat:@"%@ · %lu yêu thích · %lu nhãn",
            [r[@"date"] isKindOfClass:NSDate.class] ? [f stringFromDate:r[@"date"]] : path.lastPathComponent,
            (unsigned long)favs, (unsigned long)[r[@"labels"] count]];
}

BOOL QDBackupRestore(NSString *path, NSString **summary) {
    NSDictionary *r = QDBackupRead(path);
    if (!r) { if (summary) *summary = @"File không phải bản sao lưu Phone Magic."; return NO; }
    NSString *bid = NSBundle.mainBundle.bundleIdentifier ?: @"com.tweak.quickdial";
    NSDictionary *app = [r[@"app"] isKindOfClass:NSDictionary.class] ? r[@"app"] : @{};
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    [ud setPersistentDomain:app forName:bid];
    [ud synchronize];

    NSDictionary *labels = [r[@"labels"] isKindOfClass:NSDictionary.class] ? r[@"labels"] : nil;
    if (labels) {
        // Gộp với nhãn đang có (bản sao lưu ưu tiên), không xoá nhãn mới thêm sau khi sao lưu
        NSMutableDictionary *cur = [CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("PTNumberLabels"), CFSTR("com.apple.mobilephone"))) mutableCopy] ?: [NSMutableDictionary dictionary];
        if (![cur isKindOfClass:NSMutableDictionary.class]) cur = [NSMutableDictionary dictionary];
        [cur addEntriesFromDictionary:labels];
        CFPreferencesSetAppValue(CFSTR("PTNumberLabels"), (__bridge CFPropertyListRef)cur, CFSTR("com.apple.mobilephone"));
        CFPreferencesAppSynchronize(CFSTR("com.apple.mobilephone"));
        QDReloadLabels();
    }
    [NSNotificationCenter.defaultCenter postNotificationName:QDSettingsChangedNotification object:nil];
    if (summary) *summary = [NSString stringWithFormat:@"Đã khôi phục: %@", QDBackupDescribe(path)];
    return YES;
}
