// SPDX-License-Identifier: GPL-3.0-only
#import "LMDTheme.h"

@interface LMDButton : UIButton
@property(nonatomic) BOOL tonal;
@end
@interface LMDCard : UIView
@end
@interface LMDListRow : UIView
@property(nonatomic, readonly) UILabel *titleLabel;
@property(nonatomic, strong) UIView *accessoryView;
@end
@interface LMDMaterialSwitch : UIControl
@property(nonatomic, copy) NSDictionary *palette;
@property(nonatomic, getter=isOn) BOOL on;
@end
// Shared M3 Expressive track. The owner supplies the touch/value behavior.
@interface LMDSliderTrack : UIView
@property(nonatomic) CGFloat fraction;
@property(nonatomic) BOOL pressed;
@property(nonatomic) BOOL medium;
@property(nonatomic) NSUInteger steps;
@property(nonatomic, readonly) CGRect activeFrame;
@property(nonatomic, readonly) CGRect inactiveFrame;
- (CGFloat)fractionAtX:(CGFloat)x;
@end
@interface LMDSlider : UIControl
@property(nonatomic) float minimumValue;
@property(nonatomic) float maximumValue;
@property(nonatomic) float value;
@property(nonatomic) float stepValue;
@property(nonatomic, getter=isContinuous) BOOL continuous;
- (void)setValue:(float)value animated:(BOOL)animated;
@end
@interface LMDProgress : UIProgressView
@end
@interface LMDDialog : UIViewController
@property(nonatomic,copy) NSString *cancelTitle;
@property(nonatomic,copy) NSString *confirmTitle;
+ (instancetype)dialogWithTitle:(NSString *)title message:(NSString *)message confirmation:(void (^)(void))confirmation;
@end
