#import <objc/runtime.h>
#import "QDRecordings.h"
#import "QDStore.h"
#import <AVFoundation/AVFoundation.h>
#include <sys/stat.h>

NSString *const QDRecordingsChangedNotification = @"QDRecordingsChanged";
NSString *const QDRecPlaybackNotification = @"QDRecPlayback";

#define CRXS_REC_DIR   @"/var/mobile/Library/CallRecorderXS/Recordings"
#define CRXS_INDEX     CRXS_REC_DIR @"/index.plist"

static NSString *QDRecDigits(NSString *s) {
    if (![s isKindOfClass:NSString.class]) return @"";
    NSMutableString *o = [NSMutableString string];
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        if (c >= '0' && c <= '9') [o appendFormat:@"%C", c];
    }
    if ([o hasPrefix:@"84"] && o.length >= 11) [o replaceCharactersInRange:NSMakeRange(0, 2) withString:@"0"];
    return o;
}

@interface QDRecordings () <AVAudioPlayerDelegate>
@property (nonatomic, strong) NSDictionary<NSString *, NSArray<NSDictionary *> *> *byKey;   // số hoặc ID app -> bản ghi
@property (nonatomic) time_t loadedMtime;
@property (nonatomic) BOOL loading;
@property (nonatomic, strong) NSDate *lastCheck;
@property (nonatomic, strong) AVAudioPlayer *player;
@property (nonatomic, copy, readwrite) NSString *playingID;
@property (nonatomic, strong) NSTimer *timer;
@end

@implementation QDRecordings

+ (instancetype)shared {
    static QDRecordings *s; static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [QDRecordings new]; [s refreshIfNeeded]; });
    return s;
}

#pragma mark - Nạp kho

- (void)refreshIfNeeded {
    if (self.loading) return;
    if (self.lastCheck && -self.lastCheck.timeIntervalSinceNow < 3) return;   // tối đa 1 lần stat / 3s
    self.lastCheck = [NSDate date];
    struct stat st;
    if (stat(CRXS_INDEX.fileSystemRepresentation, &st) != 0) { self.byKey = @{}; return; }
    if (st.st_mtime == self.loadedMtime && self.byKey) return;
    self.loading = YES;
    time_t mt = st.st_mtime;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSArray *idx = [NSArray arrayWithContentsOfFile:CRXS_INDEX];
        NSMutableDictionary *map = [NSMutableDictionary dictionary];
        for (NSDictionary *r in idx) {
            if (![r isKindOfClass:NSDictionary.class] || ![r[@"date"] isKindOfClass:NSDate.class]) continue;
            NSMutableSet *keys = [NSMutableSet set];
            NSString *d = QDRecDigits(r[@"number"]);
            if (d.length >= 3) [keys addObject:d];
            if ([r[@"voipID"] length]) [keys addObject:r[@"voipID"]];
            if ([r[@"number"] length] && d.length < 3) [keys addObject:r[@"number"]];   // bản ghi cũ: số là ID app
            for (NSString *k in keys) {
                NSMutableArray *a = map[k] ?: (map[k] = [NSMutableArray array]);
                [a addObject:r];
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            self.byKey = map;
            self.loadedMtime = mt;
            self.loading = NO;
            [NSNotificationCenter.defaultCenter postNotificationName:QDRecordingsChangedNotification object:nil];
        });
    });
}

- (NSDictionary *)recordForCall:(QDCall *)c {
    if (!c || c.kind == QDCallMissed || c.kind == QDCallCancelled || c.duration < 1) return nil;
    [self refreshIfNeeded];
    NSMutableArray *cands = [NSMutableArray array];
    NSString *d = QDRecDigits(c.number);
    if (d.length >= 3 && self.byKey[d]) [cands addObjectsFromArray:self.byKey[d]];
    if (c.dialHandle.length && self.byKey[c.dialHandle]) [cands addObjectsFromArray:self.byKey[c.dialHandle]];
    if (c.number.length && d.length < 3 && self.byKey[c.number]) [cands addObjectsFromArray:self.byKey[c.number]];
    NSDictionary *best = nil; double bestDt = 181;
    for (NSDictionary *r in cands) {
        // Ghi âm bắt đầu lúc bắt máy, lịch sử ghi lúc bắt đầu gọi -> cho lệch tới 3 phút
        double dt = fabs([r[@"date"] timeIntervalSinceDate:c.date]);
        if (dt < bestDt) { bestDt = dt; best = r; }
    }
    return best;
}

#pragma mark - Phát

- (BOOL)isPlaying { return self.player.playing; }
- (double)currentTime { return self.player.currentTime; }
- (double)duration { return self.player.duration; }

- (void)post { [NSNotificationCenter.defaultCenter postNotificationName:QDRecPlaybackNotification object:nil]; }

- (void)togglePlay:(NSDictionary *)r from:(UIViewController *)host {
    if (!r) return;
    if ([r[@"id"] isEqual:self.playingID] && self.player) {
        if (self.player.playing) [self.player pause]; else [self.player play];
    } else {
        [self.player stop];
        NSString *path = [CRXS_REC_DIR stringByAppendingPathComponent:r[@"file"] ?: @""];
        [AVAudioSession.sharedInstance setCategory:AVAudioSessionCategoryPlayback error:nil];
        [AVAudioSession.sharedInstance setActive:YES error:nil];
        NSError *e = nil;
        self.player = [[AVAudioPlayer alloc] initWithContentsOfURL:[NSURL fileURLWithPath:path] error:&e];
        self.player.delegate = self;
        self.playingID = r[@"id"];
        if (!self.player || ![self.player play]) {
            self.player = nil; self.playingID = nil;
            UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Không phát được"
                message:@"File ghi âm đã bị xoá hoặc bị lỗi." preferredStyle:UIAlertControllerStyleAlert];
            [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
            [host presentViewController:a animated:YES completion:nil];
        }
    }
    [self.timer invalidate];
    if (self.player.playing) {
        __weak typeof(self) ws = self;
        self.timer = [NSTimer scheduledTimerWithTimeInterval:0.2 repeats:YES block:^(NSTimer *t) { [ws post]; }];
    }
    [self post];
}

- (void)stop {
    [self.timer invalidate]; self.timer = nil;
    [self.player stop]; self.player = nil; self.playingID = nil;
    [self post];
}

- (void)audioPlayerDidFinishPlaying:(AVAudioPlayer *)p successfully:(BOOL)ok { [self stop]; }

@end

#pragma mark - Tiện ích giao diện

void QDOpenRecordingInApp(NSDictionary *r) {
    NSString *u = [NSString stringWithFormat:@"crxs://record/%@", r[@"id"] ?: @""];
    [UIApplication.sharedApplication openURL:[NSURL URLWithString:u] options:@{} completionHandler:nil];
}

UIButton *QDRecPlayButton(CGFloat size) {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.frame = CGRectMake(0, 0, size + 10, size + 10);
    objc_setAssociatedObject(b, "qdRecSize", @(size), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    b.tintColor = UIColor.systemBlueColor;
    return b;
}

void QDRecUpdatePlayButton(UIButton *b, NSDictionary *r) {
    QDRecordings *R = QDRecordings.shared;
    BOOL active = [r[@"id"] isEqual:R.playingID];
    BOOL playing = active && R.isPlaying;
    NSNumber *fixed = objc_getAssociatedObject(b, "qdRecSize");
    CGFloat size = fixed ? fixed.doubleValue : b.bounds.size.height - 10;
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:size weight:UIImageSymbolWeightRegular];
    [b setImage:[UIImage systemImageNamed:playing ? @"pause.circle.fill" : (active ? @"play.circle.fill" : @"play.circle")
                        withConfiguration:cfg] forState:UIControlStateNormal];
    b.tintColor = active ? UIColor.systemOrangeColor : UIColor.systemBlueColor;
}
