// SPDX-License-Identifier: GPL-3.0-only
#import "Launcher.h"
#import "LMDControls.h"
#import <objc/runtime.h>
#import <objc/message.h>

@interface NSObject (LMDHomeNative)
+ (id)sharedInstance;
- (NSString *)applicationBundleID;
- (NSString *)displayNameForLocation:(int)location;
- (UIImage *)getStandardIconImageForLocation:(int)location;
- (id)model;
- (id)visibleIconIdentifiers;
- (id)leafIconForIdentifier:(NSString *)identifier;
- (void)_launchIcon:(id)icon;
- (id)application;
- (void)activateApplicationAnimated:(id)application;
- (BOOL)launchEnabled;
- (BOOL)isEditing;
- (BOOL)isUILocked;
- (BOOL)isTransitioning;
- (BOOL)isVisible;
- (void)presentAnimated:(BOOL)animated;
- (BOOL)hasOpenFolder;
- (UIView *)dockView;
- (id)_rootFolderController;
- (UIView *)contentView;
@end

static id Shared(NSString *name) {
    Class cls = NSClassFromString(name);
    return [cls respondsToSelector:@selector(sharedInstance)] ? [cls sharedInstance] : nil;
}
static UIView *ViewField(id obj,const char *name) {
    Ivar field = class_getInstanceVariable([obj class],name);
    id view = field && ivar_getTypeEncoding(field)[0]=='@' ? object_getIvar(obj,field) : nil;
    return [view isKindOfClass:UIView.class] ? view : nil;
}
static NSDictionary *HomeOptions(void) { return [LMDTheme options][@"home"]; }

UIImage *LMDHomeSymbol(NSString *name) {
    static NSCache *cache;
    if (!cache) { cache = [NSCache new]; cache.countLimit = 64; }
    UIImage *image = [cache objectForKey:name];
    if (!image) {
        NSString *file = [LMDResourceDirectory stringByAppendingPathComponent:
            [NSString stringWithFormat:@"home/icons/%@.png",name]];
        UIImage *source = [UIImage imageWithContentsOfFile:file];
        if (source.CGImage) image = [[UIImage imageWithCGImage:source.CGImage scale:4 orientation:UIImageOrientationUp] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        if (image) [cache setObject:image forKey:name];
    }
    return image;
}

static NSString *LineageName(NSString *bundle) {
    static NSDictionary *names;
    if (!names) names = @{
        @"com.apple.mobilephone":@"Dialer", @"com.apple.MobileSMS":@"Messaging",
        @"com.apple.camera":@"Camera2", @"com.apple.mobileslideshow":@"Gallery2",
        @"com.apple.Preferences":@"Settings", @"com.apple.mobilecal":@"Etar",
        @"com.apple.mobiletimer":@"DeskClock", @"com.apple.mobilesafari":@"Jelly",
        @"com.apple.Music":@"Eleven", @"com.apple.mobileipod":@"Eleven",
        @"com.apple.MobileAddressBook":@"Contacts", @"com.apple.calculator":@"ExactCalculator",
        @"com.apple.VoiceMemos":@"Recorder", @"com.apple.DocumentsApp":@"DocumentsUI",
        @"com.google.chrome.ios":@"Jelly", @"com.google.GooglePhotos":@"Gallery2"
    };
    return names[bundle ?: @""];
}

// A nil result leaves SpringBoard's original image and caching untouched.
// A clock image view supplies nativeHands because it already draws live hands.
UIImage *LMDIconReplacement(id icon, BOOL *nativeHands) {
    if (nativeHands) *nativeHands = YES;
    if (![icon respondsToSelector:@selector(applicationBundleID)]) return nil;
    NSString *bundle = [icon applicationBundleID];
    if (!bundle.length) return nil;
    NSDictionary *options = HomeOptions();
    NSString *override = options[@"overrides"][bundle];
    if ([override isEqual:@"original"]) return nil;
    NSString *folder = nil, *name = nil;
    if (override) {
        NSArray *parts = [override componentsSeparatedByString:@":"];
        folder = parts.count == 1 ? @"google" : parts.firstObject;
        if (![@[@"google",@"ios18",@"ios27",@"lineage"] containsObject:folder]) return nil;
        name = parts.lastObject;
    } else if ([options[@"themedIcons"] boolValue]) {
        folder = LMDPackDirectory(options[@"pack"]);
        name = [folder isEqual:@"google"] ? LMDGoogleIconName(bundle) :
               [folder isEqual:@"lineage"] ? LineageName(bundle) : bundle;
    }
    if (nativeHands && [name isEqual:@"com.apple.mobiletimer"] &&
        ([folder isEqual:@"ios18"] || [folder isEqual:@"ios27"])) return LMDClockFace(folder);
    UIImage *result = LMDPackImage(folder,name);
    if (result && nativeHands) *nativeHands = NO;
    return result;
}
static BOOL IsTimeIcon(id icon) {
    NSString *bundle = [icon applicationBundleID];
    NSString *custom = HomeOptions()[@"overrides"][bundle];
    if (custom) bundle = [custom componentsSeparatedByString:@":"].lastObject;
    return [bundle isEqual:@"com.apple.mobiletimer"] || [bundle isEqual:@"com.apple.mobilecal"];
}
static UIImage *AppArt(id icon) {
    UIImage *themed = LMDIconReplacement(icon,NULL);
    if (themed) return themed;
    UIImage *native = [icon respondsToSelector:@selector(getStandardIconImageForLocation:)] ? [icon getStandardIconImageForLocation:0] : nil;
    return LMDGlassEnabled() ? LMDGlassFallback(icon,native) : LMDMaskedIcon(native);
}
static NSString *IconName(id icon) {
    NSString *name = [icon respondsToSelector:@selector(displayNameForLocation:)] ? [icon displayNameForLocation:0] : nil;
    return name.length ? name : [icon applicationBundleID];
}
static NSArray *InstalledIcons(BOOL sorted) {
    id controller = Shared(@"SBIconController");
    id model = [controller respondsToSelector:@selector(model)] ? [controller model] : nil;
    if (![model respondsToSelector:@selector(visibleIconIdentifiers)] || ![model respondsToSelector:@selector(leafIconForIdentifier:)]) return @[];
    NSMutableArray *icons = [NSMutableArray array];
    for (NSString *identifier in [model visibleIconIdentifiers]) {
        if (![identifier isKindOfClass:NSString.class]) continue;
        id icon = [model leafIconForIdentifier:identifier];
        if ([icon respondsToSelector:@selector(applicationBundleID)] && [[icon applicationBundleID] length] &&
            (![icon respondsToSelector:@selector(launchEnabled)] || [icon launchEnabled])) [icons addObject:icon];
    }
    // Keep Settings independent of private app enumeration APIs. Never filter its catalog.
    NSMutableDictionary *catalog = [NSMutableDictionary dictionary];
    NSSet *hidden = [NSSet setWithArray:HomeOptions()[@"hidden"]];
    NSMutableArray *visible = [NSMutableArray array];
    for (id icon in icons) {
        NSString *bundle = [icon applicationBundleID];
        catalog[bundle] = IconName(icon);
        if (![hidden containsObject:bundle]) [visible addObject:icon];
    }
    static NSDictionary *lastCatalog;
    if (catalog.count && ![lastCatalog isEqual:catalog]) {
        NSString *path = [LMDStateDirectory stringByAppendingPathComponent:@"HomeApps.plist"];
        if ([catalog writeToFile:path atomically:YES]) {
            [NSFileManager.defaultManager setAttributes:@{NSFilePosixPermissions:@0600} ofItemAtPath:path error:NULL];
            lastCatalog = [catalog copy];
        }
    }
    if (sorted) [visible sortUsingComparator:^NSComparisonResult(id a,id b) {
        return [catalog[[a applicationBundleID]] localizedCaseInsensitiveCompare:catalog[[b applicationBundleID]]];
    }];
    return visible;
}

void LMDRefreshHomeCatalog(void) { InstalledIcons(NO); }

// Let a drag cancel the immediate press highlight and scroll the grid.
@interface LMDHomeList : UIScrollView
@end
@implementation LMDHomeList
- (BOOL)touchesShouldCancelInContentView:(UIView *)view { return YES; }
@end

static void LaunchIcon(id icon, UIView *image) {
    id lock = Shared(@"SBLockScreenManager");
    if (![lock respondsToSelector:@selector(isUILocked)] || [lock isUILocked] ||
        ([icon respondsToSelector:@selector(launchEnabled)] && ![icon launchEnabled])) return;
    id ui = Shared(@"SBUIController");
    id app = [icon respondsToSelector:@selector(application)] ? [icon application] : nil;
    [image.layer removeAnimationForKey:@"lmd.enter"];
    LMDLaunchReveal(image, [icon applicationBundleID]);
    // Start the app on this touch-up, without waiting for the visual feedback.
    if (app && [ui respondsToSelector:@selector(activateApplicationAnimated:)]) {
        [ui activateApplicationAnimated:app];
    } else {
        id controller = Shared(@"SBIconController");
        if ([controller respondsToSelector:@selector(_launchIcon:)]) [controller _launchIcon:icon];
    }
}

@interface LMDHomeSurface : UIView
@property(nonatomic,weak) UIView *owner;
- (CGRect)targetForBundle:(NSString *)bundle;
- (void)apps;
- (void)reveal;
- (BOOL)cancelDrag;
- (void)trackDrag:(UILongPressGestureRecognizer *)gesture icon:(id)icon art:(UIImage *)art fromList:(BOOL)fromList;
@end

static __weak LMDHomeSurface *currentSurface;
BOOL LMDCancelDrag(void) { return [currentSurface cancelDrag]; }
static void EnableDrag(UIView *view, id target) {
    UILongPressGestureRecognizer *hold = [[UILongPressGestureRecognizer alloc] initWithTarget:target action:@selector(dragIcon:)];
    hold.minimumPressDuration = 0.36;
    [view addGestureRecognizer:hold];
}

@interface LMDHomeDrawer : UIView <UITextFieldDelegate, UIGestureRecognizerDelegate>
@property(nonatomic) CGFloat releaseSpeed;
- (void)focusSearch;
- (void)refreshTimeIcons;
@end
static __weak LMDHomeDrawer *openDrawer;

@implementation LMDHomeDrawer {
    NSArray *_icons, *_filtered;
    UITextField *_search;
    UIScrollView *_list;
    UILabel *_empty;
    UIView *_searchSurface, *_handle;
    UIPanGestureRecognizer *_pull;
    NSMutableArray *_cells;
    CGFloat _keyboard;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [LMDTheme color:@"surface"];
        _handle = [UIView new]; _handle.layer.cornerRadius = 2;
        _handle.backgroundColor = [[LMDTheme color:@"on_surface_variant"] colorWithAlphaComponent:0.55];
        [self addSubview:_handle];
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
        self.accessibilityViewIsModal = YES;
        _icons = InstalledIcons(YES); _cells = [NSMutableArray array];
        _searchSurface = [UIView new]; _searchSurface.backgroundColor = [LMDTheme color:@"surface_container_high"]; _searchSurface.layer.cornerRadius = 24;
        [self addSubview:_searchSurface];
        UIImageView *glyph = [[UIImageView alloc] initWithImage:LMDHomeSymbol(@"search")];
        glyph.tintColor = [LMDTheme color:@"on_surface_variant"]; glyph.frame = CGRectMake(13,13,22,22); [_searchSurface addSubview:glyph];
        _search = [UITextField new]; _search.font = [LMDTheme roundedFont:16 semibold:NO]; _search.textColor = [LMDTheme color:@"on_surface"];
        BOOL ru = [NSLocale.preferredLanguages.firstObject hasPrefix:@"ru"];
        _search.attributedPlaceholder = [[NSAttributedString alloc] initWithString:(ru ? @"Поиск приложений" : @"Search apps") attributes:@{NSForegroundColorAttributeName:[LMDTheme color:@"on_surface_variant"]}];
        _search.returnKeyType = UIReturnKeySearch; _search.clearButtonMode = UITextFieldViewModeWhileEditing; _search.delegate = self;
        _search.keyboardAppearance = [LMDTheme dark] ? UIKeyboardAppearanceDark : UIKeyboardAppearanceLight;
        [_search addTarget:self action:@selector(filter) forControlEvents:UIControlEventEditingChanged]; [_searchSurface addSubview:_search];
        _list = [LMDHomeList new]; _list.delaysContentTouches = NO; _list.alwaysBounceVertical = YES; _list.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
        [self addSubview:_list];
        _empty = [UILabel new]; _empty.text = ru ? @"Ничего не найдено" : @"No apps found"; _empty.textAlignment = NSTextAlignmentCenter; _empty.textColor = [LMDTheme color:@"on_surface_variant"];
        _empty.font = [LMDTheme roundedFont:16 semibold:NO]; [_list addSubview:_empty];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(keyboardChanged:) name:UIKeyboardWillChangeFrameNotification object:nil];
        _pull = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(pull:)];
        _pull.maximumNumberOfTouches = 1; _pull.delegate = self;
        [self addGestureRecognizer:_pull];
        [_list.panGestureRecognizer requireGestureRecognizerToFail:_pull];
        [self filter];
    }
    return self;
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gesture {
    if (gesture != _pull) return [super gestureRecognizerShouldBegin:gesture];
    CGPoint v = [_pull velocityInView:self.superview];
    BOOL header = [_pull locationInView:self].y < CGRectGetMinY(_list.frame);
    return openDrawer == self && v.y > fabs(v.x) && (header || _list.contentOffset.y <= 0.5);
}
- (void)pull:(UIPanGestureRecognizer *)gesture {
    if (openDrawer != self) return;
    CGFloat distance = MAX(0,[gesture translationInView:self.superview].y);
    CGFloat height = MAX(1,self.bounds.size.height);
    if (gesture.state == UIGestureRecognizerStateBegan) [self endEditing:YES];
    if (gesture.state == UIGestureRecognizerStateBegan || gesture.state == UIGestureRecognizerStateChanged) {
        CGFloat y = [LMDTheme duration:1] ? MIN(distance,height) : 0;
        self.transform = CGAffineTransformMakeTranslation(0,y);
        self.layer.cornerRadius = MIN(28,y*0.45);
        self.clipsToBounds = YES;
        return;
    }
    CGFloat velocity = [gesture velocityInView:self.superview].y;
    if (gesture.state == UIGestureRecognizerStateEnded && (distance > height*0.22 || (distance > 16 && velocity > 480))) {
        self.releaseSpeed = MAX(0,velocity);
        [self close];
    } else {
        [UIView animateWithDuration:[LMDTheme duration:0.24] delay:0 usingSpringWithDamping:0.88 initialSpringVelocity:0
            options:UIViewAnimationOptionBeginFromCurrentState|UIViewAnimationOptionAllowUserInteraction
            animations:^{ self.transform = CGAffineTransformIdentity; self.layer.cornerRadius = 0; } completion:nil];
    }
}
- (BOOL)accessibilityPerformEscape { [self close]; return YES; }
- (void)focusSearch { [_search becomeFirstResponder]; }
- (void)keyboardChanged:(NSNotification *)note {
    CGRect rect = [self convertRect:[note.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue] fromView:nil];
    _keyboard = MAX(0,self.bounds.size.height-CGRectGetMinY(rect)); [self setNeedsLayout];
}
- (void)filter {
    NSString *query = [_search.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSMutableArray *results = [NSMutableArray array];
    for (id icon in _icons) {
        if (!query.length || [IconName(icon) rangeOfString:query options:NSCaseInsensitiveSearch|NSDiacriticInsensitiveSearch].location != NSNotFound) [results addObject:icon];
    }
    _filtered = [results copy];
    for (UIView *cell in _cells) [cell removeFromSuperview]; [_cells removeAllObjects];
    for (NSUInteger i=0;i<_filtered.count;i++) {
        id icon = _filtered[i];
        UIControl *cell = [UIControl new]; cell.tag = i; cell.isAccessibilityElement = YES;
        cell.accessibilityLabel = IconName(icon); cell.accessibilityTraits = UIAccessibilityTraitButton;
        EnableDrag(cell,self);
        [cell addTarget:self action:@selector(press:) forControlEvents:UIControlEventTouchDown|UIControlEventTouchDragEnter];
        [cell addTarget:self action:@selector(releasePress:) forControlEvents:UIControlEventTouchCancel|UIControlEventTouchDragExit|UIControlEventTouchUpInside|UIControlEventTouchUpOutside];
        [cell addTarget:self action:@selector(launch:) forControlEvents:UIControlEventTouchUpInside];
        UIImageView *image = [[UIImageView alloc] initWithImage:AppArt(icon)]; image.tag = 100;
        image.userInteractionEnabled = NO; image.contentMode = UIViewContentModeScaleAspectFit; [cell addSubview:image];
        UILabel *label = [UILabel new]; label.tag = 101; label.text = IconName(icon); label.textAlignment = NSTextAlignmentCenter;
        label.font = [LMDTheme roundedFont:12 semibold:NO]; label.textColor = [LMDTheme color:@"on_surface"];
        label.adjustsFontSizeToFitWidth = YES; label.minimumScaleFactor = 0.86;
        label.lineBreakMode = NSLineBreakByTruncatingTail; [cell addSubview:label]; [_list addSubview:cell]; [_cells addObject:cell];
    }
    _empty.hidden = _filtered.count > 0;
    _list.contentOffset = CGPointZero; [self setNeedsLayout];
}
- (void)layoutSubviews {
    [super layoutSubviews]; CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    _handle.frame = CGRectMake(round((w-32)/2),26,32,4);
    _searchSurface.frame = CGRectMake(16,42,w-32,48); _search.frame = CGRectMake(46,0,w-94,48);
    _list.frame = CGRectMake(0,102,w,MAX(0,h-102-_keyboard));
    NSUInteger columns = 4;
    BOOL labels = [HomeOptions()[@"labels"] boolValue];
    CGFloat cellWidth = (w-8)/columns, cellHeight = labels ? 92 : 74;
    CGFloat iconSize = MIN(cellWidth-8,54)*([HomeOptions()[@"iconScale"] doubleValue] ?: 1);
    for (NSUInteger i=0;i<_cells.count;i++) {
        UIView *cell = _cells[i]; cell.frame = CGRectMake(4+(i%columns)*cellWidth,(i/columns)*cellHeight,cellWidth,cellHeight);
        [cell viewWithTag:100].frame = CGRectMake((cellWidth-iconSize)/2,4,iconSize,iconSize);
        [cell viewWithTag:101].hidden = !labels;
        [cell viewWithTag:101].frame = CGRectMake(1,iconSize+8,cellWidth-2,20);
    }
    _list.contentSize = CGSizeMake(w,MAX(_list.bounds.size.height,ceil((CGFloat)_cells.count/columns)*cellHeight+8));
    _empty.frame = CGRectMake(16,24,w-32,36);
}
- (BOOL)textFieldShouldReturn:(UITextField *)field { [field resignFirstResponder]; return YES; }
- (void)dragIcon:(UILongPressGestureRecognizer *)gesture {
    UIView *cell = gesture.view;
    UIImageView *image = (UIImageView *)[cell viewWithTag:100];
    id icon = cell.tag < _filtered.count ? _filtered[cell.tag] : nil;
    [currentSurface trackDrag:gesture icon:icon art:image.image fromList:YES];
}
- (void)press:(UIControl *)sender { [sender viewWithTag:100].alpha = 0.68; }
- (void)releasePress:(UIControl *)sender { [sender viewWithTag:100].alpha = 1; }
- (void)refreshTimeIcons {
    for (UIControl *cell in _cells) {
        if (cell.tag >= _filtered.count || !IsTimeIcon(_filtered[cell.tag])) continue;
        [(UIImageView *)[cell viewWithTag:100] setImage:AppArt(_filtered[cell.tag])];
    }
}
- (void)launch:(UIControl *)sender {
    if (sender.tag >= _filtered.count) return;
    LaunchIcon(_filtered[sender.tag], [sender viewWithTag:100]);
    LMDCloseDrawer();
}
- (void)close { if (LMDCloseDrawer()) LMDHomeReveal(); }
@end

BOOL LMDCloseDrawer(void) {
    LMDHomeDrawer *drawer = openDrawer;
    if (!drawer) return NO;
    openDrawer = nil;
    [drawer endEditing:YES];
    drawer.userInteractionEnabled = NO;
    CGFloat remaining = MAX(1,drawer.bounds.size.height-drawer.transform.ty);
    CGFloat fraction = remaining/MAX(1,drawer.bounds.size.height);
    CGFloat duration = MIN(.27,MAX(.10,.27*sqrt(fraction)));
    if (drawer.releaseSpeed>0) duration=MIN(duration,MAX(.10,remaining*2/drawer.releaseSpeed));
    [UIView animateWithDuration:[LMDTheme duration:duration] delay:0 usingSpringWithDamping:1
        initialSpringVelocity:MIN(10,drawer.releaseSpeed/remaining)
        options:UIViewAnimationOptionBeginFromCurrentState|UIViewAnimationOptionAllowUserInteraction animations:^{
        drawer.transform = CGAffineTransformMakeTranslation(0,drawer.bounds.size.height);
    } completion:^(BOOL done){ [drawer removeFromSuperview]; }];
    return YES;
}

@implementation LMDHomeSurface {
    UILabel *_clock, *_date;
    UIView *_widget;
    UIView *_drag;
    NSString *_dragBundle;
    NSUInteger _origin;
    NSDictionary *_lastOptions;
    NSInteger _iconMinute;
    NSDateFormatter *_timeFormat, *_dateFormat;
    NSArray *_favorites;
    NSMutableArray *_buttons;
    NSTimer *_timer;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = UIColor.clearColor;
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
        _clock = [UILabel new]; _clock.textAlignment = NSTextAlignmentCenter;
        _clock.adjustsFontSizeToFitWidth = YES;
        _clock.textColor = UIColor.whiteColor; _clock.shadowColor = [UIColor colorWithWhite:0 alpha:0.45]; _clock.shadowOffset = CGSizeMake(0,1);
        _date = [UILabel new]; _date.textAlignment = NSTextAlignmentCenter; _date.textColor = UIColor.whiteColor;
        _date.font = [LMDTheme roundedFont:12 semibold:NO]; _date.shadowColor = _clock.shadowColor; _date.shadowOffset = _clock.shadowOffset;
        _widget = [UIView new];
        [_widget addSubview:_clock]; [_widget addSubview:_date];
        [self addSubview:_widget];
        [_widget addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(editWidget:)]];
        [self reloadHome];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(optionsChanged:) name:LMDThemeDidChangeNotification object:nil];
        UISwipeGestureRecognizer *swipe = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(apps)];
        swipe.direction = UISwipeGestureRecognizerDirectionUp; [self addGestureRecognizer:swipe];
        UISwipeGestureRecognizer *down = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(showShade)];
        down.direction = UISwipeGestureRecognizerDirectionDown; [self addGestureRecognizer:down];
        self.accessibilityCustomActions = @[[[UIAccessibilityCustomAction alloc] initWithName:@"All applications" target:self selector:@selector(accessibilityApps)]];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(resetClock:) name:UIApplicationSignificantTimeChangeNotification object:nil];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(resetClock:) name:NSCurrentLocaleDidChangeNotification object:nil];
        [self refreshClock];
    }
    return self;
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (void)optionsChanged:(NSNotification *)note {
    if ([_lastOptions isEqual:HomeOptions()]) return;
    [self cancelDrag];
    if (openDrawer) LMDCloseDrawer();
    [self reloadHome];
}
- (void)editWidget:(UILongPressGestureRecognizer *)hold {
    if (hold.state != UIGestureRecognizerStateBegan || _drag || openDrawer) return;
    BOOL ru = [NSLocale.preferredLanguages.firstObject hasPrefix:@"ru"];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:ru ? @"Виджет часов" : @"Clock widget"
        message:nil preferredStyle:UIAlertControllerStyleAlert];
    [sheet addAction:[UIAlertAction actionWithTitle:ru ? @"Убрать с экрана" : @"Remove from Home"
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *action){
            LMDWriteOptions(@{@"home":@{@"clockWidget":@NO}});
        }]];
    [sheet addAction:[UIAlertAction actionWithTitle:ru ? @"Отмена" : @"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    UIViewController *root = self.window.rootViewController;
    if (root && !root.presentedViewController) [root presentViewController:sheet animated:YES completion:nil];
}
- (void)reloadHome {
    NSDictionary *options = HomeOptions();
    _lastOptions = [options copy];
    _clock.hidden = ![options[@"showClock"] boolValue];
    _date.hidden = ![options[@"showDate"] boolValue];
    _widget.hidden = ![options[@"clockWidget"] boolValue] || (_clock.hidden && _date.hidden);
    _clock.font = [options[@"roundedClock"] boolValue] ? [LMDTheme roundedFont:72 semibold:NO] :
        ([UIFont fontWithName:@"HelveticaNeue-UltraLight" size:76] ?: [UIFont systemFontOfSize:76]);
    for (UIView *button in _buttons) [button removeFromSuperview];
    NSArray *installed = InstalledIcons(NO);
    NSMutableDictionary *byBundle = [NSMutableDictionary dictionaryWithCapacity:installed.count];
    for (id icon in installed) byBundle[[icon applicationBundleID]] = icon;
    NSArray *preferred = options[@"slots"];
    NSMutableArray *favorites = [NSMutableArray array];
    for (NSUInteger i=0; i<preferred.count && (i<12 || _widget.hidden); ++i) {
        NSString *bundle = preferred[i];
        if (byBundle[bundle]) [favorites addObject:byBundle[bundle]];
    }
    _favorites = [favorites copy]; _buttons = [NSMutableArray array];
    for (NSUInteger i=0;i<_favorites.count;i++) {
        id icon = _favorites[i]; UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom]; button.tag = i;
        [button setImage:[AppArt(icon) imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal] forState:UIControlStateNormal];
        button.imageView.contentMode = UIViewContentModeScaleAspectFit;
        button.accessibilityLabel = IconName(icon);
        EnableDrag(button,self);
        [button addTarget:self action:@selector(launch:) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:button]; [_buttons addObject:button];
    }
    [self setNeedsLayout];
}
- (void)resetClock:(NSNotification *)note {
    _timeFormat = nil;
    _dateFormat = nil;
    _iconMinute = -1;
    [self scheduleClock];
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self scheduleClock];
}
- (void)scheduleClock {
    [_timer invalidate]; _timer = nil;
    if (!self.window) return;
    [self refreshClock];
    _timer = [NSTimer scheduledTimerWithTimeInterval:60 target:self selector:@selector(refreshClock) userInfo:nil repeats:YES];
    _timer.fireDate = [NSDate dateWithTimeIntervalSince1970:(floor(NSDate.date.timeIntervalSince1970/60)+1)*60];
}
- (BOOL)accessibilityApps { [self apps]; return YES; }
- (void)refreshClock {
    NSDate *now = NSDate.date;
    NSInteger minute = (NSInteger)(now.timeIntervalSince1970/60);
    if (_iconMinute == minute && _timeFormat) return;
    if (_iconMinute != minute) {
        _iconMinute = minute;
        for (UIButton *button in _buttons) {
            id icon = _favorites[button.tag];
            if (IsTimeIcon(icon)) [button setImage:AppArt(icon) forState:UIControlStateNormal];
        }
        [openDrawer refreshTimeIcons];
    }
    if (!_timeFormat) {
        _timeFormat = [NSDateFormatter new]; _timeFormat.dateFormat = @"HH:mm";
        _dateFormat = [NSDateFormatter new]; _dateFormat.dateFormat = @"EEE, d MMM";
    }
    _clock.text = [_timeFormat stringFromDate:now];
    NSString *label = [[_dateFormat stringFromDate:now] uppercaseString];
    if ([_date.attributedText.string isEqual:label]) return;
    _date.attributedText = [[NSAttributedString alloc] initWithString:label attributes:@{NSKernAttributeName:@1.5}];
}
- (void)layoutSubviews {
    [super layoutSubviews]; CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    CGFloat y = round(h*0.215);
    _widget.frame = CGRectMake(8,y,w-16,108);
    _clock.frame = CGRectMake(0,0,w-16,88);
    _date.frame = CGRectMake(0,_clock.hidden ? 0 : 84,w-16,24);
    CGFloat cell = (w-16)/4, size = MIN(56,cell-6)*([HomeOptions()[@"iconScale"] doubleValue] ?: 1);
    for (NSUInteger i=0;i<_buttons.count;i++) {
        UIView *button = _buttons[i];
        NSUInteger slot = [_lastOptions[@"slots"] indexOfObject:[_favorites[i] applicationBundleID]];
        button.bounds = CGRectMake(0,0,size,size);
        button.center = [self slotCenter:slot];
    }
}
- (CGPoint)slotCenter:(NSInteger)slot {
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    if (slot>=12) {
        CGFloat first = round(h*0.215)+18;
        return CGPointMake(8+(slot%4+0.5)*(w-16)/4,first+(slot<16 ? 70 : 0));
    }
    CGFloat pitch = MIN(84, MAX(62, (h-282)/2.0));
    return CGPointMake(8+(slot%4+0.5)*(w-16)/4, h-56-(slot/4)*pitch);
}
- (NSInteger)dropSlot:(CGPoint)point {
    CGFloat halfRow = ([self slotCenter:0].y-[self slotCenter:4].y)/2;
    NSInteger closest = -1;
    CGFloat distance = CGFLOAT_MAX;
    for (NSInteger i=0;i<20;i++) {
        CGPoint c = [self slotCenter:i];
        CGFloat dy = fabs(c.y-point.y);
        if (fabs(c.x-point.x) <= (self.bounds.size.width-16)/8 && dy <= (i>=12 ? 35 : halfRow) && dy < distance) {
            closest = i;
            distance = dy;
        }
    }
    return closest;
}
- (BOOL)cancelDrag {
    if (!_drag) return NO;
    [_drag removeFromSuperview]; _drag = nil;
    _dragBundle = nil;
    _widget.alpha = 1;
    for (UIView *b in _buttons) b.alpha = 1;
    if (openDrawer) openDrawer.alpha = 1;
    return YES;
}
- (void)dragIcon:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateBegan) { [self trackDrag:gesture icon:nil art:nil fromList:NO]; return; }
    UIButton *button = (UIButton *)gesture.view;
    if (button.tag >= _favorites.count) return;
    [self trackDrag:gesture icon:_favorites[button.tag] art:button.currentImage fromList:NO];
}
- (void)trackDrag:(UILongPressGestureRecognizer *)gesture icon:(id)icon art:(UIImage *)art fromList:(BOOL)fromList {
    CGPoint p = [gesture locationInView:self];
    if (gesture.state == UIGestureRecognizerStateBegan) {
        if (_drag || !icon || !art || self.hidden) return;
        _widget.alpha = 0.12;
        _dragBundle = [icon applicationBundleID];
        _origin = [_lastOptions[@"slots"] indexOfObject:_dragBundle];
        _drag = [[UIView alloc] initWithFrame:self.bounds];
        _drag.userInteractionEnabled = NO;
        [self addSubview:_drag];
        if (fromList) { [openDrawer endEditing:YES]; openDrawer.alpha = 0.02; }
        for (UIButton *b in _buttons) {
            if ([_favorites[b.tag] isEqual:icon]) b.alpha = 0.22;
        }
        for (NSInteger i=0;i<20;i++) {
            UIView *target = [[UIView alloc] initWithFrame:CGRectMake(0,0,58,58)];
            target.center = [self slotCenter:i];
            target.layer.cornerRadius = 13; target.layer.borderWidth = 1;
            target.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.45].CGColor;
            target.backgroundColor = [UIColor colorWithWhite:1 alpha:0.09];
            target.tag = 500+i; [_drag addSubview:target];
        }
        UILabel *remove = [[UILabel alloc] initWithFrame:CGRectMake((self.bounds.size.width-204)/2,34,204,48)];
        remove.font = [LMDTheme roundedFont:15 semibold:YES];
        remove.textAlignment = NSTextAlignmentCenter;
        remove.layer.cornerRadius = 24; remove.clipsToBounds = YES; remove.tag = 520;
        BOOL ru = [NSLocale.preferredLanguages.firstObject hasPrefix:@"ru"];
        remove.text = _origin == NSNotFound ? (ru ? @"Отмена" : @"Cancel") : (ru ? @"Убрать с экрана" : @"Remove from Home");
        [_drag addSubview:remove];
        UIImageView *lift = [[UIImageView alloc] initWithImage:art];
        lift.bounds = CGRectMake(0,0,60,60); lift.tag = 521;
        lift.layer.shadowOpacity = 0.35; lift.layer.shadowOffset = CGSizeMake(0,5); lift.layer.shadowRadius = 7;
        [_drag addSubview:lift];
    }
    if (!_drag) return;
    UILabel *remove = (UILabel *)[_drag viewWithTag:520];
    BOOL deleting = CGRectContainsPoint(CGRectInset(remove.frame,-12,-3),p);
    NSInteger slot = [self dropSlot:p];
    if (gesture.state == UIGestureRecognizerStateBegan || gesture.state == UIGestureRecognizerStateChanged) {
        remove.backgroundColor = [LMDTheme color:deleting ? @"error" : @"surface_container_high"];
        remove.textColor = [LMDTheme color:deleting ? @"on_error" : @"on_surface"];
        for (NSInteger i=0;i<20;i++) {
            UIView *target = [_drag viewWithTag:500+i];
            target.layer.borderWidth = slot==i ? 3 : 1;
            target.layer.borderColor = (slot==i ? [LMDTheme color:@"primary"] : [UIColor colorWithWhite:1 alpha:0.45]).CGColor;
        }
        [_drag viewWithTag:521].center = CGPointMake(p.x,p.y+(deleting ? 54 : -36));
        return;
    }
    BOOL commit = gesture.state == UIGestureRecognizerStateEnded && (slot>=0 || (deleting && _origin!=NSNotFound));
    NSMutableArray *slots = [_lastOptions[@"slots"] mutableCopy];
    if (commit && slots.count==20) {
        if (_origin!=NSNotFound) slots[_origin] = deleting ? @"" : slots[slot];
        if (!deleting) slots[slot] = _dragBundle;
        NSMutableArray *favorites = [NSMutableArray array];
        for (NSUInteger i=0;i<4;i++) if ([slots[i] length]) [favorites addObject:slots[i]];
        NSMutableDictionary *changes = [@{@"slots":slots,@"favorites":favorites} mutableCopy];
        if (!deleting && slot>=12) changes[@"clockWidget"] = @NO;
        commit = LMDWriteOptions(@{@"home":changes});
    } else commit = NO;
    if (commit && fromList) LMDCloseDrawer();
    [self cancelDrag];
}
- (CGRect)targetForBundle:(NSString *)bundle {
    if (!self.window || self.hidden) return CGRectZero;
    for (NSUInteger i=0; i<_favorites.count; ++i) {
        if (![[_favorites[i] applicationBundleID] isEqual:bundle]) continue;
        UIView *button = _buttons[i];
        return [self.window convertRect:[button convertRect:button.bounds toView:self.window] toWindow:nil];
    }
    // Apps without a pinned icon collapse towards the drawer gesture area.
    return CGRectMake(CGRectGetMidX(self.bounds)-22, CGRectGetMaxY(self.bounds)-46, 44, 44);
}
- (void)reveal {
    if (self.hidden || openDrawer) return;
    [self refreshClock];
    if (!_widget.hidden) LMDHomeEnter(_widget,14,0.97,0);
    for (NSUInteger i=0; i<_buttons.count; ++i)
        LMDHomeEnter(_buttons[i],16,0.91,0.025 + 0.005*i);
}
- (void)launch:(UIButton *)sender {
    if (_drag || sender.tag >= _favorites.count) return;
    LaunchIcon(_favorites[sender.tag],sender);
}
- (void)showShade {
    if (_drag || openDrawer || !self.window || self.hidden) return;
    id lock = Shared(@"SBLockScreenManager");
    if (![lock respondsToSelector:@selector(isUILocked)] || [lock isUILocked]) return;
    id center = Shared(@"SBNotificationCenterController");
    if (([center respondsToSelector:@selector(isTransitioning)] && [center isTransitioning]) ||
        ([center respondsToSelector:@selector(isVisible)] && [center isVisible])) return;
    if ([center respondsToSelector:@selector(presentAnimated:)]) [center presentAnimated:YES];
}
- (void)apps {
    if (_drag || openDrawer || !self.owner) return;
    id lock = Shared(@"SBLockScreenManager");
    if ([lock respondsToSelector:@selector(isUILocked)] && [lock isUILocked]) return;
    LMDHomeDrawer *drawer = [[LMDHomeDrawer alloc] initWithFrame:self.owner.bounds]; openDrawer = drawer;
    [self.owner addSubview:drawer];
    [drawer layoutIfNeeded];
    drawer.transform = CGAffineTransformMakeTranslation(0,drawer.bounds.size.height);
    [UIView animateWithDuration:[LMDTheme duration:0.34] delay:0 usingSpringWithDamping:0.94 initialSpringVelocity:1
        options:UIViewAnimationOptionAllowUserInteraction animations:^{ drawer.transform = CGAffineTransformIdentity; } completion:nil];
}
@end


CGRect LMDHomeTarget(NSString *bundle) {
    return currentSurface ? [currentSurface targetForBundle:bundle] : CGRectZero;
}
void LMDHomeReveal(void) { [currentSurface reveal]; }
static char SurfaceKey;
static BOOL homeReady;
static __weak UIView *pendingRoot;
void LMDHomeReady(void) {
    homeReady = YES;
    UIView *root = pendingRoot;
    pendingRoot = nil;
    if (!root) {
        id controller = Shared(@"SBIconController");
        id folder = [controller respondsToSelector:@selector(_rootFolderController)] ? [controller _rootFolderController] : nil;
        root = [folder respondsToSelector:@selector(contentView)] ? [folder contentView] : nil;
    }
    if (root) LMDHomeLayout(root);
}
void LMDHomeLayout(UIView *root) {
    if (!homeReady) { pendingRoot = root; return; }
    if (![root respondsToSelector:@selector(dockView)] || root.bounds.size.height < 300) return;
    UIView *dock = [(id)root dockView];
    UIView *scroll = ViewField(root,"_scrollView");
    if (!dock || !scroll) return;
    id controller = Shared(@"SBIconController");
    BOOL editing = [controller respondsToSelector:@selector(isEditing)] && [controller isEditing];
    BOOL folder = [controller respondsToSelector:@selector(hasOpenFolder)] && [controller hasOpenFolder];
    LMDHomeSurface *surface = objc_getAssociatedObject(root,&SurfaceKey);
    // The lock screen covers this view. Keep Home mounted throughout the unlock animation.
    if (!surface) {
        surface = [[LMDHomeSurface alloc] initWithFrame:root.bounds];
        if (!surface) return;
        surface.owner = root;
        objc_setAssociatedObject(root,&SurfaceKey,surface,OBJC_ASSOCIATION_RETAIN_NONATOMIC); [root addSubview:surface];
    }
    currentSurface = surface;
    surface.frame = root.bounds;
    surface.hidden = editing || folder;
    scroll.alpha = surface.hidden ? 1 : 0;
    dock.alpha = surface.hidden ? 1 : 0;
    ViewField(root,"_pageControl").alpha = surface.hidden ? 1 : 0;
    if (surface.hidden) [surface cancelDrag];
    if (surface.hidden && openDrawer) LMDCloseDrawer();
    if (!openDrawer && !surface.hidden) [root bringSubviewToFront:surface];
    if (openDrawer && openDrawer.superview == root) [root bringSubviewToFront:openDrawer];
}
