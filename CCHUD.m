#import "CCHUD.h"
#import "CCAssist.h"
#import "CCBoard.h"

@implementation CCHUD {
    __weak CCAssistManager *_mgr;
    UIButton *_main;
    UIView *_panel;
    UISlider *_rating;
    UISwitch *_human;
    UILabel *_status;
}

- (instancetype)initWithManager:(CCAssistManager *)m {
    if ((self = [super initWithFrame:CGRectMake(12, 120, 56, 56)])) {
        _mgr = m;
        self.backgroundColor = UIColor.clearColor;

        _main = [UIButton buttonWithType:UIButtonTypeCustom];
        _main.frame = self.bounds;
        _main.backgroundColor = [UIColor colorWithRed:0.1 green:0.1 blue:0.12 alpha:0.78];
        _main.layer.cornerRadius = 28;
        _main.titleLabel.font = [UIFont boldSystemFontOfSize:13];
        [_main setTitle:@"OFF" forState:UIControlStateNormal];
        [_main setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
        [_main addTarget:self action:@selector(tap) forControlEvents:UIControlEventTouchUpInside];
        [_main addGestureRecognizer:[[UIPanGestureRecognizer alloc]
            initWithTarget:self action:@selector(drag:)]];
        [self addSubview:_main];

        [self buildPanel];
        UIWindow *win = nil;
        for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
            if (![sc isKindOfClass:[UIWindowScene class]]) continue;
            for (UIWindow *w in ((UIWindowScene *)sc).windows)
                if (w.isKeyWindow) { win = w; break; }
            if (win) break;
        }
        [win addSubview:self];

        UILongPressGestureRecognizer *lp =
            [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(showPanel)];
        [_main addGestureRecognizer:lp];
    }
    return self;
}

- (void)buildPanel {
    _panel = [[UIView alloc] initWithFrame:CGRectMake(0, 62, 210, 132)];
    _panel.backgroundColor = [UIColor colorWithRed:0.1 green:0.1 blue:0.12 alpha:0.94];
    _panel.layer.cornerRadius = 12;
    _panel.hidden = YES;

    UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(12, 8, 190, 18)];
    l.text = @"Target rating";
    l.textColor = UIColor.whiteColor;
    l.font = [UIFont systemFontOfSize:12];
    [_panel addSubview:l];

    _rating = [[UISlider alloc] initWithFrame:CGRectMake(12, 28, 186, 24)];
    _rating.minimumValue = 600; _rating.maximumValue = 2600;
    _rating.value = _mgr.targetRating;
    [_rating addTarget:self action:@selector(ratingChanged) forControlEvents:UIControlEventValueChanged];
    [_panel addSubview:_rating];

    UILabel *h = [[UILabel alloc] initWithFrame:CGRectMake(12, 62, 120, 18)];
    h.text = @"Human mode";
    h.textColor = UIColor.whiteColor;
    h.font = [UIFont systemFontOfSize:12];
    [_panel addSubview:h];

    _human = [[UISwitch alloc] initWithFrame:CGRectMake(140, 56, 51, 31)];
    [_human addTarget:self action:@selector(humanChanged) forControlEvents:UIControlEventValueChanged];
    [_panel addSubview:_human];

    _status = [[UILabel alloc] initWithFrame:CGRectMake(12, 96, 190, 28)];
    _status.textColor = UIColor.lightGrayColor;
    _status.font = [UIFont systemFontOfSize:10];
    _status.numberOfLines = 2;
    _status.text = @"tap = on/off · long-press = settings";
    [_panel addSubview:_status];

    [self addSubview:_panel];
}

- (void)tap {
    [_mgr toggleEnabled];
    [_main setTitle:_mgr.enabled ? @"ON" : @"OFF" forState:UIControlStateNormal];
    _main.backgroundColor = _mgr.enabled
        ? [UIColor colorWithRed:0.13 green:0.6 blue:0.3 alpha:0.85]
        : [UIColor colorWithRed:0.1 green:0.1 blue:0.12 alpha:0.78];
    if (_mgr.enabled && !_mgr.board) _status.text = @"no board found yet";
    else if (_mgr.enabled) [_mgr.board dump];
}

- (void)showPanel { _panel.hidden = !_panel.hidden; }
- (void)ratingChanged { _mgr.targetRating = (int)_rating.value; }
- (void)humanChanged { _mgr.humanMode = _human.isOn; [_mgr recompute]; }

- (void)drag:(UIPanGestureRecognizer *)g {
    CGPoint t = [g translationInView:self.superview];
    self.center = CGPointMake(self.center.x + t.x, self.center.y + t.y);
    [g setTranslation:CGPointZero inView:self.superview];
}
@end
