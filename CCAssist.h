#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

@class CCBoard, CCEngine, CCOverlay, CCHUD;

@interface CCAssistManager : NSObject
+ (instancetype)shared;
- (void)boot;
- (void)toggleEnabled;
- (void)recompute;

@property (nonatomic, strong) CCEngine *engine;
@property (nonatomic, weak)   CCBoard  *board;
@property (nonatomic, strong) CCOverlay *overlay;
@property (nonatomic, strong) CCHUD *hud;

@property (nonatomic) BOOL enabled;
@property (nonatomic) BOOL humanMode;
@property (nonatomic) BOOL snifferFENValid;

@property (nonatomic) int targetRating;
@property (nonatomic) int depth;
@property (nonatomic) CGFloat delayScale;
@property (nonatomic) BOOL autoCalibrated;
@end
