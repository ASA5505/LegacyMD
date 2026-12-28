// SPDX-License-Identifier: GPL-3.0-only
#import <UIKit/UIKit.h>
BOOL LMDNavigationEnabled(void);
BOOL LMDBeginNavigation(id controller, CGPoint point);
void LMDMoveNavigation(CGPoint point);
void LMDEndNavigation(CGPoint point, CGPoint velocity, BOOL cancelled);
void LMDResetNavigation(void);
