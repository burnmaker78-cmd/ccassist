#import <Foundation/Foundation.h>

@interface CCMoveEval : NSObject
@property (nonatomic, copy) NSString *uci;   // "e2e4"
@property (nonatomic) int cp;                // centipawns from mover's POV
@property (nonatomic) BOOL isMate;
@property (nonatomic) int mateIn;
@property (nonatomic, copy) NSArray<NSString *> *pv;
@end

@interface CCEngine : NSObject
- (BOOL)start;
- (void)stop;
- (void)analyzeFEN:(NSString *)fen
           multipv:(int)multipv
             depth:(int)depth
        completion:(void (^)(NSArray<CCMoveEval *> *))completion;
@end
