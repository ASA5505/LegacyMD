// SPDX-License-Identifier: GPL-3.0-only
#import "Launcher.h"
#import "LMDTheme.h"
#import <objc/runtime.h>

static NSHashTable *docks;
static char ScaleKey, AppliedScaleKey, GlassKey, LabelKey, MaskKey, HighlightKey;
static UIView *Part(UIView *view, const char *name) {
    Ivar ivar = class_getInstanceVariable(view.class,name);
    id value = ivar && ivar_getTypeEncoding(ivar)[0]=='@' ? object_getIvar(view,ivar) : nil;
    return [value isKindOfClass:UIView.class] ? value : nil;
}
static void Conceal(UIView *view, void *key, BOOL hide) {
    if (!view) return;
    NSNumber *prior = objc_getAssociatedObject(view,key);
    if (hide) {
        if (!prior) objc_setAssociatedObject(view,key,@(view.hidden),OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (!view.hidden) view.hidden = YES;
    } else if (prior) {
        view.hidden = prior.boolValue;
        objc_setAssociatedObject(view,key,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}
void LMDUpdateDockLabel(UIView *iconView) {
    BOOL dock = [iconView.superview isKindOfClass:NSClassFromString(@"SBDockIconListView")];
    UIView *label = Part(iconView,"_labelView");
    BOOL active = dock && LMDGlassEnabled();
    if (dock || objc_getAssociatedObject(label,&LabelKey))
        Conceal(label,&LabelKey,active);

    // Keep launch geometry and hit targets intact. Only scale the artwork.
    UIView *art = Part(iconView,"_iconImageView");
    if (!art) return;
    NSValue *prior = objc_getAssociatedObject(art,&ScaleKey);
    NSValue *applied = objc_getAssociatedObject(art,&AppliedScaleKey);
    CGAffineTransform current = art.transform;
    BOOL hasOurScale = applied && CGAffineTransformEqualToTransform(current,applied.CGAffineTransformValue);
    if (!active) {
        if (hasOurScale && prior) art.transform = prior.CGAffineTransformValue;
        objc_setAssociatedObject(art,&ScaleKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(art,&AppliedScaleKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    // A native layout can restore the transform without recreating the view.
    // Reapply our resting size in that case, and leave native zooms alone.
    if (!hasOurScale && !CGAffineTransformIsIdentity(current)) return;
    CGFloat extent = MAX(art.bounds.size.width,art.bounds.size.height);
    if (extent < 40 || extent > 90) return;
    CGAffineTransform base = hasOurScale && prior ? prior.CGAffineTransformValue : current;
    CGFloat scale = 60.0/extent;
    CGAffineTransform target = CGAffineTransformScale(base,scale,scale);
    if (CGAffineTransformEqualToTransform(current,target)) return;
    objc_setAssociatedObject(art,&ScaleKey,[NSValue valueWithCGAffineTransform:base],OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(art,&AppliedScaleKey,[NSValue valueWithCGAffineTransform:target],OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    art.transform = target;
    [CATransaction commit];
}

static void Gradient(CGContextRef ctx, CGRect box, NSArray *colors, BOOL diagonal) {
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGGradientRef g = CGGradientCreateWithColors(rgb,(__bridge CFArrayRef)colors,NULL);
    CGContextDrawLinearGradient(ctx,g,CGPointZero,CGPointMake(diagonal ? box.size.width*0.34 : 0,box.size.height),
                                kCGGradientDrawsBeforeStartLocation|kCGGradientDrawsAfterEndLocation);
    CGGradientRelease(g); CGColorSpaceRelease(rgb);
}
static id White(CGFloat alpha) { return (__bridge id)[UIColor colorWithWhite:1 alpha:alpha].CGColor; }
static id Ink(CGFloat alpha) { return (__bridge id)[UIColor colorWithWhite:0 alpha:alpha].CGColor; }

// Static specular highlights over SpringBoard's own wallpaper blur.
// No screen capture, per-frame filtering or separate blur window.
static UIImage *Rim(CGSize size,CGFloat radius) {
    CGRect box = (CGRect){CGPointZero,size};
    UIGraphicsBeginImageContextWithOptions(size,NO,0);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:box cornerRadius:radius];
    [path addClip];
    Gradient(ctx,box,@[White(.18),White(.055),White(.025),Ink(.05),White(.07)],NO);
    for (int i=0;i<3;i++) {
        CGContextSaveGState(ctx);
        CGContextAddPath(ctx,path.CGPath);
        CGContextSetLineWidth(ctx,i==0 ? 8 : i==1 ? 3 : 1.4);
        CGContextReplacePathWithStrokedPath(ctx);
        CGContextClip(ctx);
        if (i==0) Gradient(ctx,box,@[White(.06),White(.01),Ink(.04),White(.045)],NO);
        if (i==1) Gradient(ctx,box,@[White(.17),Ink(.07),Ink(.09),White(.12)],NO);
        if (i==2) Gradient(ctx,box,@[White(.62),White(.20),White(.05),White(.16),White(.54)],YES);
        CGContextRestoreGState(ctx);
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}
static void MaskBackdrop(UIView *view,UIView *dock,CGRect frame,CGFloat radius,BOOL enabled) {
    if (!view) return;
    CAShapeLayer *mask = objc_getAssociatedObject(view,&MaskKey);
    if (!enabled) {
        if (mask && view.layer.mask == mask) view.layer.mask = nil;
        objc_setAssociatedObject(view,&MaskKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    if (view.layer.mask && view.layer.mask != mask) return;
    if (!mask) {
        mask = [CAShapeLayer layer];
        mask.contentsScale = UIScreen.mainScreen.scale;
        objc_setAssociatedObject(view,&MaskKey,mask,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    CGRect local = [view convertRect:frame fromView:dock];
    if (!mask.path || !CGRectEqualToRect(mask.frame,local)) {
        mask.frame = local;
        mask.path = [UIBezierPath bezierPathWithRoundedRect:mask.bounds cornerRadius:radius].CGPath;
    }
    mask.opacity = UIAccessibilityIsReduceTransparencyEnabled() ? 1 : 0.63;
    if (view.layer.mask != mask) view.layer.mask = mask;
}

void LMDLayoutDock(UIView *dock) {
    if (!docks) docks = [NSHashTable weakObjectsHashTable];
    [docks addObject:dock];
    UIImageView *rim = objc_getAssociatedObject(dock,&GlassKey);
    UIView *list = Part(dock,"_iconListView");
    CGSize size = dock.bounds.size;
    BOOL active = LMDGlassEnabled() && list && size.width >= 240 && size.height >= 74 && size.width>size.height;
    if (!active && !rim) return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    CGFloat height = MIN(86,size.height-8), radius = height*0.28;
    CGRect frame = CGRectMake(8,MAX(2,round((size.height-height)*0.28)),size.width-16,height);
    MaskBackdrop(Part(dock,"_backgroundView"),dock,frame,radius,active);
    MaskBackdrop(Part(dock,"_backgroundImageView"),dock,frame,radius,active);
    MaskBackdrop(Part(dock,"_accessibilityBackgroundView"),dock,frame,radius,active);
    Conceal(Part(dock,"_highlightView"),&HighlightKey,active);
    // SpringBoard expands the app inside the dock icon hierarchy. Keep
    // the list at native scale so the zoom can cover the entire screen.
    if (active) {
        if (!rim) {
            rim = [UIImageView new]; rim.userInteractionEnabled = NO;
            rim.accessibilityElementsHidden = YES;
            rim.layer.shadowColor = UIColor.blackColor.CGColor;
            rim.layer.shadowRadius = 4;
            rim.layer.shadowOpacity = 0.19;
            rim.layer.shadowOffset = CGSizeMake(0,2);
            [dock insertSubview:rim belowSubview:list];
            objc_setAssociatedObject(dock,&GlassKey,rim,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (!CGRectEqualToRect(rim.frame,frame)) {
            rim.frame = frame;
            rim.image = Rim(frame.size,radius);
            rim.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:rim.bounds cornerRadius:radius].CGPath;
        }
    } else {
        [rim removeFromSuperview];
        objc_setAssociatedObject(dock,&GlassKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    for (UIView *child in list.subviews) LMDUpdateDockLabel(child);
    [CATransaction commit];
}
void LMDRefreshDocks(void) {
    for (UIView *dock in docks.allObjects) LMDLayoutDock(dock);
}

// Leave SpringBoard in charge of the live wallpaper backdrop and folder zoom.
// Stretch the same edge highlights through the transition without rerasterizing.
void LMDLayoutFolder(UIView *view, BOOL preview) {
    UIView *host = preview ? Part(view,"_backgroundView") : view;
    CALayer *rim = objc_getAssociatedObject(view,&GlassKey);
    if (!host || !LMDGlassEnabled() || UIAccessibilityIsReduceTransparencyEnabled()) {
        [rim removeFromSuperlayer];
        if (rim) objc_setAssociatedObject(view,&GlassKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    if (CGRectIsEmpty(host.bounds)) return;
    // Do not insert foreign UIViews in SpringBoard's managed backdrop hierarchy.
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (!rim) {
        static UIImage *small, *large;
        if (preview && !small) small = Rim(CGSizeMake(60,60),15);
        if (!preview && !large) large = Rim(CGSizeMake(240,240),30);
        UIImage *image = preview ? small : large;
        rim = [CALayer layer];
        rim.contents = (__bridge id)image.CGImage;
        rim.contentsScale = image.scale;
        if (!preview) rim.contentsCenter = CGRectMake(0.15,0.15,0.7,0.7);
        objc_setAssociatedObject(view,&GlassKey,rim,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (!CGRectEqualToRect(rim.frame,host.bounds)) rim.frame = host.bounds;
    if (rim.superlayer != host.layer) [host.layer addSublayer:rim];
    [CATransaction commit];
}
