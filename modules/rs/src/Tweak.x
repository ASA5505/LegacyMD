#import "LMDTheme.h"
// SPDX-License-Identifier: GPL-3.0-only
#import "Panel.h"
#import <objc/runtime.h>
#import <dispatch/dispatch.h>

@interface SBAppSwitcherPageViewController : UIViewController
- (NSArray *)displayLayouts;
@end
@interface SBAppSwitcherController : UIViewController
- (SBAppSwitcherPageViewController *)pageController;
- (void)switcherWasPresented:(BOOL)animated;
- (void)switcherWillBeDismissed:(BOOL)animated;
- (void)switcherWasDismissed:(BOOL)animated;
@end
@interface SBLockScreenManager : NSObject
+ (id)sharedInstance;
- (BOOL)isUILocked;
@end

static NSString *const State = @"/var/mobile/Library/LegacyMD/RS";
static LRSPanel *panel;
static __weak UIViewController *host;
static NSArray *nativeViews;
static NSArray *nativeHidden;
static BOOL hardDisabled;
static CFTimeInterval tapped, entered;
static id gestureSourceLayout;
static BOOL gesturePresentation;

void LRSStatus(NSString *status) {
    [status writeToFile:[State stringByAppendingPathComponent:@"STATUS"] atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    NSLog(@"[LegacyRS] %@",status);
}
BOOL LRSEnabled(void) {
    return !hardDisabled && [[LMDTheme options][@"modules"][@"recents"] boolValue] &&
        ![NSFileManager.defaultManager fileExistsAtPath:[LMDStateDirectory stringByAppendingPathComponent:@"DISABLE"]] &&
        ![NSFileManager.defaultManager fileExistsAtPath:[State stringByAppendingPathComponent:@"DISABLE"]];
}
static void Remove(void) {
    [panel prepareForDismissal]; [panel removeFromSuperview]; panel = nil; host = nil;
    for (NSUInteger i=0;i<nativeViews.count;i++) [(UIView *)nativeViews[i] setHidden:[nativeHidden[i] boolValue]];
    nativeViews = nil; nativeHidden = nil;
}
static void Disable(NSString *reason) {
    Remove(); hardDisabled = YES;
    [reason writeToFile:[State stringByAppendingPathComponent:@"DISABLE"] atomically:YES encoding:NSUTF8StringEncoding error:NULL]; LRSStatus(reason);
}
static BOOL BeginSession(void) {
    if (!LRSEnabled()) return YES;
    NSString *marker = [State stringByAppendingPathComponent:@"STARTING"];
    NSDictionary *old = [NSDictionary dictionaryWithContentsOfFile:marker];
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970], last = [old[@"time"] doubleValue];
    NSInteger count = now >= last && now-last < 30 ? [old[@"count"] integerValue]+1 : 1;
    if (count >= 3 || ![@{@"time":@(now),@"count":@(count)} writeToFile:marker atomically:YES]) { Disable(@"Startup guard disabled tweak"); return NO; }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,30*NSEC_PER_SEC),dispatch_get_main_queue(),^{ [[NSFileManager defaultManager] removeItemAtPath:marker error:NULL]; });
    return YES;
}
static BOOL Unlocked(void) {
    Class cls = NSClassFromString(@"SBLockScreenManager");
    SBLockScreenManager *manager = [cls respondsToSelector:@selector(sharedInstance)] ? [cls sharedInstance] : nil;
    return manager && [manager respondsToSelector:@selector(isUILocked)] && ![manager isUILocked];
}
static UIView *ViewIvar(id obj, const char *name) {
    Ivar ivar = class_getInstanceVariable([obj class],name);
    if (!ivar || ivar_getTypeEncoding(ivar)[0]!='@') return nil;
    id value = object_getIvar(obj,ivar);
    return [value isKindOfClass:[UIView class]] ? value : nil;
}
static void Install(UIViewController *controller) {
    if (panel || !LRSEnabled() || !Unlocked() || !controller.isViewLoaded) return;
    @try {
        NSMutableArray *views = [NSMutableArray new], *hidden = [NSMutableArray new];
        const char *names[] = {"_pageView","_iconView","_peopleView"};
        for (NSUInteger i=0;i<3;i++) {
            UIView *view = ViewIvar(controller,names[i]);
            if (view && view != controller.view && [view isDescendantOfView:controller.view]) { [views addObject:view]; [hidden addObject:@(view.hidden)]; }
        }
        if (views.count < 2) { LRSStatus(@"Native switcher views unavailable"); return; }
        CFTimeInterval start = CACurrentMediaTime();
        LRSPanel *candidate = [[LRSPanel alloc] initWithController:controller sourceLayout:gestureSourceLayout];
        if (!candidate) { LRSStatus(@"Native switcher APIs unavailable"); return; }
        host = controller; panel = candidate; nativeViews = [views copy]; nativeHidden = [hidden copy];
        for (UIView *view in nativeViews) view.hidden = YES;
        [controller.view addSubview:panel]; [panel setNeedsLayout]; [panel layoutIfNeeded];

        CFTimeInterval ready = CACurrentMediaTime();
        double total = tapped && ready-tapped < 3 ? (ready-tapped)*1000 : -1;
        double native = entered && entered >= tapped ? (start-entered)*1000 : -1;
        tapped = entered = 0;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 350*NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
            if (!hardDisabled) LRSStatus([NSString stringWithFormat:
                @"Recents displayed • tap to ready %.0f ms, native setup %.0f ms, panel %.0f ms",
                total, native, (ready-start)*1000]);
        });
    } @catch(NSException *exception) { Disable([NSString stringWithFormat:@"Switcher error: %@",exception.reason]); }
}
%group Recents
%hook SBUIController
- (BOOL)handleMenuDoubleTap {
    gestureSourceLayout = nil;
    gesturePresentation = LMDNavigationTransition;
    tapped = CACurrentMediaTime();
    return %orig;
}
%end
%hook SBAppSwitcherController
- (void)animatePresentationFromDisplayLayout:(id)layout withViews:(id)views withCompletion:(id)completion {
    entered = CACurrentMediaTime();
    if (!LRSEnabled() || !Unlocked()) { %orig; return; }
    // The native double tap normally selects the previous app. A swipe should
    // center the layout we are animating out of, including reentrant callbacks.
    gestureSourceLayout = gesturePresentation ? layout : nil;
    gesturePresentation = NO;
    // Still let SpringBoard populate the page list and run its completion.
    [UIView performWithoutAnimation:^{ %orig; }];
    if (panel.isClosing) Remove();
    // The page list is populated synchronously. Mount before the first animation frame.
    if (!panel && self.isViewLoaded) {
        SBAppSwitcherPageViewController *pages = [self pageController];
        if ([pages respondsToSelector:@selector(displayLayouts)] && [pages displayLayouts].count) {
            [UIView performWithoutAnimation:^{ Install(self); }];
            [panel animateOpening];
        }
    }
}
- (void)switcherWasPresented:(BOOL)animated {
    %orig;
    if (panel.isClosing) Remove();
    if (!panel) {
        [UIView performWithoutAnimation:^{ Install(self); }];
        if ([UIView areAnimationsEnabled]) [panel animateOpening];
        else {
            LRSPanel *current = panel;
            dispatch_async(dispatch_get_main_queue(), ^{
                if (panel == current && !current.isClosing) [current animateOpening];
            });
        }
    }
    gestureSourceLayout = nil;
    if (host == self) {
        for (UIView *view in nativeViews) view.hidden = YES;
        [self.view bringSubviewToFront:panel];
    }
}
- (void)switcherWillBeDismissed:(BOOL)animated {
    if (host == self) [panel animateClosing];
    %orig;
}
- (void)animateDismissalToDisplayLayout:(id)layout withCompletion:(id)completion {
    if (host == self) [panel animateClosing];
    %orig;
}
- (void)switcherWasDismissed:(BOOL)animated { gestureSourceLayout = nil; if (host == self) Remove(); %orig; }
- (void)viewWillLayoutSubviews { %orig; if (host == self && panel) { panel.frame = self.view.bounds; [self.view bringSubviewToFront:panel]; } }
%end
%end
%ctor {
    @autoreleasepool {
        if (![[UIDevice currentDevice].systemVersion isEqualToString:@"8.4.1"]) return;
        Class cls = NSClassFromString(@"SBAppSwitcherController");
        SEL methods[] = {@selector(animateDismissalToDisplayLayout:withCompletion:),@selector(animatePresentationFromDisplayLayout:withViews:withCompletion:),@selector(switcherWasPresented:),@selector(switcherWillBeDismissed:),@selector(switcherWasDismissed:),@selector(pageController),@selector(_askDelegateToDismissToDisplayLayout:displayIDsToURLs:displayIDsToActions:),@selector(switcherScroller:displayItemWantsToBeRemoved:)};
        for (NSUInteger i=0;i<sizeof(methods)/sizeof(methods[0]);i++) if (!class_getInstanceMethod(cls,methods[i])) { LRSStatus(@"Unsupported switcher interface"); return; }
        if (!BeginSession()) return;
        %init(Recents);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 6*NSEC_PER_SEC), dispatch_get_main_queue(), ^{
            if (LRSEnabled() && !panel && Unlocked()) [LRSPanel prepareBackground];
        });
        LRSStatus(LRSEnabled()?@"Enabled, waiting for Recents":@"Ready, disabled");
    }
}
