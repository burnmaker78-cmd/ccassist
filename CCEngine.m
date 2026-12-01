#import "CCEngine.h"
#import "stockfish_blob.h"
#include <spawn.h>
#include <unistd.h>
#include <signal.h>
#include <fcntl.h>
#include <sys/stat.h>
extern char **environ;

@implementation CCMoveEval
@end

@implementation CCEngine {
    pid_t _pid;
    int _to[2], _from[2];
    NSMutableString *_buf;
    dispatch_queue_t _q;
    void (^_pending)(NSArray *);
    NSMutableArray *_acc;
    int _wantPV;
}

- (instancetype)init {
    if ((self = [super init])) {
        _q = dispatch_queue_create("cc.engine", DISPATCH_QUEUE_SERIAL);
        _buf = [NSMutableString new];
    }
    return self;
}

- (NSString *)enginePath {
    NSString *docs = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory,
                        NSUserDomainMask, YES) firstObject];
    NSString *dst = [docs stringByAppendingPathComponent:@"cc-stockfish"];

    NSData *want = [NSData dataWithBytes:stockfish_blob length:stockfish_blob_len];
    NSData *have = [NSData dataWithContentsOfFile:dst];
    if (have && [have isEqualToData:want]) return dst;

    [want writeToFile:dst atomically:YES];
    chmod(dst.fileSystemRepresentation, 0755);
    return dst;
}

- (BOOL)start {
    if (_pid) return YES;
    NSString *path = [self enginePath];
    if (!path) return NO;

    pipe(_to); pipe(_from);
    posix_spawn_file_actions_t fa;
    posix_spawn_file_actions_init(&fa);
    posix_spawn_file_actions_adddup2(&fa, _to[0], STDIN_FILENO);
    posix_spawn_file_actions_adddup2(&fa, _from[1], STDOUT_FILENO);
    posix_spawn_file_actions_adddup2(&fa, _from[1], STDERR_FILENO);
    posix_spawn_file_actions_addclose(&fa, _to[1]);
    posix_spawn_file_actions_addclose(&fa, _from[0]);

    char *argv[] = { (char *)path.fileSystemRepresentation, "uci", NULL };
    int rc = posix_spawn(&_pid, path.fileSystemRepresentation, &fa, NULL, argv, environ);
    posix_spawn_file_actions_destroy(&fa);
    if (rc != 0) { _pid = 0; return NO; }

    close(_to[0]); close(_from[1]);
    fcntl(_to[1], F_SETFL, O_NONBLOCK);

    [self send:@"uci"];
    [self send:@"setoption name Threads value 1"];
    [self send:@"setoption name Hash value 32"];
    [self send:@"isready"];

    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        char tmp[4096];
        NSMutableString *acc = [NSMutableString new];
        while (YES) {
            ssize_t n = read(self->_from[0], tmp, sizeof(tmp));
            if (n <= 0) break;
            [acc appendString:[[NSString alloc] initWithBytes:tmp length:n
                                                      encoding:NSUTF8StringEncoding]];
            NSArray *lines = [acc componentsSeparatedByString:@"\n"];
            for (NSUInteger i = 0; i + 1 < lines.count; i++)
                [self handleLine:lines[i]];
            [acc setString:[[lines lastObject] ?: @"" copy]];
        }
    });
    return YES;
}

- (void)send:(NSString *)s {
    if (!_pid) return;
    NSString *l = [s stringByAppendingString:@"\n"];
    write(_to[1], l.UTF8String, l.length);
}

- (void)handleLine:(NSString *)line {
    if ([line hasPrefix:@"info "] && [line containsString:@" pv "]) {
        NSArray *toks = [line componentsSeparatedByString:@" "];
        CCMoveEval *ev = [CCMoveEval new];
        NSMutableArray *pv = [NSMutableArray new];
        for (NSUInteger i = 0; i < toks.count; i++) {
            NSString *t = toks[i];
            if ([t isEqualToString:@"cp"] && i + 1 < toks.count) ev.cp = [toks[i+1] intValue];
            if ([t isEqualToString:@"mate"] && i + 1 < toks.count) {
                ev.isMate = YES;
                ev.mateIn = [toks[i+1] intValue];
                ev.cp = ev.mateIn > 0 ? (100000 - ev.mateIn) : (-100000 - ev.mateIn);
            }
            if ([t isEqualToString:@"pv"]) {
                for (NSUInteger j = i + 1; j < toks.count; j++)
                    if (((NSString *)toks[j]).length >= 4) [pv addObject:toks[j]];
                break;
            }
        }
        if (pv.count) {
            ev.pv = pv;
            ev.uci = pv[0];
            // dedupe by first move, keep latest line for that move
            NSMutableArray *filtered = [NSMutableArray new];
            BOOL replaced = NO;
            for (CCMoveEval *e in _acc) {
                if ([e.uci isEqualToString:ev.uci]) { [filtered addObject:ev]; replaced = YES; }
                else [filtered addObject:e];
            }
            if (!replaced) [filtered addObject:ev];
            _acc = filtered;
        }
    } else if ([line hasPrefix:@"bestmove"]) {
        void (^cb)(NSArray *) = _pending;
        _pending = nil;
        NSArray *out = [_acc sortedArrayUsingComparator:^NSComparisonResult(CCMoveEval *a, CCMoveEval *b) {
            return a.cp > b.cp ? NSOrderedAscending : NSOrderedDescending;
        }];
        _acc = [NSMutableArray new];
        if (cb) dispatch_async(dispatch_get_main_queue(), ^{ cb(out); });
    }
}

- (void)analyzeFEN:(NSString *)fen
           multipv:(int)multipv
             depth:(int)depth
        completion:(void (^)(NSArray<CCMoveEval *> *))completion {
    dispatch_async(_q, ^{
        if (!self->_pid) return;
        self->_acc = [NSMutableArray new];
        self->_pending = completion;

        // flip scores so they are from the side-to-move's POV
        NSString *stm = [[fen componentsSeparatedByString:@" "] objectAtIndex:
                         MIN(1u, (unsigned)[fen componentsSeparatedByString:@" "].count - 1)];
        BOOL blackToMove = [stm isEqualToString:@"b"];

        [self send:[NSString stringWithFormat:@"setoption name MultiPV value %d", multipv]];
        [self send:@"ucinewgame"];
        [self send:[NSString stringWithFormat:@"position fen %@", fen]];
        [self send:[NSString stringWithFormat:@"go depth %d", depth]];

        if (blackToMove) { /* scores are already from mover POV in SF output */ }
    });
}

- (void)stop { if (_pid) { [self send:@"quit"]; kill(_pid, SIGKILL); _pid = 0; } }
@end
