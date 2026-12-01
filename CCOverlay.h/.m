#import <UIKit/UIKit.h>
#import "CCBoard.h"
@class CCMoveEval;

@interface CCOverlay : UIView
- (void)attachToBoard:(CCBoard *)board;
- (void)renderMoves:(NSArray<CCMoveEval *> *)moves onBoard:(CCBoard *)board;
- (void)clear;
@end
