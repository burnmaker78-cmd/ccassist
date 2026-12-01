#import "CCHuman.h"
#import "CCEngine.h"

@implementation CCHuman

// Higher rating -> flatter distribution across the top moves.
+ (NSArray<CCMoveEval *> *)humanizeMoves:(NSArray<CCMoveEval *> *)moves rating:(int)rating {
    if (moves.count < 2) return moves;

    double sharp = MAX(0.5, MIN(6.0, rating / 400.0));   // 800 Elo -> 2.0
    NSMutableArray *w = [NSMutableArray new];
    double total = 0;

    for (NSUInteger i = 0; i < moves.count; i++) {
        CCMoveEval *m = moves[i];
        CCMoveEval *best = moves[0];
        double loss = best.isMate ? 0 : (best.cp - m.cp);
        double ww = exp(-(loss / (35.0 * sharp))) / pow(i + 1.0, 0.35);
        [w addObject:@(ww)];
        total += ww;
    }

    // occasional outright blunder, scaled by rating
    double blunderP = rating >= 2200 ? 0.03 : rating >= 1600 ? 0.08 : 0.16;
    NSMutableArray *out = [NSMutableArray new];

    if ((double)arc4random() / UINT32_MAX < blunderP && moves.count > 2) {
        NSUInteger idx = 2 + arc4random_uniform((uint32_t)moves.count - 2);
        [out addObject:moves[idx]];
        [out addObject:moves[0]];
        return out;
    }

    double r = ((double)arc4random() / UINT32_MAX) * total, acc = 0;
    for (NSUInteger i = 0; i < w.count; i++) {
        acc += [w[i] doubleValue];
        if (r <= acc) {
            [out addObject:moves[i]];
            if (i != 0) [out addObject:moves[0]];
            return out;
        }
    }
    return moves;
}

// Log-normal-ish thinking time, longer in complex/volatile positions.
+ (NSTimeInterval)thinkTimeForRating:(int)rating
                               moves:(NSArray<CCMoveEval *> *)moves
                               scale:(CGFloat)scale {
    double base = rating >= 2200 ? 1.6 : rating >= 1600 ? 2.6 : 4.0;
    double spread = 0;
    if (moves.count > 1 && !moves[0].isMate)
        spread = MIN(120.0, fabs(moves[0].cp - moves[1].cp));
    double complexity = 1.0 + spread / 90.0;
    double jitter = 0.55 + ((double)arc4random() / UINT32_MAX) * 1.5;
    double t = base * complexity * jitter * scale;
    return MIN(MAX(t, 0.8), 22.0);
}
@end
