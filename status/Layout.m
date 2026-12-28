// SPDX-License-Identifier: GPL-3.0-only
#import "Layout.h"
#import <objc/runtime.h>
@interface NSObject (LMDVisibility)
- (BOOL)isVisible;
- (id)item;
- (NSString *)indicatorName;
@end
static char OriginalTransform;

static NSString *Kind(UIView *view) {
    NSString *name = NSStringFromClass(view.class);
    if ([name containsString:@"TimeItem"]) return @"clock";
    if ([name containsString:@"ServiceItem"]) return @"carrier";
    if ([name containsString:@"DataNetworkItem"]) return @"data";
    if ([name containsString:@"SignalStrengthItem"]) return @"cellular";
    if ([name containsString:@"BatteryPercentItem"]) return @"percent";
    if ([name containsString:@"BatteryItem"] && ![name containsString:@"Bluetooth"]) return @"battery";
    if ([name containsString:@"LocationItem"]) return @"location";
    if ([name containsString:@"QuietModeItem"]) return @"dnd";
    if ([name containsString:@"AirplaneModeItem"]) return @"airplane";
    if ([name containsString:@"Bluetooth"]) return @"bluetooth";
    if ([name containsString:@"IndicatorItem"]) {
        Ivar field = class_getInstanceVariable(view.class,"_item");
        id item = field ? object_getIvar(view,field) : nil;
        NSString *indicator = [item respondsToSelector:@selector(indicatorName)] ? [item indicatorName] : nil;
        if ([indicator isEqual:@"RotationLock"]) return @"rotation";
        if ([indicator isEqual:@"Alarm"]) return @"alarm";
        if ([indicator isEqual:@"VPN"]) return @"vpn";
    }
    return @"other";
}

static void Place(UIView *view, CGFloat x, CGFloat scale) {
    if (!objc_getAssociatedObject(view, &OriginalTransform))
        objc_setAssociatedObject(view, &OriginalTransform, [NSValue valueWithCGAffineTransform:view.transform], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CGAffineTransform transform = CGAffineTransformMakeScale(scale,scale);
    transform.tx = x - view.center.x;
    if (!CGAffineTransformEqualToTransform(view.transform,transform)) view.transform = transform;
}

void LMDRestoreStatusBar(UIView *foreground) {
    for (UIView *view in foreground.subviews) {
        NSValue *original = objc_getAssociatedObject(view, &OriginalTransform);
        if (original) {
            view.transform = original.CGAffineTransformValue;
            objc_setAssociatedObject(view, &OriginalTransform, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
}

static CGFloat Width(NSArray *items, CGFloat scale, CGFloat gap) {
    CGFloat width = 0;
    for (UIView *view in items) width += view.bounds.size.width * scale;
    return width + MAX(0,(NSInteger)items.count-1)*gap;
}
static void PlaceGroup(NSArray *items, CGFloat x, CGFloat scale, CGFloat gap) {
    for (UIView *view in items) {
        CGFloat width = view.bounds.size.width * scale;
        Place(view,x+width/2,scale);
        x += width+gap;
    }
}

void LMDArrangeStatusBar(UIView *foreground, NSDictionary *settings) {
    CGFloat width = foreground.bounds.size.width;
    if (width < 200 || foreground.bounds.size.height > 25) return;
    Class itemClass = NSClassFromString(@"UIStatusBarItemView");
    if (!itemClass) return;
    NSMutableArray *left = [NSMutableArray array], *right = [NSMutableArray array];
    NSMutableArray *data = [NSMutableArray array], *cell = [NSMutableArray array], *battery = [NSMutableArray array];
    UIView *clock = nil, *carrier = nil;
    for (UIView *view in foreground.subviews) {
        if (![view isKindOfClass:itemClass] || view.hidden || ![view isVisible] || view.bounds.size.width <= 1) continue;
        NSString *kind = Kind(view);
        if ([kind isEqual:@"clock"]) clock = view;
        else if ([kind isEqual:@"carrier"]) carrier = view;
        else if ([kind isEqual:@"data"]) [data addObject:view];
        else if ([kind isEqual:@"cellular"] && [settings[@"cellular"] boolValue]) [cell addObject:view];
        else if ([kind isEqual:@"battery"] && [settings[@"battery"] boolValue]) [battery addObject:view];
        else if ([kind isEqual:@"percent"]) Place(view,-width,1);
        else if ([settings[kind] boolValue]) [right addObject:view];
        else Place(view,-width,1);
    }
    NSString *position = settings[@"clock"];
    if (clock) {
        if ([position isEqual:@"left"]) [left addObject:clock];
        else if ([position isEqual:@"right"]) [right insertObject:clock atIndex:0];
        else if ([position isEqual:@"hidden"]) Place(clock,-width,1);
    }
    if (carrier) {
        if ([settings[@"carrier"] boolValue]) [left addObject:carrier];
        else Place(carrier,-width,1);
    }
    [right addObjectsFromArray:data]; [right addObjectsFromArray:cell]; [right addObjectsFromArray:battery];
    CGFloat scale = [settings[@"scale"] doubleValue], gap = [settings[@"spacing"] doubleValue], pad = [settings[@"padding"] doubleValue];
    CGFloat middle = clock && [position isEqual:@"center"] ? clock.bounds.size.width*scale : 0;
    CGFloat available = width - 2*pad - middle - (middle ? 2*gap : gap);
    CGFloat total = Width(left,scale,gap)+Width(right,scale,gap);
    if (total > available && carrier && [left containsObject:carrier]) {
        [left removeObject:carrier]; Place(carrier,-width,1);
        total = Width(left,scale,gap)+Width(right,scale,gap);
    }
    if (total > available && total > 0) { scale *= available/total; gap = 1; }
    PlaceGroup(left,pad,scale,gap);
    PlaceGroup(right,width-pad-Width(right,scale,gap),scale,gap);
    if (middle) {
        CGFloat minX = pad+Width(left,scale,gap)+gap+middle/2;
        CGFloat maxX = width-pad-Width(right,scale,gap)-gap-middle/2;
        Place(clock,MIN(MAX(width/2,minX),MAX(minX,maxX)),scale);
    }
}

// Keep UIKit's own item images, vertical alignment and visibility decisions.
// Reflow only the sides affected by a visible item's move or removal.
static NSString *StockKind(UIView *view) {
    NSString *kind = Kind(view);
    if (![kind isEqual:@"data"]) return kind;
    Ivar field = class_getInstanceVariable(view.class,"_dataNetworkType");
    if (!field || strcmp(ivar_getTypeEncoding(field),"i")) return @"other";
    int type;
    memcpy(&type,(const char *)(__bridge void *)view+ivar_getOffset(field),sizeof(type));
    return type == 5 ? @"wifi" : @"networkType";
}
static void StockGroup(NSArray *items, CGFloat start, CGFloat end, BOOL alignRight) {
    if (!items.count) return;
    CGFloat available = MAX(0,end-start);
    CGFloat natural = Width(items,1,0);
    CGFloat gap = items.count > 1 ? MIN(4,MAX(0,(available-natural)/(items.count-1))) : 0;
    CGFloat scale = natural > available ? available/natural : 1;
    CGFloat x = alignRight ? end-Width(items,scale,gap) : start;
    PlaceGroup(items,x,scale,gap);
}
void LMDArrangeStockStatusBar(UIView *foreground, NSDictionary *settings) {
    CGFloat width = foreground.bounds.size.width;
    if (width < 200 || foreground.bounds.size.height > 25) return;
    Class itemClass = NSClassFromString(@"UIStatusBarItemView");
    if (!itemClass) return;
    NSMutableArray *left = [NSMutableArray array], *right = [NSMutableArray array];
    NSMutableArray *toLeft = [NSMutableArray array], *toRight = [NSMutableArray array];
    BOOL changeLeft = NO, changeRight = NO;
    BOOL before = [settings[@"percent"] isEqual:@"batteryLeft"];
    BOOL beside = before || [settings[@"percent"] isEqual:@"batteryRight"];
    UIView *percent = nil, *batteryIcon = nil;
    CGFloat middle = width/2, leftEnd = width-5, rightStart = 5;
    NSArray *ordered = [foreground.subviews sortedArrayUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
        if (a.center.x == b.center.x) return NSOrderedSame;
        return a.center.x < b.center.x ? NSOrderedAscending : NSOrderedDescending;
    }];
    for (UIView *view in ordered) {
        if (![view isKindOfClass:itemClass] || view.hidden || ![view isVisible] || view.bounds.size.width <= 1) continue;
        NSString *kind = StockKind(view);
        NSString *position = settings[kind];
        BOOL center = [kind isEqual:@"clock"] || fabs(view.center.x-middle)<1;
        BOOL onLeft = view.center.x < middle;
        if (beside && [kind isEqual:@"percent"]) {
            percent = view;
            if (onLeft) changeLeft = YES;
            else changeRight = YES;
            continue;
        }
        if ([kind isEqual:@"battery"] && ![position isEqual:@"hidden"]) batteryIcon = view;
        BOOL hide = [position isEqual:@"hidden"];
        BOOL moveLeft = [position isEqual:@"left"] && (center || !onLeft);
        BOOL moveRight = [position isEqual:@"right"] && (center || onLeft);
        if (hide || moveLeft || moveRight) {
            if (!center && onLeft) changeLeft = YES;
            if (!center && !onLeft) changeRight = YES;
            if (hide) Place(view,-width*2,1);
            if (moveLeft) { [toLeft addObject:view]; changeLeft = YES; }
            if (moveRight) { [toRight addObject:view]; changeRight = YES; }
        } else if (center) {
            leftEnd = MIN(leftEnd,CGRectGetMinX(view.frame)-4);
            rightStart = MAX(rightStart,CGRectGetMaxX(view.frame)+4);
        } else if (onLeft) [left addObject:view];
        else [right addObject:view];
    }
    if (!changeLeft && !changeRight) return;
    [left addObjectsFromArray:toLeft];
    [toRight addObjectsFromArray:right];
    right = toRight;
    if (percent) {
        // Resolve the battery's final side after applying all item moves.
        NSMutableArray *side = batteryIcon && [left containsObject:batteryIcon] ? left : right;
        NSUInteger index = batteryIcon ? [side indexOfObjectIdenticalTo:batteryIcon] : NSNotFound;
        if (index == NSNotFound) {
            side = before ? left : right;
            index = before ? 0 : side.count;
        } else if (!before) {
            index++;
        }
        [side insertObject:percent atIndex:index];
        if (side == left) changeLeft = YES;
        else changeRight = YES;
    }
    if (leftEnd > rightStart && left.count && right.count) {
        // With no center item, let the two sides share the whole strip.
        if (changeLeft && changeRight) {
            CGFloat l = Width(left,1,4), r = Width(right,1,4);
            leftEnd = 5+(width-14)*l/(l+r);
            rightStart = leftEnd+4;
        } else if (changeLeft) leftEnd = CGRectGetMinX([right.firstObject frame])-4;
        else rightStart = CGRectGetMaxX([left.lastObject frame])+4;
    }
    if (changeLeft) StockGroup(left,5,leftEnd,NO);
    if (changeRight) StockGroup(right,rightStart,width-5,YES);
}
