// SPDX-License-Identifier: GPL-3.0-only
#import <UIKit/UIKit.h>
@interface LMDClockView : UIView
- (void)resetFormats;
- (void)display:(NSDate *)date style:(NSDictionary *)style compact:(BOOL)compact screenSize:(CGSize)size;
@end
