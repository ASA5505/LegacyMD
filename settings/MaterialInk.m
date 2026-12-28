// SPDX-License-Identifier: GPL-3.0-only
#import "MaterialInk.h"
#import <objc/runtime.h>
#import <math.h>

static CGFloat Linear(CGFloat c) {
    return c <= 0.04045 ? c/12.92 : pow((c+0.055)/1.055,2.4);
}
static CGFloat Luminance(UIColor *color) {
    CGFloat r,g,b,a;
    if (![color getRed:&r green:&g blue:&b alpha:&a]) return -1;
    return 0.2126*Linear(r)+0.7152*Linear(g)+0.0722*Linear(b);
}
static BOOL Readable(CGFloat fg, CGFloat bg) {
    return (MAX(fg,bg)+0.05)/(MIN(fg,bg)+0.05) >= 4.5;
}
UIColor *LMDReadableInk(UIColor *ink, UIColor *surface) {
    CGFloat bg = Luminance(surface), r,g,b,a, x,y,z;
    if (bg<0 || ![ink getRed:&r green:&g blue:&b alpha:&a] || a==0) return ink;
    CGFloat ir=1-r, ig=1-g, ib=1-b;
    if (a<1 && [surface getRed:&x green:&y blue:&z alpha:NULL]) {
        r=r*a+x*(1-a); g=g*a+y*(1-a); b=b*a+z*(1-a);
    }
    if (Readable(0.2126*Linear(r)+0.7152*Linear(g)+0.0722*Linear(b),bg)) return ink;
    if (Readable(0.2126*Linear(ir)+0.7152*Linear(ig)+0.0722*Linear(ib),bg))
        return [UIColor colorWithRed:ir green:ig blue:ib alpha:1];
    // Mid-tones can have almost the same luminance as their inverse.
    return (bg+0.05)/0.05 >= 1.05/(bg+0.05) ? UIColor.blackColor : UIColor.whiteColor;
}

// Only small transparent neutral glyphs or system blue artwork. Never apply
// template rendering to opaque thumbnails, contact photos or app artwork.
BOOL LMDIsMonochromeGlyph(UIImage *image) {
    if (!image.CGImage || image.images.count || image.size.width>24 || image.size.height>24) return NO;
    if (image.renderingMode == UIImageRenderingModeAlwaysTemplate) return YES;
    static char key;
    NSNumber *cached = objc_getAssociatedObject(image,&key);
    if (cached) return cached.boolValue;
    uint8_t rgba[16*16*4] = {0};
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(rgba,16,16,8,64,rgb,kCGImageAlphaPremultipliedLast|kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(rgb);
    if (!ctx) return NO;
    CGContextDrawImage(ctx,CGRectMake(0,0,16,16),image.CGImage);
    CGContextRelease(ctx);
    int clear=0,solid=0,neutral=0,blue=0;
    for (int i=0;i<256;i++) {
        const uint8_t *p = rgba+4*i;
        if (p[3]<12) clear++;
        if (p[3]<96) continue;
        solid++;
        if (MAX(MAX(p[0],p[1]),p[2])-MIN(MIN(p[0],p[1]),p[2]) < 12) neutral++;
        else if (p[0]<p[3]*0.15 && p[1]>p[3]*0.32 && p[1]<p[3]*0.65 && p[2]>p[3]*0.88) blue++;
    }
    BOOL result = clear>48 && solid>3 && MAX(blue,neutral)==solid;
    objc_setAssociatedObject(image,&key,@(result),OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return result;
}
void LMDTintGlyph(UIImageView *view, UIColor *color, BOOL knownGlyph) {
    if (![view isKindOfClass:UIImageView.class]) return;
    UIImage *image = view.image;
    if (!image || (!knownGlyph && !LMDIsMonochromeGlyph(image))) return;
    if (![view.tintColor isEqual:color]) view.tintColor = color;
    if (image.renderingMode != UIImageRenderingModeAlwaysTemplate)
        view.image = [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    UIImage *highlight = view.highlightedImage;
    if (highlight && highlight.renderingMode != UIImageRenderingModeAlwaysTemplate && (knownGlyph || LMDIsMonochromeGlyph(highlight)))
        view.highlightedImage = [highlight imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

// iOS 8 can reset the accessory button's tint after setChecked:. Bake the
// accent into the source alpha and retain the original mask for theme changes.
static char checkSourceKey, checkColorKey;
BOOL LMDIsCheckImage(UIImage *image) {
    return image && objc_getAssociatedObject(image,&checkSourceKey) != nil;
}
UIImage *LMDCheckImage(UIImage *image, UIColor *color) {
    if (!image.CGImage || !color || image.size.width>32 || image.size.height>32) return image;
    if ([objc_getAssociatedObject(image,&checkColorKey) isEqual:color]) return image;
    UIImage *source = objc_getAssociatedObject(image,&checkSourceKey) ?: image;
    static NSCache *cache;
    if (!cache) { cache = [NSCache new]; cache.countLimit = 32; }
    NSArray *key = @[source,color];
    UIImage *painted = [cache objectForKey:key];
    if (painted) return painted;
    CGRect rect = (CGRect){CGPointZero,source.size};
    UIGraphicsBeginImageContextWithOptions(rect.size,NO,source.scale);
    [source drawInRect:rect];
    [color setFill];
    UIRectFillUsingBlendMode(rect,kCGBlendModeSourceIn);
    painted = [UIGraphicsGetImageFromCurrentImageContext() imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
    UIGraphicsEndImageContext();
    if (!painted) return image;
    objc_setAssociatedObject(painted,&checkSourceKey,source,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(painted,&checkColorKey,color,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [cache setObject:painted forKey:key];
    return painted;
}
