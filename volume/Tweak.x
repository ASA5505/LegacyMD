// SPDX-License-Identifier: GPL-3.0-only
#import "LMDControls.h"
#import "LMDVectorIcon.h"
#import <objc/runtime.h>
#import <notify.h>

@interface AVSystemController : NSObject
+ (instancetype)sharedAVSystemController;
- (BOOL)getActiveCategoryVolume:(float *)volume andName:(NSString **)category;
- (BOOL)getVolume:(float *)volume forCategory:(NSString *)category;
- (BOOL)setVolumeTo:(float)volume forCategory:(NSString *)category;
@end
@interface SBMediaController : NSObject
+ (instancetype)sharedInstance;
- (BOOL)isRingerMuted;
- (void)setRingerMuted:(BOOL)muted;
@end
@interface VolumeControl : NSObject
- (BOOL)_isVolumeHUDVisible;
- (BOOL)_isVolumeHUDVisibleOrFading;
- (void)hideVolumeHUDIfVisible;
- (id)lastDisplayedCategory;
- (void)setMediaVolume:(float)value;
- (float)getMediaVolume;
@end

static AVSystemController *Audio(void) {
    return [NSClassFromString(@"AVSystemController") sharedAVSystemController];
}
static SBMediaController *Media(void) {
    return [NSClassFromString(@"SBMediaController") sharedInstance];
}
static BOOL Enabled(void) {
    return [[LMDTheme options][@"modules"][@"volume"] boolValue] &&
        ![NSFileManager.defaultManager fileExistsAtPath:[LMDStateDirectory stringByAppendingPathComponent:@"DISABLE"]];
}
static UIImage *Icon(NSString *name) { return [LMDVectorIcon imageNamed:name side:24]; }
static UIColor *Token(NSString *role) { return [LMDTheme color:role]; }

@interface LMDVolumeWindow : UIWindow
@end
@implementation LMDVolumeWindow
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    return hit==self || hit==self.rootViewController.view ? nil : hit;
}
@end

@interface LMDVolumeSlider : UIControl
@property(nonatomic,copy) NSString *category;
@property(nonatomic) CGFloat fraction;
@property(nonatomic,strong) LMDSliderTrack *track;
@property(nonatomic,strong) UIImageView *glyph;
@end
@implementation LMDVolumeSlider
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self=[super initWithFrame:frame])) {
        _track=[LMDSliderTrack new]; _track.medium=YES; [self addSubview:_track];
        _track.transform=CGAffineTransformMakeRotation(-M_PI_2);
        _glyph=[[UIImageView alloc] initWithImage:Icon(@"lmd_volume_music")];
        _glyph.contentMode=UIViewContentModeCenter; _glyph.userInteractionEnabled=NO;
        [self addSubview:_glyph];
        self.isAccessibilityElement=YES;
        self.accessibilityTraits=UIAccessibilityTraitAdjustable;
    }
    return self;
}
- (void)setCategory:(NSString *)category {
    if ([_category isEqual:category]) return;
    _category=[category copy];
    BOOL ring=[category isEqual:@"Ringtone"];
    _glyph.image=Icon(ring ? @"lmd_volume_bell" : @"lmd_volume_music");
    self.accessibilityLabel=ring ? @"Ringer volume" : @"Media volume";
}
- (void)setFraction:(CGFloat)value {
    value=MAX(0,MIN(1,value));
    if (_fraction==value && self.accessibilityValue) return;
    _fraction=value; _track.fraction=value;
    self.accessibilityValue=[NSString stringWithFormat:@"%d%%",(int)round(_fraction*100)];
    [self setNeedsLayout];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat height=self.bounds.size.height;
    _track.bounds=CGRectMake(0,0,height,52);
    _track.center=CGPointMake(CGRectGetMidX(self.bounds),CGRectGetMidY(self.bounds));
    BOOL filled=self.fraction>(height-30)/MAX(1,height);
    _glyph.tintColor=Token(filled ? @"on_primary" : @"on_secondary_container");
    _glyph.frame=CGRectMake((self.bounds.size.width-24)/2,14,24,24);
}
- (void)changeTo:(CGFloat)value {
    value=MAX(0,MIN(1,value));
    if ([Audio() setVolumeTo:value forCategory:self.category]) self.fraction=value;
    [self sendActionsForControlEvents:UIControlEventValueChanged];
}
- (BOOL)beginTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    _track.pressed=YES; [self continueTrackingWithTouch:touch withEvent:event]; return YES;
}
- (BOOL)continueTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    [self changeTo:[_track fractionAtX:self.bounds.size.height-[touch locationInView:self].y]];
    return YES;
}
- (void)endTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    _track.pressed=NO; [self sendActionsForControlEvents:UIControlEventEditingDidEnd];
}
- (void)cancelTrackingWithEvent:(UIEvent *)event {
    _track.pressed=NO; [self sendActionsForControlEvents:UIControlEventEditingDidEnd];
}
- (void)accessibilityIncrement { [self changeTo:self.fraction+0.0625]; }
- (void)accessibilityDecrement { [self changeTo:self.fraction-0.0625]; }
@end

typedef NS_ENUM(NSInteger, LMDVolumeMode) {
    LMDVolumeModeRing, LMDVolumeModeVibrate, LMDVolumeModeSilent
};

static BOOL VibratesWhenSilent(void) {
    Boolean exists=NO;
    BOOL vibrates=CFPreferencesGetAppBooleanValue(CFSTR("silent-vibrate"),CFSTR("com.apple.springboard"),&exists);
    return !exists || vibrates;
}
static LMDVolumeMode CurrentMode(void) {
    if (![Media() isRingerMuted]) return LMDVolumeModeRing;
    return VibratesWhenSilent() ? LMDVolumeModeVibrate : LMDVolumeModeSilent;
}
static void SelectMode(LMDVolumeMode mode) {
    if (mode!=LMDVolumeModeRing) {
        CFPreferencesSetAppValue(CFSTR("silent-vibrate"),mode==LMDVolumeModeVibrate ? kCFBooleanTrue : kCFBooleanFalse,CFSTR("com.apple.springboard"));
        CFPreferencesAppSynchronize(CFSTR("com.apple.springboard"));
        notify_post("com.apple.preferences.sounds.changed");
    }
    [Media() setRingerMuted:mode!=LMDVolumeModeRing];
}
static NSString *ModeIcon(LMDVolumeMode mode) {
    switch(mode) {
        case LMDVolumeModeRing: return @"lmd_volume_bell";
        case LMDVolumeModeVibrate: return @"ic_mobile_vibrate";
        case LMDVolumeModeSilent: return @"lmd_volume_silent";
    }
    return @"lmd_volume_bell";
}
static NSString *ModeName(LMDVolumeMode mode) {
    return @[@"Ring",@"Vibrate",@"Silent"][mode];
}

@interface LMDVolumePanel : NSObject
@property(nonatomic,strong) LMDVolumeWindow *window;
@property(nonatomic,strong) UIView *panel;
@property(nonatomic,strong) UIVisualEffectView *backdrop;
@property(nonatomic) BOOL darkBackdrop;
@property(nonatomic,strong) NSDictionary *lastPalette;
@property(nonatomic) LMDVolumeMode lastMode;
@property(nonatomic) BOOL lastExpanded;
@property(nonatomic,strong) UIButton *ringer;
@property(nonatomic,strong) NSArray *modeButtons;
@property(nonatomic) BOOL modeMenu;
@property(nonatomic,strong) UIButton *more;
@property(nonatomic,strong) LMDVolumeSlider *slider;
@property(nonatomic,strong) LMDVolumeSlider *extra;
@property(nonatomic,strong) NSTimer *timer;
@property(nonatomic) BOOL expanded;
@property(nonatomic) BOOL dismissing;
@property(nonatomic,strong) NSTimer *motion;
@property(nonatomic) CFTimeInterval lastFrame;
@property(nonatomic) CGFloat menuProgress;
@property(nonatomic) CGFloat widthProgress;
@property(nonatomic) CGFloat mediaTarget;
- (void)show:(float)volume category:(NSString *)category;
- (void)hide;
@end

@implementation LMDVolumePanel
- (UIButton *)button:(SEL)action {
    UIButton *button=[UIButton buttonWithType:UIButtonTypeCustom];
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [self.panel addSubview:button]; return button;
}
- (LMDVolumeSlider *)newSlider {
    LMDVolumeSlider *slider=[LMDVolumeSlider new];
    [slider addTarget:self action:@selector(sliderChanged:) forControlEvents:UIControlEventValueChanged|UIControlEventEditingDidEnd];
    [self.panel addSubview:slider]; return slider;
}
- (void)build {
    self.window=[[LMDVolumeWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.windowLevel=UIWindowLevelAlert+1;
    self.window.backgroundColor=UIColor.clearColor;
    self.window.rootViewController=[UIViewController new];
    self.window.rootViewController.view.backgroundColor=UIColor.clearColor;
    self.panel=[UIView new];
    self.panel.clipsToBounds=YES;
    self.panel.opaque=NO;
    self.window.opaque=NO;
    [self.window.rootViewController.view addSubview:self.panel];
    self.ringer=[self button:@selector(toggleRingerMenu)];
    self.modeButtons=@[[self button:@selector(chooseMode:)],[self button:@selector(chooseMode:)]];
    self.more=[self button:@selector(toggleExpanded)];
    self.slider=[self newSlider];
    self.extra=[self newSlider];
    [self.panel bringSubviewToFront:self.ringer];
    self.ringer.accessibilityLabel=@"Ringer mode";
    self.more.accessibilityLabel=@"More volume controls";
}
- (void)refreshAppearance {
    LMDVolumeMode selected=CurrentMode();
    NSDictionary *palette=[LMDTheme palette];
    if (self.lastPalette==palette && self.lastMode==selected && self.lastExpanded==self.expanded) return;
    self.lastPalette=palette;
    self.lastMode=selected;
    self.lastExpanded=self.expanded;
    // Keep the blur below the controls so only the scene behind the HUD diffuses.
    BOOL dark=[LMDTheme dark];
    if (!self.backdrop || self.darkBackdrop!=dark) {
        [self.backdrop removeFromSuperview];
        UIBlurEffectStyle style=dark ? UIBlurEffectStyleDark : UIBlurEffectStyleLight;
        self.backdrop=[[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:style]];
        self.backdrop.userInteractionEnabled=NO;
        [self.panel insertSubview:self.backdrop atIndex:0];
        self.darkBackdrop=dark;
    }
    self.backdrop.contentView.backgroundColor=[Token(@"surface") colorWithAlphaComponent:dark ? 0.38 : 0.48];
    self.panel.layer.cornerRadius=28;

    self.ringer.layer.cornerRadius=21;
    self.ringer.backgroundColor=Token(@"primary");
    self.ringer.tintColor=Token(@"on_primary");
    [self.ringer setImage:Icon(ModeIcon(selected)) forState:UIControlStateNormal];
    self.ringer.accessibilityValue=ModeName(selected);
    NSUInteger index=0;
    for (NSNumber *item in @[@(LMDVolumeModeVibrate),@(LMDVolumeModeSilent),@(LMDVolumeModeRing)]) {
        LMDVolumeMode mode=item.integerValue;
        if (mode==selected) continue;
        UIButton *button=self.modeButtons[index];
        button.tag=mode;
        button.accessibilityLabel=ModeName(mode);
        button.backgroundColor=Token(@"surface_container_high");
        button.tintColor=Token(@"on_surface");
        button.layer.cornerRadius=13;
        [button setImage:Icon(ModeIcon(mode)) forState:UIControlStateNormal];
        index++;
    }
    self.more.tintColor=Token(@"primary");
    [self.more setImage:Icon(self.expanded ? @"ic_close" : @"lmd_volume_tune") forState:UIControlStateNormal];
}
- (void)layout {
    CGSize size=self.window.rootViewController.view.bounds.size;
    CGFloat baseHeight=MIN(302,MAX(202,size.height-50));
    CGFloat bottom=(size.height-baseHeight)*0.46+baseHeight;
    CGFloat height=baseHeight+self.menuProgress*MIN(100,MAX(0,bottom-baseHeight-16));
    CGFloat top=MAX(16,bottom-height);
    CGFloat added=height-baseHeight;
    CGFloat width=62+66*self.widthProgress;
    self.panel.bounds=CGRectMake(0,0,width,height);
    self.panel.center=CGPointMake(8+width/2,top+height/2);
    self.backdrop.frame=self.panel.bounds;
    self.ringer.frame=CGRectMake(10,9,42,42);
    NSUInteger index=0;
    for (UIButton *button in self.modeButtons) {
        CGFloat reveal=MAX(0,MIN(1,(self.menuProgress-index*0.18)/0.82));
        button.frame=CGRectMake(10,9+(index+1)*50*self.menuProgress,42,42);
        button.alpha=reveal*reveal;
        button.userInteractionEnabled=self.modeMenu && reveal>0.8;
        index++;
    }
    self.more.frame=CGRectMake(9,height-49,width-18,44);
    CGFloat sliderTop=61+100*self.menuProgress;
    CGFloat sliderHeight=MAX(44,baseHeight-117+added-100*self.menuProgress);
    self.slider.frame=CGRectMake(5,sliderTop,52,sliderHeight);
    self.extra.frame=CGRectMake(50+18*self.widthProgress,sliderTop,52,sliderHeight);
    self.extra.alpha=self.widthProgress*self.widthProgress;
    self.extra.userInteractionEnabled=self.expanded && self.widthProgress>0.8;

}
// The shared slider draws its paths without implicit layer animations.
// Update the track and its container together, including on reversal.
static CGFloat Approach(CGFloat current, CGFloat target, CGFloat step) {
    CGFloat next=current+(target-current)*step;
    return fabs(next-target)<0.002 ? target : next;
}
- (void)stopMotion {
    [self.motion invalidate];
    self.motion=nil;
}
- (void)advance:(NSTimer *)link {
    CFTimeInterval now=CACurrentMediaTime();
    CGFloat elapsed=MIN(1.0/30,MAX(0,now-self.lastFrame));
    self.lastFrame=now;
    CGFloat step=link ? 1-exp(-elapsed/0.048) : 1;
    BOOL resizing=self.menuProgress!=self.modeMenu || self.widthProgress!=self.expanded;
    self.menuProgress=Approach(self.menuProgress,self.modeMenu,step);
    self.widthProgress=Approach(self.widthProgress,self.expanded,step);
    if (self.slider.tracking) self.mediaTarget=self.slider.fraction;
    if (self.slider.fraction!=self.mediaTarget)
        self.slider.fraction=Approach(self.slider.fraction,self.mediaTarget,link ? 1-exp(-elapsed/0.034) : 1);
    if (resizing) [self layout];
    if (self.menuProgress==self.modeMenu && self.widthProgress==self.expanded &&
        self.slider.fraction==self.mediaTarget) [self stopMotion];
}
- (void)animateChanges {
    if (![LMDTheme duration:1]) { [self advance:nil]; return; }
    if (self.motion) return;
    self.lastFrame=CACurrentMediaTime();
    // SpringBoard can suspend display links while the screen wakes.
    self.motion=[NSTimer timerWithTimeInterval:1.0/60 target:self selector:@selector(advance:) userInfo:nil repeats:YES];
    [NSRunLoop.mainRunLoop addTimer:self.motion forMode:NSRunLoopCommonModes];
}
- (void)sliderChanged:(LMDVolumeSlider *)slider {
    if (slider==self.slider) self.mediaTarget=slider.fraction;
    [self postpone];
}
- (void)postpone {
    [self.timer invalidate];
    self.timer=[NSTimer scheduledTimerWithTimeInterval:(self.expanded || self.modeMenu) ? 5 : 3 target:self selector:@selector(timeout) userInfo:nil repeats:NO];
}
- (void)timeout {
    if (self.slider.tracking || self.extra.tracking) [self postpone]; else [self hide];
}
- (void)show:(float)volume category:(NSString *)category {
    if (!self.window) [self build];
    BOOL appearing=self.window.hidden;
    if (appearing) self.window.frame=UIScreen.mainScreen.bounds;
    self.slider.category=category;
    self.mediaTarget=volume;
    if (appearing) self.slider.fraction=volume;
    self.extra.category=[category isEqual:@"Ringtone"] ? @"Audio/Video" : @"Ringtone";
    float other=0;
    BOOL available=[Audio() getVolume:&other forCategory:self.extra.category];
    if (!available) self.expanded=NO;
    self.more.enabled=available;
    self.extra.fraction=other;
    [self refreshAppearance];
    [self layout];
    if (!appearing) [self animateChanges];
    UIView *host=self.panel;
    if (appearing) {
        host.transform=CGAffineTransformMakeTranslation(-host.bounds.size.width-8,0);
        self.window.hidden=NO;
    }
    if (appearing || self.dismissing) {
        self.dismissing=NO;
        [UIView animateWithDuration:[LMDTheme duration:0.16] delay:0
             usingSpringWithDamping:1.0 initialSpringVelocity:4.0
                            options:UIViewAnimationOptionBeginFromCurrentState|UIViewAnimationOptionAllowUserInteraction|UIViewAnimationOptionCurveEaseOut
                         animations:^{
            host.transform=CGAffineTransformIdentity;
        } completion:nil];
    }
    [self postpone];
}
- (void)hide {
    [self.timer invalidate];
    self.timer=nil;
    if (!self.window || self.window.hidden || self.dismissing) return;
    self.dismissing=YES;
    UIView *host=self.panel;
    [UIView animateWithDuration:[LMDTheme duration:0.12] delay:0
                        options:UIViewAnimationOptionBeginFromCurrentState|UIViewAnimationOptionAllowUserInteraction|UIViewAnimationOptionCurveEaseIn
                     animations:^{
        host.transform=CGAffineTransformMakeTranslation(-host.bounds.size.width-8,0);
    } completion:^(BOOL finished) {
        if (!finished || !self.dismissing) return;
        [self stopMotion];
        self.window.hidden=YES;
        self.dismissing=NO;
        self.expanded=NO;
        self.modeMenu=NO;
        self.menuProgress=0;
        self.widthProgress=0;
    }];
}
- (void)toggleRingerMenu {
    self.modeMenu=!self.modeMenu;
    [self refreshAppearance];
    [self animateChanges];
    [self postpone];
}
- (void)chooseMode:(UIButton *)button {
    SelectMode((LMDVolumeMode)button.tag);
    self.modeMenu=NO;
    [self refreshAppearance];
    [self layout];
    [self animateChanges];
    [self postpone];
}
- (void)toggleExpanded {
    self.expanded=!self.expanded;
    [self refreshAppearance];
    [self animateChanges];
    [self postpone];
}
@end

static LMDVolumePanel *panel;

@interface SBRingerHUDView : UIView
- (BOOL)isSilent;
@end

// Fixed capsule for both side switch positions.
@interface LMDSwitchHUD : LMDVolumeWindow
- (void)showSilent:(BOOL)silent;
- (void)dismiss;
@end

@implementation LMDSwitchHUD {
    UIView *_bubble;
    CAShapeLayer *_surface;
    UIImageView *_icon;
    UILabel *_label;
    NSUInteger _generation;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self=[super initWithFrame:frame])) {
        self.windowLevel=UIWindowLevelAlert+2;
        self.userInteractionEnabled=NO;
        self.opaque=NO;
        self.backgroundColor=UIColor.clearColor;
        self.rootViewController=[UIViewController new];
        self.rootViewController.view.backgroundColor=UIColor.clearColor;
        _bubble=[UIView new];
        _surface=[CAShapeLayer layer];
        _surface.shadowOpacity=0.19;
        _surface.shadowRadius=5;
        _surface.shadowOffset=CGSizeMake(0,3);
        [_bubble.layer addSublayer:_surface];
        _icon=[[UIImageView alloc] initWithFrame:CGRectMake(16,12,24,24)];
        _icon.contentMode=UIViewContentModeScaleAspectFit;
        _label=[UILabel new];
        _label.font=[LMDTheme roundedFont:13 semibold:NO];
        CGFloat width=136;
        _label.frame=CGRectMake(52,0,width-64,48);
        _label.adjustsFontSizeToFitWidth=YES;
        _label.minimumScaleFactor=0.85;
        _bubble.bounds=CGRectMake(0,0,width,48);
        _surface.frame=_bubble.bounds;
        UIBezierPath *path=[UIBezierPath bezierPathWithRoundedRect:_bubble.bounds cornerRadius:24];
        _surface.path=path.CGPath;
        _surface.shadowPath=path.CGPath;
        [_bubble addSubview:_icon];
        [_bubble addSubview:_label];
        [self.rootViewController.view addSubview:_bubble];
    }
    return self;
}
- (void)showSilent:(BOOL)silent {
    BOOL ru=[NSLocale.preferredLanguages.firstObject hasPrefix:@"ru"];
    BOOL vibrate=silent && VibratesWhenSilent();
    _label.text=!silent ? (ru ? @"Звук" : @"Normal") :
        vibrate ? (ru ? @"Вибрация" : @"Vibration") : (ru ? @"Без звука" : @"Silent");
    _icon.image=Icon(!silent ? @"lmd_switch_sound" : vibrate ? @"lmd_switch_vibrate" : @"lmd_volume_silent");
    _icon.tintColor=_label.textColor=Token(@"on_surface");
    _surface.fillColor=Token(@"surface_container_high").CGColor;
    NSUInteger generation=++_generation;
    if (self.hidden) {
        self.frame=UIScreen.mainScreen.bounds;
        CGFloat y=MAX(52,round(self.rootViewController.view.bounds.size.height*0.22)-44);
        _bubble.center=CGPointMake(12+CGRectGetWidth(_bubble.bounds)/2,y);
        _bubble.alpha=0;
        self.hidden=NO;
    }
    if (_bubble.alpha<1) {
        [UIView animateWithDuration:[LMDTheme duration:0.13] delay:0
            options:UIViewAnimationOptionBeginFromCurrentState|UIViewAnimationOptionCurveEaseOut
            animations:^{ _bubble.alpha=1; } completion:nil];
    }
    if (UIAccessibilityIsVoiceOverRunning()) UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,_label.text);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 1500*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
        if (generation==_generation) [self dismiss];
    });
}
- (void)dismiss {
    if (self.hidden) return;
    NSUInteger generation=++_generation;
    [UIView animateWithDuration:[LMDTheme duration:0.13] delay:0
        options:UIViewAnimationOptionBeginFromCurrentState|UIViewAnimationOptionCurveEaseIn
        animations:^{
            _bubble.alpha=0;
        } completion:^(BOOL done){
            if (generation==_generation) self.hidden=YES;
        }];
}
@end

static LMDSwitchHUD *switchHUD;
%group SideSwitch
%hook SBHUDController
- (void)presentHUDView:(id)view autoDismissWithDelay:(double)delay {
    // Let SpringBoard handle the physical event, its haptics and audio routing.
    if (![view isKindOfClass:NSClassFromString(@"SBRingerHUDView")] ||
        !NSThread.isMainThread || !Enabled()) { %orig; return; }
    if (!switchHUD) switchHUD=[[LMDSwitchHUD alloc] initWithFrame:UIScreen.mainScreen.bounds];
    if (!switchHUD) { %orig; return; }
    [panel hide];
    [switchHUD showSilent:[(SBRingerHUDView *)view isSilent]];
}
%end
%end

static BOOL CanReplace(VolumeControl *control, NSString **category) {
    if (!Enabled() || !Audio() || !Media() ||
        ![Audio() respondsToSelector:@selector(getActiveCategoryVolume:andName:)] ||
        ![Audio() respondsToSelector:@selector(getVolume:forCategory:)] ||
        ![Audio() respondsToSelector:@selector(setVolumeTo:forCategory:)]) return NO;
    // Keep Apple's hearing-protection HUD and non-media audio routes.
    Ivar enforced=class_getInstanceVariable(control.class,"_euVolumeLimitEnforced");
    if (enforced && *((BOOL *)((uint8_t *)(__bridge void *)control+ivar_getOffset(enforced)))) return NO;
    Ivar limit=class_getInstanceVariable(control.class,"_euVolumeLimit");
    if (limit) {
        float value=*((float *)((uint8_t *)(__bridge void *)control+ivar_getOffset(limit)));
        if (value>0 && value<1) return NO;
    }
    float volume=0;
    NSString *active=nil;
    if (![Audio() getActiveCategoryVolume:&volume andName:&active]) return NO;
    if (![active isEqual:@"Ringtone"] && ![active isEqual:@"Audio/Video"]) return NO;
    *category=active;
    return YES;
}

// Keep the hardware button repeat and routing logic intact. Only redirect
// the idle ringer adjustment to the actual media volume category.
static BOOL IdleRinger(VolumeControl *control, float *mediaVolume) {
    NSString *category=nil;
    return CanReplace(control,&category) && [category isEqual:@"Ringtone"] &&
        [Audio() getVolume:mediaVolume forCategory:@"Audio/Video"];
}
static void PresentMedia(float value) {
    if (switchHUD && !switchHUD.hidden) [switchHUD dismiss];
    if (!panel) panel=[LMDVolumePanel new];
    [panel show:value category:@"Audio/Video"];
}

%group Volume
%hook VolumeControl
- (float)volumeStepUp {
    float media=0;
    if (IdleRinger((id)self,&media)) return 0.0625f;
    return %orig;
}
- (float)volumeStepDown {
    float media=0;
    if (IdleRinger((id)self,&media)) return 0.0625f;
    return %orig;
}
- (void)_changeVolumeBy:(float)delta {
    float media=0;
    if (!IdleRinger((id)self,&media)) { %orig; return; }
    float target=MAX(0,MIN(1,media+delta));
    if (target!=media) [(VolumeControl *)self setMediaVolume:target];
    // The native media HUD may be suppressed while no audio is playing.
    // The volume button still opens our media panel in this case.
    float actual=target;
    [Audio() getVolume:&actual forCategory:@"Audio/Video"];
    PresentMedia(actual);
}
- (void)_presentVolumeHUDWithMode:(int)mode volume:(float)value {
    NSString *category=nil;
    if (!CanReplace((id)self,&category)) {
        [panel hide]; %orig; return;
    }
    float media=0;
    if (![Audio() getVolume:&media forCategory:@"Audio/Video"]) { %orig; return; }
    PresentMedia(media);
}
- (BOOL)_isVolumeHUDVisible {
    return (panel.window && !panel.window.hidden) || %orig;
}
- (BOOL)_isVolumeHUDVisibleOrFading {
    return (panel.window && !panel.window.hidden) || %orig;
}
- (void)hideVolumeHUDIfVisible {
    [panel hide]; %orig;
}
%end
%end

%ctor {
    @autoreleasepool {
        if (![UIDevice.currentDevice.systemVersion isEqual:@"8.4.1"]) return;
        [LMDTheme start];
        if (class_getInstanceMethod(NSClassFromString(@"SBHUDController"),@selector(presentHUDView:autoDismissWithDelay:)) &&
            class_getInstanceMethod(NSClassFromString(@"SBRingerHUDView"),@selector(isSilent))) {
            %init(SideSwitch);
        }
        if (NSClassFromString(@"VolumeControl") && NSClassFromString(@"AVSystemController") &&
            class_getInstanceMethod(NSClassFromString(@"VolumeControl"),@selector(_presentVolumeHUDWithMode:volume:))) %init(Volume);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 5*NSEC_PER_SEC), dispatch_get_main_queue(), ^{
            if (panel || !Enabled() || !Media()) return;
            panel=[LMDVolumePanel new];
            [panel build];
            [panel refreshAppearance];
            [panel layout];
        });
        [NSNotificationCenter.defaultCenter addObserverForName:LMDThemeDidChangeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            [panel hide];
            [switchHUD dismiss];
        }];
    }
}
