// SPDX-License-Identifier: GPL-3.0-only
#import <UIKit/UIKit.h>
BOOL LMDNativeApp(void);
BOOL LMDProtectedView(UIView *view);
BOOL LMDNeutralColor(UIColor *color);
UIColor *LMDLocalSurface(UIView *view);
UIColor *LMDPageInk(UIView *view, NSString *role);
void LMDAdaptSurface(UIView *view, NSString *role);
BOOL LMDAppAccent(UIColor *color);
BOOL LMDAppSurfaceColor(UIColor *color);
BOOL LMDProtectedNode(UIView *view);
UIColor *LMDAutoInk(UIView *view, UIColor *current, UIColor *normal, BOOL enabled);
void LMDWindowAccent(UIWindow *window, UIColor *accent);
void LMDInheritSurface(UIView *view);
