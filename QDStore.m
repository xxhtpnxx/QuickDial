// Đọc lịch sử cuộc gọi của iOS + danh bạ để dùng cho tab Gần đây và gợi ý ở Bàn phím.

#import "QDStore.h"
#import "PhoneUtils.h"
#import "QDSettings.h"
#import <Contacts/Contacts.h>
#import <sqlite3.h>
#import <dlfcn.h>
#import <objc/runtime.h>

@implementation QDCall
@end

static NSString *const kDBPath = @"/var/mobile/Library/CallHistoryDB/CallHistory.storedata";

static NSString *appNameForProvider(NSString *p) {
    if (![p isKindOfClass:NSString.class] || !p.length) return nil;
    NSString *l = p.lowercaseString;
    if ([l containsString:@"telephony"]) return nil;
    if ([l containsString:@"facetime"]) return @"FaceTime";
    if ([l containsString:@"zalo"] || [l containsString:@"zingalo"] || [l containsString:@"vng"]) return @"Zalo";
    if ([l containsString:@"messenger"] || [l containsString:@"facebook"]) return @"Messenger";
    if ([l containsString:@"whatsapp"]) return @"WhatsApp";
    if ([l containsString:@"telegram"]) return @"Telegram";
    if ([l containsString:@"viber"]) return @"Viber";
    if ([l containsString:@"skype"]) return @"Skype";
    return [p componentsSeparatedByString:@"."].lastObject;
}

static NSString *columnString(sqlite3_stmt *st, int i) {
    int type = sqlite3_column_type(st, i);
    if (type == SQLITE_NULL) return nil;
    if (type == SQLITE_BLOB) {
        const void *b = sqlite3_column_blob(st, i);
        int len = sqlite3_column_bytes(st, i);
        if (!b || len <= 0) return nil;
        return [[NSString alloc] initWithBytes:b length:len encoding:NSUTF8StringEncoding];
    }
    const unsigned char *t = sqlite3_column_text(st, i);
    return t ? [NSString stringWithUTF8String:(const char *)t] : nil;
}

// Giải mã danh sách người tham gia cuộc gọi (CHHandle) → mã gọi thật (vd mã Zalo dài "ZIDF…")
static void decodeParticipant(NSData *data, NSString **value, NSInteger *type) {
    if (!data.length) return;
    dlopen("/System/Library/PrivateFrameworks/CallHistory.framework/CallHistory", RTLD_LAZY);
    @try {
        NSError *e = nil;
        NSKeyedUnarchiver *ua = [[NSKeyedUnarchiver alloc] initForReadingFromData:data error:&e];
        if (!ua) return;
        ua.requiresSecureCoding = NO;
        id obj = [ua decodeObjectForKey:NSKeyedArchiveRootObjectKey];
        [ua finishDecoding];
        id h = nil;
        if ([obj isKindOfClass:NSSet.class]) h = [(NSSet *)obj anyObject];
        else if ([obj isKindOfClass:NSArray.class]) h = [(NSArray *)obj firstObject];
        else h = obj;
        id v = [h valueForKey:@"value"];
        if ([v isKindOfClass:NSString.class] && [v length]) *value = v;
        id t = [h valueForKey:@"type"];
        if ([t respondsToSelector:@selector(integerValue)]) *type = [t integerValue];
    } @catch (NSException *ex) {}
}

static NSString *gHandleSource = @"chưa đọc";

static NSArray<NSString *> *tableColumns(sqlite3 *db, NSString *table) {
    NSMutableArray *out = [NSMutableArray array];
    sqlite3_stmt *st = NULL;
    NSString *q = [NSString stringWithFormat:@"PRAGMA table_info(%@)", table];
    if (sqlite3_prepare_v2(db, q.UTF8String, -1, &st, NULL) == SQLITE_OK) {
        while (sqlite3_step(st) == SQLITE_ROW) {
            const unsigned char *n = sqlite3_column_text(st, 1);
            if (n) [out addObject:[NSString stringWithUTF8String:(const char *)n]];
        }
    }
    sqlite3_finalize(st);
    return out;
}

// Bảng ZHANDLE + bảng nối người tham gia: Z_PK cuộc gọi → @[giá trị, kiểu]
static NSDictionary<NSNumber *, NSArray *> *participantHandles(sqlite3 *db) {
    NSMutableArray *tables = [NSMutableArray array];
    sqlite3_stmt *st = NULL;
    if (sqlite3_prepare_v2(db, "SELECT name FROM sqlite_master WHERE type='table'", -1, &st, NULL) == SQLITE_OK) {
        while (sqlite3_step(st) == SQLITE_ROW) {
            const unsigned char *n = sqlite3_column_text(st, 0);
            if (n) [tables addObject:[NSString stringWithUTF8String:(const char *)n]];
        }
    }
    sqlite3_finalize(st);
    if (![tables containsObject:@"ZHANDLE"]) { gHandleSource = @"không có bảng ZHANDLE"; return @{}; }
    NSString *join = nil;
    for (NSString *t in tables) {
        NSString *u = t.uppercaseString;
        if ([u hasPrefix:@"Z_"] && [u containsString:@"PARTICIPANT"] && [u containsString:@"HANDLE"]) { join = t; break; }
    }
    if (!join) { gHandleSource = @"không có bảng nối"; return @{}; }
    NSString *callCol = nil, *handleCol = nil;
    for (NSString *c in tableColumns(db, join)) {
        NSString *u = c.uppercaseString;
        if ([u containsString:@"CALL"]) callCol = c;
        else if ([u containsString:@"HANDLE"]) handleCol = c;
    }
    NSArray *hcols = tableColumns(db, @"ZHANDLE");
    if (!callCol || !handleCol || ![hcols containsObject:@"ZVALUE"]) {
        gHandleSource = [NSString stringWithFormat:@"%@: thiếu cột (%@)", join, [tableColumns(db, join) componentsJoinedByString:@","]];
        return @{};
    }
    NSString *typeCol = [hcols containsObject:@"ZTYPE"] ? @"h.ZTYPE" : @"0";
    NSString *q = [NSString stringWithFormat:@"SELECT j.%@, h.ZVALUE, %@ FROM %@ j JOIN ZHANDLE h ON h.Z_PK = j.%@", callCol, typeCol, join, handleCol];
    NSMutableDictionary *map = [NSMutableDictionary dictionary];
    if (sqlite3_prepare_v2(db, q.UTF8String, -1, &st, NULL) == SQLITE_OK) {
        while (sqlite3_step(st) == SQLITE_ROW) {
            NSString *v = columnString(st, 1);
            if (v.length) map[@(sqlite3_column_int64(st, 0))] = @[v, @(sqlite3_column_int(st, 2))];
        }
        gHandleSource = [NSString stringWithFormat:@"bảng %@ (%lu mã)", join, (unsigned long)map.count];
    } else {
        gHandleSource = [NSString stringWithFormat:@"lỗi đọc %@: %s", join, sqlite3_errmsg(db)];
    }
    sqlite3_finalize(st);
    return map;
}

NSString *QDHandleSource(void) { return gHandleSource; }

static NSArray<QDCall *> *loadFromSQLiteRange(NSString **err, NSDate *from, NSDate *to) {
    sqlite3 *db = NULL;
    if (sqlite3_open_v2(kDBPath.UTF8String, &db, SQLITE_OPEN_READONLY, NULL) != SQLITE_OK) {
        if (err) *err = [NSString stringWithFormat:@"Không mở được lịch sử cuộc gọi (%s)", db ? sqlite3_errmsg(db) : "?"];
        sqlite3_close(db);
        return nil;
    }

    NSMutableSet *cols = [NSMutableSet set];
    sqlite3_stmt *st = NULL;
    if (sqlite3_prepare_v2(db, "PRAGMA table_info(ZCALLRECORD)", -1, &st, NULL) == SQLITE_OK) {
        while (sqlite3_step(st) == SQLITE_ROW) {
            const unsigned char *n = sqlite3_column_text(st, 1);
            if (n) [cols addObject:[NSString stringWithUTF8String:(const char *)n]];
        }
    }
    sqlite3_finalize(st);
    if (![cols containsObject:@"ZADDRESS"] || ![cols containsObject:@"ZDATE"]) {
        if (err) *err = @"Không đọc được bảng lịch sử cuộc gọi";
        sqlite3_close(db);
        return nil;
    }

    NSArray *want = @[@"ZADDRESS", @"ZDATE", @"ZDURATION", @"ZORIGINATED", @"ZANSWERED", @"ZSERVICE_PROVIDER", @"ZNAME", @"ZHANDLE_TYPE"];
    NSMutableArray *sel = [NSMutableArray array];
    for (NSString *c in want) [sel addObject:[cols containsObject:c] ? c : @"NULL"];
    // Cột chứa người tham gia cuộc gọi (tên khác nhau theo bản iOS)
    NSString *partCol = nil;
    for (NSString *c in cols) {
        NSString *u = c.uppercaseString;
        if ([u containsString:@"PARTICIPANT"] && [u containsString:@"HANDLE"] && [u containsString:@"REMOTE"]) { partCol = c; break; }
    }
    [sel addObject:partCol ?: @"NULL"];
    [sel addObject:@"Z_PK"];
    NSDictionary<NSNumber *, NSArray *> *handles = participantHandles(db);
    NSString *where = (from && to) ? [NSString stringWithFormat:@" WHERE ZDATE >= %f AND ZDATE < %f",
                                      from.timeIntervalSinceReferenceDate, to.timeIntervalSinceReferenceDate] : @"";
    long limit = (from && to) ? 5000 : (long)QDSettingHistoryLimit();
    NSString *sql = [NSString stringWithFormat:@"SELECT %@ FROM ZCALLRECORD%@ ORDER BY ZDATE DESC LIMIT %ld",
                     [sel componentsJoinedByString:@", "], where, limit];

    NSMutableArray *out = [NSMutableArray array];
    if (sqlite3_prepare_v2(db, sql.UTF8String, -1, &st, NULL) == SQLITE_OK) {
        while (sqlite3_step(st) == SQLITE_ROW) {
            QDCall *c = [QDCall new];
            NSString *addr = columnString(st, 0) ?: @"";
            NSString *norm = QDNormalizeVN(addr);
            c.number = norm.length ? norm : addr;
            c.date = [NSDate dateWithTimeIntervalSinceReferenceDate:sqlite3_column_double(st, 1)];
            c.duration = sqlite3_column_double(st, 2);
            BOOL originated = sqlite3_column_int(st, 3) != 0;
            BOOL answered = sqlite3_column_int(st, 4) != 0 || c.duration > 0;
            c.providerId = columnString(st, 5);
            c.app = appNameForProvider(c.providerId);
            c.name = columnString(st, 6);
            c.handleType = sqlite3_column_int(st, 7);   // 1 = mã chung (ID app), 2 = số điện thoại, 3 = email
            if (c.app && sqlite3_column_type(st, 8) == SQLITE_BLOB) {
                NSData *blob = [NSData dataWithBytes:sqlite3_column_blob(st, 8) length:sqlite3_column_bytes(st, 8)];
                NSString *hv = nil; NSInteger ht = 0;
                decodeParticipant(blob, &hv, &ht);
                if (hv.length) { c.dialHandle = hv; if (ht > 0) c.handleType = ht; }
            }
            if (c.app) {
                NSArray *jh = handles[@(sqlite3_column_int64(st, 9))];
                if (jh) {
                    c.dialHandle = jh[0];
                    NSInteger t = [jh[1] integerValue];
                    if (t > 0) c.handleType = t;
                }
            }
            c.kind = originated ? (answered ? QDCallOut : QDCallCancelled) : (answered ? QDCallIn : QDCallMissed);
            c.count = 1;
            [out addObject:c];
        }
    } else if (err) {
        *err = [NSString stringWithFormat:@"Không đọc được lịch sử cuộc gọi (%s)", sqlite3_errmsg(db)];
    }
    sqlite3_finalize(st);
    sqlite3_close(db);
    return out;
}

// Cách dự phòng: framework CallHistory của Apple
static NSArray<QDCall *> *loadFromSQLite(NSString **err) { return loadFromSQLiteRange(err, nil, nil); }

static NSArray<QDCall *> *loadFromFramework(void) {
    dlopen("/System/Library/PrivateFrameworks/CallHistory.framework/CallHistory", RTLD_LAZY);
    Class cls = objc_getClass("CHManager");
    if (!cls) return nil;
    NSArray *recent = nil;
    @try {
        id m = [cls new];
        recent = [m valueForKey:@"recentCalls"];
    } @catch (NSException *e) { return nil; }
    if (![recent isKindOfClass:NSArray.class]) return nil;

    NSMutableArray *out = [NSMutableArray array];
    for (id r in recent) {
        @try {
            QDCall *c = [QDCall new];
            NSString *addr = [r valueForKey:@"callerId"];
            if (![addr isKindOfClass:NSString.class]) addr = @"";
            NSString *norm = QDNormalizeVN(addr);
            c.number = norm.length ? norm : addr;
            c.date = [r valueForKey:@"date"];
            c.duration = [[r valueForKey:@"duration"] doubleValue];
            unsigned status = [[r valueForKey:@"callStatus"] unsignedIntValue];
            c.kind = (status & 8) ? QDCallMissed : (status & 16) ? QDCallCancelled : (status & 2) ? QDCallOut : QDCallIn;
            id sp = [r valueForKey:@"serviceProvider"];
            c.providerId = [sp isKindOfClass:NSString.class] ? sp : nil;
            @try { c.handleType = [[r valueForKey:@"handleType"] integerValue]; } @catch (NSException *e) {}
            @try {
                id hs = [r valueForKey:@"remoteParticipantHandles"];
                id h = [hs respondsToSelector:@selector(anyObject)] ? [hs anyObject] : nil;
                id v = [h valueForKey:@"value"];
                if ([v isKindOfClass:NSString.class] && [v length]) {
                    c.dialHandle = v;
                    NSInteger t = [[h valueForKey:@"type"] integerValue];
                    if (t > 0) c.handleType = t;
                }
            } @catch (NSException *e) {}
            c.app = appNameForProvider(c.providerId);
            c.count = 1;
            if ([c.date isKindOfClass:NSDate.class]) [out addObject:c];
        } @catch (NSException *e) {}
    }
    [out sortUsingComparator:^NSComparisonResult(QDCall *a, QDCall *b) { return [b.date compare:a.date]; }];
    NSInteger limit = QDSettingHistoryLimit();
    if ((NSInteger)out.count > limit) [out removeObjectsInRange:NSMakeRange(limit, out.count - limit)];
    return out;
}

// Gộp các cuộc liên tiếp cùng số, cùng loại, cùng ngày
#pragma mark - Lưu trữ riêng (giữ lịch sử lâu hơn iOS, kiểu CallLog)

static NSString *const kArchivePath = @"/var/mobile/Library/PhoneMagic/CallArchive.plist";
NSInteger QDArchiveLimit(void) {
    NSInteger v = [[NSUserDefaults.standardUserDefaults objectForKey:@"set.archiveLimit"] integerValue];
    return v >= 100 ? MIN(v, 10000) : 5000;
}
static NSString *QDArchiveKey(QDCall *c) {
    return [NSString stringWithFormat:@"%.0f|%@|%@", floor(c.date.timeIntervalSince1970), c.number ?: @"", c.app ?: @""];
}
static NSArray<QDCall *> *QDArchiveLoad(void) {
    NSArray *arr = [NSArray arrayWithContentsOfFile:kArchivePath];
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *d in arr) {
        if (![d isKindOfClass:NSDictionary.class]) continue;
        QDCall *c = [QDCall new];
        c.number = d[@"n"]; c.date = [NSDate dateWithTimeIntervalSince1970:[d[@"d"] doubleValue]];
        c.duration = [d[@"du"] doubleValue]; c.kind = [d[@"k"] integerValue];
        c.app = d[@"a"]; c.dialHandle = d[@"h"]; c.handleType = [d[@"ht"] integerValue]; c.providerId = d[@"p"];
        c.count = 1; c.totalDuration = c.duration;
        [out addObject:c];
    }
    return out;
}
static void QDArchiveSave(NSArray<QDCall *> *calls) {
    NSMutableArray *arr = [NSMutableArray array];
    for (QDCall *c in calls) {
        NSMutableDictionary *d = [NSMutableDictionary dictionary];
        if (c.number) d[@"n"] = c.number;
        d[@"d"] = @(c.date.timeIntervalSince1970); d[@"du"] = @(c.duration); d[@"k"] = @(c.kind);
        if (c.app) d[@"a"] = c.app;
        if (c.dialHandle) d[@"h"] = c.dialHandle;
        if (c.handleType) d[@"ht"] = @(c.handleType);
        if (c.providerId) d[@"p"] = c.providerId;
        [arr addObject:d];
    }
    [NSFileManager.defaultManager createDirectoryAtPath:kArchivePath.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
    [arr writeToFile:kArchivePath atomically:YES];
}
// Gộp cuộc gọi đọc từ iOS với bản lưu riêng; iOS xoá bớt thì vẫn còn trong bản lưu
static NSArray<QDCall *> *QDArchiveMerge(NSArray<QDCall *> *fresh, BOOL save) {
    NSMutableDictionary *byKey = [NSMutableDictionary dictionary];
    for (QDCall *c in QDArchiveLoad()) byKey[QDArchiveKey(c)] = c;
    for (QDCall *c in fresh) byKey[QDArchiveKey(c)] = c;   // bản iOS mới hơn → ghi đè
    NSArray *all = [byKey.allValues sortedArrayUsingComparator:^NSComparisonResult(QDCall *a, QDCall *b) { return [b.date compare:a.date]; }];
    NSInteger lim = QDArchiveLimit();
    if ((NSInteger)all.count > lim) all = [all subarrayWithRange:NSMakeRange(0, lim)];
    if (save) QDArchiveSave(all);
    return all;
}
void QDArchiveClear(void) { [NSFileManager.defaultManager removeItemAtPath:kArchivePath error:nil]; }

static NSArray<QDCall *> *QDGroupConsecutive(NSArray<QDCall *> *raw) {
    NSCalendar *cal = NSCalendar.currentCalendar;
    NSMutableArray<QDCall *> *grouped = [NSMutableArray array];
    for (QDCall *c in raw) {
        QDCall *last = grouped.lastObject;
        if (last && [last.number isEqualToString:c.number] && last.kind == c.kind &&
            ((last.app == nil && c.app == nil) || [last.app isEqualToString:c.app]) &&
            [cal isDate:last.date inSameDayAsDate:c.date]) {
            last.count += 1;
            last.totalDuration += c.duration;
            continue;
        }
        QDCall *g = [QDCall new];
        g.number = c.number; g.name = c.name; g.date = c.date; g.duration = c.duration;
        g.kind = c.kind; g.app = c.app; g.providerId = c.providerId; g.handleType = c.handleType; g.dialHandle = c.dialHandle; g.count = 1; g.totalDuration = c.duration;
        [grouped addObject:g];
    }
    return grouped;
}

// Gộp theo số: mỗi số một dòng, lấy cuộc mới nhất làm đại diện
static NSArray<QDCall *> *QDGroupByNumber(NSArray<QDCall *> *raw) {
    NSMutableDictionary<NSString *, QDCall *> *byNumber = [NSMutableDictionary dictionary];
    NSMutableArray<QDCall *> *merged = [NSMutableArray array];
    for (QDCall *c in raw) {
        QDCall *g = byNumber[c.number];
        if (g) { g.count += 1; g.totalDuration += c.duration; continue; }
        g = [QDCall new];
        g.number = c.number; g.name = c.name; g.date = c.date; g.duration = c.duration;
        g.kind = c.kind; g.app = c.app; g.providerId = c.providerId; g.handleType = c.handleType; g.dialHandle = c.dialHandle; g.count = 1; g.totalDuration = c.duration;
        byNumber[c.number] = g;
        [merged addObject:g];
    }
    return merged;
}

@interface QDStore ()
@property (nonatomic, strong) NSArray<QDCall *> *calls;
@property (nonatomic, strong) NSArray<QDCall *> *mergedCalls;
@property (nonatomic, strong) NSArray<QDCall *> *rawCalls;
@property (nonatomic, copy) NSString *historyError;
@property (nonatomic, copy) NSString *monthStats;
@property (nonatomic, strong) NSDictionary<NSString *, NSString *> *contactNames;   // số → tên
@property (nonatomic, strong) NSArray<NSArray<NSString *> *> *entries;              // [tên, số] để gợi ý
@end

@implementation QDStore

+ (instancetype)shared {
    static QDStore *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [QDStore new]; });
    return s;
}

- (void)loadDay:(NSDate *)day completion:(void (^)(NSArray<QDCall *> *raw, NSArray<QDCall *> *grouped, NSArray<QDCall *> *merged))done {
    NSDictionary *names = self.contactNames ?: @{};
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSCalendar *cal = NSCalendar.currentCalendar;
        NSDate *from = [cal startOfDayForDate:day];
        NSDate *to = [cal dateByAddingUnit:NSCalendarUnitDay value:1 toDate:from options:0];
        NSString *err = nil;
        NSArray<QDCall *> *raw = loadFromSQLiteRange(&err, from, to);
        if (!raw.count) {
            NSMutableArray *fw = [NSMutableArray array];
            for (QDCall *c in loadFromFramework() ?: @[])
                if ([c.date compare:from] != NSOrderedAscending && [c.date compare:to] == NSOrderedAscending) [fw addObject:c];
            if (fw.count) raw = fw;
        }
        if (!raw) raw = @[];
        // Thêm cuộc gọi của ngày đó còn trong bản lưu riêng
        NSMutableSet *have = [NSMutableSet set];
        for (QDCall *c in raw) [have addObject:QDArchiveKey(c)];
        NSMutableArray *mix = [raw mutableCopy];
        for (QDCall *c in QDArchiveLoad())
            if ([c.date compare:from] != NSOrderedAscending && [c.date compare:to] == NSOrderedAscending && ![have containsObject:QDArchiveKey(c)]) [mix addObject:c];
        raw = [mix sortedArrayUsingComparator:^NSComparisonResult(QDCall *a, QDCall *b) { return [b.date compare:a.date]; }];
        for (QDCall *c in raw) { NSString *n = names[c.number]; if (n) c.name = n; }
        NSArray *g = QDGroupConsecutive(raw), *m = QDGroupByNumber(raw);
        dispatch_async(dispatch_get_main_queue(), ^{ if (done) done(raw, g, m); });
    });
}

- (NSString *)nameForNumber:(NSString *)number {
    return self.contactNames[QDNormalizeVN(number)];
}

- (void)reloadWithCompletion:(void (^)(void))done {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        QDReloadLabels();

        // Danh bạ
        NSMutableDictionary *names = [NSMutableDictionary dictionary];
        NSMutableArray *entries = [NSMutableArray array];
        if ([CNContactStore authorizationStatusForEntityType:CNEntityTypeContacts] == CNAuthorizationStatusAuthorized) {
            NSArray *keys = @[CNContactPhoneNumbersKey, [CNContactFormatter descriptorForRequiredKeysForStyle:CNContactFormatterStyleFullName]];
            CNContactFetchRequest *req = [[CNContactFetchRequest alloc] initWithKeysToFetch:keys];
            [[CNContactStore new] enumerateContactsWithFetchRequest:req error:nil usingBlock:^(CNContact *c, BOOL *stop) {
                NSString *name = [CNContactFormatter stringFromContact:c style:CNContactFormatterStyleFullName];
                if (!name.length) return;
                for (CNLabeledValue<CNPhoneNumber *> *lv in c.phoneNumbers) {
                    NSString *n = QDNormalizeVN(lv.value.stringValue);
                    if (n.length < 3) continue;
                    if (!names[n]) { names[n] = name; [entries addObject:@[name, n]]; }
                }
            }];
        }

        // Lịch sử cuộc gọi
        NSString *err = nil;
        NSArray<QDCall *> *raw = loadFromSQLite(&err);
        if (!raw.count) {
            NSArray *fw = loadFromFramework();
            if (fw.count) { raw = fw; err = nil; }
        }
        if (!raw) raw = @[];
        // Lưu trữ riêng: giữ tối đa N cuộc (mặc định 500) kể cả khi iOS đã xoá bớt
        raw = QDArchiveMerge(raw, YES);
        NSInteger showLim = MAX(QDSettingHistoryLimit(), QDArchiveLimit());
        if ((NSInteger)raw.count > showLim) raw = [raw subarrayWithRange:NSMakeRange(0, showLim)];

        for (QDCall *c in raw) {
            NSString *n = names[c.number];
            if (n) c.name = n;
        }

        NSArray<QDCall *> *grouped = QDGroupConsecutive(raw);
        NSArray<QDCall *> *merged = QDGroupByNumber(raw);

        // Số trong lịch sử cũng dùng để gợi ý
        NSMutableSet *seen = [NSMutableSet setWithArray:names.allKeys];
        for (QDCall *c in raw) {
            if (c.number.length >= 8 && ![seen containsObject:c.number]) {
                [seen addObject:c.number];
                [entries addObject:@[c.name ?: @"", c.number]];
            }
        }

        // Thống kê gọi đi tháng này theo nhà mạng (chỉ cuộc gọi điện thoại thường)
        NSCalendar *cal = NSCalendar.currentCalendar;
        NSDate *monthStart = nil;
        [cal rangeOfUnit:NSCalendarUnitMonth startDate:&monthStart interval:NULL forDate:NSDate.date];
        NSMutableDictionary<NSString *, NSNumber *> *byCarrier = [NSMutableDictionary dictionary];
        double total = 0;
        for (QDCall *c in raw) {
            if (c.kind != QDCallOut || c.app || [c.date compare:monthStart] == NSOrderedAscending) continue;
            total += c.duration;
            NSString *carrier = QDCarrierFor(c.number) ?: @"Khác";
            byCarrier[carrier] = @(byCarrier[carrier].doubleValue + c.duration);
        }
        NSString *stats = nil;
        if (raw.count) {
            NSInteger month = [cal component:NSCalendarUnitMonth fromDate:NSDate.date];
            NSMutableArray *parts = [NSMutableArray arrayWithObject:
                [NSString stringWithFormat:@"Tháng %ld · gọi đi %@", (long)month, total > 0 ? QDDurationText(total) : @"0 phút"]];
            NSArray *sorted = [byCarrier keysSortedByValueUsingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) { return [b compare:a]; }];
            for (NSString *k in sorted) [parts addObject:[NSString stringWithFormat:@"%@ %@", k, QDDurationText(byCarrier[k].doubleValue)]];
            stats = [parts componentsJoinedByString:@" · "];
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            self.contactNames = names;
            self.entries = entries;
            self.calls = grouped;
            self.mergedCalls = merged;
            self.rawCalls = raw;
            self.historyError = raw.count ? nil : (err ?: @"Chưa có cuộc gọi nào");
            self.monthStats = stats;
            if (done) done();
        });
    });
}

- (NSArray<NSString *> *)bestSuggestionForDigits:(NSString *)digits {
    NSString *d = QDNormalizeVN(digits);
    if (d.length < 3) return nil;
    NSArray *best = nil;
    for (NSArray *e in self.entries) {
        NSString *n = e[1];
        if ([n isEqualToString:d]) return nil;               // đã gõ đủ số
        if ([n hasPrefix:d]) { best = e; if ([e[0] length]) break; }
        else if (!best && d.length >= 4 && [n containsString:d]) best = e;
    }
    return best;
}

@end
