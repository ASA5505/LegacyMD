// SPDX-License-Identifier: GPL-3.0-only
#import "LMDTheme.h"

@interface LMDRecentsBackground : UIView
- (void)applySwitcherStyle:(NSDictionary *)style;
- (void)applyStyle:(NSDictionary *)style;
+ (UIColor *)colorForStyle:(NSDictionary *)style;
@end
