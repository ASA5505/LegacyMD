// SPDX-License-Identifier: GPL-3.0-only
#import "Launcher.h"
#import "LMDTheme.h"
#import <objc/runtime.h>
@interface NSObject (LMDHomeHook)
- (id)icon;
- (void)purgeCachedImages;
- (BOOL)isUILocked;
- (void)updateImageAnimated:(BOOL)animated;
- (void)_clearCachedImages;
@end

static NSHashTable *nativeImages, *previews, *folderBackgrounds;
static NSDictionary *lastHome;

static UIImage *Replacement(id view) {
    [nativeImages addObject:view];
    return LMDIconReplacement([view icon],NULL);
}
static UIImage *ClockReplacement(id view) {
    [nativeImages addObject:view];
    BOOL hands = YES;
    UIImage *image = LMDIconReplacement([view icon],&hands);
    const char *names[] = {"_seconds","_minutes","_hours","_blackDot","_redDot"};
    for (NSUInteger i=0;i<sizeof(names)/sizeof(names[0]);i++) {
        Ivar field = class_getInstanceVariable([view class],names[i]);
        id layer = field && ivar_getTypeEncoding(field)[0]=='@' ? object_getIvar(view,field) : nil;
        if ([layer isKindOfClass:CALayer.class]) [(CALayer *)layer setHidden:!hands];
    }
    return image;
}
static void RefreshNativeImages(void) {
    NSDictionary *home = [LMDTheme options][@"home"];
    BOOL changed = ![lastHome[@"pack"] isEqual:home[@"pack"]] ||
                   ![lastHome[@"themedIcons"] isEqual:home[@"themedIcons"]] ||
                   ![lastHome[@"overrides"] isEqual:home[@"overrides"]];
    lastHome = home;
    if (!changed) return;
    [UIView performWithoutAnimation:^{
        LMDRefreshDocks();
        for (UIView *view in folderBackgrounds.allObjects) LMDLayoutFolder(view,NO);
        for (id view in previews.allObjects) {
            LMDLayoutFolder(view,YES);
            if (![view respondsToSelector:@selector(icon)] ||
                ![view respondsToSelector:@selector(updateImageAnimated:)]) continue;
            id folder = [view icon];
            if ([folder respondsToSelector:@selector(purgeCachedImages)]) {
                [folder purgeCachedImages];
                [view updateImageAnimated:NO];
            }
        }
        for (id view in nativeImages.allObjects) {
            if (![view icon]) continue;
            if ([view respondsToSelector:@selector(_clearCachedImages)]) [view _clearCachedImages];
            if ([view respondsToSelector:@selector(updateImageAnimated:)]) [view updateImageAnimated:NO];
        }
    }];
}
%group NativeIcons
%hook SBIconImageView
- (id)contentsImage {
    UIImage *themed = Replacement(self);
    if (themed) return themed;
    UIImage *original = %orig;
    return LMDGlassFallback([(id)self icon],original);
}
- (id)_generateSquareContentsImage {
    // Let SpringBoard supply its unmasked transition image for unsupported
    // apps. The icon shader is only needed on the resting icon.
    return Replacement(self) ?: %orig;
}
%end
%end

%group FolderIcons
%hook SBIcon
- (id)gridCellImage {
    UIImage *native = %orig;
    if (![native isKindOfClass:UIImage.class] || !native.CGImage ||
        native.size.width <= 0 || native.size.height <= 0) return native;
    UIImage *image = LMDIconReplacement(self,NULL) ?: LMDGlassFallback(self,native);
    if (native == image || CGSizeEqualToSize(image.size,native.size)) return image;
    UIGraphicsBeginImageContextWithOptions(native.size,NO,native.scale);
    [image drawInRect:(CGRect){CGPointZero,native.size}];
    UIImage *cell = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return cell ?: native;
}
%end
%hook SBFolderIconImageView
- (void)layoutSubviews {
    %orig;
    [previews addObject:self];
    LMDLayoutFolder((UIView *)self,YES);
}
%end
%hook SBFolderBackgroundView
- (void)layoutSubviews {
    %orig;
    [folderBackgrounds addObject:self];
    LMDLayoutFolder((UIView *)self,NO);
}
%end
%end

%group GlassDock
%hook SBDockView
- (void)layoutSubviews {
    %orig;
    LMDLayoutDock((UIView *)self);
}
%end
%hook SBIconView
- (void)layoutSubviews {
    %orig;
    LMDUpdateDockLabel((UIView *)self);
}
%end
%end

%group NativeClock
%hook SBClockApplicationIconImageView
- (id)contentsImage { return ClockReplacement(self) ?: %orig; }
- (id)_generateSquareContentsImage { return ClockReplacement(self) ?: %orig; }
%end
%end

%group Home
%hook SBIconLabelImageParameters
- (UIFont *)font {
    UIFont *font = %orig;
    return font ? [LMDTheme roundedFont:font.pointSize semibold:NO] : font;
}
%end
%hook SBRootFolderView
- (void)_layoutSubviews {
    %orig;
    LMDHomeLayout((UIView *)self);
}
%end
%hook SBLockScreenManager
- (void)_setUILocked:(BOOL)locked {
    BOOL wasLocked = [(id)self isUILocked];
    %orig;
    if (locked) { LMDStopLaunch(); LMDCancelDrag(); LMDCloseDrawer(); }
    else if (wasLocked && ![(id)self isUILocked]) {
        [UIView performWithoutAnimation:^{ LMDHomeReady(); }];
        LMDHomeReveal();
    }
}
%end
%hook SBIconController
- (void)handleHomeButtonTap {
    LMDStopLaunch();
    if (LMDCancelDrag()) return;
    if (LMDCloseDrawer()) LMDHomeReveal(); else %orig;
}
%end
%end

%group AppMotion
%hook SBUIAnimationZoomUpAppFromHome
- (void)animateZoomWithCompletion:(id)completion {
    %orig;
    LMDAnimateApp(self, YES);
}
- (void)cleanupZoom {
    %orig;
    LMDFinishApp(self);
}
%end
%hook SBUIAnimationZoomDownAppToHome
- (void)animateZoomWithCompletion:(id)completion {
    %orig;
    LMDAnimateApp(self, NO);
}
- (void)cleanupZoom {
    %orig;
    LMDFinishApp(self);
}
%end
%end

static BOOL SupportsMotion(Class cls, SEL app) {
    return cls && class_getInstanceVariable(cls,"_viewToAnimate") &&
        class_getInstanceMethod(cls,app) && class_getInstanceMethod(cls,@selector(animationDuration)) &&
        class_getInstanceMethod(cls,@selector(animateZoomWithCompletion:)) &&
        class_getInstanceMethod(cls,@selector(cleanupZoom));
}
%ctor {
    @autoreleasepool {
        if (![NSBundle.mainBundle.bundleIdentifier isEqual:@"com.apple.springboard"] ||
            ![UIDevice.currentDevice.systemVersion isEqual:@"8.4.1"] ||
            [NSFileManager.defaultManager fileExistsAtPath:[LMDStateDirectory stringByAppendingPathComponent:@"DISABLE"]]) return;
        Class root = NSClassFromString(@"SBRootFolderView");
        Class icon = NSClassFromString(@"SBIconImageView");
        Class controller = NSClassFromString(@"SBIconController");
        // Native icon art is independent of the optional replacement launcher.
        if (class_getInstanceMethod(icon,@selector(icon)) &&
            class_getInstanceMethod(icon,@selector(contentsImage)) &&
            class_getInstanceMethod(icon,@selector(_generateSquareContentsImage))) {
            nativeImages = [NSHashTable weakObjectsHashTable];
            lastHome = [LMDTheme options][@"home"];
            %init(NativeIcons);
            if (class_getInstanceMethod(NSClassFromString(@"SBIcon"),@selector(gridCellImage)) &&
                NSClassFromString(@"SBFolderIconImageView") && NSClassFromString(@"SBFolderBackgroundView")) {
                previews = [NSHashTable weakObjectsHashTable];
                folderBackgrounds = [NSHashTable weakObjectsHashTable];
                %init(FolderIcons);
            }
            if (NSClassFromString(@"SBDockView") && NSClassFromString(@"SBIconView")) {
                %init(GlassDock);
            }
            Class clock = NSClassFromString(@"SBClockApplicationIconImageView");
            if (clock && class_getInstanceMethod(clock,@selector(icon))) {
                %init(NativeClock);
            }
            [NSNotificationCenter.defaultCenter addObserverForName:LMDThemeDidChangeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
                RefreshNativeImages();
            }];
            [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidFinishLaunchingNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
                dispatch_async(dispatch_get_main_queue(), ^{ LMDRefreshHomeCatalog(); });
            }];
        }
        if (![[LMDTheme options][@"modules"][@"springboard"] boolValue]) return;
        if (!class_getInstanceMethod(root,@selector(_layoutSubviews)) ||
            !class_getInstanceMethod(controller,@selector(_launchIcon:))) return;
        %init(Home);
        if (SupportsMotion(NSClassFromString(@"SBUIAnimationZoomUpAppFromHome"),@selector(activatingApp)) &&
            SupportsMotion(NSClassFromString(@"SBUIAnimationZoomDownAppToHome"),@selector(deactivatingApp))) {
            %init(AppMotion);
        }
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidFinishLaunchingNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            LMDHomeReady();
        }];
    }
}
