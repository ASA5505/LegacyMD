// SPDX-License-Identifier: GPL-3.0-only
#import "LMDControls.h"

static void Observe(id object) {
    [LMDTheme start];
    [NSNotificationCenter.defaultCenter addObserver:object selector:@selector(themeChanged) name:LMDThemeDidChangeNotification object:nil];
}
@implementation LMDButton
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.clipsToBounds = YES;
        self.titleLabel.font = [LMDTheme font:14 semibold:YES];
        self.titleLabel.adjustsFontSizeToFitWidth = YES;
        self.contentEdgeInsets = UIEdgeInsetsMake(0, 12, 0, 12);
        Observe(self); [self themeChanged];
    }
    return self;
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (void)setTonal:(BOOL)tonal { _tonal = tonal; [self themeChanged]; }
- (void)setEnabled:(BOOL)enabled { [super setEnabled:enabled]; [self themeChanged]; }
- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    [UIView animateWithDuration:[LMDTheme duration:0.12] animations:^{ [self themeChanged]; }];
}
- (void)themeChanged {
    UIColor *background = [LMDTheme color:self.tonal?@"secondary_container":@"primary"];
    self.backgroundColor = self.enabled ? background : [LMDTheme color:@"surface_container_highest"];
    UIColor *foreground = [LMDTheme color:self.tonal?@"on_secondary_container":@"on_primary"];
    [self setTitleColor:foreground forState:UIControlStateNormal];
    self.tintColor = self.enabled ? foreground : [LMDTheme color:@"on_surface_variant"];
    [self setTitleColor:[LMDTheme color:@"on_surface_variant"] forState:UIControlStateDisabled];
    self.alpha = self.highlighted ? 0.78 : 1;
    [self setNeedsLayout];
}
- (void)layoutSubviews { [super layoutSubviews]; self.layer.cornerRadius = MIN(self.bounds.size.height/2, [LMDTheme radius:24]); }
@end
@implementation LMDCard
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) { self.clipsToBounds = YES; Observe(self); [self themeChanged]; }
    return self;
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (void)themeChanged { self.backgroundColor = [LMDTheme color:@"surface_container"]; self.layer.cornerRadius = [LMDTheme radius:24]; }
@end
@implementation LMDListRow
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _titleLabel = [UILabel new]; _titleLabel.font = [LMDTheme font:15 semibold:NO];
        _titleLabel.numberOfLines = 0; [self addSubview:_titleLabel]; Observe(self); [self themeChanged];
    }
    return self;
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (void)setAccessoryView:(UIView *)accessoryView {
    [_accessoryView removeFromSuperview]; _accessoryView = accessoryView;
    if (accessoryView) [self addSubview:accessoryView];
    [self setNeedsLayout];
}
- (void)themeChanged { _titleLabel.textColor = [LMDTheme color:@"on_surface"]; }
- (void)layoutSubviews {
    [super layoutSubviews]; CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    CGFloat accessoryWidth = _accessoryView ? MAX(64, _accessoryView.bounds.size.width) : 0;
    _titleLabel.frame = CGRectMake(0,0,MAX(0,w-accessoryWidth-(_accessoryView?16:0)),h);
    _accessoryView.frame = CGRectMake(w-accessoryWidth,0,accessoryWidth,h);
}
@end
@implementation LMDMaterialSwitch {
    UIView *_track, *_thumb;
    CGPoint _touchStart;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _track = [UIView new]; _track.userInteractionEnabled = NO; [self addSubview:_track];
        _thumb = [UIView new]; _thumb.userInteractionEnabled = NO; [_track addSubview:_thumb];
        self.isAccessibilityElement = YES; self.accessibilityTraits = UIAccessibilityTraitButton;
        Observe(self); [self setOn:NO];
    }
    return self;
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (void)setPalette:(NSDictionary *)palette { _palette = [palette copy]; [self setNeedsLayout]; }
- (void)themeChanged { [self setNeedsLayout]; }
- (void)setOn:(BOOL)on { _on = on; self.accessibilityValue = on ? @"On" : @"Off"; [self setNeedsLayout]; }
- (void)setEnabled:(BOOL)enabled { [super setEnabled:enabled]; self.alpha = enabled ? 1 : 0.5; }
- (void)setHighlighted:(BOOL)highlighted { [super setHighlighted:highlighted]; [self setNeedsLayout]; }
- (void)layoutSubviews {
    [super layoutSubviews];
    NSDictionary *colors = _palette ?: [LMDTheme palette];
    _track.frame = CGRectMake(CGRectGetMidX(self.bounds)-26, CGRectGetMidY(self.bounds)-16, 52, 32);
    _track.layer.cornerRadius = 16;
    _track.backgroundColor = colors[self.on?@"primary":@"surface_container_highest"];
    _track.layer.borderColor = [colors[@"outline"] CGColor];
    _track.layer.borderWidth = self.on ? 0 : 2;
    CGFloat d = self.highlighted ? 28 : self.on ? 24 : 16;
    _thumb.frame = CGRectMake((self.on?36:16)-d/2, 16-d/2, d, d);
    _thumb.layer.cornerRadius = d/2; _thumb.backgroundColor = colors[self.on?@"on_primary":@"outline"];
}
- (BOOL)beginTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    if (!self.enabled) return NO;
    _touchStart = [touch locationInView:self]; self.highlighted = YES; return YES;
}
- (void)endTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    self.highlighted = NO;
    CGPoint p = [touch locationInView:self];
    if (!CGRectContainsPoint(CGRectInset(self.bounds,-12,-12), p)) return;
    BOOL next = fabs(p.x-_touchStart.x)>8 ? p.x>_touchStart.x : !self.on;
    if (next != self.on) [self accessibilityActivate];
}
- (void)cancelTrackingWithEvent:(UIEvent *)event { self.highlighted = NO; }
- (BOOL)accessibilityActivate {
    if (!self.enabled) return NO;
    [self layoutIfNeeded]; self.on = !self.on;
    [UIView animateWithDuration:[LMDTheme duration:0.18] animations:^{ [self layoutIfNeeded]; }];
    [self sendActionsForControlEvents:UIControlEventValueChanged]; return YES;
}
@end
@implementation LMDProgress
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) { Observe(self); [self themeChanged]; }
    return self;
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (void)themeChanged { self.progressTintColor = [LMDTheme color:@"primary"]; self.trackTintColor = [LMDTheme color:@"secondary_container"]; }
@end
@implementation LMDDialog {
    NSString *_message, *_heading;
    void (^_confirmation)(void);
    LMDCard *_card;
    UIScrollView *_textScroll;
    UILabel *_titleLabel, *_messageLabel;
    LMDButton *_cancel, *_confirm;
}
+ (instancetype)dialogWithTitle:(NSString *)title message:(NSString *)message confirmation:(void (^)(void))confirmation {
    LMDDialog *dialog = [self new]; dialog->_heading = [title copy]; dialog->_message = [message copy];
    dialog->_confirmation = [confirmation copy]; dialog.modalPresentationStyle = UIModalPresentationOverFullScreen;
    return dialog;
}
- (void)viewDidLoad {
    [super viewDidLoad]; self.view.backgroundColor = [UIColor colorWithWhite:0 alpha:0.54];
    _card = [LMDCard new]; [self.view addSubview:_card];
    _titleLabel = [UILabel new]; _titleLabel.font = [LMDTheme font:22 semibold:YES]; _titleLabel.text = _heading; _titleLabel.numberOfLines = 0;
    _messageLabel = [UILabel new]; _messageLabel.font = [LMDTheme font:14 semibold:NO]; _messageLabel.text = _message; _messageLabel.numberOfLines = 0;
    _textScroll = [UIScrollView new]; [_card addSubview:_textScroll];
    [_textScroll addSubview:_titleLabel]; [_textScroll addSubview:_messageLabel];
    _cancel = [LMDButton new]; _cancel.tonal = YES; [_cancel setTitle:self.cancelTitle ?: @"Cancel" forState:UIControlStateNormal];
    _confirm = [LMDButton new]; [_confirm setTitle:self.confirmTitle ?: @"OK" forState:UIControlStateNormal];
    [_cancel addTarget:self action:@selector(cancel) forControlEvents:UIControlEventTouchUpInside];
    [_confirm addTarget:self action:@selector(confirm) forControlEvents:UIControlEventTouchUpInside];
    [_card addSubview:_cancel]; [_card addSubview:_confirm]; Observe(self); [self themeChanged];
    self.view.accessibilityViewIsModal = YES;
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (void)themeChanged { _titleLabel.textColor = [LMDTheme color:@"on_surface"]; _messageLabel.textColor = [LMDTheme color:@"on_surface_variant"]; }
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews]; CGSize s = self.view.bounds.size; CGFloat w = MIN(360,s.width-32), inner = w-48;
    CGFloat titleH = [_titleLabel sizeThatFits:CGSizeMake(inner, CGFLOAT_MAX)].height;
    CGFloat messageH = [_messageLabel sizeThatFits:CGSizeMake(inner, CGFLOAT_MAX)].height;
    CGFloat textH = titleH+12+messageH;
    CGFloat h = MIN(s.height-32, 24+textH+24+48+24);
    _card.frame = CGRectMake((s.width-w)/2,(s.height-h)/2,w,h);
    _textScroll.frame = CGRectMake(24,24,inner,MAX(0,h-120));
    _textScroll.contentSize = CGSizeMake(inner,textH);
    _titleLabel.frame = CGRectMake(0,0,inner,titleH); _messageLabel.frame = CGRectMake(0,titleH+12,inner,messageH);
    _cancel.frame = CGRectMake(24,h-72,(inner-8)/2,48); _confirm.frame = CGRectMake(CGRectGetMaxX(_cancel.frame)+8,h-72,(inner-8)/2,48);
}
- (void)cancel { [self dismissViewControllerAnimated:[LMDTheme duration:0.2]>0 completion:nil]; }
- (void)confirm { [self dismissViewControllerAnimated:[LMDTheme duration:0.2]>0 completion:_confirmation]; }
@end
