// SPDX-License-Identifier: GPL-3.0-only
#import "LMDStatusBattery.h"
#import "Layout.h"
#import "Contrast.h"
#import "LMDTheme.h"
#import "LMDVectorIcon.h"
#import <objc/runtime.h>

@interface NSObject (LMDStatusAPI)
- (id)foregroundStyle;
- (id)item;
- (NSString *)indicatorName;
- (int)textStyle;
- (UIColor *)textColorForStyle:(int)style;
- (CGFloat)updateContentsAndWidth;
- (id)image;
- (NSString *)textForNetworkType:(int)type;
- (instancetype)initWithImage:(UIImage *)image shadowImage:(UIImage *)shadow;
@end

static Class imageSet;
static NSCache *images;
static NSDictionary *settings;
static NSUInteger layoutDepth;
static BOOL stock;
static UIColor *automaticInk;
static NSHashTable *foregrounds;

// iOS 8 uses int fields for network levels and battery data on both slices.
static int ReadInt(id item, const char *name) {
    Ivar field = class_getInstanceVariable([item class], name);
    if (!field || strcmp(ivar_getTypeEncoding(field), "i")) return -1;
    int result;
    memcpy(&result, (const char *)(__bridge void *)item + ivar_getOffset(field), sizeof(result));
    return result;
}

static BOOL NumericSignal(id item) {
    Ivar field = class_getInstanceVariable([item class], "_showRSSI");
    if (!field) return NO;
    return *((const unsigned char *)(__bridge void *)item + ivar_getOffset(field)) != 0;
}

static UIColor *Ink(id item) {
    if (automaticInk) return automaticInk;
    id style = [item respondsToSelector:@selector(foregroundStyle)] ? [item foregroundStyle] : nil;
    UIColor *color = [style respondsToSelector:@selector(tintColor)] ? [style tintColor] : nil;
    if (!color && [style respondsToSelector:@selector(textColorForStyle:)])
        color = [style textColorForStyle:[item respondsToSelector:@selector(textStyle)] ? [item textStyle] : 0];
    CGFloat r=1,g=1,b=1,a=1,w=1;
    if ([color getRed:&r green:&g blue:&b alpha:&a])
        return (0.2126*r+0.7152*g+0.0722*b) > 0.5 ? UIColor.whiteColor : UIColor.blackColor;
    if ([color getWhite:&w alpha:&a]) return w > 0.5 ? UIColor.whiteColor : UIColor.blackColor;
    return UIColor.whiteColor;
}

static id Render(id key, CGSize size, void (^draw)(CGRect)) {
    id cached = [images objectForKey:key];
    if (cached) return cached;
    if (size.width <= 0 || size.height <= 0) return nil;
    UIGraphicsBeginImageContextWithOptions(size, NO, 0);
    draw((CGRect){CGPointZero, size});
    UIImage *result = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    if (!result) return nil;
    id pair = [[imageSet alloc] initWithImage:result shadowImage:nil];
    if (pair) [images setObject:pair forKey:key];
    return pair;
}

static id Empty(void) {
    return Render(@"empty", CGSizeMake(1,1), ^(CGRect bounds) {});
}
static id Icon(id item, NSString *name, CGFloat height) {
    UIImage *icon = [LMDVectorIcon imageNamed:name height:height];
    if (!icon) return nil;
    UIColor *ink = Ink(item);
    NSString *key = [NSString stringWithFormat:@"%@-%@", name, ink];
    return Render(key, icon.size, ^(CGRect bounds) {
        [icon drawInRect:bounds];
        [ink setFill];
        UIRectFillUsingBlendMode(bounds, kCGBlendModeSourceIn);
    });
}

static id TextImage(id item, NSString *text, CGFloat fontSize) {
    if (![text isKindOfClass:NSString.class] || !text.length) return nil;
    UIColor *ink = Ink(item);
    NSDictionary *attrs = @{NSFontAttributeName:[LMDTheme roundedFont:fontSize semibold:YES], NSForegroundColorAttributeName:ink};
    CGSize size = [text sizeWithAttributes:attrs];
    NSString *key = [NSString stringWithFormat:@"text-%@-%@-%.1f",text,ink,fontSize];
    return Render(key, CGSizeMake(ceil(size.width),ceil(size.height)), ^(CGRect bounds) {
        [text drawAtPoint:CGPointZero withAttributes:attrs];
    });
}

static id Battery(id item) {
    int level = ReadInt(item, "_capacity"), state = ReadInt(item, "_state");
    if (level < 0 || level > 100 || state < 0) return nil;
    BOOL lightInk = [Ink(item) isEqual:UIColor.whiteColor];
    NSString *key = [NSString stringWithFormat:@"battery-%d-%d-%d-%@", level, state, lightInk, settings[@"batteryPercent"]];
    id cached = [images objectForKey:key];
    if (cached) return cached;
    LMDStatusBattery *battery = [LMDStatusBattery new];
    battery.level = level;
    battery.charging = state == 1 || state == 2;
    battery.showPercent = [settings[@"batteryPercent"] isEqual:@"inside"];
    battery.darkBackground = lightInk;
    CGSize size = [battery sizeThatFits:CGSizeMake(0, 13)];
    battery.frame = (CGRect){CGPointZero, size};
    NSString *percent = [settings[@"batteryPercent"] isEqual:@"outside"] ? [NSString stringWithFormat:@"%d%%",level] : nil;
    NSDictionary *attrs = @{NSFontAttributeName:[LMDTheme roundedFont:11 semibold:YES], NSForegroundColorAttributeName:Ink(item)};
    CGSize textSize = [percent sizeWithAttributes:attrs];
    CGSize imageSize = CGSizeMake(size.width + (percent ? ceil(textSize.width)+4 : 0), MAX(size.height,textSize.height));
    return Render(key, imageSize, ^(CGRect bounds) {
        [battery drawRect:(CGRect){CGPointZero,size}];
        if (percent) [percent drawAtPoint:CGPointMake(size.width+4,(imageSize.height-textSize.height)/2) withAttributes:attrs];
    });
}

static id AdaptNativeImage(id item, id original) {
    if (!automaticInk || ![original isKindOfClass:imageSet] ||
        [item isKindOfClass:NSClassFromString(@"UIStatusBarBatteryItemView")]) return original;
    UIImage *source = [original image];
    if (![source isKindOfClass:UIImage.class]) return original;
    NSArray *key = @[@"native",source,automaticInk];
    UIColor *ink = automaticInk;
    return Render(key,source.size,^(CGRect bounds) {
        [source drawInRect:bounds]; [ink setFill];
        UIRectFillUsingBlendMode(bounds,kCGBlendModeSourceIn);
    }) ?: original;
}
%group MaterialBar
%hook UIStatusBarItemView
- (void)setLayerContentsImage:(id)image {
    %orig(AdaptNativeImage(self,image));
}
%end
%hook UIStatusBarSignalStrengthItemView
- (id)contentsImage {
    if (![settings[@"cellular"] boolValue]) return Empty() ?: %orig;
    int bars = ReadInt(self, "_signalStrengthBars");
    if (bars < 0 || NumericSignal(self)) return %orig;
    NSString *name = [NSString stringWithFormat:@"ic_mobile_%d_4_bar", MIN(4, bars)];
    return Icon(self, name, 12) ?: %orig;
}
%end
%hook UIStatusBarDataNetworkItemView
- (id)contentsImage {
    int bars = ReadInt(self, "_wifiStrengthBars");
    BOOL wifi = ReadInt(self, "_dataNetworkType") == 5;
    if (wifi && ![settings[@"wifi"] boolValue]) return Empty() ?: %orig;
    if (!wifi && ![settings[@"networkType"] boolValue]) return Empty() ?: %orig;
    if (!wifi) {
        int type = ReadInt(self, "_dataNetworkType");
        id style = [(id)self foregroundStyle];
        if (type >= 0 && [style respondsToSelector:@selector(textForNetworkType:)]) {
            return TextImage(self,[style textForNetworkType:type],11) ?: %orig;
        }
        return %orig;
    }
    if (bars < 0 || NumericSignal(self)) return %orig;
    NSString *name = [NSString stringWithFormat:@"ic_wifi_%d", MIN(3, bars)];
    return Icon(self, name, 12.58) ?: %orig;
}
%end
%hook UIStatusBarAirplaneModeItemView
- (id)contentsImage { return [settings[@"airplane"] boolValue] ? (Icon(self, @"qs_airplane_icon_on", 15) ?: %orig) : (Empty() ?: %orig); }
%end
%hook UIStatusBarQuietModeItemView
- (id)contentsImage { return [settings[@"dnd"] boolValue] ? (Icon(self, @"qs_dnd_icon_on", 14) ?: %orig) : (Empty() ?: %orig); }
%end
%hook UIStatusBarLocationItemView
- (id)contentsImage {
    if (![settings[@"location"] boolValue]) return Empty() ?: %orig;
    return Icon(self, @"qs_location_icon_on", 13) ?: %orig;
}
%end
%hook UIStatusBarBluetoothItemView
- (id)contentsImage {
    if (![settings[@"bluetooth"] boolValue]) return Empty() ?: %orig;
    return %orig;
}
%end
%hook UIStatusBarBluetoothBatteryItemView
- (id)contentsImage {
    if (![settings[@"bluetooth"] boolValue]) return Empty() ?: %orig;
    return %orig;
}
%end
%hook UIStatusBarIndicatorItemView
- (id)contentsImage {
    Ivar field = class_getInstanceVariable(object_getClass(self), "_item");
    id item = field ? object_getIvar(self,field) : nil;
    NSString *name = [item respondsToSelector:@selector(indicatorName)] ? [item indicatorName] : nil;
    if ([name isEqual:@"RotationLock"]) return [settings[@"rotation"] boolValue] ? (Icon(self,@"qs_auto_rotate_icon_off",14) ?: %orig) : (Empty() ?: %orig);
    if ([name isEqual:@"Alarm"]) return [settings[@"alarm"] boolValue] ? (Icon(self,@"ic_alarm",14) ?: %orig) : (Empty() ?: %orig);
    if ([name isEqual:@"VPN"]) return [settings[@"vpn"] boolValue] ? (Icon(self,@"ic_qs_vpn",14) ?: %orig) : (Empty() ?: %orig);
    return %orig;
}
%end
%hook UIStatusBarServiceItemView
- (id)contentsImage {
    if (![settings[@"carrier"] boolValue]) return Empty() ?: %orig;
    return %orig;
}
%end
%hook UIStatusBarTimeItemView
- (id)contentsImage {
    if ([settings[@"clock"] isEqual:@"hidden"]) return Empty() ?: %orig;
    Ivar field = class_getInstanceVariable(object_getClass(self), "_timeString");
    NSString *time = field ? object_getIvar(self, field) : nil;
    if (![time isKindOfClass:NSString.class] || !time.length) return %orig;
    return TextImage(self,time,13) ?: %orig;
}
%end
%end

%group MaterialBattery
%hook UIStatusBarBatteryItemView
- (id)contentsImage { return [settings[@"battery"] boolValue] ? (Battery(self) ?: %orig) : (Empty() ?: %orig); }
- (BOOL)_needsAccessoryImage { return NO; }
%end
%hook UIStatusBarBatteryPercentItemView
- (id)contentsImage {
    // The percentage now occupies the battery body.
    return Render(@"percent", CGSizeMake(1,1), ^(CGRect bounds) {}) ?: %orig;
}
%end
%end

static void Arrange(UIView *foreground) {
    if (stock) LMDArrangeStockStatusBar(foreground,settings);
    else LMDArrangeStatusBar(foreground,settings);
}

// SpringBoard 8.4.1 updates battery (7), percentage (8) and the
// "Not Charging" detail (9) together. Let UIKit draw the native text.
%group StockPercentage
%hook SBStatusBarStateAggregator
- (BOOL)_setItem:(int)item enabled:(BOOL)enabled {
    if (item == 8) {
        Ivar state = class_getInstanceVariable(object_getClass(self), "_showingNotChargingItem");
        BOOL detail = state && *((const unsigned char *)(__bridge void *)self + ivar_getOffset(state));
        enabled = !detail && ![settings[@"percent"] isEqual:@"hidden"];
    }
    return %orig(item,enabled);
}
%end
%end

%group Layout
%hook UIStatusBarForegroundView
- (void)_reflowItemViewsWithDuration:(double)duration preserveHistory:(BOOL)preserve {
    [foregrounds addObject:(UIView *)self];
    BOOL outer = layoutDepth++ == 0;
    if (outer) LMDRestoreStatusBar((UIView *)self);
    %orig;
    if (--layoutDepth == 0) Arrange((UIView *)self);
}
- (void)setStatusBarData:(id)data actions:(int)actions animated:(BOOL)animated {
    [foregrounds addObject:(UIView *)self];
    BOOL outer = layoutDepth++ == 0;
    if (outer) LMDRestoreStatusBar((UIView *)self);
    %orig;
    if (--layoutDepth == 0) Arrange((UIView *)self);
}
%end
%end

static void RefreshContrast(void) {
    UIApplication *app = UIApplication.sharedApplication;
    if (app.applicationState != UIApplicationStateActive || app.statusBarHidden || !foregrounds.count) return;
    UIColor *color = LMDStatusContrastColor();
    if (color == automaticInk || [color isEqual:automaticInk]) return;
    automaticInk = color;
    [images removeAllObjects];
    Class itemClass = NSClassFromString(@"UIStatusBarItemView");
    for (UIView *foreground in foregrounds.allObjects) {
        if (!foreground.window || foreground.hidden) continue;
        for (UIView *item in foreground.subviews) {
            if ([item isKindOfClass:itemClass] && [item respondsToSelector:@selector(updateContentsAndWidth)])
                [(id)item updateContentsAndWidth];
        }
    }
}

%ctor {
    @autoreleasepool {
        NSString *path = NSBundle.mainBundle.bundlePath;
        if (![path hasSuffix:@".app"] || ![UIDevice.currentDevice.systemVersion isEqual:@"8.4.1"]) return;
        if ([NSFileManager.defaultManager fileExistsAtPath:[LMDStateDirectory stringByAppendingPathComponent:@"DISABLE"]]) return;
        NSDictionary *options = LMDReadOptions();
        stock = ![options[@"modules"][@"statusBar"] boolValue];
        settings = options[stock ? @"stockStatusBar" : @"statusBar"];
        if (stock && [settings isEqual:LMDDefaultStockStatusOptions()]) return;
        foregrounds = [NSHashTable weakObjectsHashTable];
        Class foreground = NSClassFromString(@"UIStatusBarForegroundView");
        if (class_getInstanceMethod(foreground, @selector(_reflowItemViewsWithDuration:preserveHistory:)) &&
            class_getInstanceMethod(foreground, @selector(setStatusBarData:actions:animated:))) {
            %init(Layout);
        }
        if (stock) {
            Class aggregator = NSClassFromString(@"SBStatusBarStateAggregator");
            if (![settings[@"percent"] isEqual:@"system"] &&
                [NSBundle.mainBundle.bundleIdentifier isEqual:@"com.apple.springboard"] &&
                class_getInstanceMethod(aggregator,@selector(_setItem:enabled:))) {
                %init(StockPercentage);
            }
            return;
        }
        imageSet = NSClassFromString(@"_UILegibilityImageSet");
        if (![imageSet instancesRespondToSelector:@selector(initWithImage:shadowImage:)]) return;
        images = [NSCache new];
        images.countLimit = 48;
        [LMDVectorIcon setResourceDirectory:[LMDResourceDirectory stringByAppendingPathComponent:@"vectors"]];
        %init(MaterialBar);
        if (![NSBundle.mainBundle.bundleIdentifier isEqual:@"com.apple.springboard"]) {
            dispatch_async(dispatch_get_main_queue(), ^{
                // Check solid window backgrounds at low frequency on the A5.
                static dispatch_source_t timer;
                timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER,0,0,dispatch_get_main_queue());
                void (^schedule)(BOOL) = ^(BOOL active) {
                    dispatch_source_set_timer(timer,active ? dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC/4) : DISPATCH_TIME_FOREVER,
                                              2*NSEC_PER_SEC,NSEC_PER_SEC/2);
                };
                NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
                [center addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue
                                usingBlock:^(NSNotification *note){ schedule(YES); }];
                [center addObserverForName:UIApplicationWillResignActiveNotification object:nil queue:NSOperationQueue.mainQueue
                                usingBlock:^(NSNotification *note){ schedule(NO); }];
                schedule(UIApplication.sharedApplication.applicationState == UIApplicationStateActive);
                dispatch_source_set_event_handler(timer,^{ RefreshContrast(); });
                dispatch_resume(timer);
            });
        }
        Class battery = NSClassFromString(@"UIStatusBarBatteryItemView");
        if (class_getInstanceVariable(battery, "_capacity") && class_getInstanceVariable(battery, "_state")
            && [NSFileManager.defaultManager fileExistsAtPath:[LMDResourceDirectory stringByAppendingPathComponent:@"battery_glyphs.json"]]) {
            %init(MaterialBattery);
        }
    }
}
