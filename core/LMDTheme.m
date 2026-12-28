// SPDX-License-Identifier: GPL-3.0-only
// Monet table lookup adapted from MaterialYou (Apache-2.0). See NOTICE.
#import "LMDTheme.h"
#import "LMDVectorIcon.h"
#import <CoreText/CoreText.h>
#import <dispatch/dispatch.h>

BOOL LMDNavigationTransition;
static NSDictionary *options, *palette;
static UIColor *RGB(uint32_t rgb) {
    return [UIColor colorWithRed:((rgb >> 16)&255)/255.0 green:((rgb >> 8)&255)/255.0 blue:(rgb&255)/255.0 alpha:1];
}
static NSDictionary *Fallback(BOOL dark) {
    return @{@"primary":RGB(dark?0xb8c6ee:0x465b92), @"on_primary":RGB(dark?0x22345e:0xffffff),
             @"primary_container":RGB(dark?0x364775:0xd9e2ff), @"on_primary_container":RGB(dark?0xd9e2ff:0x001945),
             @"surface":RGB(dark?0x121318:0xfaf8ff), @"background":RGB(dark?0x121318:0xfaf8ff),
             @"surface_container":RGB(dark?0x202128:0xeeedf4), @"surface_container_low":RGB(dark?0x1a1b22:0xf4f3fa),
             @"surface_container_lowest":RGB(dark?0x0d0e12:0xffffff), @"surface_container_high":RGB(dark?0x292a31:0xe8e7ee),
             @"surface_container_highest":RGB(dark?0x34353c:0xe2e1e8), @"on_surface":RGB(dark?0xe5e2ea:0x1b1b20),
             @"on_surface_variant":RGB(dark?0xc5c6d0:0x45464f), @"outline":RGB(dark?0x91919c:0x767680),
             @"outline_variant":RGB(dark?0x44454e:0xc5c6d0), @"secondary_container":RGB(dark?0x3e4659:0xdce1f0),
             @"on_secondary_container":RGB(dark?0xdce1f0:0x151c2d), @"tertiary":RGB(dark?0xe5badf:0x79536f),
             @"on_tertiary":RGB(dark?0x46263f:0xffffff), @"error":RGB(dark?0xffb4ab:0xba1a1a),
             @"on_error":RGB(dark?0x690005:0xffffff), @"scrim":UIColor.blackColor};
}
static NSDictionary *Palette(NSDictionary *settings) {
    static NSData *table;
    static NSArray *tokens;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        table = [NSData dataWithContentsOfFile:[LMDResourceDirectory stringByAppendingPathComponent:@"monet_table.bin"] options:NSDataReadingMappedIfSafe error:NULL];
        NSString *names = [NSString stringWithContentsOfFile:[LMDResourceDirectory stringByAppendingPathComponent:@"monet_tokens.txt"] encoding:NSUTF8StringEncoding error:NULL];
        tokens = [[names stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] componentsSeparatedByString:@"\n"];
    });
    BOOL dark = ![settings[@"theme"] isEqual:@"light"];
    NSMutableDictionary *colors = [Fallback(dark) mutableCopy];
    NSUInteger count = tokens.count;
    if (count && table.length == 4 * 360 * 2 * count * sizeof(uint32_t)) {
        NSUInteger style = [LMDStyles() indexOfObject:settings[@"monetStyle"] ?: @"tonal_spot"];
        NSUInteger row = ((style == NSNotFound ? 1 : style) * 360 + ([settings[@"monetHue"] unsignedIntegerValue] % 360)) * 2 + dark;
        const uint32_t *values = (const uint32_t *)table.bytes + row * count;
        for (NSUInteger i = 0; i < count; i++) colors[tokens[i]] = RGB(values[i]);
    }
    if ([settings[@"theme"] isEqual:@"black"]) {
        NSDictionary *black = @{@"background":@0x000000, @"surface":@0x000000, @"surface_dim":@0x000000,
            @"surface_container_lowest":@0x000000, @"surface_container_low":@0x090909, @"surface_container":@0x141414,
            @"surface_container_high":@0x202020, @"surface_container_highest":@0x2b2b2b, @"overview_background":@0x000000};
        for (NSString *role in black) colors[role] = RGB([black[role] unsignedIntValue]);
    }
    return [colors copy];
}
static BOOL SamePalette(NSDictionary *a, NSDictionary *b) {
    return [a[@"theme"] isEqual:b[@"theme"]] && [a[@"monetStyle"] isEqual:b[@"monetStyle"]] &&
           [a[@"monetHue"] isEqual:b[@"monetHue"]];
}
static void Reload(void) {
    NSDictionary *next = LMDReadOptions();
    if ([options isEqual:next]) return;
    NSDictionary *previous = options;
    options = next;
    if (!SamePalette(previous,options)) {
        palette = Palette(options);
        [LMDVectorIcon invalidateColors];
    }
    [NSNotificationCenter.defaultCenter postNotificationName:LMDThemeDidChangeNotification object:nil
        userInfo:@{@"previousOptions":previous}];
}
static void Changed(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef info) {
    dispatch_async(dispatch_get_main_queue(), ^{ Reload(); });
}
@implementation LMDTheme
+ (void)start {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        [LMDVectorIcon setResourceDirectory:[LMDResourceDirectory stringByAppendingPathComponent:@"vectors"]];
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, Changed,
            (__bridge CFStringRef)LMDThemeDidChangeNotification, NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
        options = LMDReadOptions(); palette = Palette(options);
        [LMDVectorIcon setColorResolver:^UIColor *(NSString *reference) {
            NSString *role = [[reference componentsSeparatedByString:@"/"] lastObject];
            if ([role hasPrefix:@"system_"]) role = [role substringFromIndex:7];
            return palette[role];
        }];
    });
}
+ (BOOL)appearanceChanged:(NSNotification *)notification {
    NSDictionary *prior = notification.userInfo[@"previousOptions"];
    return !SamePalette(prior,options) || ![prior[@"shape"] isEqual:options[@"shape"]];
}
+ (NSDictionary *)paletteForOptions:(NSDictionary *)settings { return SamePalette(options,settings) ? palette : Palette(settings); }
+ (NSDictionary *)options { [self start]; return options; }
+ (NSDictionary *)palette { [self start]; return palette; }
+ (UIColor *)color:(NSString *)role { return [self palette][role] ?: [self palette][@"on_surface"]; }
+ (BOOL)dark { return ![[self options][@"theme"] isEqual:@"light"]; }
+ (UIFont *)font:(CGFloat)size semibold:(BOOL)semibold {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        for (NSString *file in @[@"LegacyQSSans-Regular.ttf", @"LegacyQSSans-Semibold.ttf"]) {
            NSURL *url = [NSURL fileURLWithPath:[[LMDResourceDirectory stringByAppendingPathComponent:@"fonts"] stringByAppendingPathComponent:file]];
            CTFontManagerRegisterFontsForURL((__bridge CFURLRef)url, kCTFontManagerScopeProcess, NULL);
        }
    });
    return [UIFont fontWithName:semibold?@"LegacyQSSans-Semibold":@"LegacyQSSans-Regular" size:size] ?: (semibold ? [UIFont boldSystemFontOfSize:size] : [UIFont systemFontOfSize:size]);
}
+ (UIFont *)roundedFont:(CGFloat)size semibold:(BOOL)semibold {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        for (NSString *style in @[@"Regular", @"Semibold"]) {
            NSString *file = [NSString stringWithFormat:@"fonts/LegacyMDRounded-%@.ttf",style];
            NSURL *url = [NSURL fileURLWithPath:[LMDResourceDirectory stringByAppendingPathComponent:file]];
            CTFontManagerRegisterFontsForURL((__bridge CFURLRef)url, kCTFontManagerScopeProcess, NULL);
        }
    });
    return [UIFont fontWithName:semibold ? @"LegacyMDRounded-Semibold" : @"LegacyMDRounded-Regular" size:size] ?: [self font:size semibold:semibold];
}
+ (CGFloat)radius:(CGFloat)expressive {
    NSString *shape = [self options][@"shape"];
    return [shape isEqual:@"square"] ? MIN(12, expressive) : [shape isEqual:@"rounded"] ? expressive * 1.5 : expressive;
}
+ (CGFloat)spacing { return 16; }
+ (CGFloat)touchTarget { return 48; }
+ (NSTimeInterval)duration:(NSTimeInterval)base { return [[self options][@"animations"] boolValue] && !UIAccessibilityIsReduceMotionEnabled() ? base : 0; }
+ (CAMediaTimingFunction *)standardTiming { return [CAMediaTimingFunction functionWithControlPoints:0.2 :0 :0 :1]; }
@end
