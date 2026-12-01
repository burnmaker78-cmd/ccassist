#import "CCOverlay.h"
#import "CCEngine.h"

@implementation CCOverlay {
    __weak CCBoard *_board;
    NSMutableArray<CAShapeLayer *> *_layers;
}

- (instancetype)init {
    if ((self = [super initWithFrame:UIScreen.mainScreen.bounds])) {
        self.backgroundColor = UIColor.clearColor;
        self.userInteractionEnabled = NO;
        _layers = [NSMutableArray new];
    }
    return self;
}

- (void)attachToBoard:(CCBoard *)board {
    _board = board;
    [self removeFromSuperview];
    [board.boardView.window addSubview:self];
    self.frame = board.boardView.window.bounds;
    [board.boardView.window bringSubviewToFront:self];
}

- (void)clear {
    for (CAShapeLayer *l in _layers) [l removeFromSuperlayer];
    [_layers removeAllObjects];
}

- (void)renderMoves:(NSArray<CCMoveEval *> *)moves onBoard:(CCBoard *)board {
    [self clear];
    if (!moves.count) return;

    NSInteger i = 0;
    for (CCMoveEval *m in moves) {
        if (i > 2) break;
        CGFloat alpha = i == 0 ? 0.85 : 0.45;
        UIColor *col = i == 0
            ? [UIColor colorWithRed:0.20 green:0.75 blue:0.35 alpha:alpha]
            : [UIColor colorWithRed:0.25 green:0.55 blue:0.95 alpha:alpha];

        int f1 = [m.uci characterAtIndex:0] - 'a';
        int r1 = [m.uci characterAtIndex:1] - '1';
        int f2 = [m.uci characterAtIndex:2] - 'a';
        int r2 = [m.uci characterAtIndex:3] - '1';
        int r2 = m.uci.characterAtIndex(3) - '1';
        if (f1 < 0 || f1 > 7 || r1 < 0 || r1 > 7) { i++; continue; }

        CGPoint a = [board centerForFile:f1 rank:r1];
        CGPoint b = [board centerForFile:f2 rank:r2];

        // origin dot
        CGFloat d = board.square.width * 0.42;
        UIBezierPath *dot = [UIBezierPath bezierPathWithOvalInRect:
            CGRectMake(a.x - d/2, a.y - d/2, d, d)];
        CAShapeLayer *dl = [CAShapeLayer layer];
        dl.path = dot.CGPath; dl.fillColor = col.CGColor;
        [self.layer addSublayer:dl]; [_layers addObject:dl];

        // arrow shaft
        CGFloat w = board.square.width * 0.16;
        CGFloat head = board.square.width * 0.34;
        CGFloat ang = atan2(b.y - a.y, b.x - a.x);
        CGPoint tip = CGPointMake(b.x - cos(ang) * board.square.width * 0.30,
                                  b.y - sin(ang) * board.square.width * 0.30);
        CGPoint base = CGPointMake(tip.x - cos(ang) * head, tip.y - sin(ang) * head);
        CGPoint nx = CGPointMake(-sin(ang), cos(ang));

        UIBezierPath *p = [UIBezierPath bezierPath];
        [p moveToPoint:CGPointMake(a.x + nx.x*w, a.y + nx.y*w)];
        [p addLineToPoint:CGPointMake(base.x + nx.x*w, base.y + nx.y*w)];
        [p addLineToPoint:CGPointMake(base.x + nx.x*head*0.9, base.y + nx.y*head*0.9)];
        [p addLineToPoint:tip];
        [p addLineToPoint:CGPointMake(base.x - nx.x*head*0.9, base.y - nx.y*head*0.9)];
        [p addLineToPoint:CGPointMake(base.x - nx.x*w, base.y - nx.y*w)];
        [p addLineToPoint:CGPointMake(a.x - nx.x*w, a.y - nx.y*w)];
        [p closePath];

        CAShapeLayer *sl = [CAShapeLayer layer];
        sl.path = p.CGPath; sl.fillColor = col.CGColor;
        [self.layer addSublayer:sl]; [_layers addObject:sl];
        i++;
    }
}
@end
