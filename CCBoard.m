#import "CCBoard.h"
#import <objc/runtime.h>

@implementation CCBoard {
    NSString *_sniffedFEN;
    char _grid[64];      // 'P','n', 0 = empty
    BOOL _gridValid;
}

#pragma mark - discovery

+ (instancetype)locateBoard {
    UIWindow *win = nil;
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
        if (![sc isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)sc).windows)
            if (w.isKeyWindow) { win = w; break; }
        if (win) break;
    }
    UIView *found = [self search:win depth:0];
    if (!found) return nil;
    CCBoard *b = [CCBoard new];
    b.boardView = found;
    return b;
}

+ (UIView *)search:(UIView *)v depth:(int)d {
    if (d > 30 || v.hidden || v.alpha < 0.05) return nil;
    CGRect f = v.frame;
    if (f.size.width > 180 && fabs(f.size.width - f.size.height) < 6) {
        int leaves = [self leafCount:v];
        if (leaves >= 2 && leaves <= 34) return v;
    }
    for (UIView *s in v.subviews) {
        UIView *r = [self search:s depth:d + 1];
        if (r) return r;
    }
    return nil;
}

+ (int)leafCount:(UIView *)v {
    if (v.subviews.count == 0) return 1;
    int n = 0;
    for (UIView *s in v.subviews) n += [self leafCount:s];
    return n;
}

#pragma mark - reading

- (void)calibrate {
    UIView *b = self.boardView;
    if (!b || b.bounds.size.width < 10) return;
    self.square = CGSizeMake(b.bounds.size.width / 8.0, b.bounds.size.height / 8.0);

    // orientation from the light pieces' mean row
    float sum = 0; int n = 0;
    for (UIView *v in [self pieceViews]) {
        CGPoint c = [v.superview convertPoint:v.center toView:b];
        int row = (int)(c.y / self.square.height);
        BOOL light = [self isLightPiece:v];
        if (light) { sum += row; n++; }
    }
    if (n > 0) self.flipped = (sum / n) < 3.5;
    self.ready = YES;
}

- (NSArray<UIView *> *)pieceViews {
    NSMutableArray *out = [NSMutableArray new];
    [self collect:self.boardView into:out];
    return out;
}

- (void)collect:(UIView *)v into:(NSMutableArray *)out {
    if (v.subviews.count == 0) { [out addObject:v]; return; }
    for (UIView *s in v.subviews) [self collect:s into:out];
}

- (BOOL)isLightPiece:(UIView *)v {
    UIImage *img = nil;
    if ([v isKindOfClass:[UIImageView class]]) img = ((UIImageView *)v).image;
    if (!img) return YES;
    return [self meanLuma:img] > 0.5;
}

- (CGFloat)meanLuma:(UIImage *)img {
    CGImageRef cg = img.CGImage;
    if (!cg) return 0.5;
    CFDataRef data = CGDataProviderCopyData(CGImageGetDataProvider(cg));
    if (!data) return 0.5;
    const UInt8 *p = CFDataGetBytePtr(data);
    size_t len = CFDataGetLength(data), bpp = CGImageGetBitsPerPixel(cg) / 8;
    double sum = 0; size_t n = 0;
    for (size_t i = 0; i + bpp <= len; i += bpp * 7) {
        if (bpp == 4 && p[i+3] < 40) continue;
        sum += (p[i] * 0.299 + p[i+1] * 0.587 + p[i+2] * 0.114);
        n++;
    }
    CFRelease(data);
    return n ? (sum / n) / 255.0 : 0.5;
}

// piece letter from asset-ish hints, then from learned signature table
- (char)pieceTypeForView:(UIView *)v light:(BOOL)light {
    NSMutableString *hints = [NSMutableString new];
    if (v.accessibilityLabel) [hints appendString:v.accessibilityLabel];
    if (v.accessibilityIdentifier) [hints appendString:v.accessibilityIdentifier];
    if ([v isKindOfClass:[UIImageView class]]) {
        UIImageView *iv = (UIImageView *)v;
        if (iv.image.accessibilityIdentifier)
            [hints appendString:iv.image.accessibilityIdentifier];
    }
    unsigned int c = 0;
    Class cls = object_getClass(v);
    while (cls && c++ < 6) {
        [hints appendString:NSStringFromClass(cls)];
        cls = class_getSuperclass(cls);
    }
    NSString *h = hints.lowercaseString;

    char t = 0;
    if ([h containsString:@"king"]   || [h containsString:@" wk"] || [h containsString:@"bk"]) t = 'k';
    else if ([h containsString:@"queen"] || [h containsString:@"wq"] || [h containsString:@"bq"]) t = 'q';
    else if ([h containsString:@"rook"]  || [h containsString:@"wr"] || [h containsString:@"br"]) t = 'r';
    else if ([h containsString:@"bishop"]|| [h containsString:@"wb"] || [h containsString:@"bb"]) t = 'b';
    else if ([h containsString:@"knight"]|| [h containsString:@"wn"] || [h containsString:@"bn"]) t = 'n';
    else if ([h containsString:@"pawn"]  || [h containsString:@"wp"] || [h containsString:@"bp"]) t = 'p';
    if (!t) return 0;
    return light ? (char)toupper(t) : t;
}

- (void)refresh {
    if (!self.ready || !self.boardView) return;
    memset(_grid, 0, sizeof(_grid));
    BOOL any = NO;
    for (UIView *v in [self pieceViews]) {
        CGPoint c = [v.superview convertPoint:v.center toView:self.boardView];
        int file = (int)(c.x / self.square.width);
        int row  = (int)(c.y / self.square.height);
        if (file < 0 || file > 7 || row < 0 || row > 7) continue;
        int rank = self.flipped ? row : 7 - row;
        if (self.flipped) file = 7 - file;
        BOOL light = [self isLightPiece:v];
        char t = [self pieceTypeForView:v light:light];
        if (!t) { any = NO; break; }
        _grid[rank * 8 + file] = t;
        any = YES;
    }
    _gridValid = any;
}

- (NSString *)placementFromGrid {
    NSMutableString *s = [NSMutableString new];
    for (int r = 7; r >= 0; r--) {
        int empty = 0;
        for (int f = 0; f < 8; f++) {
            char c = _grid[r * 8 + f];
            if (!c) { empty++; continue; }
            if (empty) { [s appendFormat:@"%d", empty]; empty = 0; }
            [s appendFormat:@"%c", c];
        }
        if (empty) [s appendFormat:@"%d", empty];
        if (r) [s appendString:@"/"];
    }
    return s;
}

- (NSString *)currentFEN {
    if (!_gridValid) return nil;
    NSString *placement = [self placementFromGrid];

    if (_sniffedFEN) {
        NSMutableArray *parts = [[_sniffedFEN componentsSeparatedByString:@" "] mutableCopy];
        if (parts.count >= 4) {
            parts[0] = placement;               // fresh pieces
            if (parts.count < 6) [parts addObjectsFromArray:@[@"0", @"1"]];
            return [parts componentsJoinedByString:@" "];
        }
    }
    return [placement stringByAppendingString:@" w KQkq - 0 1"];
}

- (void)ingestSniffedFEN:(NSString *)fen { if (fen) _sniffedFEN = fen; }

- (CGPoint)centerForFile:(int)f rank:(int)r {
    int ff = self.flipped ? 7 - f : f;
    int rr = self.flipped ? r : 7 - r;
    CGPoint p = CGPointMake((ff + 0.5) * self.square.width,
                            (rr + 0.5) * self.square.height);
    return [self.boardView convertPoint:p toView:self.boardView.window];
}

- (void)dump {
    NSLog(@"[CCAssist] board=%@ sq=%@ flipped=%d", self.boardView, NSStringFromCGSize(self.square), self.flipped);
    for (UIView *v in [self pieceViews])
        NSLog(@"[CCAssist] leaf %@ label=%@ id=%@", NSStringFromClass(v.class),
              v.accessibilityLabel, v.accessibilityIdentifier);
}
@end
