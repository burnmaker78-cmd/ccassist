#import "CCAssist.h"
#import "CCBoard.h"
#import "CCEngine.h"
#import "CCOverlay.h"
#import "CCHuman.h"
#import "CCHUD.h"
#import <objc/runtime.h>

static CCAssistManager *gMgr;
static dispatch_source_t gScanTimer;

@implementation CCAssistManager

+ (instancetype)shared {
    static CCAssistManager *m;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ m = [CCAssistManager new]; });
    return m;
}

- (instancetype)init {
    if ((self = [super init])) {
        _targetRating = 1400;
        _depth = 18;
        _delayScale = 1.0;
        _engine = [CCEngine new];
    }
    return self;
}

- (void)boot {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3ull * NSEC_PER_SEC),
                   dispatch_get_main_queue(), ^{
        self.hud = [[CCHUD alloc] initWithManager:self];
        self.overlay = [CCOverlay new];
        [self startScanLoop];
        [self.engine start];
    });
}

- (void)startScanLoop {
    __weak typeof(self) weakSelf = self;
    gScanTimer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0,
        dispatch_get_global_queue(QOS_CLASS_UTILITY, 0));
    dispatch_source_set_timer(gScanTimer, DISPATCH_TIME_NOW,
                              400ull * NSEC_PER_MSEC, 120ull * NSEC_PER_MSEC);
    dispatch_source_set_event_handler(gScanTimer, ^{
        CCAssistManager *s = weakSelf;
        if (!s) return;
        CCBoard *b = [CCBoard locateBoard];
        if (!b) { s.board = nil; return; }
        if (s.board.boardView == b.boardView) { [s.board refresh]; }
        else {
            s.board = b;
            [b calibrate];
            dispatch_async(dispatch_get_main_queue(), ^{
                [s.overlay attachToBoard:b];
            });
        }
        if (s.enabled) [s recompute];
    });
    dispatch_resume(gScanTimer);
}

- (void)toggleEnabled {
    self.enabled = !self.enabled;
    if (!self.enabled) [self.overlay clear];
    else [self recompute];
}

- (void)recompute {
    CCBoard *b = self.board;
    if (!b || !b.ready) return;

    NSString *fen = [b currentFEN];
    if (!fen) return;

    int multipv = self.humanMode ? 6 : 3;
    int depth   = self.humanMode ? 12 : self.depth;

    __weak typeof(self) weakSelf = self;
    [self.engine analyzeFEN:fen multipv:multipv depth:depth completion:^(NSArray *moves) {
        CCAssistManager *s = weakSelf;
        if (!s.enabled || s.board != b) return;

        if (s.humanMode) {
            NSArray *shown = [CCHuman humanizeMoves:moves rating:s.targetRating];
            NSTimeInterval d = [CCHuman thinkTimeForRating:s.targetRating
                                                    moves:moves
                                                    scale:s.delayScale];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(d * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                if (s.enabled && s.board == b) [s.overlay renderMoves:shown onBoard:b];
            });
            return;
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            [s.overlay renderMoves:moves onBoard:b];
        });
    }];
}
@end

#pragma mark - FEN sniffer

static NSString *CCExtractFEN(id obj, int depth) {
    if (depth > 8 || !obj) return nil;
    if ([obj isKindOfClass:[NSDictionary class]]) {
        for (NSString *k in (NSDictionary *)obj) {
            if (![k isKindOfClass:[NSString class]]) continue;
            if ([k caseInsensitiveCompare:@"fen"] == NSOrderedSame ||
                [k caseInsensitiveCompare:@"position"] == NSOrderedSame) {
                id v = ((NSDictionary *)obj)[k];
                if ([v isKindOfClass:[NSString class]] &&
                    [(NSString *)v componentsSeparatedByString:@"/"].count >= 8)
                    return v;
            }
            NSString *r = CCExtractFEN(((NSDictionary *)obj)[k], depth + 1);
            if (r) return r;
        }
    } else if ([obj isKindOfClass:[NSArray class]]) {
        for (id v in (NSArray *)obj) {
            NSString *r = CCExtractFEN(v, depth + 1);
            if (r) return r;
        }
    } else if ([obj isKindOfClass:[NSString class]]) {
        NSString *s = obj;
        if ([s containsString:@"\"fen\""] && [s containsString:@"/"]) {
            NSRange r = [s rangeOfString:@"\"fen\""];
            NSRange colon = [s rangeOfString:@":" options:0
                                       range:NSMakeRange(r.location, s.length - r.location)];
            if (colon.location == NSNotFound) return nil;
            NSRange q1 = [s rangeOfString:@"\"" options:0
                                   range:NSMakeRange(colon.location + 1,
                                                     s.length - colon.location - 1)];
            if (q1.location == NSNotFound) return nil;
            NSRange q2 = [s rangeOfString:@"\"" options:0
                                   range:NSMakeRange(q1.location + 1,
                                                     s.length - q1.location - 1)];
            if (q2.location == NSNotFound) return nil;
            return [s substringWithRange:NSMakeRange(q1.location + 1,
                                                     q2.location - q1.location - 1)];
        }
    }
    return nil;
}

static void CCFeedFEN(NSString *fen) {
    if (!fen) return;
    CCAssistManager *m = [CCAssistManager shared];
    m.snifferFENValid = YES;
    [m.board ingestSniffedFEN:fen];
}

static id (*origJSON)(id, SEL, NSData *, NSJSONReadingOptions, NSError **);

static id replJSON(id self, SEL _cmd, NSData *data, NSJSONReadingOptions o, NSError **e) {
    id r = origJSON(self, _cmd, data, o, e);
    CCFeedFEN(CCExtractFEN(r, 0));
    return r;
}

static void (*origWS)(id, SEL, void (^)(NSURLSessionWebSocketMessage *, NSError *));

static void replWS(id self, SEL _cmd, void (^h)(NSURLSessionWebSocketMessage *, NSError *)) {
    void (^copy)(NSURLSessionWebSocketMessage *, NSError *) = [h copy];
    origWS(self, _cmd, ^(NSURLSessionWebSocketMessage *msg, NSError *err) {
        if (msg.type == NSURLSessionWebSocketMessageTypeString)
            CCFeedFEN(CCExtractFEN(msg.string, 0));
        if (copy) copy(msg, err);
    });
}

static void CCInstallHooks(void) {
    Method m = class_getClassMethod([NSJSONSerialization class],
                  @selector(JSONObjectWithData:options:error:));
    if (m) {
        origJSON = (id (*)(id, SEL, NSData *, NSJSONReadingOptions, NSError **))
                   method_getImplementation(m);
        method_setImplementation(m, (IMP)replJSON);
    }

    Class ws = NSClassFromString(@"NSURLSessionWebSocketTask");
    if (ws) {
        Method w = class_getInstanceMethod(ws,
                    @selector(receiveMessageWithCompletionHandler:));
        if (w) {
            origWS = (void (*)(id, SEL, void (^)(NSURLSessionWebSocketMessage *, NSError *)))
                     method_getImplementation(w);
            method_setImplementation(w, (IMP)replWS);
        }
    }
}

__attribute__((constructor)) static void ccInit(void) {
    @autoreleasepool {
        CCInstallHooks();
        gMgr = [CCAssistManager shared];
        [gMgr boot];
    }
}
