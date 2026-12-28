// SPDX-License-Identifier: GPL-3.0-only
#import "LMDTheme.h"

NSString *LMDGoogleIconName(NSString *bundle) {
    static NSDictionary *names;
    if (!names) names = @{
        @"com.apple.mobilephone":@"dialer", @"com.apple.MobileSMS":@"messages",
        @"com.apple.camera":@"camera", @"com.apple.mobileslideshow":@"photos",
        @"com.apple.mobilecal":@"calendar", @"com.apple.mobiletimer":@"clock",
        @"com.apple.mobilesafari":@"chrome", @"com.apple.Music":@"youtube_music",
        @"com.apple.mobileipod":@"youtube_music", @"com.apple.MobileAddressBook":@"contacts",
        @"com.apple.calculator":@"calculator", @"com.apple.DocumentsApp":@"files",
        @"com.apple.mobilemail":@"gmail", @"com.apple.Maps":@"maps",
        @"com.apple.mobilenotes":@"keep", @"com.apple.reminders":@"tasks",
        @"com.apple.stocks":@"finance", @"com.apple.Health":@"fit",
        @"com.apple.weather":@"weather", @"com.apple.iBooks":@"play_books",
        @"com.apple.gamecenter":@"play_games", @"com.apple.VoiceMemos":@"recorder",
        @"com.apple.Passbook":@"wallet", @"com.apple.videos":@"google_tv",
        @"com.apple.facetime":@"meet", @"com.apple.mobileme.fmip1":@"find",
        @"com.apple.Home":@"home", @"com.apple.tv":@"google_tv",
        @"com.apple.Pages":@"docs", @"com.apple.Numbers":@"sheets",
        @"com.apple.Keynote":@"slides", @"com.google.chrome.ios":@"chrome",
        @"com.google.GooglePhotos":@"photos", @"com.google.ios.youtube":@"youtube",
        @"com.google.ios.youtubemusic":@"youtube_music", @"com.google.Maps":@"maps",
        @"com.google.Gmail":@"gmail", @"com.google.Drive":@"drive",
        @"com.google.Translate":@"translate", @"com.google.assistant":@"google",
        @"com.google.Gboard":@"gboard", @"com.google.Tachyon":@"meet",
        @"com.google.Keep":@"keep", @"com.google.Docs":@"docs",
        @"com.google.Sheets":@"sheets", @"com.google.Slides":@"slides",
        @"com.google.Calendar":@"calendar", @"com.google.GoogleMobile":@"google",
        @"com.google.Authenticator":@"authenticator", @"com.google.b612":@"earth",
        @"com.google.Gemini":@"gemini", @"com.google.ios.home":@"home"
    };
    return names[bundle ?: @""];
}

NSArray *LMDHomePacks(void) {
    return @[@"Google",@"iOS 18",@"iOS 27",@"LineageOS",@"Original"];
}
NSString *LMDPackDirectory(NSString *pack) {
    return @{@"Google":@"google",@"iOS 18":@"ios18",@"iOS 27":@"ios27",@"LineageOS":@"lineage"}[pack];
}

// Both the picker and SpringBoard render through the mask shipped on the device.
UIImage *LMDSystemIconMask(void) {
    static UIImage *mask;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *base = @"/System/Library/PrivateFrameworks/MobileIcons.framework/AppIconMask";
        NSMutableArray *suffixes = [NSMutableArray array];
        if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad)
            [suffixes addObjectsFromArray:@[@"@2x~ipad.png",@"~ipad.png"]];
        if (UIScreen.mainScreen.scale > 2) [suffixes addObject:@"@3x~iphone.png"];
        [suffixes addObjectsFromArray:@[@"@2x~iphone.png",@"@2x.png",@"~iphone.png",@".png"]];
        for (NSString *suffix in suffixes) {
            mask = [UIImage imageWithContentsOfFile:[base stringByAppendingString:suffix]];
            if (mask.CGImage) break;
        }
    });
    return mask;
}

BOOL LMDGlassEnabled(void) {
    NSDictionary *home = [LMDTheme options][@"home"];
    return [home[@"themedIcons"] boolValue] && [home[@"pack"] isEqual:@"iOS 27"];
}
UIImage *LMDGlassIconMask(void) {
    static UIImage *mask;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        mask = [UIImage imageWithContentsOfFile:[LMDResourceDirectory stringByAppendingPathComponent:@"home/ios27-mask.png"]];
    });
    return mask ?: LMDSystemIconMask();
}

static void DrawCalendar(NSDate *now, BOOL glass) {
    NSDateFormatter *fmt = [NSDateFormatter new];
    fmt.dateFormat = @"EEE";
    NSString *weekday = [[fmt stringFromDate:now] uppercaseString];
    fmt.dateFormat = @"d";
    NSString *day = [fmt stringFromDate:now];
    for (NSString *text in @[weekday,day]) {
        BOOL title = text == weekday;
        UIFont *font = title ? [UIFont boldSystemFontOfSize:11] :
            ([UIFont fontWithName:glass ? @"HelveticaNeue" : @"HelveticaNeue-Light" size:40] ?: [UIFont systemFontOfSize:40]);
        NSDictionary *attrs = @{NSFontAttributeName:font,NSForegroundColorAttributeName:title ?
            [UIColor colorWithRed:1 green:0.19 blue:0.16 alpha:1] : UIColor.blackColor};
        CGFloat x = (60-[text sizeWithAttributes:attrs].width)/2;
        [text drawAtPoint:CGPointMake(x,title ? 4 : 12) withAttributes:attrs];
    }
}
static void DrawHands(NSDate *now) {
    NSDateComponents *c = [NSCalendar.currentCalendar components:NSCalendarUnitHour|NSCalendarUnitMinute fromDate:now];
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextSaveGState(ctx);
    CGContextTranslateCTM(ctx,30,30);
    CGContextSetLineCap(ctx,kCGLineCapRound);
    for (int i=0;i<2;i++) {
        CGFloat angle = (i ? c.minute/60.0 : (c.hour%12+c.minute/60.0)/12.0)*2*M_PI;
        CGFloat length = i ? 21 : 13;
        CGContextSetLineWidth(ctx,i ? 1.6 : 2);
        CGContextMoveToPoint(ctx,0,0);
        CGContextAddLineToPoint(ctx,sin(angle)*length,-cos(angle)*length);
        CGContextStrokePath(ctx);
    }
    CGContextSetFillColorWithColor(ctx,UIColor.orangeColor.CGColor);
    CGContextFillEllipseInRect(ctx,CGRectMake(-1.5,-1.5,3,3));
    CGContextRestoreGState(ctx);
}

static UIImage *PackImage(NSString *folder, NSString *name, BOOL nativeHands) {
    if (!folder.length || !name.length || [name containsString:@"/"] || [folder containsString:@"/"]) return nil;
    BOOL apple = [folder isEqual:@"ios18"] || [folder isEqual:@"ios27"];
    BOOL calendar = apple && [name isEqual:@"com.apple.mobilecal"];
    BOOL clock = !nativeHands && apple && [name isEqual:@"com.apple.mobiletimer"];
    NSDate *now = calendar || clock ? NSDate.date : nil;
    NSString *path = [NSString stringWithFormat:@"home/%@/%@.png",folder,name];
    NSString *key = now ? [path stringByAppendingFormat:@"-%lld",(long long)(now.timeIntervalSince1970/60)] : path;
    BOOL glass = LMDGlassEnabled();
    if (glass) key = [@"glass/" stringByAppendingString:key];
    static NSCache *cache;
    if (!cache) { cache = [NSCache new]; cache.countLimit = 72; }
    id cached = [cache objectForKey:key];
    if (cached) return cached == NSNull.null ? nil : cached;
    UIImage *source = [UIImage imageWithContentsOfFile:[LMDResourceDirectory stringByAppendingPathComponent:path]];
    if (!source.CGImage) {
        // Unsupported apps ask again for the launch transition.
        [cache setObject:NSNull.null forKey:key];
        return nil;
    }
    CGRect box = CGRectMake(0,0,60,60);
    UIGraphicsBeginImageContextWithOptions(box.size,NO,MAX(2,UIScreen.mainScreen.scale));
    UIImage *mask = glass ? LMDGlassIconMask() : LMDSystemIconMask();
    if (!mask) [[UIBezierPath bezierPathWithRoundedRect:box cornerRadius:13.5] addClip];
    if (!apple) { [UIColor.whiteColor setFill]; UIRectFill(box); }
    [source drawInRect:box];
    if (calendar) DrawCalendar(now,[folder isEqual:@"ios27"]);
    if (clock) DrawHands(now);
    [mask drawInRect:box blendMode:kCGBlendModeDestinationIn alpha:1];
    UIImage *result = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    if (result) [cache setObject:result forKey:key];
    return result;
}

UIImage *LMDPackImage(NSString *folder, NSString *name) {
    return PackImage(folder,name,NO);
}
UIImage *LMDClockFace(NSString *folder) {
    return PackImage(folder,@"com.apple.mobiletimer",YES);
}
