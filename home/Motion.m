// SPDX-License-Identifier: GPL-3.0-only
#import "Launcher.h"
#import "LMDTheme.h"
#import <QuartzCore/QuartzCore.h>
#import <math.h>

// iOS 8 has no CASpringAnimation. Sample the Material 3 Expressive
// default spatial (380, 0.8) and effects (1600, 1) springs at 60 Hz.
void LMDHomeEnter(UIView *view, CGFloat lift, CGFloat scale, NSTimeInterval delay) {
    CALayer *layer = view.layer;
    [layer removeAnimationForKey:@"lmd.enter"];
    if (![LMDTheme duration:0.4]) return;
    NSMutableArray *poses = [NSMutableArray arrayWithCapacity:25];
    NSMutableArray *opacity = [NSMutableArray arrayWithCapacity:25];
    for (int i = 0; i <= 24; ++i) {
        double t = i / 60.0, x = sqrt(380.0)*t;
        double remaining = i == 24 ? 0 : exp(-0.8*x)*(cos(0.6*x)+(0.8/0.6)*sin(0.6*x));
        CGFloat s = 1 - (1-scale)*remaining;
        CATransform3D transform = CATransform3DMakeTranslation(0,lift*remaining,0);
        [poses addObject:[NSValue valueWithCATransform3D:CATransform3DScale(transform,s,s,1)]];
        [opacity addObject:@(i == 24 ? 1 : 1-(1+40*t)*exp(-40*t))];
    }
    CAKeyframeAnimation *move = [CAKeyframeAnimation animationWithKeyPath:@"transform"];
    CAKeyframeAnimation *fade = [CAKeyframeAnimation animationWithKeyPath:@"opacity"];
    move.values = poses; fade.values = opacity;
    CAAnimationGroup *group = [CAAnimationGroup animation];
    group.duration = move.duration = fade.duration = 0.4;
    group.animations = @[move,fade];
    group.beginTime = [layer convertTime:CACurrentMediaTime() fromLayer:nil]+delay;
    group.fillMode = kCAFillModeBackwards;
    [layer addAnimation:group forKey:@"lmd.enter"];
}

#import <objc/runtime.h>
@interface NSObject (LMDAppTransition)
- (id)activatingApp;
- (id)deactivatingApp;
- (NSString *)bundleIdentifier;
- (NSString *)displayIdentifier;
- (NSTimeInterval)animationDuration;
@end

static CGRect origin;
static NSString *pendingBundle;
static CFTimeInterval launchTime;
static char AnimatedViewKey, ClippedKey;
static __weak id currentTransition;

void LMDFinishApp(id transition) {
    if (!transition) return;
    UIView *view = objc_getAssociatedObject(transition,&AnimatedViewKey);
    if (!view) return;
    [view.layer removeAnimationForKey:@"lmd.app"];
    view.clipsToBounds = [objc_getAssociatedObject(transition,&ClippedKey) boolValue];
    objc_setAssociatedObject(transition,&AnimatedViewKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (transition == currentTransition) currentTransition = nil;
}

void LMDStopLaunch(void) {
    pendingBundle = nil;
    LMDFinishApp(currentTransition);
}

void LMDLaunchReveal(UIView *source, NSString *bundle) {
    LMDStopLaunch();
    if (![LMDTheme duration:1] || !source.window || CGRectIsEmpty(source.bounds)) return;
    origin = [source.window convertRect:[source convertRect:source.bounds toView:source.window] toWindow:nil];
    pendingBundle = [bundle copy];
    launchTime = CACurrentMediaTime();
    CAKeyframeAnimation *press = [CAKeyframeAnimation animationWithKeyPath:@"transform.scale"];
    press.values = @[@1, @0.92, @1];
    press.duration = 0.14;
    [source.layer addAnimation:press forKey:@"lmd.press"];
}

static CAKeyframeAnimation *Track(NSString *key, NSArray *values, NSTimeInterval duration) {
    CAKeyframeAnimation *track = [CAKeyframeAnimation animationWithKeyPath:key];
    track.values = values;
    track.duration = duration;
    return track;
}

// Animate the compositor's app view. SpringBoard still owns activation,
// snapshots, cancellation and the handoff to the live application.
void LMDAnimateApp(id transition, BOOL opening) {
    if (LMDNavigationTransition || ![LMDTheme duration:1]) return;
    id app = opening ? [transition activatingApp] : [transition deactivatingApp];
    NSString *bundle = [app respondsToSelector:@selector(bundleIdentifier)] ? [app bundleIdentifier] : nil;
    if (!bundle && [app respondsToSelector:@selector(displayIdentifier)]) bundle = [app displayIdentifier];
    if (!bundle.length) return;
    CGRect target = LMDHomeTarget(bundle);
    if (opening) {
        if (![pendingBundle isEqual:bundle] || CACurrentMediaTime()-launchTime > 3) return;
        target = origin;
        pendingBundle = nil;
    }
    Ivar field = class_getInstanceVariable([transition class],"_viewToAnimate");
    if (!field || ivar_getTypeEncoding(field)[0]!='@') return;
    UIView *view = object_getIvar(transition,field);
    if (![view isKindOfClass:UIView.class] || !view.superview || !CGAffineTransformIsIdentity(view.transform)) return;
    CGRect screen = UIScreen.mainScreen.bounds;
    if (CGRectIsEmpty(target) || !CGRectIntersectsRect(screen,target) ||
        !CGSizeEqualToSize(view.bounds.size,screen.size)) return;
    NSTimeInterval duration = opening ? 0.30 : 0.25;
    NSTimeInterval native = [transition animationDuration];
    if (native > 0) duration = MIN(native,duration);
    LMDFinishApp(currentTransition);
    currentTransition = transition;
    objc_setAssociatedObject(transition,&AnimatedViewKey,view,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(transition,&ClippedKey,@(view.clipsToBounds),OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    view.clipsToBounds = YES;
    CGFloat dx = CGRectGetMidX(target)-CGRectGetMidX(screen);
    CGFloat dy = CGRectGetMidY(target)-CGRectGetMidY(screen);
    CGFloat scale = CGRectGetWidth(target)/CGRectGetWidth(screen);
    NSMutableArray *poses = [NSMutableArray array], *radii = [NSMutableArray array], *opacity = [NSMutableArray array];
    // Critically damped expansion, a softer landing on return. Keep
    // the content's aspect ratio constant even on the first frame.
    for (int i=0; i<=20; ++i) {
        CGFloat t = i/20.0;
        CGFloat x = t * 7;
        CGFloat progress = (1-(1+x)*exp(-x))/(1-8*exp(-7));
        CGFloat small = opening ? 1-progress : t*t*(3-2*t);
        CGFloat s = 1-(1-scale)*small;
        CATransform3D pose = CATransform3DMakeTranslation(dx*small,dy*small-18*small*(1-small),0);
        [poses addObject:[NSValue valueWithCATransform3D:CATransform3DScale(pose,s,s,1)]];
        [radii addObject:@(MIN(CGRectGetWidth(screen)/2,CGRectGetWidth(target)*0.225*small/s))];
        CGFloat alpha = MIN(1, (opening ? t : 1-t)*5);
        [opacity addObject:@(alpha*alpha*(3-2*alpha))];
    }
    CAAnimationGroup *group = [CAAnimationGroup animation];
    group.animations = @[Track(@"transform",poses,duration),Track(@"cornerRadius",radii,duration),
                         Track(@"opacity",opacity,duration)];
    group.duration = duration;
    group.removedOnCompletion = opening;
    group.fillMode = kCAFillModeForwards;
    [view.layer addAnimation:group forKey:@"lmd.app"];
}
