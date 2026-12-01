#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

@class CCBoard, CCEngine, CCOverlay, CCHUD;

@interface CCAssistManager : NSObject
+ (instancetype)shared;
- (void)boot;

@property (nonatomic, strong) CCEngine *engine;
@property (nonatomic, weak)   CCBoard  *board;
@property (nonatomic, strong) CCOverlay *overlay;
@property (nonatomic, strong) CCHUD *hud;

@property (nonatomic) BOOL enabled;       // overlay on/off
@property (nonatomic) BOOL humanMode;     // strength limiting + delays
@property (nonatomic) BOOL snifferFENValid;

@property (nonatomic) int targetRating;   // human mode Elo
@property (nonatomic) int depth;          // engine depth when humanMode == NO
@property (nonatomic) CGFloat delayScale; // human mode delay multiplier
@property (nonatomic) BOOL autoCalibrated;
@end
