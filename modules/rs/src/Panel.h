// SPDX-License-Identifier: GPL-3.0-only
#import <UIKit/UIKit.h>
@interface LRSPanel : UIView
+ (void)prepareBackground;
- (instancetype)initWithController:(UIViewController *)controller sourceLayout:(id)sourceLayout;
@property(nonatomic, readonly, getter=isClosing) BOOL closing;
- (void)animateOpening;
- (void)animateClosing;
- (void)prepareForDismissal;
@end
BOOL LRSEnabled(void);
void LRSStatus(NSString *status);
