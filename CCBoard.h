#import <UIKit/UIKit.h>

@interface CCBoard : NSObject
@property (nonatomic, weak) UIView *boardView;
@property (nonatomic) BOOL flipped;     // black at bottom
@property (nonatomic) BOOL ready;
@property (nonatomic) CGSize square;

+ (nullable instancetype)locateBoard;
- (void)calibrate;
- (void)refresh;
- (nullable NSString *)currentFEN;
- (void)ingestSniffedFEN:(nullable NSString *)fen;
- (CGPoint)centerForFile:(int)f rank:(int)r;
- (void)dump;
@end
