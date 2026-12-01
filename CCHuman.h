#import <Foundation/Foundation.h>
@class CCMoveEval;

@interface CCHuman : NSObject
+ (NSArray<CCMoveEval *> *)humanizeMoves:(NSArray<CCMoveEval *> *)moves rating:(int)rating;
+ (NSTimeInterval)thinkTimeForRating:(int)rating
                               moves:(NSArray<CCMoveEval *> *)moves
                               scale:(CGFloat)scale;
@end
