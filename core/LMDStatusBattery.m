// Adapted from LegacyQS and LineageQS. See NOTICE.
#import "LMDStatusBattery.h"
#import "LMDTheme.h"
#import "LMDVectorIcon.h"


static NSDictionary *BatteryGlyphs(void) {
    static NSDictionary *g;
    if (!g) {
        NSData *d = [NSData dataWithContentsOfFile:[LMDResourceDirectory stringByAppendingPathComponent:@"battery_glyphs.json"]];
        g = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:NULL] : nil;
    }
    return g;
}

static NSString *const kCap = @"M0.3333,-0.0037L0,-0.0037L0,6.0234L0.3333,6.0234C0.9777,6.0234 1.5,5.5011 1.5,4.8567L1.5,1.163C1.5,0.5187 0.9777,-0.0037 0.3333,-0.0037Z";

@implementation LMDStatusBattery

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) { self.opaque = NO; self.backgroundColor = UIColor.clearColor; self.isAccessibilityElement = YES; _darkBackground = YES; _level = 50; }
    return self;
}
- (void)setLevel:(NSInteger)level { _level = MAX(0, MIN(100, level)); self.accessibilityLabel = [NSString stringWithFormat:@"%ld%%", (long)_level]; [self setNeedsDisplay]; }
- (void)setCharging:(BOOL)c { _charging = c; [self setNeedsDisplay]; }
- (void)setPowerSave:(BOOL)p { _powerSave = p; [self setNeedsDisplay]; }
- (void)setShowPercent:(BOOL)s { _showPercent = s; [self setNeedsDisplay]; }
- (void)setDarkBackground:(BOOL)d { _darkBackground = d; [self setNeedsDisplay]; }

- (NSString *)attribution { return self.charging ? @"Bolt" : self.powerSave ? @"Plus" : nil; }

// Body 24x13 (BatteryFrame.bodyPathSpec); cap 1.5x6.03 after 1dp, or the
// attribution glyph overlapping the body by 20% of its width (BatteryMeasurePolicy).
- (CGSize)sizeThatFits:(CGSize)size {
    CGFloat s = (size.height > 0 && size.height < 1000 ? size.height : 13) / 13.0;
    NSDictionary *attr = [self attribution] ? BatteryGlyphs()[[self attribution]] : nil;
    CGFloat w = 24 * s + (attr ? [attr[@"w"] doubleValue] * s * 0.8 : 1.5 * s + s);
    return CGSizeMake(ceil(w), 13 * s);
}

- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGFloat s = self.bounds.size.height / 13.0;
    CGContextScaleCTM(ctx, s, s);
    BOOL dark = self.darkBackground;
    // BatteryColors.kt
    UIColor *fill = self.charging ? [UIColor colorWithRed:0x18 / 255.0 green:0xcc / 255.0 blue:0x47 / 255.0 alpha:1]
                  : self.powerSave ? [UIColor colorWithRed:1 green:0xc9 / 255.0 blue:0x17 / 255.0 alpha:1]
                  : (self.level <= 5 ? [UIColor colorWithRed:1 green:0x0e / 255.0 blue:0x01 / 255.0 alpha:1] // isCritical threshold: assumption
                     : (dark ? UIColor.whiteColor : UIColor.blackColor));
    NSMutableArray *digits = [NSMutableArray array];
    if (self.showPercent) {
        NSArray *names = @[@"Zero", @"One", @"Two", @"Three", @"Four", @"Five", @"Six", @"Seven", @"Eight", @"Nine"];
        for (NSUInteger i = 0; i < [@(self.level) stringValue].length; i++) [digits addObject:names[[[@(self.level) stringValue] characterAtIndex:i] - '0']];
    }
    BOOL full = self.level >= 100 && !digits.count;
    UIColor *bgOnly = dark ? [UIColor colorWithWhite:1 alpha:0.45] : [UIColor colorWithWhite:0 alpha:0.20];
    UIColor *bgGlyph = dark ? [UIColor colorWithWhite:1 alpha:0.55] : (self.charging || self.powerSave ? [UIColor colorWithWhite:0 alpha:0.20] : [UIColor colorWithWhite:0 alpha:0.55]);
    UIColor *frameColor = full ? fill : (digits.count ? bgGlyph : bgOnly);
    UIBezierPath *body = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, 24, 13) cornerRadius:4];
    [frameColor setFill];
    [body fill];
    if (!full && self.level > 0) {
        CGContextSaveGState(ctx);
        CGContextClipToRect(ctx, CGRectMake(0, 0, ceil(self.level / 100.0 * 24), 13));
        [fill setFill];
        [body fill];
        CGContextRestoreGState(ctx);
    }
    NSDictionary *glyphs = BatteryGlyphs();
    if (digits.count) {
        CGFloat total = 0;
        for (NSString *n in digits) total += [glyphs[n][@"w"] doubleValue];
        total += 0.8 * (digits.count - 1); // INTER_GLYPH_PADDING_PX
        CGFloat x = (24 - total) / 2;
        // Glyph colour: DarkTheme black @ 0.75; LightTheme.Default white @ 0.9, others black @ 0.75.
        UIColor *glyphColor = (!dark && !self.charging && !self.powerSave) ? [UIColor colorWithWhite:1 alpha:0.9] : [UIColor colorWithWhite:0 alpha:0.75];
        for (NSString *n in digits) {
            NSDictionary *g = glyphs[n];
            CGPathRef p = [LMDVectorIcon newPathFromString:g[@"d"]];
            if (!p) continue;
            CGContextSaveGState(ctx);
            CGContextTranslateCTM(ctx, x, (13 - [g[@"h"] doubleValue]) / 2);
            CGContextAddPath(ctx, p);
            CGContextSetFillColorWithColor(ctx, glyphColor.CGColor);
            CGContextFillPath(ctx);
            CGContextRestoreGState(ctx);
            if (p) CGPathRelease(p);
            x += [g[@"w"] doubleValue] + 0.8;
        }
    }
    NSString *attrName = [self attribution];
    UIColor *attrColor = dark ? UIColor.whiteColor : UIColor.blackColor;
    if (attrName && glyphs[attrName]) {
        NSDictionary *g = glyphs[attrName];
        CGFloat gw = [g[@"w"] doubleValue], gh = [g[@"h"] doubleValue];
        CGPathRef p = [LMDVectorIcon newPathFromString:g[@"d"]];
        if (!p) return;
        CGContextSaveGState(ctx);
        CGContextTranslateCTM(ctx, 24 - 0.2 * gw, (13 - gh) / 2);
        // Clear a 2px stroke around the glyph (BlendMode.Clear), then draw it.
        CGContextSetBlendMode(ctx, kCGBlendModeClear);
        CGContextSetLineWidth(ctx, 2);
        CGContextAddPath(ctx, p);
        CGContextStrokePath(ctx);
        CGContextSetBlendMode(ctx, kCGBlendModeNormal);
        CGContextAddPath(ctx, p);
        CGContextSetFillColorWithColor(ctx, attrColor.CGColor);
        CGContextFillPath(ctx);
        CGContextRestoreGState(ctx);
        if (p) CGPathRelease(p);
    } else {
        CGPathRef p = [LMDVectorIcon newPathFromString:kCap];
        if (!p) return;
        CGContextSaveGState(ctx);
        CGContextTranslateCTM(ctx, 25, (13 - 6.03) / 2);
        CGContextAddPath(ctx, p);
        CGContextSetFillColorWithColor(ctx, frameColor.CGColor);
        CGContextFillPath(ctx);
        CGContextRestoreGState(ctx);
        if (p) CGPathRelease(p);
    }
}

@end
