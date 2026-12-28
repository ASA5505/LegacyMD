// SPDX-License-Identifier: GPL-3.0-only
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>

// Main-thread handoff between the gesture overlay, Home and Recents.
extern BOOL LMDNavigationTransition;
extern NSString *const LMDThemeDidChangeNotification;
extern NSString *const LMDStateDirectory;
extern NSString *const LMDResourceDirectory;

// Settings are schema-versioned. Only recognized keys are writable.
NSDictionary *LMDDefaultOptions(void);
NSDictionary *LMDDefaultStatusOptions(void);
NSArray *LMDStockStatusKeys(void);
NSDictionary *LMDDefaultStockStatusOptions(void);
NSDictionary *LMDReadOptions(void);
void LMDPublishAppearance(NSDictionary *settings);
BOOL LMDWriteOptions(NSDictionary *changes);
BOOL LMDResetOptions(void);
BOOL LMDModuleEnabled(NSString *module);
NSArray *LMDStyles(void);
NSArray *LMDModules(void);

@interface LMDTheme : NSObject
// Call on the main thread. Observers receive a local notification on that thread.
+ (void)start;
+ (NSDictionary *)options;
+ (NSDictionary *)palette;
+ (BOOL)appearanceChanged:(NSNotification *)notification;
+ (NSDictionary *)paletteForOptions:(NSDictionary *)settings;
+ (UIColor *)color:(NSString *)role;
+ (BOOL)dark;
+ (UIFont *)font:(CGFloat)size semibold:(BOOL)semibold;
+ (UIFont *)roundedFont:(CGFloat)size semibold:(BOOL)semibold;
+ (CGFloat)radius:(CGFloat)expressive;
+ (CGFloat)spacing;
+ (CGFloat)touchTarget;
+ (NSTimeInterval)duration:(NSTimeInterval)base;
+ (CAMediaTimingFunction *)standardTiming;
@end
NSString *LMDGoogleIconName(NSString *bundle);
NSArray *LMDHomePacks(void);
NSString *LMDPackDirectory(NSString *pack);
UIImage *LMDPackImage(NSString *folder, NSString *name);
UIImage *LMDSystemIconMask(void);
UIImage *LMDClockFace(NSString *folder);
BOOL LMDGlassEnabled(void);
UIImage *LMDGlassIconMask(void);
