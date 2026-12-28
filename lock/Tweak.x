// SPDX-License-Identifier: GPL-3.0-only
#import "LMDTheme.h"
#import "LMDClockView.h"
#import <objc/runtime.h>

// Only presentation views inside the system lock screen are decorated.
static id Field(id obj, const char *name) {
    Ivar ivar = obj ? class_getInstanceVariable([obj class],name) : NULL;
    return ivar && ivar_getTypeEncoding(ivar)[0]=='@' ? object_getIvar(obj,ivar) : nil;
}
static UIView *Part(id obj, const char *name) {
    id v = Field(obj,name);
    return [v isKindOfClass:UIView.class] ? v : nil;
}
static UIView *LockRoot(UIView *view) {
    Class cls = NSClassFromString(@"SBLockScreenView");
    while (view && ![view isKindOfClass:cls]) view = view.superview;
    return view;
}
static BOOL Visible(UIView *v) { return v.superview && !v.hidden && v.alpha > 0.01; }
static UIImageView *Symbol(NSString *file) {
    NSString *path = [LMDResourceDirectory stringByAppendingPathComponent:file];
    UIImage *icon = [UIImage imageWithContentsOfFile:path];
    UIImageView *v = [[UIImageView alloc] initWithImage:[icon imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate]];
    v.contentMode = UIViewContentModeScaleAspectFit;
    return v;
}
// A transparent mask keeps native accessibility, visibility and animations
// intact. Preserve and restore any legibility mask installed by iOS.
static char maskKey, originalKey, faceKey, hintKey, cameraKey;
static void Suppress(UIView *view, BOOL suppress) {
    if (!view) return;
    CALayer *ours = objc_getAssociatedObject(view,&maskKey);
    if (suppress && (!ours || view.layer.mask != ours)) {
        if (!ours) {
            ours = [CALayer layer];
            ours.frame = CGRectMake(0,0,1,1);
            ours.backgroundColor = UIColor.clearColor.CGColor;
            ours.opacity = 0;
            objc_setAssociatedObject(view,&maskKey,ours,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        objc_setAssociatedObject(view,&originalKey,view.layer.mask,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        view.layer.mask = ours;
    } else if (!suppress && ours && view.layer.mask == ours) {
        view.layer.mask = objc_getAssociatedObject(view,&originalKey);
        objc_setAssociatedObject(view,&originalKey,nil,OBJC_ASSOCIATION_ASSIGN);
    }
}
@interface LMDLockFace : UIView
- (void)update:(UIView *)root;
@end
@implementation LMDLockFace {
    LMDClockView *_clock;
    BOOL _compact, _laidOut, _ready;
    NSInteger _minute;
    CGSize _lastSize;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.userInteractionEnabled = NO; self.accessibilityElementsHidden = YES;
        _clock = [[LMDClockView alloc] initWithFrame:frame];
        [self addSubview:_clock];
        // SpringBoard presents startup alerts before populating its table.
        __weak LMDLockFace *weakFace = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,4*NSEC_PER_SEC),dispatch_get_main_queue(),^{
            LMDLockFace *face = weakFace;
            if (face) {
                face->_ready = YES;
                UIView *root = LockRoot(face);
                if (root) [face update:root];
            }
        });
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(changed:) name:LMDThemeDidChangeNotification object:nil];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(changed:) name:NSCurrentLocaleDidChangeNotification object:nil];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(changed:) name:UIApplicationSignificantTimeChangeNotification object:nil];
    }
    return self;
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (void)changed:(NSNotification *)note {
    if ([note.name isEqual:LMDThemeDidChangeNotification]) {
        if (![LMDTheme appearanceChanged:note] &&
            [note.userInfo[@"previousOptions"][@"lock"] isEqual:[LMDTheme options][@"lock"]]) return;
    } else [_clock resetFormats];
    _laidOut = NO;
    UIView *root = LockRoot(self);
    if (root) { [self update:root]; [root setNeedsLayout]; }
}
- (void)update:(UIView *)root {
    UIView *host = self.superview;
    CGFloat w = host.bounds.size.width, h = root.bounds.size.height;
    if (!host || w < 1) return;
    UITableView *table = (id)Part(Part(root,"_notificationView"),"_tableView");
    NSDictionary *style = [LMDTheme options][@"lock"];
    BOOL compact = ![style[@"autoSize"] boolValue] || !_ready || Visible(Part(root,"_modalAlertView")) || ![table isKindOfClass:UITableView.class] || host.clipsToBounds || h < 450 || w > h;
    if (!compact) {
        compact = table.visibleCells.count > 0 || table.contentSize.height > 1;
        NSInteger count = table.numberOfSections;
        for (NSInteger i=0;i<count;i++) if ([table numberOfRowsInSection:i]) { compact = YES; break; }
    }
    UIView *overlays = Part(root,"_foregroundLockContentOverlaysView");
    if (!compact && Visible(overlays)) {
        for (UIView *v in overlays.subviews) if (Visible(v) && v.frame.size.height>1) { compact = YES; break; }
    }
    compact = compact || Visible(Part(root,"_mediaControlsView")) || Visible(Part(root,"_pluginView")) ||
        Visible(Part(root,"_timerView")) || Visible(Part(root,"_batteryChargingView")) || Visible(Part(root,"_statusTextView"));
    NSDate *now = Field(host,"_date");
    if (![now isKindOfClass:NSDate.class]) now = NSDate.date;
    NSInteger minute = (NSInteger)(now.timeIntervalSinceReferenceDate / 60);
    if (_laidOut && minute == _minute && _compact == compact && CGSizeEqualToSize(_lastSize,CGSizeMake(w,h))) return;
    _lastSize = CGSizeMake(w,h); _minute = minute;
    [_clock display:now style:style compact:compact screenSize:CGSizeMake(w,h)];
    self.frame = _clock.frame;
    if (_laidOut && _compact!=compact && [LMDTheme duration:0.22]) {
        CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
        fade.fromValue = @0.45; fade.toValue = @1;
        fade.duration = 0.22; fade.timingFunction = [LMDTheme standardTiming];
        [self.layer addAnimation:fade forKey:@"lmd.size"];
    }
    _compact = compact; _laidOut = YES;
}
@end

static void UpdateClock(UIView *root) {
    UIView *host = Part(root,"_dateView");
    if (!host || host.bounds.size.width < 200) return;
    UIView *time = Part(host,"_legibilityTimeLabel"), *date = Part(host,"_legibilityDateLabel");
    UIView *plainTime = Part(host,"_timeLabel"), *plainDate = Part(host,"_dateLabel");
    LMDLockFace *face = objc_getAssociatedObject(host,&faceKey);
    BOOL show = (time.superview == host || plainTime.superview == host) &&
                (date.superview == host || plainDate.superview == host) && !Field(host,"_customSubtitleText");
    if (show && !face) {
        face = [[LMDLockFace alloc] initWithFrame:host.bounds];
        objc_setAssociatedObject(host,&faceKey,face,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [host addSubview:face];
    }
    [UIView performWithoutAnimation:^{
        face.hidden = !show;
        Suppress(time,show); Suppress(date,show);
        Suppress(plainTime,show); Suppress(plainDate,show);
        if (show) [face update:root];
    }];
}

@interface LMDLockHint : UIView
- (void)applyText:(NSString *)text;
@end
@implementation LMDLockHint {
    UILabel *_label;
    UIImageView *_arrow;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.userInteractionEnabled = NO; self.accessibilityElementsHidden = YES;
        _label = [UILabel new]; _label.font = [LMDTheme roundedFont:14 semibold:YES];
        _label.textAlignment = NSTextAlignmentCenter; _label.adjustsFontSizeToFitWidth = YES; _arrow = Symbol(@"lock/arrow_forward.png");
        [self addSubview:_label]; [self addSubview:_arrow];
    }
    return self;
}
- (void)applyText:(NSString *)text {
    _label.text = text;
    CGSize size = self.superview.bounds.size;
    CGFloat w = MIN(size.width-16,MAX(150,ceil([_label sizeThatFits:CGSizeMake(400,32)].width)+68));
    CGFloat h = MIN(size.height,40);
    self.frame = CGRectMake(round((size.width-w)/2),round((size.height-h)/2),w,h);
    self.layer.cornerRadius = MIN(h/2,[LMDTheme radius:20]);
    self.backgroundColor = [LMDTheme color:@"primary_container"];
    _label.textColor = _arrow.tintColor = [LMDTheme color:@"on_primary_container"];
    _label.frame = CGRectMake(16,0,w-56,h);
    _arrow.frame = CGRectMake(w-34,(h-20)/2,20,20);
}
@end

static void UpdateHint(UIView *hint) {
    if (hint.frame.size.width > 140 && hint.frame.size.height > 24) {
        id text = Field(hint,"_text") ?: Field(hint,"_string");
        if ([text isKindOfClass:NSAttributedString.class]) text = [text string];
        if (![text isKindOfClass:NSString.class] || ![text length])
            text = [NSLocale.preferredLanguages.firstObject hasPrefix:@"ru"] ? @"Смахните вправо" : @"Swipe right";
        LMDLockHint *pill = objc_getAssociatedObject(hint,&hintKey);
        BOOL show = [text isKindOfClass:NSString.class] && [text length] && [text length] < 55;
        if (show && !pill) {
            pill = [[LMDLockHint alloc] initWithFrame:hint.bounds];
            objc_setAssociatedObject(hint,&hintKey,pill,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [hint addSubview:pill];
        }
        if (pill && pill.superview != hint) [hint addSubview:pill];
        if (pill) {
            pill.hidden = !show || ![[LMDTheme options][@"lock"][@"hint"] boolValue];
            for (UIView *child in hint.subviews) if (child!=pill) Suppress(child,show);
            if (show) [pill applyText:text];
        }
    }
}
static void UpdateActions(UIView *root) {
    UpdateHint(Part(root,"_slideToUnlockView"));
    UIView *camera = Part(root,"_cameraGrabberView");
    if (!camera || !camera.superview || camera.bounds.size.width<18) return;
    UIImageView *symbol = objc_getAssociatedObject(camera,&cameraKey);
    if (!symbol) {
        symbol = Symbol(@"home/icons/photo_camera.png");
        if (!symbol.image) return;
        symbol.image = [[UIImage imageWithCGImage:symbol.image.CGImage scale:5 orientation:UIImageOrientationUp] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        symbol.userInteractionEnabled = NO; symbol.accessibilityElementsHidden = YES;
        symbol.contentMode = UIViewContentModeCenter;
        objc_setAssociatedObject(camera,&cameraKey,symbol,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (symbol.superview != camera.superview) [camera.superview insertSubview:symbol aboveSubview:camera];
    symbol.bounds = CGRectMake(0,0,34,34); symbol.center = camera.center;
    symbol.layer.cornerRadius = 17;
    symbol.hidden = camera.hidden; symbol.alpha = camera.alpha;
    symbol.backgroundColor = [LMDTheme color:@"secondary_container"];
    symbol.tintColor = [LMDTheme color:@"on_secondary_container"];
    Suppress(camera,YES);
}

%group MaterialLock
%hook SBLockScreenView
- (void)_layoutStatusTextView {
    %orig;
    UpdateClock((UIView *)self);
}
- (void)_layoutChargingView {
    %orig;
    UpdateClock((UIView *)self);
}
- (void)layoutSubviews {
    %orig;
    UpdateClock((UIView *)self);
    UpdateActions((UIView *)self);
}
%end
%hook _UIGlintyStringView
- (void)layoutSubviews {
    %orig;
    UIView *hint = (UIView *)self;
    if (Part(LockRoot(hint),"_slideToUnlockView") == hint) UpdateHint(hint);
}
%end
%hook SBFLockScreenDateView
- (void)layoutSubviews {
    %orig;
    UIView *root = LockRoot((UIView *)self);
    if (root) UpdateClock(root);
}
- (void)_updateLabelAlpha {
    %orig;
    UIView *root = LockRoot((UIView *)self);
    if (root) UpdateClock(root);
}
- (void)_updateLabels {
    %orig;
    UIView *root = LockRoot((UIView *)self);
    if (root) UpdateClock(root);
}
%end
%hook SBLockScreenNotificationListView
- (void)layoutSubviews {
    %orig;
    UIView *root = LockRoot((UIView *)self);
    if (root) UpdateClock(root);
}
%end
%hook SBLockScreenNotificationTableView
- (void)layoutSubviews {
    %orig;
    UIView *root = LockRoot((UIView *)self);
    if (root) UpdateClock(root);
}
%end
%end
%ctor {
    @autoreleasepool {
        if (![NSBundle.mainBundle.bundleIdentifier isEqual:@"com.apple.springboard"] ||
            ![UIDevice.currentDevice.systemVersion isEqual:@"8.4.1"] || !LMDModuleEnabled(@"lockScreen")) return;
        Class root = NSClassFromString(@"SBLockScreenView");
        Class date = NSClassFromString(@"SBFLockScreenDateView");
        if (!root || !date || !NSClassFromString(@"SBLockScreenNotificationTableView") ||
            !class_getInstanceVariable(root,"_dateView") || !class_getInstanceMethod(date,@selector(_updateLabels))) return;
        %init(MaterialLock);
    }
}
