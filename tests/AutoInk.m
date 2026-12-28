// Device regression test. Link with AppSurfaces.m, MaterialInk.m and libLegacyMD.
#import "AppSurfaces.h"
#import "MaterialInk.h"
#import "LMDTheme.h"
#import <math.h>
#define Check(expr) do { if (!(expr)) { printf("Failed line %d: %s\n",__LINE__,#expr); return 1; } } while (0)
static CGFloat LinearChannel(CGFloat x) {
    return x<=0.04045 ? x/12.92 : pow((x+0.055)/1.055,2.4);
}
static CGFloat Lum(UIColor *color) {
    CGFloat r,g,b,a;
    [color getRed:&r green:&g blue:&b alpha:&a];
    return 0.2126*LinearChannel(r)+0.7152*LinearChannel(g)+0.0722*LinearChannel(b);
}
int main(void) {
    @autoreleasepool {
        UIView *page=[UIView new], *overlay=[UIView new];
        UILabel *label=[UILabel new];
        [page addSubview:overlay]; [overlay addSubview:label];
        page.backgroundColor=UIColor.blackColor;
        overlay.backgroundColor=[UIColor colorWithWhite:1 alpha:0.5];
        Check(fabs(Lum(LMDLocalSurface(label))-0.214)<0.002);
        label.opaque=YES;
        label.backgroundColor=UIColor.whiteColor;
        LMDInheritSurface(label);
        Check(!label.opaque && CGColorGetAlpha(label.backgroundColor.CGColor)==0);
        Check(fabs(Lum(LMDLocalSurface(label))-0.214)<0.002);
        UIColor *dark=[UIColor colorWithRed:0.1 green:0.2 blue:0.3 alpha:1];
        UIColor *inverse=[UIColor colorWithRed:0.9 green:0.8 blue:0.7 alpha:1];
        Check(fabs(Lum(LMDReadableInk(dark,UIColor.blackColor))-Lum(inverse))<0.0001);
        Check([LMDReadableInk(dark,UIColor.whiteColor) isEqual:dark]);
        UITableViewCell *cell=[UITableViewCell new];
        cell.backgroundView=[UIView new];
        cell.backgroundView.backgroundColor=UIColor.redColor;
        cell.contentView.backgroundColor=UIColor.clearColor;
        Check([LMDLocalSurface(cell.contentView) isEqual:UIColor.redColor]);
        LMDInheritSurface(cell.backgroundView);
        Check([cell.backgroundView.backgroundColor isEqual:UIColor.redColor]);
        UIColor *red=[UIColor colorWithRed:0.8 green:0.12 blue:0.2 alpha:1];
        for (int i=0;i<=100;i++) {
            UIColor *bg=[UIColor colorWithWhite:i/100.0 alpha:1];
            for (UIColor *fg in @[red,UIColor.whiteColor,UIColor.blackColor,UIColor.blueColor]) {
                CGFloat x=Lum(LMDReadableInk(fg,bg)), y=Lum(bg);
                Check((MAX(x,y)+0.05)/(MIN(x,y)+0.05)>=4.499);
            }
        }
        LMDAdaptSurface(page,@"surface");
        overlay.backgroundColor=UIColor.clearColor;
        UIColor *normal=[LMDTheme color:@"on_surface"];
        UIColor *detail=LMDAutoInk(label,UIColor.grayColor,normal,YES);
        Check([detail isEqual:[LMDTheme color:@"on_surface_variant"]]);
        Check([detail isEqual:LMDAutoInk(label,detail,normal,YES)]);
        UIColor *action=LMDAutoInk(label,[UIColor colorWithRed:0 green:0.48 blue:1 alpha:1],normal,YES);
        Check([action isEqual:[LMDTheme color:@"primary"]]);
        UIColor *status=LMDAutoInk(label,red,normal,YES);
        Check([status isEqual:LMDReadableInk(red,page.backgroundColor)]);
        Check([status isEqual:LMDAutoInk(label,status,normal,YES)]);
        Check(LMDProtectedView([UIWebView new]));
        puts("Inversion, transparency, cell backdrop, 404 contrast cases, compositing, roles, reuse, idempotence and web exclusion passed");
    }
    return 0;
}
