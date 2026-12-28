// SPDX-License-Identifier: GPL-3.0-only
#import "Launcher.h"
#import "LMDTheme.h"

UIImage *LMDMaskedIcon(UIImage *source) {
    if (!source.CGImage || source.size.width <= 0 || source.size.height <= 0) return source;
    static NSCache *cache;
    if (!cache) { cache = [NSCache new]; cache.countLimit = 64; }
    UIImage *result = [cache objectForKey:source];
    if (result) return result;
    CGRect box = CGRectMake(0,0,60,60);
    UIGraphicsBeginImageContextWithOptions(box.size,NO,MAX(2,UIScreen.mainScreen.scale));
    UIImage *mask = LMDSystemIconMask();
    if (!mask) [[UIBezierPath bezierPathWithRoundedRect:box cornerRadius:13.5] addClip];
    [source drawInRect:box];
    [mask drawInRect:box blendMode:kCGBlendModeDestinationIn alpha:1];
    result = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    if (result) [cache setObject:result forKey:source];
    return result ?: source;
}

@interface NSObject (LMDGlassIcon)
- (NSString *)applicationBundleID;
@end

// Generate the lighting once at icon resolution. The inward sample at the
// perimeter simulates a beveled lens and keeps transparent stock edges out.
static UIImage *ShadeIcon(UIImage *source) {
    const int n = UIScreen.mainScreen.scale > 2 ? 180 : 120;
    size_t bytes = n*n*4;
    uint8_t *pixels = calloc(2,bytes);
    if (!pixels) return source;
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGBitmapInfo info = kCGBitmapByteOrder32Big | kCGImageAlphaPremultipliedLast;
    CGContextRef input = CGBitmapContextCreate(pixels,n,n,8,4*n,rgb,info);
    CGContextRef output = CGBitmapContextCreate(pixels+bytes,n,n,8,4*n,rgb,info);
    CGColorSpaceRelease(rgb);
    if (!input || !output) {
        if (input) CGContextRelease(input);
        if (output) CGContextRelease(output);
        free(pixels);
        return source;
    }
    CGContextDrawImage(input,CGRectMake(0,0,n,n),source.CGImage);
    float mid = (n-1)*0.5f, r = n*0.255f;
    for (int y=0;y<n;y++) for (int x=0;x<n;x++) {
        float u=x-mid, v=y-mid;
        float a=fabsf(u)-mid+r, b=fabsf(v)-mid+r;
        float ax=fmaxf(0,a), ay=fmaxf(0,b);
        float len=sqrtf(ax*ax+ay*ay);
        float d=r-len-fminf(fmaxf(a,b),0);
        float edge=fmaxf(0,1-fmaxf(0,d)/(n*0.075f));
        float zoom=0.984f-0.085f*edge*edge;
        int sx=lroundf(mid+u*zoom), sy=lroundf(mid+v*zoom);
        const uint8_t *src=pixels+4*(sy*n+sx);
        uint8_t *dst=pixels+bytes+4*(y*n+x);
        float nx=len>0 ? copysignf(ax/len,u) : 0;
        float ny=len>0 ? copysignf(ay/len,v) : 0;
        float light=-0.52f*nx-0.85f*ny;
        float shine=edge*edge*(0.16f+0.38f*fmaxf(0,light)+0.21f*fmaxf(0,-light));
        float haze=0.12f*fmaxf(0,1-1.6f*y/n-0.32f*x/n);
        float shade=0.10f*edge*(1-edge)*4+0.055f*y/n;
        for(int c=0;c<3;c++) {
            float base=src[c]+(255-src[3])*0.93f;
            float tone=base*(1-shade);
            dst[c]=(uint8_t)(tone+(255-tone)*(shine+haze));
        }
        dst[3]=255;
    }
    CGImageRef shaded=CGBitmapContextCreateImage(output);
    UIImage *result=source;
    if (shaded) {
        CGRect box=CGRectMake(0,0,60,60);
        UIGraphicsBeginImageContextWithOptions(box.size,NO,n/60.0);
        [[UIImage imageWithCGImage:shaded] drawInRect:box];
        [LMDGlassIconMask() drawInRect:box blendMode:kCGBlendModeDestinationIn alpha:1];
        result=UIGraphicsGetImageFromCurrentImageContext() ?: source;
        UIGraphicsEndImageContext();
        CGImageRelease(shaded);
    }
    CGContextRelease(input); CGContextRelease(output); free(pixels);
    return result;
}
UIImage *LMDGlassFallback(id icon, UIImage *source) {
    if (!LMDGlassEnabled() || ![source isKindOfClass:UIImage.class] || !source.CGImage ||
        ![icon respondsToSelector:@selector(applicationBundleID)]) return source;
    NSString *bundle = [icon applicationBundleID];
    if (!bundle.length || [[LMDTheme options][@"home"][@"overrides"][bundle] isEqual:@"original"]) return source;
    static NSCache *cache;
    if (!cache) { cache = [NSCache new]; cache.countLimit = 48; }
    UIImage *result = [cache objectForKey:source];
    if (!result) {
        result = ShadeIcon(source);
        [cache setObject:result forKey:source];
    }
    return result;
}
