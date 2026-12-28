// SPDX-License-Identifier: GPL-3.0-only
#import "AppSurfaces.h"
#import "MaterialInk.h"
#import "LMDTheme.h"
#import <objc/runtime.h>

static char windowSource, windowApplied, inkMapping, surfaceMapping;

void LMDWindowAccent(UIWindow *window, UIColor *accent) {
    UIColor *old = window.tintColor;
    if ([old isEqual:accent]) return;
    if (![old isEqual:objc_getAssociatedObject(window,&windowApplied)])
        objc_setAssociatedObject(window,&windowSource,old,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(window,&windowApplied,accent,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    window.tintColor = accent;
}

BOOL LMDAppAccent(UIColor *color) {
    CGFloat r,g,b,a;
    if (![color getRed:&r green:&g blue:&b alpha:&a] || a<0.7) return NO;
    NSString *bundle = NSBundle.mainBundle.bundleIdentifier;
    // iOS 8 uses yellow in Notes, orange in Clock and red in Calendar/Music.
    if ([bundle isEqual:@"com.apple.mobilenotes"]) return r>0.65 && g>0.42 && b<0.30;
    if ([bundle isEqual:@"com.apple.mobiletimer"]) return r>0.75 && g>0.25 && g<0.75 && b<0.20;
    if ([bundle isEqual:@"com.apple.mobilecal"] || [bundle isEqual:@"com.apple.Music"])
        return r>0.8 && g<0.35 && b<0.45;
    return NO;
}

BOOL LMDAppSurfaceColor(UIColor *color) {
    if (LMDNeutralColor(color)) return YES;
    CGFloat r,g,b,a;
    return [color getRed:&r green:&g blue:&b alpha:&a] && a>0.92 &&
        r>0.85 && g>0.80 && b>0.65 && r>=b && r-b<0.24;
}

BOOL LMDNativeApp(void) {
    return [NSBundle.mainBundle.bundleIdentifier hasPrefix:@"com.apple."];
}

BOOL LMDNeutralColor(UIColor *color) {
    CGFloat r,g,b,a;
    return [color getRed:&r green:&g blue:&b alpha:&a] && a>0.85 &&
        MAX(MAX(r,g),b)-MIN(MIN(r,g),b)<0.09;
}

BOOL LMDProtectedNode(UIView *part) {
    Class cls = part.class;
    static char protectedKey;
    NSNumber *cached = objc_getAssociatedObject(cls,&protectedKey);
    if (cached) return cached.boolValue;
    NSString *name = NSStringFromClass(cls).lowercaseString;
    BOOL skip = [part isKindOfClass:UIWebView.class] || [part isKindOfClass:UIVisualEffectView.class];
    for (NSString *term in @[@"webview",@"webbrowser",@"wkcontent",@"keyboard",@"passcode",@"alert",@"actionsheet",
                              @"balloon",@"transcript",@"keypad",@"pickerwheel",@"camera",@"preview",@"videoplayer",
                              @"mapview",@"photocontent",@"photoimage",@"artwork",@"waveform",@"graphview",@"chartview"]) {
        if ([name containsString:term]) { skip = YES; break; }
    }
    objc_setAssociatedObject(cls,&protectedKey,@(skip),OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return skip;
}

BOOL LMDProtectedView(UIView *view) {
    for (UIView *part=view; part; part=part.superview)
        if (LMDProtectedNode(part)) return YES;
    return NO;
}

// Table background views are siblings of the content, not its ancestors.
static UIView *Backdrop(UIView *view) {
    if ([view isKindOfClass:UITableViewCell.class]) {
        UITableViewCell *cell = (id)view;
        UIView *selected = cell.selectedBackgroundView;
        if ((cell.selected || cell.highlighted) && selected.superview && !selected.hidden && selected.alpha>0)
            return selected;
        return cell.backgroundView;
    }
    if ([view isKindOfClass:UITableView.class]) return [(UITableView *)view backgroundView];
    if ([view isKindOfClass:UITableViewHeaderFooterView.class]) return [(UITableViewHeaderFooterView *)view backgroundView];
    if ([view isKindOfClass:UICollectionView.class]) return [(UICollectionView *)view backgroundView];
    if ([view isKindOfClass:UICollectionViewCell.class]) {
        UICollectionViewCell *cell = (id)view;
        return cell.selected && cell.selectedBackgroundView ? cell.selectedBackgroundView : cell.backgroundView;
    }
    return nil;
}

// Accumulate the visible contribution of each layer front to back.
UIColor *LMDLocalSurface(UIView *view) {
    CGFloat red=0, green=0, blue=0, remaining=1;
    for (UIView *part=view; ; part=part.superview) {
        UIView *backdrop = Backdrop(part);
        for (int layer = backdrop && !backdrop.hidden ? 0 : 1; layer<2; layer++) {
            UIColor *color = layer==0 ? backdrop.backgroundColor :
                (part ? part.backgroundColor : [LMDTheme color:@"surface"]);
            if (!color && part.layer.backgroundColor && layer==1)
                color = [UIColor colorWithCGColor:part.layer.backgroundColor];
            CGFloat r,g,b,a;
            if (![color getRed:&r green:&g blue:&b alpha:&a] || a<=0) continue;
            if (!layer) a*=backdrop.alpha;
            if (remaining==1 && a==1) return color;
            red+=remaining*a*r; green+=remaining*a*g; blue+=remaining*a*b;
            remaining*=1-a;
            if (remaining<0.001) break;
        }
        if (!part || remaining<0.001) break;
    }
    return [UIColor colorWithRed:red green:green blue:blue alpha:1];
}

UIColor *LMDPageInk(UIView *view, NSString *role) {
    return LMDReadableInk([LMDTheme color:role],LMDLocalSurface(view));
}

// Keep the app's input and our last output separate. Reused cells can switch
// roles, and a palette change must always start from the original color.
static UIColor *Source(UIView *view, char *key, UIColor *current) {
    NSArray *pair = objc_getAssociatedObject(view,key);
    if ([current isEqual:pair.lastObject]) return pair.firstObject;
    if (pair) objc_setAssociatedObject(view,key,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return current;
}
static void Remember(UIView *view, char *key, UIColor *source, UIColor *output) {
    NSArray *pair = objc_getAssociatedObject(view,key);
    if (source && output && ![output isEqual:pair.lastObject])
        objc_setAssociatedObject(view,key,@[source,output],OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

UIColor *LMDAutoInk(UIView *view, UIColor *current, UIColor *normal, BOOL enabled) {
    UIColor *source = Source(view,&inkMapping,current);
    CGFloat r,g,b,a;
    if (![source getRed:&r green:&g blue:&b alpha:&a] || a<0.1) return source;
    CGFloat high=MAX(MAX(r,g),b), low=MIN(MIN(r,g),b);
    UIColor *candidate = source;
    if (!enabled) candidate = [LMDTheme color:@"outline"];
    else if (high-low<0.10) {
        BOOL secondary = a<0.78 || (high>0.29 && high<0.78);
        candidate = secondary ? [LMDTheme color:@"on_surface_variant"] : normal;
    } else if ((r<0.09 && g>0.36 && g<0.60 && b>0.90) ||
               [source isEqual:objc_getAssociatedObject(view.window,&windowSource)] ||
               [source isEqual:objc_getAssociatedObject(view.window,&windowApplied)] ||
               ([view isKindOfClass:UIButton.class] && LMDAppAccent(source))) {
        candidate = [LMDTheme color:@"primary"];
    }
    UIColor *result = LMDReadableInk(candidate,LMDLocalSurface(view));
    Remember(view,&inkMapping,source,result);
    return result;
}

void LMDAdaptSurface(UIView *view, NSString *role) {
    UIColor *old = view.backgroundColor;
    UIColor *source = Source(view,&surfaceMapping,old);
    if (!LMDAppSurfaceColor(source)) return;
    UIColor *next = [[LMDTheme color:role] colorWithAlphaComponent:CGColorGetAlpha(source.CGColor)];
    Remember(view,&surfaceMapping,source,next);
    if (![old isEqual:next]) view.backgroundColor = next;
}

// Remove flat paper behind text without flattening badges or shaped controls.
void LMDInheritSurface(UIView *view) {
    if (!view || view.layer.cornerRadius>0 || view.layer.borderWidth>0) return;
    if (!LMDAppSurfaceColor(view.backgroundColor)) return;
    view.opaque = NO;
    view.backgroundColor = UIColor.clearColor;
}
