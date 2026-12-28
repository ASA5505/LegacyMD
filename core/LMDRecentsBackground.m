// SPDX-License-Identifier: GPL-3.0-only
#import "LMDRecentsBackground.h"

@interface NSObject (LMDRecentsFilter)
+ (id)filterWithType:(NSString *)type;
@end

// SpringBoard 8.4.1 maintains these views as the wallpaper changes.
@interface LMDWallpaperBlurView : UIView
- (void)requestStyle:(int)style;
@end
@interface LMDWallpaperController : NSObject
+ (instancetype)sharedInstance;
- (LMDWallpaperBlurView *)_newFakeBlurViewForVariant:(int)variant;
@end

@implementation LMDRecentsBackground {
    CALayer *_backdrop;
    CALayer *_overlay;
    CGFloat _radius, _saturation;
    BOOL _configured;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.userInteractionEnabled = NO;
        self.opaque = NO;
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        self.clipsToBounds = YES;
        _overlay = [CALayer layer];
        [self.layer addSublayer:_overlay];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    _backdrop.frame = self.bounds;
    _overlay.frame = self.bounds;
}
+ (UIColor *)colorForStyle:(NSDictionary *)style {
    NSString *tone = style[@"tone"];
    if ([tone isEqual:@"black"]) return UIColor.blackColor;
    if ([tone isEqual:@"white"]) return UIColor.whiteColor;
    if ([tone isEqual:@"custom"])
        return [UIColor colorWithHue:[style[@"hue"] doubleValue]/360 saturation:0.68 brightness:0.86 alpha:1];
    return [LMDTheme color:[tone isEqual:@"accent"] ? @"primary" : @"surface"];
}
// Called once when the switcher mounts. Blend cached home wallpaper
// variants instead of filtering the entire scene during card animations.
- (void)applySwitcherStyle:(NSDictionary *)style {
    CGFloat strength = [style[@"blur"] doubleValue]/100;
    CGFloat opacity = [style[@"opacity"] doubleValue]/100;
    CGFloat saturation = [style[@"saturation"] doubleValue]/100;
    Class controllerClass = NSClassFromString(@"SBWallpaperController");
    if (strength<=0 || opacity>=1 || UIAccessibilityIsReduceTransparencyEnabled() ||
        ![controllerClass respondsToSelector:@selector(sharedInstance)]) {
        [self applyStyle:style];
        return;
    }
    LMDWallpaperController *controller = [controllerClass sharedInstance];
    if (![controller respondsToSelector:@selector(_newFakeBlurViewForVariant:)]) {
        [self applyStyle:style];
        return;
    }
    // Variant 1 is the home screen. Styles 4 and 2 are the neutral light
    // and strong blur images on this release.
    UIView *wallpaper = [[UIView alloc] initWithFrame:self.bounds];
    wallpaper.autoresizingMask = self.autoresizingMask;
    CGFloat mix = MAX(0,(strength-0.25)/0.75);
    for (NSNumber *number in @[@4,@2]) {
        BOOL strong = number.intValue==2;
        if ((strong && mix==0) || (!strong && mix==1)) continue;
        LMDWallpaperBlurView *view = [controller _newFakeBlurViewForVariant:1];
        if (![view respondsToSelector:@selector(requestStyle:)]) {
            [self applyStyle:style];
            return;
        }
        view.frame = wallpaper.bounds;
        view.autoresizingMask = self.autoresizingMask;
        [view requestStyle:number.intValue];
        view.alpha = strong ? mix : MIN(1,strength/0.25);
        [wallpaper addSubview:view];
    }
    Class filterClass = NSClassFromString(@"CAFilter");
    if (saturation!=1 && [filterClass respondsToSelector:@selector(filterWithType:)]) {
        id color = [filterClass filterWithType:@"colorSaturate"];
        if (color) {
            [color setValue:@(saturation) forKey:@"inputAmount"];
            wallpaper.layer.filters = @[color];
            wallpaper.layer.shouldRasterize = YES;
            wallpaper.layer.rasterizationScale = 1;
        }
    }
    [self addSubview:wallpaper];
    _overlay.zPosition = 1;
    _overlay.backgroundColor = [[[self class] colorForStyle:style] colorWithAlphaComponent:opacity].CGColor;
}

- (void)applyStyle:(NSDictionary *)style {
    CGFloat opacity = [style[@"opacity"] doubleValue]/100;
    CGFloat radius = [style[@"blur"] doubleValue]*0.4;
    CGFloat saturation = [style[@"saturation"] doubleValue]/100;
    if (UIAccessibilityIsReduceTransparencyEnabled()) opacity = 1;
    if (opacity>=1) {
        radius = 0;
        saturation = 1;
    }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (!_configured || radius!=_radius || saturation!=_saturation) {
        [self updateFiltersForRadius:radius saturation:saturation];
        _radius = radius;
        _saturation = saturation;
        _configured = YES;
    }
    _overlay.backgroundColor = [[[self class] colorForStyle:style] colorWithAlphaComponent:opacity].CGColor;
    [CATransaction commit];
}
- (void)updateFiltersForRadius:(CGFloat)radius saturation:(CGFloat)saturation {
    Class filterClass = NSClassFromString(@"CAFilter");
    NSMutableArray *filters = [NSMutableArray array];
    if ([filterClass respondsToSelector:@selector(filterWithType:)]) {
        if (radius>0) {
            id blur = [filterClass filterWithType:@"gaussianBlur"];
            if (blur) {
                [blur setValue:@(radius) forKey:@"inputRadius"];
                [filters addObject:blur];
            }
        }
        if (saturation!=1) {
            id color = [filterClass filterWithType:@"colorSaturate"];
            if (color) {
                [color setValue:@(saturation) forKey:@"inputAmount"];
                [filters addObject:color];
            }
        }
    }
    if (filters.count && !_backdrop) {
        _backdrop = [NSClassFromString(@"CABackdropLayer") layer];
        _backdrop.frame = self.bounds;
        if (_backdrop) [self.layer insertSublayer:_backdrop below:_overlay];
    }
    // iOS 8 keeps the blur radius in screen coordinates. Downsample only
    // the backdrop, retaining full resolution for unblurred backgrounds.
    if ([_backdrop respondsToSelector:@selector(setScale:)]) {
        CGFloat scale = radius>=8 ? 0.25 : radius>=2 ? 0.5 : 1;
        [_backdrop setValue:@(scale) forKey:@"scale"];
    }
    _backdrop.hidden = !filters.count;
    _backdrop.filters = filters.count ? filters : nil;
}

@end
