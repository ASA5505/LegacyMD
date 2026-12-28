// SPDX-License-Identifier: GPL-3.0-only
#import "Navigation.h"
#import "LSRuntime.h"
#import "LMDTheme.h"
#import <dlfcn.h>

@interface NSObject (LMDNavigationActions)
- (BOOL)clickedMenuButton;
- (BOOL)handleMenuDoubleTap;
- (BOOL)isAppSwitcherShowing;
@end

BOOL LMDNavigationEnabled(void) {
    return [[LMDTheme options][@"modules"][@"gestures"] boolValue] && LSUnlocked() &&
        ![NSFileManager.defaultManager fileExistsAtPath:[LMDStateDirectory stringByAppendingPathComponent:@"DISABLE"]];
}

@interface LMDNavigation : NSObject
@property(nonatomic,weak) id controller;
@property(nonatomic,strong) UIWindow *window;
@property(nonatomic,strong) UIImageView *card;
@property(nonatomic,strong) UIView *back;
@property(nonatomic,strong) NSTimer *hold;
@property(nonatomic) CGPoint anchor;
@property(nonatomic) CGFloat distance;
@property(nonatomic) BOOL finished;
@property(nonatomic,strong) CADisplayLink *link;
@property(nonatomic) CGFloat shown, speed;
@property(nonatomic) CFTimeInterval lastTick;
@property(nonatomic) BOOL motion;
@end

static LMDNavigation *active;

@implementation LMDNavigation
- (void)clear {
    [self.hold invalidate]; self.hold=nil;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(clear) object:nil];
    [self.link invalidate]; self.link=nil;
    if (active==self) LMDNavigationTransition=NO;
    self.window.hidden=YES;
    self.card.image=nil;
    self.window=nil;
    if (active==self) active=nil;
}
- (void)finishHome:(BOOL)home recents:(BOOL)recents {
    if (self.finished) return;
    self.finished=YES;
    [self.hold invalidate]; self.hold=nil;
    if (!LMDNavigationEnabled()) { [self clear]; return; }
    CGSize size=self.window.bounds.size;
    BOOL switching=[self.controller isAppSwitcherShowing];
    if (recents && switching) recents=NO;
    [self.link invalidate]; self.link=nil;
    LMDNavigationTransition=self.motion && (home || recents);
    BOOL accepted=recents ? [self.controller handleMenuDoubleTap] : home ? [self.controller clickedMenuButton] : NO;
    if (self!=active || !self.window) return;
    if (!self.motion) { [self clear]; return; }
    if (!accepted) LMDNavigationTransition=NO;
    CGFloat h=size.height;
    CGAffineTransform start=self.card.transform;
    CGFloat endScale=1, endY=0, radius=0;
    NSTimeInterval duration=.23;
    if (accepted && recents) {
        CGFloat top=MAX(28,h*.105);
        endScale=MIN(.68,(h-top-MAX(56,h*.13)-60)/h);
        endY=top+h*(endScale-1)/2;
        radius=[LMDTheme radius:22]/endScale;
        duration=.29;
    } else if (accepted) {
        endScale=.32;
        endY=MAX(-.34*h,start.ty-h*.075);
        radius=36;
        duration=.32-MIN(.055,MAX(0,-self.speed)*.000035);
    }
    // Carry the release velocity into the first frames and settle at zero
    // velocity. The background conceals the native zoom during handoff.
    CGFloat momentum=MAX(-.19*h,MIN(.19*h,self.speed*duration*.58));
    if (accepted && recents) momentum=0;
    if (!accepted) momentum=MAX(0,MIN(momentum,-3*start.ty));
    NSMutableArray *poses=[NSMutableArray array], *corners=[NSMutableArray array];
    CGFloat initialRadius=self.card.layer.cornerRadius;
    for (NSInteger i=0;i<=24;i++) {
        CGFloat t=i/24.0, u=1-t;
        CGFloat smooth=t*t*(3-2*t);
        CGFloat y=start.ty+(endY-start.ty)*smooth+momentum*t*u*u;
        CGFloat scale=start.a+(endScale-start.a)*smooth;
        CATransform3D pose=CATransform3DMakeScale(scale,scale,1);
        pose.m42=y;
        [poses addObject:[NSValue valueWithCATransform3D:pose]];
        [corners addObject:@(initialRadius+(radius-initialRadius)*smooth)];
    }
    CAKeyframeAnimation *move=[CAKeyframeAnimation animationWithKeyPath:@"transform"];
    move.values=poses; move.duration=duration;
    CAKeyframeAnimation *round=[CAKeyframeAnimation animationWithKeyPath:@"cornerRadius"];
    round.values=corners; round.duration=duration;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [CATransaction setCompletionBlock:^{ [self clear]; }];
    self.card.transform=CGAffineTransformMake(endScale,0,0,endScale,0,endY);
    self.card.layer.cornerRadius=radius;
    [self.card.layer addAnimation:move forKey:@"nav.motion"];
    [self.card.layer addAnimation:round forKey:@"nav.radius"];
    for (UIView *view in @[self.back,self.card]) {
        if (!accepted && view==self.card) continue;
        CAKeyframeAnimation *fade=[CAKeyframeAnimation animationWithKeyPath:@"opacity"];
        fade.values=@[@(view.alpha),@(view.alpha),@0];
        fade.keyTimes=@[@0, @(accepted ? (view==self.card ? (recents ? .83 : .52) : .34) : .15), @1];
        fade.timingFunctions=@[[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear],
                               [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut]];
        fade.duration=duration;
        view.alpha=0;
        [view.layer addAnimation:fade forKey:@"nav.fade"];
    }
    [CATransaction commit];
}
- (void)held:(NSTimer *)timer {
    if (self==active && timer==self.hold && !self.finished) [self finishHome:NO recents:YES];
}
- (void)tick:(CADisplayLink *)link {
    if (self.finished || self!=active) return;
    CFTimeInterval now=CACurrentMediaTime();
    CGFloat dt=MIN(.05,MAX(.001,now-self.lastTick));
    self.lastTick=now;
    CGFloat h=self.window.bounds.size.height;
    CGFloat d=self.shown+(self.distance-self.shown)*(1-exp(-dt/.019));
    if (fabs(d-self.distance)<.2) { d=self.distance; link.paused=YES; }
    self.shown=d;
    CGFloat progress=MIN(1,d/(.36*h));
    CGFloat eased=progress*(2-progress);
    CGFloat scale=1-.36*eased;
    CGFloat threshold=h*.22;
    CGFloat lift=d<=threshold ? d : threshold+.15*h*(1-exp(-(d-threshold)/(.15*h)));
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.card.transform=CGAffineTransformMake(scale,0,0,scale,0,h*(1-scale)/2-lift);
    self.card.layer.cornerRadius=32*eased;
    self.back.alpha=1;
    [CATransaction commit];
}
- (void)move:(CGPoint)p {
    if (self.finished) return;
    CGFloat h=self.window.bounds.size.height;
    CGFloat d=self.distance=MAX(0,MIN(h,h-p.y));
    if (self.link.paused) { self.lastTick=CACurrentMediaTime()-1./60; self.link.paused=NO; }
    if (d<MAX(54,h*.12) || hypot(p.x-self.anchor.x,p.y-self.anchor.y)>7) {
        [self.hold invalidate]; self.hold=nil;
    }
    if (!self.hold && d>=MAX(54,h*.12) && ![self.controller isAppSwitcherShowing]) {
        self.anchor=p;
        self.hold=[NSTimer timerWithTimeInterval:.18 target:self selector:@selector(held:) userInfo:nil repeats:NO];
        [NSRunLoop.mainRunLoop addTimer:self.hold forMode:NSRunLoopCommonModes];
    }
}
@end

void LMDResetNavigation(void) { [active clear]; }
BOOL LMDBeginNavigation(id controller, CGPoint point) {
    if (!LMDNavigationEnabled() || !NSThread.isMainThread) return NO;
    LMDResetNavigation();
    CGRect bounds=UIScreen.mainScreen.bounds;
    if (CGRectIsEmpty(bounds)) return NO;
    LMDNavigation *nav=[LMDNavigation new];
    nav.controller=controller;
    // Capture once, before showing the overlay. No disk writes or per-frame sampling.
    CGImageRef (*capture)(void)=dlsym(RTLD_DEFAULT,"UIGetScreenImage");
    CGImageRef frame=capture ? capture() : NULL;
    if (!frame) return NO;
    UIImage *image=[UIImage imageWithCGImage:frame];
    CGImageRelease(frame);
    nav.window=[[UIWindow alloc] initWithFrame:bounds];
    nav.window.userInteractionEnabled=NO;
    nav.window.windowLevel=UIWindowLevelStatusBar+1;
    nav.window.opaque=NO;
    nav.window.backgroundColor=UIColor.clearColor;
    nav.back=[[UIView alloc] initWithFrame:bounds];
    nav.back.backgroundColor=[LMDTheme color:@"surface_container"];
    [nav.window addSubview:nav.back];
    nav.card=[[UIImageView alloc] initWithFrame:bounds];
    nav.card.image=image;
    nav.card.clipsToBounds=YES;
    [nav.window addSubview:nav.card];
    active=nav;
    nav.motion=[LMDTheme duration:1]>0;
    if (nav.motion) {
        nav.lastTick=CACurrentMediaTime();
        nav.link=[CADisplayLink displayLinkWithTarget:nav selector:@selector(tick:)];
        [nav.link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    }
    [nav move:point];
    nav.window.hidden=NO;
    // A lost edge callback must never leave the captured frame covering the UI.
    [nav performSelector:@selector(clear) withObject:nil afterDelay:8 inModes:@[NSRunLoopCommonModes]];
    return YES;
}
void LMDMoveNavigation(CGPoint point) { [active move:point]; }
void LMDEndNavigation(CGPoint point, CGPoint velocity, BOOL cancelled) {
    if (!active || active.finished) return;
    if (!cancelled && point.y>0 && point.y<=active.window.bounds.size.height) [active move:point];
    active.speed=cancelled ? 0 : velocity.y;
    CGFloat d=active.distance;
    BOOL home=!cancelled && velocity.y<300 && (d>=52 || (d>=22 && velocity.y < -420));
    [active finishHome:home recents:NO];
}
