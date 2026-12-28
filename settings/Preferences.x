// SPDX-License-Identifier: GPL-3.0-only
#import "LMDControls.h"
#import <objc/runtime.h>

#import "MaterialInk.h"
#import "AppSurfaces.h"

static BOOL preferences;
static UIColor *accent, *ink, *muted;

static void ReadPalette(void) {
    UIColor *bg = [LMDTheme color:@"surface_container"];
    accent = LMDReadableInk([LMDTheme color:@"primary"],bg);
    ink = LMDReadableInk([LMDTheme color:@"on_surface"],bg);
    muted = LMDReadableInk([LMDTheme color:@"on_surface_variant"],bg);
}
static id Part(id owner,const char *name) {
    if (!owner) return nil;
    Ivar field = class_getInstanceVariable([owner class],name);
    return field && ivar_getTypeEncoding(field)[0]=='@' ? object_getIvar(owner,field) : nil;
}
static void Tint(UIView *view,UIColor *color) {
    if (view && color && ![view.tintColor isEqual:color]) view.tintColor = color;
}
static char detailKey, runsKey;
static BOOL PaintRuns(UILabel *label) {
    NSAttributedString *value = label.attributedText;
    NSArray *previous = objc_getAssociatedObject(label,&runsKey);
    BOOL reused = previous && [value isEqualToAttributedString:previous.lastObject];
    if (reused) value = previous.firstObject;
    else if (previous) objc_setAssociatedObject(label,&runsKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (!value.length) return NO;
    NSRange full = NSMakeRange(0,value.length), run;
    [value attribute:NSForegroundColorAttributeName atIndex:0 longestEffectiveRange:&run inRange:full];
    if (run.length==full.length) return NO;
    UIColor *surface = LMDLocalSurface(label);
    NSMutableAttributedString *output = [value mutableCopy];
    [value enumerateAttributesInRange:full options:0 usingBlock:^(NSDictionary *attrs, NSRange range, BOOL *stop) {
        UIColor *fg = attrs[NSForegroundColorAttributeName] ?: label.textColor;
        UIColor *bg = attrs[NSBackgroundColorAttributeName];
        if (![fg isKindOfClass:UIColor.class]) return;
        if (![bg isKindOfClass:UIColor.class] || CGColorGetAlpha(bg.CGColor)<0.9) bg=surface;
        UIColor *next = LMDReadableInk(fg,bg);
        if (![next isEqual:fg]) [output addAttribute:NSForegroundColorAttributeName value:next range:range];
    }];
    if (![output isEqualToAttributedString:label.attributedText]) {
        label.attributedText=output;
        objc_setAssociatedObject(label,&runsKey,@[[value copy],[output copy]],OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return YES;
}
static void PaintLabel(UILabel *label,UIColor *normal) {
    LMDInheritSurface(label);
    if (label.highlighted && label.highlightedTextColor) {
        UIColor *highlight = LMDReadableInk(label.highlightedTextColor,LMDLocalSurface(label));
        if (![highlight isEqual:label.highlightedTextColor]) label.highlightedTextColor = highlight;
        return;
    }
    if (objc_getAssociatedObject(label,&detailKey)) normal = muted;
    if (PaintRuns(label)) return;
    UIColor *color = LMDAutoInk(label,label.textColor,normal,label.enabled);
    if (color && ![label.textColor isEqual:color]) label.textColor = color;
}
static void PaintButton(UIButton *button) {
    if (button.currentBackgroundImage) return;
    Tint(button,LMDPageInk(button,@"primary"));
    UIColor *title = [button titleColorForState:UIControlStateNormal];
    UIColor *color = LMDAutoInk(button,title,button.buttonType==UIButtonTypeSystem ? accent : ink,YES);
    if (color && ![title isEqual:color]) [button setTitleColor:color forState:UIControlStateNormal];
}
static void PaintField(UITextField *field) {
    if (field.borderStyle==UITextBorderStyleNone && !field.background) LMDInheritSurface(field);
    else LMDAdaptSurface(field,@"surface_container_high");
    Tint(field,LMDPageInk(field,@"primary"));
    UIColor *text = LMDAutoInk(field,field.textColor,ink,field.enabled);
    if (text && ![text isEqual:field.textColor]) field.textColor = text;
    UIColor *hint = LMDPageInk(field,@"on_surface_variant");
    field.keyboardAppearance = [LMDTheme dark] ? UIKeyboardAppearanceDark : UIKeyboardAppearanceLight;
    if (field.placeholder.length && (!field.attributedPlaceholder.length || ![[field.attributedPlaceholder attribute:NSForegroundColorAttributeName atIndex:0 effectiveRange:NULL] isEqual:hint])) {
        NSMutableAttributedString *value = [field.attributedPlaceholder mutableCopy] ?: [[NSMutableAttributedString alloc] initWithString:field.placeholder];
        [value addAttribute:NSForegroundColorAttributeName value:hint range:NSMakeRange(0,value.length)];
        field.attributedPlaceholder = value;
    }
}
static void AdaptPage(UIView *view, BOOL inherited, UIColor *normal);
static void PaintContents(UIView *view, UIColor *color) {
    for (UIView *child in view.subviews) AdaptPage(child,YES,color);
}
static BOOL IsList(UIView *view) {
    if (LMDProtectedView(view)) return NO;
    if (preferences) return YES;
    NSString *name = NSStringFromClass(view.class);
    return ![name containsString:@"Transcript"] && ![name containsString:@"Balloon"] &&
        ![name containsString:@"Alert"] && ![name containsString:@"ActionSheet"] &&
        ![name containsString:@"Keypad"] && ![name containsString:@"Picker"];
}
static void PaintTable(UITableView *table) {
    if (!IsList(table)) return;
    UIColor *surface = [LMDTheme color:@"surface"];
    if (preferences) {
        if (![table.backgroundColor isEqual:surface]) table.backgroundColor = surface;
    }
    else LMDAdaptSurface(table,@"surface");
    LMDAdaptSurface(table.backgroundView,@"surface");
    if (![table.separatorColor isEqual:[LMDTheme color:@"outline_variant"]])
        table.separatorColor = [LMDTheme color:@"outline_variant"];
    Tint(table,accent);
    if (![table.sectionIndexColor isEqual:accent]) table.sectionIndexColor = accent;
    table.indicatorStyle = [LMDTheme dark] ? UIScrollViewIndicatorStyleWhite : UIScrollViewIndicatorStyleBlack;
}
static char checkViewKey;
static void PaintCheck(UIImageView *view) {
    if (![view isKindOfClass:UIImageView.class]) return;
    objc_setAssociatedObject(view,&checkViewKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    UIImage *normal = LMDCheckImage(view.image,accent);
    if (view.image != normal) view.image = normal;
    UIImage *highlight = LMDCheckImage(view.highlightedImage,accent);
    if (view.highlightedImage != highlight) view.highlightedImage = highlight;
}
static void PaintAccessories(UITableViewCell *cell) {
    Tint(cell,accent);
    UIView *accessory = Part(cell,"_accessoryView");
    if ([accessory isKindOfClass:UIView.class]) {
        Tint(accessory,accent);
        if (cell.accessoryType == UITableViewCellAccessoryCheckmark) {
            if ([accessory isKindOfClass:UIButton.class]) {
                UIButton *button = (id)accessory;
                UIImage *image = [button imageForState:UIControlStateNormal];
                UIImage *painted = LMDCheckImage(image,accent);
                if (painted != image) [button setImage:painted forState:UIControlStateNormal];
                UIImage *background = [button backgroundImageForState:UIControlStateNormal];
                UIImage *colored = LMDCheckImage(background,accent);
                if (colored != background) [button setBackgroundImage:colored forState:UIControlStateNormal];
                for (UIView *part in button.subviews)
                    if ([part isKindOfClass:UIImageView.class]) PaintCheck((id)part);
            } else PaintCheck((id)accessory);
        } else LMDTintGlyph((id)accessory,muted,NO);
    }
    if (cell.accessoryView && cell.accessoryView!=accessory) Tint(cell.accessoryView,accent);
    if (!preferences) return;
    PaintCheck(Part(cell,"_checkedImageView"));
    // APTableCell and CheckableTableCell also put a leading check directly
    // inside the content view, separate from the trailing info button.
    BOOL network = [cell isKindOfClass:NSClassFromString(@"APTableCell")] ||
                   [cell isKindOfClass:NSClassFromString(@"CheckableTableCell")];
    if (network) for (UIView *child in cell.contentView.subviews) {
        if (![child isKindOfClass:UIImageView.class]) continue;
        CGSize size = child.bounds.size;
        if (size.width>=12 && size.width<=16 && size.height>=10 && size.height<=16 &&
            (CGRectGetMinX(child.frame)<36 || child==Part(cell,"_imageView"))) PaintCheck((id)child);
    }
}
static void PaintNetwork(UITableViewCell *cell) {
    PaintAccessories(cell);
    LMDTintGlyph(Part(cell,"_barsView"),ink,YES);
    LMDTintGlyph(Part(cell,"_lockView"),muted,YES);
    LMDTintGlyph(Part(cell,"_hotspotIndicatorView"),muted,YES);
    LMDTintGlyph(Part(cell,"_hotspotBatteryLifeView"),muted,YES);
    for (const char **name = (const char *[]){"_hotspotSignal1View","_hotspotSignal2View","_hotspotSignal3View","_hotspotSignal4View","_hotspotSignal5View",NULL}; *name; name++)
        LMDTintGlyph(Part(cell,*name),ink,YES);
    UIActivityIndicatorView *spinner = Part(cell,"_spinnerView");
    if ([spinner isKindOfClass:UIActivityIndicatorView.class]) spinner.color = accent;
}
static void PaintCell(UITableViewCell *cell) {
    if (!IsList(cell)) return;
    UIColor *surface = [LMDTheme color:@"surface_container"];
    if (preferences) {
        if (![cell.backgroundColor isEqual:surface]) cell.backgroundColor = surface;
        LMDAdaptSurface(cell.backgroundView,@"surface_container");
    } else {
        LMDInheritSurface(cell);
        LMDInheritSurface(cell.backgroundView);
    }
    LMDInheritSurface(cell.contentView);
    LMDAdaptSurface(cell.selectedBackgroundView,@"secondary_container");
    UILabel *detail = Part(cell,"_detailTextLabel");
    if ([detail isKindOfClass:UILabel.class] && !objc_getAssociatedObject(detail,&detailKey))
        objc_setAssociatedObject(detail,&detailKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    PaintContents(cell.contentView,ink);
    UILabel *title = Part(cell,"_textLabel");
    if ([title isKindOfClass:UILabel.class] && title.font.pointSize > 0 && title.font.pointSize <= 20) {
        UIFont *font = [LMDTheme roundedFont:title.font.pointSize semibold:NO];
        if (![title.font isEqual:font]) title.font = font;
    }
    if ([detail isKindOfClass:UILabel.class] && ![detail isDescendantOfView:cell.contentView]) PaintLabel(detail,muted);
    if (preferences && [cell isKindOfClass:NSClassFromString(@"APTableCell")]) PaintNetwork(cell);
    else PaintAccessories(cell);
}
static void PaintHeader(UITableViewHeaderFooterView *header) {
    if (!IsList(header)) return;
    LMDInheritSurface(header.contentView);
    LMDAdaptSurface(header.backgroundView,@"surface");
    PaintContents(header.contentView,muted);
}

static void PaintBar(UINavigationBar *bar) {
    if (LMDProtectedView(bar)) return;
    UIBarStyle style = [LMDTheme dark] ? UIBarStyleBlack : UIBarStyleDefault;
    if (bar.barStyle != style) bar.barStyle = style;
    if (![bar.barTintColor isEqual:[LMDTheme color:@"surface"]]) bar.barTintColor = [LMDTheme color:@"surface"];
    Tint(bar,accent);
    NSMutableDictionary *attributes = [bar.titleTextAttributes mutableCopy] ?: [NSMutableDictionary dictionary];
    attributes[NSForegroundColorAttributeName] = ink;
    attributes[NSFontAttributeName] = [LMDTheme roundedFont:17 semibold:YES];
    if (![attributes isEqual:bar.titleTextAttributes]) bar.titleTextAttributes = attributes;
}

// Keep the original switch as the sole touch, accessibility and target/action owner.
static char switchKey;
static void UpdateSwitch(UISwitch *control, BOOL animated) {
    LMDMaterialSwitch *face = objc_getAssociatedObject(control, &switchKey);
    if (!face) {
        face = [LMDMaterialSwitch new];
        face.userInteractionEnabled = NO;
        face.isAccessibilityElement = NO;
        face.accessibilityElementsHidden = YES;
        objc_setAssociatedObject(control, &switchKey, face, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [control addSubview:face];
        [control addTarget:control action:@selector(lmdValueChanged:) forControlEvents:UIControlEventValueChanged];
        animated = NO;
    }
    for (UIView *part in control.subviews) {
        if (part != face) part.layer.opacity = 0.011f;
    }
    face.frame = control.bounds;
    face.enabled = control.enabled;
    face.highlighted = control.tracking || control.highlighted;
    if (face.on != control.on) {
        [face layoutIfNeeded];
        face.on = control.on;
        [UIView animateWithDuration:animated ? [LMDTheme duration:0.18] : 0
                         animations:^{ [face layoutIfNeeded]; }];
    }
}

// Keep UIKit's slider tracking and actions. Draw the shared expressive track
// at the native thumb centers so the visible value matches the system value.
static char sliderKey;
static void UpdateSlider(UISlider *slider) {
    LMDSliderTrack *face = objc_getAssociatedObject(slider,&sliderKey);
    if (!face) {
        face = [LMDSliderTrack new];
        face.isAccessibilityElement = NO; face.accessibilityElementsHidden = YES;
        objc_setAssociatedObject(slider,&sliderKey,face,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [slider addSubview:face];
        [slider addTarget:slider action:@selector(lmdSliderChanged:) forControlEvents:UIControlEventValueChanged];
    }
    for (UIView *part in slider.subviews) if (part != face) part.layer.opacity = 0.011f;
    CGRect nativeTrack = [slider trackRectForBounds:slider.bounds];
    CGRect minimum = [slider thumbRectForBounds:slider.bounds trackRect:nativeTrack value:slider.minimumValue];
    CGRect maximum = [slider thumbRectForBounds:slider.bounds trackRect:nativeTrack value:slider.maximumValue];
    CGFloat left = CGRectGetMidX(minimum)-8, right = CGRectGetMidX(maximum)+8;
    CGFloat height = MAX(44,slider.bounds.size.height);
    face.frame = CGRectMake(left,CGRectGetMidY(slider.bounds)-height/2,MAX(0,right-left),height);
    CGFloat range = slider.maximumValue-slider.minimumValue;
    face.fraction = range>0 ? (slider.value-slider.minimumValue)/range : 0;
    face.pressed = slider.tracking || slider.highlighted;
    face.alpha = slider.enabled ? 1 : 0.38;
    [face layoutIfNeeded];
}

static void PaintTools(UIView *view) {
    if (LMDProtectedView(view)) return;
    UIColor *surface = [LMDTheme color:@"surface_container"];
    UIBarStyle style = [LMDTheme dark] ? UIBarStyleBlack : UIBarStyleDefault;
    Tint(view,accent);
    if ([view isKindOfClass:UITabBar.class]) {
        UITabBar *bar = (id)view;
        if (bar.barStyle != style) bar.barStyle = style;
        if (![bar.barTintColor isEqual:surface]) bar.barTintColor = surface;
        for (UITabBarItem *item in bar.items) {
            for (NSNumber *state in @[@(UIControlStateNormal),@(UIControlStateSelected)]) {
                UIColor *color = state.integerValue ? accent : muted;
                NSDictionary *attrs = [item titleTextAttributesForState:state.integerValue];
                if (![attrs[NSForegroundColorAttributeName] isEqual:color])
                    [item setTitleTextAttributes:@{NSForegroundColorAttributeName:color, NSFontAttributeName:[LMDTheme roundedFont:10 semibold:YES]} forState:state.integerValue];
            }
        }
    } else if ([view isKindOfClass:UIToolbar.class]) {
        UIToolbar *bar = (id)view;
        if (bar.barStyle!=style) bar.barStyle = style;
        if (![bar.barTintColor isEqual:surface]) bar.barTintColor = surface;
    } else if ([view isKindOfClass:UISearchBar.class]) {
        UISearchBar *bar = (id)view;
        if (bar.barStyle!=style) bar.barStyle = style;
        if (![bar.barTintColor isEqual:surface]) bar.barTintColor = surface;
        UITextField *field = Part(bar,"_searchField");
        if ([field isKindOfClass:UITextField.class]) {
            if (![field.backgroundColor isEqual:[LMDTheme color:@"surface_container_high"]])
                field.backgroundColor = [LMDTheme color:@"surface_container_high"];
            PaintField(field);
            field.layer.cornerRadius = MIN(field.bounds.size.height/2,24);
            field.clipsToBounds = YES;
            LMDTintGlyph((id)field.leftView,muted,NO);
        }
    }
}

%group Network
%hook APTableCell
- (void)layoutSubviews { %orig; PaintNetwork((UITableViewCell *)self); }
- (void)updateImages { %orig; PaintNetwork((UITableViewCell *)self); }
%end
%hook CheckableTableCell
- (void)layoutSubviews { %orig; PaintAccessories((UITableViewCell *)self); }
- (void)setChecked:(BOOL)value { %orig; PaintAccessories((UITableViewCell *)self); }
%end
%hook APNetworksGroupHeader
- (void)layoutSubviews {
    %orig;
    UIView *header = (UIView *)self;
    header.backgroundColor = [LMDTheme color:@"surface"];
    PaintContents(header,muted);
    UIActivityIndicatorView *spinner = Part(header,"_spinner");
    if ([spinner isKindOfClass:UIActivityIndicatorView.class]) spinner.color = accent;
}
%end
%end

// AirPortSettings is loaded on demand, after Preferences starts.
static void InstallNetwork(void) {
    static BOOL installed;
    if (installed) return;
    Class cell = NSClassFromString(@"APTableCell");
    Class header = NSClassFromString(@"APNetworksGroupHeader");
    if (!cell || !header || !NSClassFromString(@"CheckableTableCell") || !class_getInstanceMethod(cell,@selector(updateImages))) return;
    installed = YES;
    %init(Network);
}

%group PreferenceCells
%hook UIImageView
- (void)setImage:(UIImage *)image {
    if (objc_getAssociatedObject(self,&checkViewKey)) image = LMDCheckImage(image,accent);
    %orig(image);
}
%end
%hook PSTableCell
- (UIImage *)_checkmarkImage:(BOOL)selected {
    UIImage *image = %orig;
    return LMDCheckImage(image,accent);
}
- (void)setChecked:(BOOL)checked {
    %orig;
    PaintAccessories((UITableViewCell *)self);
}
%end
%end

// Adapt standard UIKit pages. Leave custom drawing, media, web content and
// branded backgrounds to the app. A window tint also covers new controls
// created after the page first appears.
static void AdaptPage(UIView *view, BOOL inherited, UIColor *normal) {
    if (!view || LMDProtectedNode(view) || [view isKindOfClass:UITableView.class] ||
        [view isKindOfClass:UINavigationBar.class] || [view isKindOfClass:UITabBar.class] ||
        [view isKindOfClass:UIToolbar.class] || [view isKindOfClass:UISearchBar.class]) return;
    BOOL eligible = inherited || LMDNativeApp() || view.superview != nil;
    if ([view isKindOfClass:UIImageView.class]) {
        UIImageView *image = (id)view;
        if (eligible && !LMDIsCheckImage(image.image) &&
            (preferences || image.image.renderingMode==UIImageRenderingModeAlwaysTemplate))
            LMDTintGlyph(image,LMDPageInk(image,@"on_surface_variant"),NO);
        return;
    }
    if ([view isKindOfClass:UILabel.class]) {
        if (eligible) PaintLabel((id)view,normal);
        return;
    }
    if ([view isKindOfClass:UIButton.class]) {
        if (eligible) PaintButton((id)view);
        return;
    }
    if ([view isKindOfClass:UITextField.class]) {
        if (eligible) PaintField((id)view);
        return;
    }
    if ([view isKindOfClass:UIControl.class]) return;
    if ([view isKindOfClass:UITextView.class]) {
        UITextView *text = (id)view;
        if (text.allowsEditingTextAttributes) return;
        if (inherited) LMDInheritSurface(text);
        else LMDAdaptSurface(text,@"surface");
        if (eligible || LMDAppSurfaceColor(text.backgroundColor)) {
            UIColor *color = LMDAutoInk(text,text.textColor,normal,YES);
            if (color && ![text.textColor isEqual:color]) text.textColor = color;
            Tint(text,LMDPageInk(text,@"primary"));
        }
        return;
    }
    BOOL card = [view isKindOfClass:UICollectionViewCell.class] || [view.superview isKindOfClass:UICollectionViewCell.class];
    BOOL container = card || view.subviews.count || [view isKindOfClass:UIScrollView.class];
    if (container && !view.layer.contents) {
        if (inherited || card) LMDInheritSurface(view);
        else LMDAdaptSurface(view,@"surface");
    }
    BOOL themed = inherited || CGColorGetAlpha(view.backgroundColor.CGColor ?: UIColor.clearColor.CGColor)>0.05;
    for (UIView *child in view.subviews) AdaptPage(child,themed,normal);
}
static BOOL AdaptNativePage(void) {
    NSString *bundle = NSBundle.mainBundle.bundleIdentifier;
    return ![@[@"com.apple.camera",@"com.apple.mobileslideshow",@"com.apple.Maps",
               @"com.apple.weather",@"com.apple.compass",@"com.apple.calculator"] containsObject:bundle];
}
static BOOL AppWindow(UIWindow *window) {
    return window && window.windowLevel==UIWindowLevelNormal && window.rootViewController &&
           ![NSStringFromClass(window.class) containsString:@"TextEffects"];
}
static void AdaptWindow(UIWindow *window) {
    if (!AppWindow(window)) return;
    LMDWindowAccent(window,accent);
    if (!preferences && AdaptNativePage()) AdaptPage(window.rootViewController.view,NO,ink);
}
%group Pages
%hook UICollectionViewCell
- (void)layoutSubviews {
    %orig;
    if (AdaptNativePage() && !LMDProtectedView(self)) AdaptPage(self,YES,ink);
}
%end
%hook UIViewController
- (void)viewDidLayoutSubviews {
    %orig;
    if (!preferences && self.isViewLoaded && ![self isKindOfClass:UINavigationController.class] &&
        ![self isKindOfClass:UITabBarController.class] && AdaptNativePage() && AppWindow(self.view.window) && !LMDProtectedView(self.view)) AdaptPage(self.view,NO,ink);
}
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    if (!self.isViewLoaded || !AppWindow(self.view.window)) return;
    LMDWindowAccent(self.view.window,accent);
    if (!preferences && AdaptNativePage() && !LMDProtectedView(self.view)) AdaptPage(self.view,NO,ink);
}
%end
%hook UIWindow
- (void)makeKeyAndVisible {
    %orig;
    AdaptWindow(self);
}
%end
%end

// Preferences uses both application and controller-driven status bar styling.
static UIStatusBarStyle PreferencesStyle(void) {
    return [LMDTheme dark] ? UIStatusBarStyleLightContent : UIStatusBarStyleDefault;
}
static void RefreshPreferencesStyle(void) {
    UIApplication *app = UIApplication.sharedApplication;
    [app.keyWindow.rootViewController setNeedsStatusBarAppearanceUpdate];
    if (app.statusBarStyle != PreferencesStyle()) [app setStatusBarStyle:PreferencesStyle() animated:NO];
}
%group StockPreferencesBar
%hook UIApplication
- (void)setStatusBarStyle:(UIStatusBarStyle)style animated:(BOOL)animated {
    %orig(PreferencesStyle(),animated);
}
%end
%hook UINavigationController
- (UIStatusBarStyle)preferredStatusBarStyle { return PreferencesStyle(); }
%end
%hook UIViewController
- (UIStatusBarStyle)preferredStatusBarStyle { return PreferencesStyle(); }
%end
%end

%group Settings
%hook UISearchBar
- (void)layoutSubviews { %orig; PaintTools(self); }
%end
%hook UIToolbar
- (void)layoutSubviews { %orig; PaintTools(self); }
%end
%hook UITabBar
- (void)layoutSubviews { %orig; PaintTools(self); }
%end
%hook UISegmentedControl
- (void)layoutSubviews { %orig; Tint(self,accent); }
%end

%hook UISlider
- (void)layoutSubviews { %orig; UpdateSlider(self); }
- (void)setValue:(float)value animated:(BOOL)animated { %orig; if (self.window) UpdateSlider(self); }
- (void)setValue:(float)value { %orig; if (self.window) UpdateSlider(self); }
- (void)setHighlighted:(BOOL)highlighted { %orig; if (self.window) UpdateSlider(self); }
- (void)setEnabled:(BOOL)enabled { %orig; if (self.window) UpdateSlider(self); }
%new
- (void)lmdSliderChanged:(UISlider *)sender { UpdateSlider(sender); }
%end
%hook UISwitch
- (void)layoutSubviews {
    %orig;
    UpdateSwitch(self, NO);
}
%new
- (void)lmdValueChanged:(UISwitch *)sender {
    UpdateSwitch(sender, YES);
}
- (void)setOn:(BOOL)value animated:(BOOL)animated {
    %orig;
    if (self.window) UpdateSwitch(self, animated);
}
- (void)setOn:(BOOL)value {
    %orig;
    if (self.window) UpdateSwitch(self, NO);
}
- (void)setHighlighted:(BOOL)highlighted {
    %orig;
    LMDMaterialSwitch *face = objc_getAssociatedObject(self, &switchKey);
    face.highlighted = highlighted;
}
%end

%hook UITableView
- (void)layoutSubviews {
    %orig;
    PaintTable(self);
}
%end
%hook UITableViewCell
- (void)layoutSubviews {
    %orig;
    PaintCell(self);
}
%end
%hook UITableViewHeaderFooterView
- (void)layoutSubviews {
    %orig;
    PaintHeader(self);
}
%end
%hook UINavigationBar
- (void)layoutSubviews {
    %orig;
    PaintBar(self);
}
%end
%end

static void Refresh(UIView *view) {
    if (LMDProtectedView(view)) return;
    if ([view isKindOfClass:UITableView.class]) PaintTable((UITableView *)view);
    if ([view isKindOfClass:UITableViewCell.class]) PaintCell((UITableViewCell *)view);
    if ([view isKindOfClass:UITableViewHeaderFooterView.class]) PaintHeader((UITableViewHeaderFooterView *)view);
    if ([view isKindOfClass:UINavigationBar.class]) PaintBar((UINavigationBar *)view);
    if ([view isKindOfClass:UIToolbar.class] || [view isKindOfClass:UITabBar.class] || [view isKindOfClass:UISearchBar.class]) PaintTools(view);
    if ([view isKindOfClass:UISegmentedControl.class]) Tint(view,accent);
    if ([view isKindOfClass:UISlider.class] || [view isKindOfClass:UISwitch.class] ||
        [view isKindOfClass:NSClassFromString(@"APNetworksGroupHeader")]) [view setNeedsLayout];
    for (UIView *child in view.subviews) Refresh(child);
}

// Filza 4.x exposes its own palette, including custom file-browser views.
// Use the native theme before it constructs rows, bars and masked images.
static UIColor *FilzaMaskColor(UIColor *color) {
    CGFloat r,g,b,a;
    if ([color getRed:&r green:&g blue:&b alpha:&a] && b>0.65 && b>r+0.25 && b>g+0.12)
        return [[LMDTheme color:@"primary"] colorWithAlphaComponent:a];
    return color;
}

static void FilzaTintBarItems(NSArray *items, UIColor *color) {
    for (UIBarButtonItem *item in items) {
        if (![item.tintColor isEqual:color]) item.tintColor = color;
        UIImage *image = item.image;
        if (image.renderingMode==UIImageRenderingModeAlwaysOriginal && LMDIsMonochromeGlyph(image))
            item.image = [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        if ([item.customView isKindOfClass:UIButton.class]) {
            UIButton *button = (id)item.customView;
            Tint(button,color);
            LMDTintGlyph(button.imageView,color,NO);
        }
    }
}

%group Filza
%hook ThemeManager
- (UIImage *)imageWithName:(NSString *)name withMaskColor:(UIColor *)color cache:(BOOL)cache {
    return %orig(name,FilzaMaskColor(color),cache);
}
- (UIImage *)imageWithName:(NSString *)name withMaskColor:(UIColor *)color {
    return %orig(name,FilzaMaskColor(color));
}
- (UIColor *)background { return [LMDTheme color:@"surface"]; }
- (UIColor *)secondaryColor { return [LMDTheme color:@"on_surface_variant"]; }
- (UIColor *)text { return [LMDTheme color:@"on_surface"]; }
- (UIColor *)bar { return [LMDTheme color:@"primary"]; }
- (UIColor *)header { return [LMDTheme color:@"surface"]; }
- (UIColor *)lightGray { return [LMDTheme color:@"on_surface_variant"]; }
- (UIColor *)gray { return [LMDTheme color:@"on_surface_variant"]; }
- (UIColor *)darkGray { return [LMDTheme color:@"on_surface"]; }
- (UIColor *)systemColor { return [LMDTheme color:@"primary"]; }
- (UIColor *)highlight { return [LMDTheme color:@"secondary_container"]; }
- (UIColor *)selected { return [LMDTheme color:@"secondary_container"]; }
- (UIColor *)thumbnailBorderColor { return [LMDTheme color:@"outline_variant"]; }
- (UIColor *)barBackground { return [LMDTheme color:@"surface"]; }
- (UIColor *)separatorColor { return [LMDTheme color:@"outline_variant"]; }
- (UIColor *)toolbarSeparatorColor { return [LMDTheme color:@"outline_variant"]; }
- (UIColor *)highlight_selected { return [LMDTheme color:@"secondary_container"]; }
- (UIStatusBarStyle)statusBarStyle { return [LMDTheme dark] ? UIStatusBarStyleLightContent : UIStatusBarStyleDefault; }
- (UIBarStyle)barStyle { return [LMDTheme dark] ? UIBarStyleBlack : UIBarStyleDefault; }
- (BOOL)translucent { return NO; }
- (BOOL)isBlackTheme { return [LMDTheme dark]; }
%end
%hook UIWindow
- (void)makeKeyAndVisible {
    if (self.windowLevel==UIWindowLevelNormal) Tint(self,[LMDTheme color:@"primary"]);
    %orig;
    if (self.windowLevel==UIWindowLevelNormal) Tint(self,[LMDTheme color:@"primary"]);
}
%end
%hook UINavigationBar
- (void)layoutSubviews {
    %orig;
    UIColor *color = [LMDTheme color:@"primary"];
    Tint(self,color);
    FilzaTintBarItems(self.topItem.leftBarButtonItems,color);
    FilzaTintBarItems(self.topItem.rightBarButtonItems,color);
    if (self.backItem.backBarButtonItem) FilzaTintBarItems(@[self.backItem.backBarButtonItem],color);
}
%end
%hook UIToolbar
- (void)layoutSubviews {
    %orig;
    UIColor *color = [LMDTheme color:@"primary"];
    Tint(self,color);
    FilzaTintBarItems(self.items,color);
}
%end
%hook UITabBar
- (void)layoutSubviews {
    %orig;
    Tint(self,[LMDTheme color:@"primary"]);
}
%end
%hook TGMainView
- (void)viewDidLoad {
    %orig;
    UIViewController *controller = (id)self;
    Tint(controller.view,[LMDTheme color:@"primary"]);
}
- (void)viewWillAppear:(BOOL)animated {
    %orig;
    UIViewController *controller = (id)self;
    Tint(controller.view,[LMDTheme color:@"primary"]);
}
%end
%hook TGFileSystemListViewController
- (void)viewDidLoad {
    %orig;
    UIViewController *controller = (id)self;
    controller.view.backgroundColor = [LMDTheme color:@"surface"];
    controller.view.tintColor = [LMDTheme color:@"primary"];
}
- (void)viewWillAppear:(BOOL)animated {
    %orig;
    UIViewController *controller = (id)self;
    controller.view.backgroundColor = [LMDTheme color:@"surface"];
    controller.view.tintColor = [LMDTheme color:@"primary"];
    UINavigationBar *bar = controller.navigationController.navigationBar;
    PaintBar(bar);
    bar.translucent = NO;
}
%end
%end

%ctor {
    @autoreleasepool {
        NSBundle *bundle = NSBundle.mainBundle;
        if (![bundle.bundlePath hasSuffix:@".app"] || !bundle.bundleIdentifier.length ||
            [bundle.bundleIdentifier isEqual:@"com.apple.springboard"]) return;
        preferences = [bundle.bundleIdentifier isEqual:@"com.apple.Preferences"];
        if (![UIDevice.currentDevice.systemVersion isEqual:@"8.4.1"]) return;
        if ([NSFileManager.defaultManager fileExistsAtPath:[LMDStateDirectory stringByAppendingPathComponent:@"DISABLE"]]) return;
        [LMDTheme start];
        if (!preferences && ![[LMDTheme options][@"modules"][@"apps"] boolValue]) return;
        ReadPalette();
        if ([bundle.bundleIdentifier isEqual:@"com.tigisoftware.Filza"] ||
            [bundle.bundleIdentifier.lowercaseString isEqual:@"com.tigisoftware.filza"]) {
            if (NSClassFromString(@"ThemeManager") && NSClassFromString(@"TGFileSystemListViewController")) {
                %init(Filza);
                return;
            }
        }
        %init(Settings);
        %init(Pages);
        if (preferences) {
            if (![[LMDTheme options][@"modules"][@"statusBar"] boolValue]) {
                %init(StockPreferencesBar);
                [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil
                    queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note){ RefreshPreferencesStyle(); }];
            }
            Class prefCell = NSClassFromString(@"PSTableCell");
            if (class_getInstanceMethod(prefCell,@selector(setChecked:)) &&
                class_getInstanceMethod(prefCell,@selector(_checkmarkImage:))) {
                %init(PreferenceCells);
            }
            InstallNetwork();
            [NSNotificationCenter.defaultCenter addObserverForName:NSBundleDidLoadNotification object:nil
                queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) { InstallNetwork(); }];
        }
        [NSNotificationCenter.defaultCenter addObserverForName:LMDThemeDidChangeNotification object:nil
            queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *notification) {
                if (![LMDTheme appearanceChanged:notification]) return;
                ReadPalette();
                if (preferences && ![[LMDTheme options][@"modules"][@"statusBar"] boolValue]) RefreshPreferencesStyle();
                for (UIWindow *window in UIApplication.sharedApplication.windows) {
                    if (!AppWindow(window)) continue;
                    AdaptWindow(window);
                    Refresh(window);
                }
            }];
    }
}
