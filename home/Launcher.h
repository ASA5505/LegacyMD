// SPDX-License-Identifier: GPL-3.0-only
#import <UIKit/UIKit.h>
UIImage *LMDMaskedIcon(UIImage *source);
UIImage *LMDIconReplacement(id icon, BOOL *nativeHands);
void LMDRefreshHomeCatalog(void);
UIImage *LMDHomeSymbol(NSString *name);
void LMDHomeReady(void);
void LMDHomeLayout(UIView *root);
BOOL LMDCloseDrawer(void);
void LMDHomeEnter(UIView *view, CGFloat lift, CGFloat scale, NSTimeInterval delay);
void LMDHomeReveal(void);
void LMDLaunchReveal(UIView *source, NSString *bundle);
CGRect LMDHomeTarget(NSString *bundle);
void LMDAnimateApp(id transition, BOOL opening);
void LMDFinishApp(id transition);
void LMDStopLaunch(void);
BOOL LMDCancelDrag(void);
UIImage *LMDGlassFallback(id icon, UIImage *source);
void LMDLayoutDock(UIView *dock);
void LMDRefreshDocks(void);
void LMDUpdateDockLabel(UIView *iconView);
void LMDLayoutFolder(UIView *view, BOOL preview);
