#import "LMDTheme.h"
#import "LMDRecentsBackground.h"
// SPDX-License-Identifier: GPL-3.0-only
#import "Panel.h"
#import "Core.h"
#import "LMDVectorIcon.h"
#import <CoreText/CoreText.h>
#import <QuartzCore/QuartzCore.h>
#import <dispatch/dispatch.h>
#import <objc/runtime.h>

static NSString *const Resources = @"/Library/Application Support/LegacyMD";

// Private interfaces verified against the iOS 8.1 class dump and 8.4.1 metadata.
@interface UIView (LRSSystemBar)
- (id)initWithFrame:(CGRect)frame showForegroundView:(BOOL)show;
- (void)requestStyle:(int)style;
@end
@interface NSObject (LRSNative)
+ (id)sharedInstance;
- (id)pageController;
- (NSArray *)displayLayouts;
- (NSUInteger)currentPage;
- (void)setOffsetToIndex:(NSUInteger)index animated:(BOOL)animated;
- (NSArray *)displayItems;
- (NSString *)displayIdentifier;
- (id)applicationWithBundleIdentifier:(NSString *)identifier;
- (NSString *)displayName;
- (id)statusBarViewCache;
- (id)initWithApplication:(id)application;
- (UIImage *)generateIconImage:(int)format;
- (void)_askDelegateToDismissToDisplayLayout:(id)layout
                            displayIDsToURLs:(id)urls
                         displayIDsToActions:(id)actions;
- (void)switcherScroller:(id)scroller displayItemWantsToBeRemoved:(id)item;
- (BOOL)switcherScroller:(id)scroller isDisplayItemRemovable:(id)item;
- (void)forceDismissAnimated:(BOOL)animated;
+ (id)appSwitcherSnapshotViewForDisplayItem:(id)item
                                orientation:(NSInteger)orientation
                                  loadAsync:(BOOL)async
                                  withQueue:(id)queue
                             statusBarCache:(id)cache;
@end

static id Shared(NSString *name) {
    Class cls = NSClassFromString(name);
    return [cls respondsToSelector:@selector(sharedInstance)] ? [cls sharedInstance] : nil;
}
static CGRect LRSCGRect(LRSRect r) { return CGRectMake(r.x, r.y, r.width, r.height); }
static UIColor *Palette(NSString *role, uint32_t fallback) { return [LMDTheme color:role]; }
static UIFont *Font(CGFloat size, BOOL bold) { return [LMDTheme font:size semibold:bold]; }
static UIButton *Button(NSString *title, CGFloat size, UIColor *color) {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    [button setTitle:title forState:UIControlStateNormal];
    [button setTitleColor:Palette(@"on_surface", 0xe7e7ef) forState:UIControlStateNormal];
    button.titleLabel.font = Font(size, YES);
    button.backgroundColor = color;
    button.titleLabel.adjustsFontSizeToFitWidth = YES;
    button.titleLabel.minimumScaleFactor = 0.65;
    button.clipsToBounds = YES;
    return button;
}
static void SetIcon(UIButton *button, NSString *name) {
    UIImage *image = [LMDVectorIcon imageNamed:name side:18];
    if (!image)
        return;
    [button setImage:image forState:UIControlStateNormal];
    button.tintColor = Palette(@"on_surface", 0xe7e7ef);
    button.imageEdgeInsets = UIEdgeInsetsMake(0, -3, 0, 3);
    button.titleEdgeInsets = UIEdgeInsetsMake(0, 3, 0, -3);
}
static void Notice(NSString *title, NSString *message) {
    [[[UIAlertView alloc] initWithTitle:title
                                message:message
                               delegate:nil
                      cancelButtonTitle:@"OK"
                      otherButtonTitles:nil] show];
}
@interface LRSCard : UIView
@property(nonatomic, strong) id layout;
@property(nonatomic, strong) id item;
@property(nonatomic, strong) id application;
@property(nonatomic, copy) NSString *identifier;
@property(nonatomic, strong) UIView *snapshot;
@property(nonatomic, strong) UIView *header;
@property(nonatomic, strong) UILabel *title;
@property(nonatomic, strong) UILabel *placeholder;
@end
@implementation LRSCard
- (void)fitPreview:(CGSize)screen {
    // SpringBoard lays out the snapshot in screen coordinates, then scales its parent.
    if (!_snapshot || screen.width <= 0)
        return;
    _snapshot.bounds = (CGRect){CGPointZero, screen};
    _snapshot.center = CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds));
    CGFloat scale = self.bounds.size.width / screen.width;
    _snapshot.transform = CGAffineTransformMakeScale(scale, scale);
}
@end
@interface LRSPanel () <UIScrollViewDelegate, UIGestureRecognizerDelegate>
@end
// Keep only the wallpaper between presentations. Cards and snapshots stay session-local.
static LMDRecentsBackground *wallpaper;
static NSDictionary *wallpaperOptions;
static BOOL reducedTransparency;
@implementation LRSPanel {
    __weak UIViewController *_controller;
    id _page;
    UIScrollView *_scroll;
    NSMutableArray *_cards;
    UIButton *_screenshot, *_clear;
    UILabel *_empty;
    UIView *_statusBar;
    LMDRecentsBackground *_background;
    NSInteger _visibleIndex;
    LRSLayout _geometry;
    CGSize _lastSize;
    BOOL _closing, _rebuilding, _clearing;
    __weak LRSCard *_launchCard;
    dispatch_queue_t _snapshotQueue;
}
+ (void)prepareBackground {
    NSDictionary *options = [LMDTheme options];
    BOOL reduced = UIAccessibilityIsReduceTransparencyEnabled();
    if (wallpaper && wallpaperOptions == options && reducedTransparency == reduced) return;
    LMDRecentsBackground *next = [[LMDRecentsBackground alloc] initWithFrame:UIScreen.mainScreen.bounds];
    [next applySwitcherStyle:options[@"recents"]];
    wallpaper = next;
    wallpaperOptions = options;
    reducedTransparency = reduced;
}
- (instancetype)initWithController:(UIViewController *)controller sourceLayout:(id)sourceLayout {
    if (!(self = [super initWithFrame:controller.view.bounds]))
        return nil;
    _controller = controller;
    _page = [controller pageController];
    if (![_page respondsToSelector:@selector(displayLayouts)] ||
        ![_page respondsToSelector:@selector(currentPage)])
        return nil;
    if (![controller respondsToSelector:@selector(_askDelegateToDismissToDisplayLayout:displayIDsToURLs:
                                                  displayIDsToActions:)] ||
        ![controller respondsToSelector:@selector(switcherScroller:displayItemWantsToBeRemoved:)])
        return nil;
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [LRSPanel prepareBackground];
    _background = wallpaper;
    _background.frame = self.bounds;
    [self addSubview:_background];
    static dispatch_once_t vectors;
    dispatch_once(&vectors, ^{
      [LMDVectorIcon setResourceDirectory:[Resources stringByAppendingPathComponent:@"vectors"]];
    });
    _snapshotQueue = dispatch_queue_create("org.sasa.legacyrs.snapshots", DISPATCH_QUEUE_SERIAL);
    _cards = [NSMutableArray new];
    _scroll = [UIScrollView new];
    _scroll.delegate = self;
    _scroll.showsHorizontalScrollIndicator = NO;
    _scroll.showsVerticalScrollIndicator = NO;
    _scroll.alwaysBounceHorizontal = YES;
    _scroll.directionalLockEnabled = YES;
    _scroll.decelerationRate = UIScrollViewDecelerationRateFast;
    _scroll.clipsToBounds = YES;
    _scroll.delaysContentTouches = NO;
    [self addSubview:_scroll];
    UIColor *actionColor = [Palette(@"surface_container_high", 0x33343a) colorWithAlphaComponent:0.83];
    _screenshot = Button(@"Screenshot", 14, actionColor);
    _clear = Button(@"Clear all", 14, actionColor);
    SetIcon(_screenshot, @"lrs_screenshot");
    SetIcon(_clear, @"lrs_clear");
    [_screenshot addTarget:self action:@selector(screenshot) forControlEvents:UIControlEventTouchUpInside];
    [_clear addTarget:self action:@selector(clearAll) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:_screenshot];
    [self addSubview:_clear];
    _empty = [UILabel new];
    _empty.text = @"No recent apps";
    _empty.font = Font(17, YES);
    _empty.textAlignment = NSTextAlignmentCenter;
    _empty.textColor = UIColor.whiteColor;
    [self addSubview:_empty];
    Class bar = NSClassFromString(@"UIStatusBar");
    if ([bar instancesRespondToSelector:@selector(initWithFrame:showForegroundView:)]) {
        _statusBar = [[bar alloc] initWithFrame:CGRectMake(0, 0, self.bounds.size.width, 20)
                             showForegroundView:YES];
        if ([_statusBar respondsToSelector:@selector(requestStyle:)])
            [_statusBar requestStyle:([LMDTheme dark] ? UIStatusBarStyleLightContent : UIStatusBarStyleDefault)];
        _statusBar.userInteractionEnabled = NO;
        [self addSubview:_statusBar];
    }
    UITapGestureRecognizer *outside =
        [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapBackground:)];
    outside.delegate = self;
    [_scroll addGestureRecognizer:outside];
    NSUInteger index = [_page currentPage];
    if (sourceLayout) {
        NSArray *layouts = [_page displayLayouts];
        NSUInteger sourceIndex = [layouts indexOfObject:sourceLayout];
        if (sourceIndex == NSNotFound && [sourceLayout respondsToSelector:@selector(displayItems)]) {
            id item = [[sourceLayout displayItems] firstObject];
            NSString *identifier = [item respondsToSelector:@selector(displayIdentifier)] ? [item displayIdentifier] : nil;
            for (NSUInteger i = 0; identifier && i < layouts.count; i++) {
                id candidate = layouts[i];
                if (![candidate respondsToSelector:@selector(displayItems)]) continue;
                id candidateItem = [[candidate displayItems] firstObject];
                if ([candidateItem respondsToSelector:@selector(displayIdentifier)] &&
                    [identifier isEqualToString:[candidateItem displayIdentifier]]) {
                    sourceIndex = i;
                    break;
                }
            }
        }
        if (sourceIndex != NSNotFound) index = sourceIndex;
    }
    [self rebuildAtIndex:index];
    return self;
}
- (LRSCard *)currentCard {
    return _cards.count ? _cards[lrs_page(_scroll.contentOffset.x, _geometry.stride, (uint32_t)_cards.count)]
                        : nil;
}
- (void)rebuildAtIndex:(NSUInteger)nativeIndex {
    _rebuilding = YES;
    _visibleIndex = NSNotFound;
    for (LRSCard *card in _cards)
        [card removeFromSuperview];
    [_cards removeAllObjects];
    NSArray *layouts = [_page displayLayouts];
    NSUInteger selected = 0;
    id appController = Shared(@"SBApplicationController");
    for (NSUInteger i = 0; i < layouts.count; i++) {
        id layout = layouts[i];
        if (![layout respondsToSelector:@selector(displayItems)])
            continue;
        id item = [[layout displayItems] firstObject];
        NSString *bundle =
            [item respondsToSelector:@selector(displayIdentifier)] ? [item displayIdentifier] : nil;
        id app = bundle && [appController respondsToSelector:@selector(applicationWithBundleIdentifier:)]
                     ? [appController applicationWithBundleIdentifier:bundle]
                     : nil;
        if (!app)
            continue;
        LRSCard *card = [LRSCard new];
        card.layout = layout;
        card.item = item;
        card.application = app;
        card.identifier = bundle;
        card.clipsToBounds = YES;
        card.backgroundColor = Palette(@"surface", 0x1a1b20);
        if (i <= nativeIndex)
            selected = _cards.count;
        [_cards addObject:card];
        [_scroll addSubview:card];
    }
    _lastSize = CGSizeZero;
    [self setNeedsLayout];
    [self layoutIfNeeded];
    [_scroll setContentOffset:CGPointMake(selected * _geometry.stride, 0) animated:NO];
    _empty.hidden = _cards.count > 0;
    _screenshot.enabled = _cards.count > 0;
    _clear.enabled = _cards.count > 0;
    _screenshot.alpha = _screenshot.enabled ? 1 : 0.45;
    _clear.alpha = _clear.enabled ? 1 : 0.45;
    _rebuilding = NO;
    [self loadVisibleSnapshots];
}
- (void)configureCard:(LRSCard *)card {
    if (!card.header) {
        id app = card.application;
        NSString *bundle = card.identifier;
        card.placeholder = [UILabel new];
        card.placeholder.text = [app displayName] ?: bundle;
        card.placeholder.textColor = Palette(@"on_surface_variant", 0xc4c5d0);
        card.placeholder.font = Font(16, YES);
        card.placeholder.textAlignment = NSTextAlignmentCenter;
        [card addSubview:card.placeholder];
        card.placeholder.frame = card.bounds;
        card.header = [UIView new];
        card.header.userInteractionEnabled = NO;
        card.header.backgroundColor =
            [Palette(@"surface_container_high", 0x292a30) colorWithAlphaComponent:0.97];
        card.header.layer.cornerRadius = 17;
        [card addSubview:card.header];
        UIImageView *icon = [[UIImageView alloc] initWithFrame:CGRectMake(6, 5, 24, 24)];
        icon.contentMode = UIViewContentModeScaleAspectFit;
        static NSCache *icons;
        if (!icons) { icons = [NSCache new]; icons.countLimit = 16; }
        icon.image = [icons objectForKey:bundle];
        if (!icon.image) {
            __weak LRSCard *target = card;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 32*NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
                if (!target.superview || self->_closing) return;
                id source = [[NSClassFromString(@"SBApplicationIcon") alloc] initWithApplication:app];
                if ([source respondsToSelector:@selector(generateIconImage:)])
                    icon.image = [source generateIconImage:2];
                if (icon.image) [icons setObject:icon.image forKey:bundle];
            });
        }
        [card.header addSubview:icon];
        card.title = [UILabel new];
        card.title.text = card.placeholder.text;
        card.title.font = Font(14, NO);
        card.title.textColor = Palette(@"on_surface", 0xe7e7ef);
        card.title.lineBreakMode = NSLineBreakByTruncatingTail;
        [card.header addSubview:card.title];
        card.isAccessibilityElement = YES;
        card.accessibilityLabel = card.title.text;
        card.accessibilityTraits = UIAccessibilityTraitButton;
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self
                                                                              action:@selector(activate:)];
        tap.delegate = self;
        [card addGestureRecognizer:tap];
        UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self
                                                                              action:@selector(swipe:)];
        pan.delegate = self;
        [card addGestureRecognizer:pan];
        [_scroll.panGestureRecognizer requireGestureRecognizerToFail:pan];
    }
    CGFloat width =
        MIN(card.bounds.size.width - 20, MAX(100, ceil(card.title.intrinsicContentSize.width) + 52));
    card.header.frame = CGRectMake(10, 10, width, 34);
    card.title.frame = CGRectMake(38, 0, width - 50, 34);
}
- (void)layoutSubviews {
    [super layoutSubviews];
    if (CGSizeEqualToSize(_lastSize, self.bounds.size))
        return;
    NSUInteger index = lrs_page(_scroll.contentOffset.x, _geometry.stride, (uint32_t)_cards.count);
    _lastSize = self.bounds.size;
    lrs_layout((uint32_t)_lastSize.width, (uint32_t)_lastSize.height, &_geometry);
    _scroll.frame = self.bounds;
    _scroll.contentSize = CGSizeMake(
        _lastSize.width + (_cards.count ? (_cards.count - 1) * _geometry.stride : 0), _lastSize.height);
    for (NSUInteger i = 0; i < _cards.count; i++) {
        LRSCard *card = _cards[i];
        CGRect frame = LRSCGRect(_geometry.card);
        frame.origin.x += i * _geometry.stride;
        card.frame = frame;
        card.layer.cornerRadius = [LMDTheme radius:_geometry.radius];
        card.placeholder.frame = card.bounds;
        [card fitPreview:_lastSize];
        if (card.header)
            [self configureCard:card];
    }
    _screenshot.frame = LRSCGRect(_geometry.screenshot);
    _clear.frame = LRSCGRect(_geometry.clear_all);
    _screenshot.layer.cornerRadius = _clear.layer.cornerRadius = 21;
    _empty.frame = CGRectMake(0, CGRectGetMidY(self.bounds) - 20, _lastSize.width, 40);
    _statusBar.frame = CGRectMake(0, 0, _lastSize.width, 20);
    [_scroll setContentOffset:CGPointMake(index * _geometry.stride, 0) animated:NO];
}
- (void)loadVisibleSnapshots {
    if (_rebuilding || _closing || !_cards.count)
        return;
    NSInteger index = lrs_page(_scroll.contentOffset.x, _geometry.stride, (uint32_t)_cards.count);
    if (_visibleIndex == index)
        return;
    BOOL first = _visibleIndex == NSNotFound;
    _visibleIndex = index;
    if (first && _cards.count > 1) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 24*NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
            if (!self->_closing && self->_visibleIndex == index)
                [self loadSnapshotsAtIndex:index centerOnly:NO];
        });
    }
    [self loadSnapshotsAtIndex:index centerOnly:first];
}
- (void)loadSnapshotsAtIndex:(NSInteger)index centerOnly:(BOOL)centerOnly {
    Class factory = NSClassFromString(@"SBAppSwitcherSnapshotView");
    SEL create =
        @selector(appSwitcherSnapshotViewForDisplayItem:orientation:loadAsync:withQueue:statusBarCache:);
    if (![factory respondsToSelector:create])
        return;
    for (NSInteger i = 0; i < (NSInteger)_cards.count; i++) {
        LRSCard *card = _cards[i];
        if (labs(i - index) > 1) {
            [card.snapshot removeFromSuperview];
            card.snapshot = nil;
            continue;
        }
        if (centerOnly && i != index) continue;
        [self configureCard:card];
        if (card.snapshot)
            continue;
        @try {
            id cache = [_controller respondsToSelector:@selector(statusBarViewCache)]
                           ? [_controller statusBarViewCache]
                           : nil;
            UIView *snapshot = [factory
                appSwitcherSnapshotViewForDisplayItem:card.item
                                          orientation:[UIApplication sharedApplication].statusBarOrientation
                                            loadAsync:YES
                                            withQueue:_snapshotQueue
                                       statusBarCache:cache];
            if (![snapshot isKindOfClass:[UIView class]])
                continue;
            card.snapshot = snapshot;
            [card fitPreview:_lastSize];
            snapshot.userInteractionEnabled = NO;
            snapshot.clipsToBounds = YES;
            [card insertSubview:snapshot belowSubview:card.header];
        } @catch (NSException *exception) {
            NSLog(@"[LegacyRS] snapshot: %@", exception);
        }
    }
}
- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    [self loadVisibleSnapshots];
}
- (void)scrollViewWillEndDragging:(UIScrollView *)scrollView
                     withVelocity:(CGPoint)velocity
              targetContentOffset:(inout CGPoint *)target {
    target->x = lrs_page(target->x, _geometry.stride, (uint32_t)_cards.count) * _geometry.stride;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldReceiveTouch:(UITouch *)touch {
    if (gesture.view == _scroll)
        return touch.view == _scroll;
    return ![touch.view isKindOfClass:[UIControl class]] &&
           ![touch.view.superview isKindOfClass:[UIControl class]];
}
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gesture {
    if ([gesture isKindOfClass:[UIPanGestureRecognizer class]]) {
        CGPoint v = [(UIPanGestureRecognizer *)gesture velocityInView:self];
        return v.y < 0 && fabs(v.y) > fabs(v.x);
    }
    return YES;
}
- (void)tapBackground:(UITapGestureRecognizer *)gesture {
    if ([_controller respondsToSelector:@selector(forceDismissAnimated:)])
        [_controller forceDismissAnimated:YES];
}
- (void)activate:(UITapGestureRecognizer *)gesture {
    if (_closing || _clearing)
        return;
    LRSCard *card = (LRSCard *)gesture.view;
    NSUInteger native = [[_page displayLayouts] indexOfObject:card.layout];
    if (native == NSNotFound)
        return;
    _launchCard = card;
    if ([_page respondsToSelector:@selector(setOffsetToIndex:animated:)])
        [_page setOffsetToIndex:native animated:NO];
    [_controller _askDelegateToDismissToDisplayLayout:card.layout
                                     displayIDsToURLs:nil
                                  displayIDsToActions:nil];
}
- (void)swipe:(UIPanGestureRecognizer *)gesture {
    LRSCard *card = (LRSCard *)gesture.view;
    CGFloat y = MIN(0, [gesture translationInView:self].y);
    if (gesture.state == UIGestureRecognizerStateChanged) {
        card.transform = CGAffineTransformMakeTranslation(0, y);
        card.alpha = MAX(0.35, 1 + y / card.bounds.size.height);
    }
    if (gesture.state == UIGestureRecognizerStateEnded ||
        gesture.state == UIGestureRecognizerStateCancelled) {
        BOOL remove = gesture.state == UIGestureRecognizerStateEnded &&
                      lrs_should_dismiss(y, [gesture velocityInView:self].y, card.bounds.size.height);
        [UIView animateWithDuration:[LMDTheme duration:0.18]
                         animations:^{
                           card.transform =
                               remove
                                   ? CGAffineTransformMakeTranslation(0, -CGRectGetMaxY(card.frame) - fabs(y))
                                   : CGAffineTransformIdentity;
                           card.alpha = remove ? 0 : 1;
                         }];
        if (remove) {
            if ([self removeCard:card])
                [self refreshAfterRemoval];
            else {
                card.transform = CGAffineTransformIdentity;
                card.alpha = 1;
            }
        }
    }
}
- (BOOL)removeCard:(LRSCard *)card {
    if (!card || _closing || ![[_page displayLayouts] containsObject:card.layout])
        return NO;
    if ([_controller respondsToSelector:@selector(switcherScroller:isDisplayItemRemovable:)] &&
        ![_controller switcherScroller:_page isDisplayItemRemovable:card.item])
        return NO;
    [_controller switcherScroller:_page displayItemWantsToBeRemoved:card.item];
    return YES;
}
- (void)clearAll {
    if (_clearing || _closing)
        return;
    _clearing = YES;
    _clear.enabled = NO;
    _scroll.userInteractionEnabled = NO;
    _screenshot.enabled = NO;
    NSArray *cards = [_cards copy];
    NSMutableArray *visible = [NSMutableArray arrayWithCapacity:3];
    for (LRSCard *card in cards) {
        if (CGRectIntersectsRect(card.frame, _scroll.bounds))
            [visible addObject:card];
    }
    [UIView animateWithDuration:([LMDTheme duration:1] == 0) ? 0 : 0.16
        delay:0
        options:UIViewAnimationOptionCurveEaseIn | UIViewAnimationOptionBeginFromCurrentState
        animations:^{
          for (LRSCard *card in visible) {
              card.alpha = 0;
              card.transform = CGAffineTransformMakeTranslation(0, -card.bounds.size.height * 0.65);
          }
        }
        completion:^(BOOL finished) {
          if (self->_closing)
              return;
          // Each request uses its original display item even as the native list shrinks.
          [UIView performWithoutAnimation:^{
            for (LRSCard *card in cards) {
                if (self->_closing)
                    break;
                [self removeCard:card];
            }
          }];
          if (self->_closing)
              return;
          self->_clearing = NO;
          self->_scroll.userInteractionEnabled = YES;
          if ([self->_controller respondsToSelector:@selector(forceDismissAnimated:)])
              [self->_controller forceDismissAnimated:NO];
          else
              [self rebuildAtIndex:[self->_page currentPage]];
        }];
}
- (void)refreshAfterRemoval {
    NSUInteger index = [_cards indexOfObject:[self currentCard]];
    _scroll.userInteractionEnabled = NO;
    _clear.enabled = NO;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 350 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
      if (self->_closing || self->_clearing)
          return;
      [self rebuildAtIndex:[self->_page currentPage]];
      if (self->_cards.count) {
          NSUInteger next = MIN(index, self->_cards.count - 1);
          [self->_scroll setContentOffset:CGPointMake(next * self->_geometry.stride, 0) animated:NO];
      }
      self->_scroll.userInteractionEnabled = YES;
    });
}
- (void)screenshotCard:(LRSCard *)card {
    if (!card.snapshot) {
        Notice(@"Screenshot", @"The system has no snapshot for this app yet.");
        return;
    }
    UIView *snapshot = card.snapshot;
    UIGraphicsBeginImageContextWithOptions(snapshot.bounds.size, YES, 0);
    BOOL drawn = [snapshot drawViewHierarchyInRect:snapshot.bounds afterScreenUpdates:NO];
    if (!drawn)
        [snapshot.layer renderInContext:UIGraphicsGetCurrentContext()];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    if (image)
        UIImageWriteToSavedPhotosAlbum(image, self, @selector(image:didFinishSavingWithError:contextInfo:),
                                       NULL);
}
- (void)image:(UIImage *)image didFinishSavingWithError:(NSError *)error contextInfo:(void *)context {
    Notice(@"Screenshot", error ? error.localizedDescription : @"Saved to Camera Roll.");
}
- (void)screenshot {
    [self screenshotCard:[self currentCard]];
}
// Animate only the content. The system status bar stays at its native size.
- (BOOL)isClosing { return _closing; }
- (void)animateOpening {
    if (([LMDTheme duration:1] == 0))
        return;
    BOOL gesture = LMDNavigationTransition;
    [UIView performWithoutAnimation:^{
      self->_scroll.transform = gesture ? CGAffineTransformIdentity : CGAffineTransformMake(1.035, 0, 0, 1.035, 0, 5);
      self->_scroll.alpha = gesture ? 1 : 0.72;
      for (UIView *button in @[ self->_screenshot, self->_clear ]) {
          button.transform = CGAffineTransformMakeTranslation(0, 12);
          button.alpha = 0;
      }
    }];
    [UIView animateWithDuration:[LMDTheme duration:0.21]
                          delay:gesture ? 0.07 : 0
                        options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction
                     animations:^{
                       self->_scroll.transform = CGAffineTransformIdentity;
                       self->_scroll.alpha = 1;
                       for (UIView *button in @[ self->_screenshot, self->_clear ]) {
                           button.transform = CGAffineTransformIdentity;
                           button.alpha = self->_cards.count ? 1 : 0.45;
                       }
                     }
                     completion:nil];
}
- (void)animateClosing {
    if (_closing)
        return;
    [self prepareForDismissal];
    self.userInteractionEnabled = NO;
    if (_clearing)
        return;
    LRSCard *card = _launchCard;
    BOOL expand = card.snapshot && card.bounds.size.width > 0 && !([LMDTheme duration:1] == 0);
    NSTimeInterval duration = [LMDTheme duration:expand ? 0.20 : 0.14];
    UIViewAnimationOptions options =
        UIViewAnimationOptionBeginFromCurrentState |
        (expand ? UIViewAnimationOptionCurveEaseOut : UIViewAnimationOptionCurveEaseInOut);
    if (expand) {
        // Keep the original snapshot alive during the system handoff. Its center
        // is expressed in scroll coordinates, including partially visible pages.
        [_scroll bringSubviewToFront:card];
        CABasicAnimation *corners = [CABasicAnimation animationWithKeyPath:@"cornerRadius"];
        corners.fromValue = @(card.layer.cornerRadius);
        corners.toValue = @0;
        corners.duration = duration;
        corners.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
        card.layer.cornerRadius = 0;
        [card.layer addAnimation:corners forKey:@"LegacyRS.expand"];
    }
    [UIView animateWithDuration:duration
                          delay:0
                        options:options
                     animations:^{
                       self->_screenshot.alpha = self->_clear.alpha = 0;
                       self->_empty.alpha = 0;
                       self->_background.alpha = 0;
                       if (expand) {
                           CGFloat scale = self.bounds.size.width / card.bounds.size.width;
                           card.center = CGPointMake(CGRectGetMidX(self->_scroll.bounds),
                                                     CGRectGetMidY(self->_scroll.bounds));
                           card.transform = CGAffineTransformMakeScale(scale, scale);
                           for (LRSCard *other in self->_cards) {
                               if (other != card && other.snapshot)
                                   other.alpha = 0;
                           }
                       } else {
                           self->_scroll.alpha = 0;
                           if (!([LMDTheme duration:1] == 0)) {
                               self->_scroll.transform = CGAffineTransformMake(0.955, 0, 0, 0.955, 0, 10);
                               self->_screenshot.transform = self->_clear.transform =
                                   CGAffineTransformMakeTranslation(0, 10);
                           }
                       }
                     }
                     completion:nil];
    if (expand) {
        [UIView animateWithDuration:[LMDTheme duration:0.085]
                              delay:0
                            options:options
                         animations:^{
                           card.header.alpha = 0;
                           self->_statusBar.alpha = 0;
                         }
                         completion:nil];
    }
}
- (void)prepareForDismissal {
    _closing = YES;
    _scroll.delegate = nil;
}
@end
