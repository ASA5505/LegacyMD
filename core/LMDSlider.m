// SPDX-License-Identifier: GPL-3.0-only
// Measurements: https://m3.material.io/components/sliders/specs
#import "LMDControls.h"

static CGFloat Clamp(CGFloat value, CGFloat low, CGFloat high) {
    return MIN(high,MAX(low,value));
}

// The outer end is rounded, the end toward the handle uses the smaller radius.
static UIBezierPath *TrackPath(CGRect r, CGFloat left, CGFloat right) {
    if (CGRectIsEmpty(r)) return [UIBezierPath bezierPath];
    left = MIN(left,MIN(r.size.height/2,r.size.width/2));
    right = MIN(right,MIN(r.size.height/2,r.size.width/2));
    CGFloat x = CGRectGetMinX(r), y = CGRectGetMinY(r), maxX = CGRectGetMaxX(r), maxY = CGRectGetMaxY(r);
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(x+left,y)];
    [path addLineToPoint:CGPointMake(maxX-right,y)];
    [path addQuadCurveToPoint:CGPointMake(maxX,y+right) controlPoint:CGPointMake(maxX,y)];
    [path addLineToPoint:CGPointMake(maxX,maxY-right)];
    [path addQuadCurveToPoint:CGPointMake(maxX-right,maxY) controlPoint:CGPointMake(maxX,maxY)];
    [path addLineToPoint:CGPointMake(x+left,maxY)];
    [path addQuadCurveToPoint:CGPointMake(x,maxY-left) controlPoint:CGPointMake(x,maxY)];
    [path addLineToPoint:CGPointMake(x,y+left)];
    [path addQuadCurveToPoint:CGPointMake(x+left,y) controlPoint:CGPointMake(x,y)];
    [path closePath];
    return path;
}

@implementation LMDSliderTrack {
    CAShapeLayer *_active, *_inactive, *_activeStops, *_inactiveStops;
    CALayer *_handle;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.userInteractionEnabled = NO; self.opaque = NO;
        _active = [CAShapeLayer layer]; _inactive = [CAShapeLayer layer];
        _activeStops = [CAShapeLayer layer]; _inactiveStops = [CAShapeLayer layer];
        _handle = [CALayer layer];
        for (CALayer *layer in @[_active,_inactive,_activeStops,_inactiveStops,_handle]) [self.layer addSublayer:layer];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(themeChanged:) name:LMDThemeDidChangeNotification object:nil];
        [self themeChanged:nil];
    }
    return self;
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (void)themeChanged:(NSNotification *)notification {
    if (notification && ![LMDTheme appearanceChanged:notification]) return;
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    _active.fillColor = [LMDTheme color:@"primary"].CGColor;
    _inactive.fillColor = [LMDTheme color:@"secondary_container"].CGColor;
    _activeStops.fillColor = [LMDTheme color:@"on_primary"].CGColor;
    _inactiveStops.fillColor = [LMDTheme color:@"on_secondary_container"].CGColor;
    _handle.backgroundColor = [LMDTheme color:@"primary"].CGColor;
    [CATransaction commit];
}
- (void)setFraction:(CGFloat)fraction {
    fraction = Clamp(fraction,0,1);
    if (_fraction == fraction) return;
    _fraction = fraction; [self setNeedsLayout];
}
- (void)setPressed:(BOOL)pressed { if (_pressed == pressed) return; _pressed = pressed; [self setNeedsLayout]; }
- (void)setMedium:(BOOL)medium { if (_medium == medium) return; _medium = medium; [self setNeedsLayout]; }
- (void)setSteps:(NSUInteger)steps { if (_steps == steps) return; _steps = MIN(steps,20); [self setNeedsLayout]; }
- (CGFloat)travelInset { return 8; }
- (CGFloat)fractionAtX:(CGFloat)x {
    CGFloat inset = [self travelInset];
    return Clamp((x-inset)/MAX(1,self.bounds.size.width-2*inset),0,1);
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width, height = self.bounds.size.height;
    CGFloat inset = [self travelInset], trackHeight = MIN(height,self.medium ? 40 : 16);
    CGFloat handleHeight = MIN(height,self.medium ? 52 : 44);
    CGFloat handleWidth = self.pressed ? 2 : 4;
    CGFloat center = inset + MAX(0,width-2*inset)*self.fraction;
    CGFloat y = (height-trackHeight)/2, gap = 6+handleWidth/2;
    CGFloat start = MIN(width,center+gap), end = MAX(0,center-gap);
    _activeFrame = CGRectMake(0,y,end,trackHeight);
    _inactiveFrame = CGRectMake(start,y,MAX(0,width-start),trackHeight);
    CGFloat corner = self.medium ? 12 : 8;

    [CATransaction begin]; [CATransaction setDisableActions:YES];
    for (CAShapeLayer *layer in @[_active,_inactive,_activeStops,_inactiveStops]) layer.frame = self.bounds;
    _active.path = TrackPath(_activeFrame,corner,2).CGPath;
    _inactive.path = TrackPath(_inactiveFrame,2,corner).CGPath;
    _handle.frame = CGRectMake(center-handleWidth/2,(height-handleHeight)/2,handleWidth,handleHeight);
    _handle.cornerRadius = handleWidth/2;
    UIBezierPath *activeStops = [UIBezierPath bezierPath], *inactiveStops = [UIBezierPath bezierPath];
    NSUInteger count = self.steps ?: 1;
    for (NSUInteger i=0;i<=count;i++) {
        if (!self.steps && i!=count) continue;
        CGFloat x = inset+(width-2*inset)*i/count;
        CGRect dot = CGRectMake(x-2,height/2-2,4,4);
        if (CGRectContainsRect(_activeFrame,dot)) [activeStops appendPath:[UIBezierPath bezierPathWithOvalInRect:dot]];
        else if (CGRectContainsRect(_inactiveFrame,dot)) [inactiveStops appendPath:[UIBezierPath bezierPathWithOvalInRect:dot]];
    }
    _activeStops.path = activeStops.CGPath;
    _inactiveStops.path = inactiveStops.CGPath;
    [CATransaction commit];
}
@end

@implementation LMDSlider {
    LMDSliderTrack *_track;
    float _startValue;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _maximumValue = 1; _continuous = YES;
        _track = [LMDSliderTrack new]; [self addSubview:_track];
        self.isAccessibilityElement = YES; self.accessibilityTraits = UIAccessibilityTraitAdjustable;
        [self updateValue];
    }
    return self;
}
- (void)layoutSubviews { [super layoutSubviews]; _track.frame = self.bounds; [_track setNeedsLayout]; }
- (CGSize)intrinsicContentSize { return CGSizeMake(UIViewNoIntrinsicMetric,48); }
- (void)setMinimumValue:(float)value { _minimumValue = value; if (_maximumValue < value) _maximumValue = value; self.value = _value; [self updateSteps]; }
- (void)setMaximumValue:(float)value { _maximumValue = value; if (_minimumValue > value) _minimumValue = value; self.value = _value; [self updateSteps]; }
- (void)setStepValue:(float)value { _stepValue = MAX(0,value); self.value = _value; [self updateSteps]; }
- (void)updateSteps {
    CGFloat count = _stepValue > 0 ? round((_maximumValue-_minimumValue)/_stepValue) : 0;
    _track.steps = count <= 20 ? count : 0;
}
- (void)setValue:(float)value {
    if (_stepValue > 0) value = _minimumValue + roundf((value-_minimumValue)/_stepValue)*_stepValue;
    _value = Clamp(value,_minimumValue,_maximumValue); [self updateValue];
}
- (void)setValue:(float)value animated:(BOOL)animated {
    // Layer paths update atomically, including accessibility adjustments.
    self.value = value;
}
- (void)updateValue {
    CGFloat range = _maximumValue-_minimumValue;
    _track.fraction = range > 0 ? (_value-_minimumValue)/range : 0;
    self.accessibilityValue = [NSString stringWithFormat:@"%g",_value];
}
- (void)setEnabled:(BOOL)enabled { [super setEnabled:enabled]; _track.alpha = enabled ? 1 : 0.38; }
- (void)updateTouch:(UITouch *)touch {
    CGFloat fraction = [_track fractionAtX:[touch locationInView:_track].x];
    float previous = self.value;
    self.value = self.minimumValue + fraction*(self.maximumValue-self.minimumValue);
    if (self.continuous && previous != self.value) [self sendActionsForControlEvents:UIControlEventValueChanged];
}
- (BOOL)beginTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    if (!self.enabled) return NO;
    _startValue = self.value; _track.pressed = YES; [self updateTouch:touch]; return YES;
}
- (BOOL)continueTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    [self updateTouch:touch]; return YES;
}
- (void)endTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    if (touch) [self updateTouch:touch];
    _track.pressed = NO;
    if (!self.continuous && _startValue != self.value) [self sendActionsForControlEvents:UIControlEventValueChanged];
}
- (void)cancelTrackingWithEvent:(UIEvent *)event {
    _track.pressed = NO;
    if (!self.continuous) self.value = _startValue;
}
- (void)accessibilityIncrement { [self adjust:1]; }
- (void)accessibilityDecrement { [self adjust:-1]; }
- (void)adjust:(NSInteger)direction {
    if (!self.enabled) return;
    float previous = self.value;
    self.value += direction*(self.stepValue > 0 ? self.stepValue : (self.maximumValue-self.minimumValue)/10);
    if (previous != self.value) [self sendActionsForControlEvents:UIControlEventValueChanged];
}
@end
