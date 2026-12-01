#import "CCAssist.h"
#import "CCBoard.h"
#import "CCEngine.h"
#import "CCOverlay.h"
#import "CCHUD.h"
#import <objc/runtime.h>

static CCAssistManager *gMgr;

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
    dispatch_source_t t = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0,
        dispatch_get_global_queue(QOS_CLASS_UTILITY, 0));
    dispatch_source_set_timer(t, DISPATCH_TIME_NOW, 400ull * NSEC_PER_MSEC, 120ull * NSEC_PER_MSEC);
    dispatch_source_set_event_handler(t, ^{
        CCBoard *b = [CCBoard locateBoard];
        if (!b) { weakSelf.board = nil; return; }
        if (weakSelf.board.boardView == b.boardView) { [weakSelf.board refresh]; }
        else {
            weakSelf.board = b;
            [b calibrate];
            dispatch_async(dispatch_get_main_queue(), ^{
                [weakSelf.overlay attachToBoard:b];
            });
        }
        if (weakSelf.enabled) [weakSelf recompute];
    });
    dispatch_resume(t);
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

        NSArray *shown = moves;
        if (s.humanMode) {
            shown = [CCHuman humanizeMoves:moves rating:s.targetRating];
            NSTimeInterval d = [CCHuman thinkTimeForRating:s.targetRating
                                                 moves:moves
                                                 scale:s.delayScale];
            // show nothing for the first part of the "thinking" time,
            // so you can't react faster than a human would
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(d * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                if (s.enabled && s.board == b) [s.overlay renderMoves:shown onBoard:b];
            });
            return;
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            [s.overlay renderMoves:shown onBoard:b];
        });
    }];
}
@end

// ---------------------------------------------------------------------------
// FEN sniffer: catches positions the app itself receives, which is the only
// reliable source for side-to-move / castling / ep.
// ---------------------------------------------------------------------------
static NSString *CCExtractFEN(id obj, int depth) {
    if (depth > 8 || !obj) return nil;
    if ([obj isKindOfClass:[NSDictionary class]]) {
        for (NSString *k in (NSDictionary *)obj) {
            if ([k isKindOfClass:[NSString class]] &&
                ([k caseInsensitiveCompare:@"fen"] == NSOrderedSame ||
                 [k caseInsensitiveCompare:@"position"] == NSOrderedSame)) {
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
        if ([s rangeOfString:@"fen"].location != NSNotFound && [s containsString:@"/"]) {
            NSRange r = [s rangeOfString:@"\"fen\""];
            if (r.location != NSNotFound) {
                NSRange colon = [s rangeOfString:@":" options:0 range:
                    NSMakeRange(r.location, s.length - r.location)];
                NSRange q1 = [s rangeOfString:@"\"" options:0 range:
                    NSMakeRange(colon.location + 1, s.length - colon.location - 1)];
                NSRange q2 = [s rangeOfString:@"\"" options:0 range:
                    NSMakeRange(q1.location + 1, s.length - q1.location - 1)];
                if (q1.location != NSNotFound && q2.location != NSNotFound)
                    return [s substringWithRange:
                        NSMakeRange(q1.location + 1, q2.location - q1.location - 1)];
            }
        }
    }
    return nil;
}

%hook NSJSONSerialization
+ (id)JSONObjectWithData:(NSData *)data options:(NSJSONReadingOptions)o error:(NSError **)e {
    id r = %orig;
    NSString *fen = CCExtractFEN(r, 0);
    if (fen) {
        CCAssistManager *m = [CCAssistManager shared];
        m.snifferFENValid = YES;
        [m.board ingestSniffedFEN:fen];
    }
    return r;
}
%end

%hook NSURLSessionWebSocketTask
- (void)receiveMessageWithCompletionHandler:(void (^)(NSURLSessionWebSocketMessage *, NSError *))h {
    %orig(^(NSURLSessionWebSocketMessage *msg, NSError *err) {
        if (msg.type == NSURLSessionWebSocketMessageTypeString) {
            NSString *fen = CCExtractFEN(msg.string, 0);
            if (fen) [[CCAssistManager shared].board ingestSniffedFEN:fen];
        }
        if (h) h(msg, err);
    });
}
%end

%ctor {
    gMgr = [CCAssistManager shared];
    [gMgr boot];
}
