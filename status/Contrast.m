// SPDX-License-Identifier: GPL-3.0-only
#import "Contrast.h"

static UIColor *VisibleBackground(UIView *view, CGPoint point, UIColor *under) {
    if (view.hidden || view.alpha < 0.1) return under;
    BOOL inside = CGRectContainsPoint(view.bounds,point);
    if (!inside && view.clipsToBounds) return under;
    UIColor *color = inside ? view.backgroundColor : nil;
    if ([view isKindOfClass:UINavigationBar.class] && point.y >= -24 && point.y <= view.bounds.size.height) {
        UINavigationBar *bar = (UINavigationBar *)view;
        color = bar.barTintColor ?: (bar.barStyle == UIBarStyleBlack ? UIColor.blackColor : UIColor.whiteColor);
    }
    if (color && CGColorGetAlpha(color.CGColor)*view.alpha >= 0.85) under = color;
    for (UIView *child in view.subviews) {
        CGPoint local = [child convertPoint:point fromView:view];
        // Extending navigation backgrounds may begin immediately below the status bar.
        if (CGRectContainsPoint(child.bounds,local) ||
            ([child isKindOfClass:UINavigationBar.class] && local.y >= -24 && local.y <= child.bounds.size.height))
            under = VisibleBackground(child,local,under);
    }
    return under;
}

UIColor *LMDStatusContrastColor(void) {
    // SpringBoard selects its own legibility style for wallpaper, lock screen and overlays.
    if ([NSBundle.mainBundle.bundleIdentifier isEqual:@"com.apple.springboard"]) return nil;
    UIWindow *window = UIApplication.sharedApplication.keyWindow;
    if (!window || window.hidden || window.windowLevel != UIWindowLevelNormal) return nil;
    CGFloat sum = 0; NSUInteger count = 0;
    for (NSUInteger index=1;index<=3;index++) {
        CGPoint point = CGPointMake(window.bounds.size.width*index/4,8);
        UIColor *background = VisibleBackground(window,point,nil);
        CGFloat r=0,g=0,b=0,a=0,w=0;
        if ([background getRed:&r green:&g blue:&b alpha:&a]) {
            sum += 0.2126*r+0.7152*g+0.0722*b; count++;
        } else if ([background getWhite:&w alpha:&a]) { sum += w; count++; }
    }
    if (!count) return nil;
    return sum/count < 0.55 ? UIColor.whiteColor : UIColor.blackColor;
}
