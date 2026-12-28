#import "LMDRecentsController.h"
#import "LMDLockController.h"
#import "LMDRespring.h"
#import "LMDHomeController.h"
#import "LMDStatusController.h"
// SPDX-License-Identifier: GPL-3.0-only
#import <Preferences/PSListController.h>
#import "LMDControls.h"
#import "LMDVectorIcon.h"

@interface LMDHueControl : UIControl
@property(nonatomic) NSInteger hue;
@end
@implementation LMDHueControl {
    CAGradientLayer *_gradient;
    UIView *_marker;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _gradient = [CAGradientLayer layer];
        NSMutableArray *stops = [NSMutableArray array];
        for (NSInteger h=0;h<=360;h+=15) {
            UIColor *color = [LMDTheme paletteForOptions:@{@"monetHue":@(h),@"monetStyle":@"vibrant"}][@"primary"] ?: UIColor.grayColor;
            [stops addObject:(id)color.CGColor];
        }
        _gradient.colors = stops; _gradient.startPoint = CGPointMake(0,0.5); _gradient.endPoint = CGPointMake(1,0.5);
        _gradient.cornerRadius = 14; [self.layer addSublayer:_gradient];
        _marker = [UIView new]; _marker.layer.cornerRadius = 5; _marker.backgroundColor = UIColor.blackColor;
        _marker.layer.borderWidth = 2; _marker.layer.borderColor = UIColor.whiteColor.CGColor;
        _marker.userInteractionEnabled = NO; [self addSubview:_marker];
        self.isAccessibilityElement = YES; self.accessibilityLabel = @"Hue"; self.accessibilityTraits = UIAccessibilityTraitAdjustable;
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    _gradient.frame = CGRectInset(self.bounds,0,9);
    _marker.frame = CGRectMake(3+(self.bounds.size.width-16)*_hue/359.0,2,10,42);
}
- (void)setHue:(NSInteger)hue {
    _hue = MAX(0,MIN(359,hue)); self.accessibilityValue = [NSString stringWithFormat:@"%ld°",(long)_hue];
    [self setNeedsLayout];
}
- (void)change:(NSInteger)hue {
    self.hue = hue; [self sendActionsForControlEvents:UIControlEventValueChanged];
}
- (BOOL)beginTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    return [self continueTrackingWithTouch:touch withEvent:event];
}
- (BOOL)continueTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    [self change:lround(359*([touch locationInView:self].x-8)/(self.bounds.size.width-16))]; return YES;
}
- (void)accessibilityIncrement { [self change:_hue+5]; }
- (void)accessibilityDecrement { [self change:_hue-5]; }
@end

@interface LMDAppearanceController : UIViewController
@end
@implementation LMDAppearanceController {
    NSMutableDictionary *_draft;
    UIScrollView *_scroll;
    UIButton *_cancel, *_apply;
    UILabel *_title, *_previewOn, *_previewOff;
    LMDHueControl *_hue;
    NSArray *_choices, *_keys, *_toggles;
    NSMutableArray *_labels, *_groups, *_switches;
}
- (UIButton *)button:(NSString *)name action:(SEL)action parent:(UIView *)parent {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    [button setTitle:name forState:UIControlStateNormal]; button.titleLabel.font = [LMDTheme font:13 semibold:YES];
    button.titleLabel.adjustsFontSizeToFitWidth = YES; button.layer.cornerRadius = 19;
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside]; [parent addSubview:button]; return button;
}
- (UILabel *)label:(NSString *)text size:(CGFloat)size {
    UILabel *label = [UILabel new]; label.text = text; label.font = [LMDTheme font:size semibold:NO]; [_scroll addSubview:label]; return label;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    _keys = @[@"monetStyle",@"theme",@"shape",@"compactRows"];
    _choices = @[LMDStyles(),@[@"light",@"dark",@"black"],@[@"expressive",@"rounded",@"square"],@[@1,@2]];
    _toggles = @[@"animations",@"showNotifications",@"showMedia"];
    NSDictionary *options = LMDReadOptions();
    _draft = [NSMutableDictionary dictionaryWithObject:options[@"monetHue"] forKey:@"monetHue"];
    for (NSString *key in [_keys arrayByAddingObjectsFromArray:_toggles]) _draft[key] = options[key];
    _cancel = [self button:@"Cancel" action:@selector(cancel) parent:self.view];
    _apply = [self button:@"Apply" action:@selector(apply) parent:self.view];
    _scroll = [UIScrollView new]; _scroll.delaysContentTouches = NO; [self.view addSubview:_scroll];
    self.automaticallyAdjustsScrollViewInsets = NO;
    _title = [self label:@"Colors & layout" size:28];
    _previewOn = [self label:@"Internet" size:16]; _previewOff = [self label:@"Bluetooth" size:16];
    for (UILabel *label in @[_previewOn,_previewOff]) { label.textAlignment = NSTextAlignmentCenter; label.clipsToBounds = YES; }
    _hue = [LMDHueControl new]; _hue.hue = [_draft[@"monetHue"] integerValue];
    [_hue addTarget:self action:@selector(hueChanged) forControlEvents:UIControlEventValueChanged]; [_scroll addSubview:_hue];
    _labels = [NSMutableArray array]; _groups = [NSMutableArray array]; _switches = [NSMutableArray array];
    NSArray *titles = @[@"Palette",@"Theme",@"Shape",@"Compact rows",@"Animations",@"Notifications",@"Media"];
    NSArray *names = @[@[@"Neutral",@"Soft",@"Bright",@"Bold"],@[@"Light",@"Dark",@"AMOLED"],@[@"Expressive",@"Round",@"Square"],@[@"One",@"Two"]];
    for (NSUInteger i=0;i<titles.count;i++) {
        [_labels addObject:[self label:titles[i] size:15]];
        if (i < _keys.count) {
            NSMutableArray *group = [NSMutableArray array];
            for (NSString *name in names[i]) {
                UIButton *button = [self button:name action:@selector(pick:) parent:_scroll];
                button.tag = 10*i + group.count; [group addObject:button];
            }
            [_groups addObject:group];
        } else {
            LMDMaterialSwitch *control = [LMDMaterialSwitch new]; control.tag = i-_keys.count;
            control.accessibilityLabel = titles[i]; control.on = [_draft[_toggles[control.tag]] boolValue];
            [control addTarget:self action:@selector(changeSwitch:) forControlEvents:UIControlEventValueChanged];
            [_scroll addSubview:control]; [_switches addObject:control];
        }
    }
    [self paint];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.view.bounds.size.width, cw = MIN(480,w-32), x = (w-cw)/2;
    _cancel.frame = CGRectMake(x,24,80,38); _apply.frame = CGRectMake(w-x-80,24,80,38);
    _scroll.frame = CGRectMake(0,70,w,self.view.bounds.size.height-70);
    _title.frame = CGRectMake(x,4,cw,38);
    _previewOn.frame = CGRectMake(x,56,cw/2-4,60); _previewOff.frame = CGRectMake(w/2+4,56,cw/2-4,60);
    _hue.frame = CGRectMake(x,128,cw,46);
    CGFloat y = 181;
    for (NSUInteger i=0;i<_groups.count;i++) {
        [_labels[i] setFrame:CGRectMake(x+4,y,cw-8,20)];
        NSArray *group = _groups[i]; CGFloat step = (cw+4)/group.count;
        for (NSUInteger j=0;j<group.count;j++) [group[j] setFrame:CGRectMake(x+step*j,y+26,step-4,40)];
        y += 80;
    }
    for (NSUInteger i=0;i<_switches.count;i++) {
        [_labels[i+_groups.count] setFrame:CGRectMake(x+4,y,cw-76,48)];
        [_switches[i] setFrame:CGRectMake(x+cw-64,y,64,48)]; y += 52;
    }
    _scroll.contentSize = CGSizeMake(w,y+24);
}
- (UIStatusBarStyle)preferredStatusBarStyle {
    return [_draft[@"theme"] isEqual:@"light"] ? UIStatusBarStyleDefault : UIStatusBarStyleLightContent;
}
- (void)paint {
    [self setNeedsStatusBarAppearanceUpdate];
    NSDictionary *p = [LMDTheme paletteForOptions:_draft];
    self.view.backgroundColor = [_draft[@"theme"] isEqual:@"black"] ? UIColor.blackColor : p[@"surface"];
    _title.textColor = p[@"on_surface"];
    for (UILabel *label in _labels) label.textColor = p[@"on_surface_variant"];
    _previewOn.backgroundColor = _apply.backgroundColor = p[@"primary"];
    _previewOff.backgroundColor = _cancel.backgroundColor = p[@"surface_container_high"];
    _previewOn.textColor = p[@"on_primary"]; _previewOff.textColor = p[@"on_surface"];
    BOOL square = [_draft[@"shape"] isEqual:@"square"];
    _previewOn.layer.cornerRadius = square ? 10 : [_draft[@"shape"] isEqual:@"rounded"] ? 30 : 20;
    _previewOff.layer.cornerRadius = square ? 10 : 30;
    [_apply setTitleColor:p[@"on_primary"] forState:UIControlStateNormal];
    [_cancel setTitleColor:p[@"on_surface"] forState:UIControlStateNormal];
    for (NSArray *group in _groups) for (UIButton *button in group) {
        NSInteger i = button.tag/10, j = button.tag%10;
        BOOL active = [_draft[_keys[i]] isEqual:_choices[i][j]];
        button.backgroundColor = p[active ? @"secondary_container" : @"surface_container_high"];
        [button setTitleColor:p[active ? @"on_secondary_container" : @"on_surface"] forState:UIControlStateNormal];
        button.layer.cornerRadius = active ? 20 : 12;
        button.accessibilityTraits = UIAccessibilityTraitButton | (active ? UIAccessibilityTraitSelected : 0);
    }
    for (LMDMaterialSwitch *control in _switches) control.palette = p;
}
- (void)hueChanged { _draft[@"monetHue"] = @(_hue.hue); [self paint]; }
- (void)pick:(UIButton *)button {
    NSInteger i = button.tag/10; _draft[_keys[i]] = _choices[i][button.tag%10]; [self paint];
}
- (void)changeSwitch:(LMDMaterialSwitch *)control { _draft[_toggles[control.tag]] = @(control.on); }
- (void)cancel { [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)apply {
    if (LMDWriteOptions(_draft)) [self cancel];
    else _title.text = @"Could not save changes";
}
@end

@interface LMDPreviewController : UIViewController
@end
@implementation LMDPreviewController {
    UIScrollView *_scroll;
    UIView *_header;
    UILabel *_heading, *_previewTitle, *_previewSubtitle;
    NSMutableArray *_labels, *_rows;
    NSMutableDictionary *_moduleSwitches;
    LMDSlider *_sampleSlider;
    LMDMaterialSwitch *_sampleSwitch;
    LMDProgress *_progress;
    LMDCard *_preview;
    LMDButton *_done, *_sampleButton, *_reset, *_restart;
}
- (UILabel *)label:(NSString *)text size:(CGFloat)size strong:(BOOL)strong {
    UILabel *label = [UILabel new]; label.text = text; label.font = [LMDTheme font:size semibold:strong];
    label.numberOfLines = 0; [_labels addObject:label]; return label;
}
- (void)addRow:(UIView *)view height:(CGFloat)height {
    [_scroll addSubview:view]; [_rows addObject:@{ @"view":view, @"height":@(height) }];
}
- (void)section:(NSString *)title { [self addRow:[self label:title size:18 strong:YES] height:36]; }
- (LMDMaterialSwitch *)switchRow:(NSString *)title action:(SEL)action {
    LMDListRow *row = [LMDListRow new]; row.titleLabel.text = title;
    LMDMaterialSwitch *control = [LMDMaterialSwitch new]; control.accessibilityLabel = title;
    [control addTarget:self action:action forControlEvents:UIControlEventValueChanged]; row.accessoryView = control;
    [self addRow:row height:52]; return control;
}
- (void)viewDidLoad {
    [super viewDidLoad]; [LMDTheme start];
    _labels = [NSMutableArray new]; _rows = [NSMutableArray new];
    _moduleSwitches = [NSMutableDictionary new];
    _scroll = [UIScrollView new]; _scroll.alwaysBounceVertical = YES; [self.view addSubview:_scroll];
    _header = [UIView new]; [self.view addSubview:_header];
    _heading = [self label:@"LegacyMD" size:24 strong:YES]; [_header addSubview:_heading];
    _done = [LMDButton new]; _done.tonal = YES; [_done setTitle:@"Done" forState:UIControlStateNormal];
    [_done addTarget:self action:@selector(done) forControlEvents:UIControlEventTouchUpInside]; [_header addSubview:_done];
    [self section:@"Component preview"];
    _preview = [LMDCard new];
    _previewTitle = [self label:@"Material components" size:20 strong:YES]; [_preview addSubview:_previewTitle];
    _previewSubtitle = [self label:@"Shared colors, typography and shape" size:13 strong:NO]; [_preview addSubview:_previewSubtitle];
    _sampleButton = [LMDButton new]; [_sampleButton setTitle:@"Open dialog" forState:UIControlStateNormal];
    [_sampleButton setImage:[LMDVectorIcon imageNamed:@"ic_settings_24dp" side:18] forState:UIControlStateNormal];
    _sampleButton.imageEdgeInsets = UIEdgeInsetsMake(0,-6,0,0);
    [_sampleButton addTarget:self action:@selector(dialog) forControlEvents:UIControlEventTouchUpInside]; [_preview addSubview:_sampleButton];
    _sampleSwitch = [LMDMaterialSwitch new]; _sampleSwitch.on = YES; _sampleSwitch.accessibilityLabel = @"Preview switch"; [_preview addSubview:_sampleSwitch];
    _sampleSlider = [LMDSlider new]; _sampleSlider.value = 0.6; _sampleSlider.accessibilityLabel = @"Preview slider";
    [_sampleSlider addTarget:self action:@selector(sampleChanged:) forControlEvents:UIControlEventValueChanged]; [_preview addSubview:_sampleSlider];
    _progress = [[LMDProgress alloc] initWithFrame:CGRectZero]; _progress.progress = 0.6; [_preview addSubview:_progress];
    [self addRow:_preview height:205];
    [self section:@"Status bar"];
    _moduleSwitches[@"statusBar"] = [self switchRow:@"Material status bar" action:@selector(moduleChanged:)];

    [self section:@"System modules"];

    NSArray *names = @[@"Quick Settings",@"Recents",@"Material Home",@"Material lock screen"];
    NSArray *modules = LMDModules();
    for (NSUInteger i=0;i<names.count;i++) {
        LMDMaterialSwitch *control = [self switchRow:names[i] action:@selector(moduleChanged:)];
        _moduleSwitches[modules[i]] = control;
    }
    BOOL russian = [NSLocale.preferredLanguages.firstObject hasPrefix:@"ru"];
    _moduleSwitches[@"gestures"] = [self switchRow:russian ? @"Навигация жестами" : @"Gesture navigation" action:@selector(moduleChanged:)];
    [self addRow:[self label:russian ? @"Снизу вверх — домой. Задержите палец для недавних." : @"Swipe up to go Home. Hold for Recents." size:13 strong:NO] height:48];
    _moduleSwitches[@"volume"] = [self switchRow:@"Material volume panel" action:@selector(moduleChanged:)];
    _moduleSwitches[@"apps"] = [self switchRow:@"Material You in all apps" action:@selector(moduleChanged:)];
    [self addRow:[self label:@"Reopen apps after switching this option." size:13 strong:NO] height:38];
    _restart = [LMDButton new];
    [_restart setTitle:[NSLocale.preferredLanguages.firstObject hasPrefix:@"ru"] ? @"Перезапустить SpringBoard" : @"Restart SpringBoard" forState:UIControlStateNormal];
    [_restart addTarget:self action:@selector(offerRestart) forControlEvents:UIControlEventTouchUpInside];
    [self addRow:_restart height:48];
    _reset = [LMDButton new]; _reset.tonal = YES; [_reset setTitle:@"Reset appearance and modules" forState:UIControlStateNormal];
    [_reset addTarget:self action:@selector(reset) forControlEvents:UIControlEventTouchUpInside]; [self addRow:_reset height:48];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:LMDThemeDidChangeNotification object:nil];
    [self refresh];
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews]; CGSize size = self.view.bounds.size; CGFloat top = self.topLayoutGuide.length;
    _header.frame = CGRectMake(0,top,size.width,60); _heading.frame = CGRectMake(16,0,size.width-116,60);
    _done.frame = CGRectMake(size.width-88,6,72,48);
    _scroll.frame = CGRectMake(0,top+60,size.width,MAX(0,size.height-top-60));
    CGFloat inset = [LMDTheme spacing], w = size.width-2*inset, y = 8;
    for (NSDictionary *row in _rows) {
        UIView *view = row[@"view"];
        if (view.hidden) continue;
        CGFloat h = [row[@"height"] floatValue]; view.frame = CGRectMake(inset,y,w,h); y += h+8;
    }
    _scroll.contentSize = CGSizeMake(size.width,y+12);
    _previewTitle.frame = CGRectMake(16,12,w-32,32); _previewSubtitle.frame = CGRectMake(16,44,w-32,34);
    _sampleButton.frame = CGRectMake(16,82,w-106,48); _sampleSwitch.frame = CGRectMake(w-80,82,64,48);
    _sampleSlider.frame = CGRectMake(16,136,w-32,48); _progress.frame = CGRectMake(16,188,w-32,4);
}
- (UIStatusBarStyle)preferredStatusBarStyle { return [LMDTheme dark] ? UIStatusBarStyleLightContent : UIStatusBarStyleDefault; }
- (void)refresh {
    [self setNeedsStatusBarAppearanceUpdate];
    NSDictionary *options = [LMDTheme options];
    self.view.backgroundColor = [LMDTheme color:@"surface"]; _header.backgroundColor = [LMDTheme color:@"surface_container_low"];
    for (UILabel *label in _labels) label.textColor = [LMDTheme color:@"on_surface"];
    _previewSubtitle.textColor = [LMDTheme color:@"on_surface_variant"];
    _restart.hidden = !LMDNeedsRespring(options);
    for (NSString *module in _moduleSwitches) [(LMDMaterialSwitch *)_moduleSwitches[module] setOn:[options[@"modules"][module] boolValue]];
    [self.view setNeedsLayout];
}
- (void)offerRestart { LMDOfferRespring(self); }
- (void)moduleChanged:(LMDMaterialSwitch *)sender {
    for (NSString *key in _moduleSwitches) {
        if (_moduleSwitches[key] != sender) continue;
        NSDictionary *before = LMDReadOptions();
        if ([before[@"modules"][key] boolValue] == sender.on) return;
        if (!LMDWriteOptions(@{@"modules":@{key:@(sender.on)}})) {
            sender.on = [before[@"modules"][key] boolValue];
            [[[UIAlertView alloc] initWithTitle:@"LegacyMD" message:@"Could not save options." delegate:nil cancelButtonTitle:@"OK" otherButtonTitles:nil] show];
            return;
        }
        if ([@[@"springboard",@"lockScreen",@"statusBar"] containsObject:key] && LMDNeedsRespring(LMDReadOptions()))
            [self offerRestart];
        return;
    }
}
- (void)sampleChanged:(LMDSlider *)sender { [_progress setProgress:sender.value animated:NO]; }
- (void)dialog {
    LMDDialog *dialog = [LMDDialog dialogWithTitle:@"Material dialog" message:@"The dialog uses the same theme as the rest of LegacyMD." confirmation:nil];
    [self presentViewController:dialog animated:[LMDTheme duration:0.2]>0 completion:nil];
}
- (void)reset {
    __weak LMDPreviewController *weakSelf = self;
    LMDDialog *dialog = [LMDDialog dialogWithTitle:@"Reset preferences?" message:@"Restore the default colors, shape, animations and module preferences." confirmation:^{
        if (!LMDResetOptions()) {
            [[[UIAlertView alloc] initWithTitle:@"LegacyMD" message:@"Could not reset options." delegate:nil cancelButtonTitle:@"OK" otherButtonTitles:nil] show];
            return;
        }
        if (LMDNeedsRespring(LMDReadOptions())) [weakSelf offerRestart];
    }];
    [self presentViewController:dialog animated:[LMDTheme duration:0.2]>0 completion:nil];
}
- (void)done { [self dismissViewControllerAnimated:[LMDTheme duration:0.2]>0 completion:nil]; }
@end

@interface LMDRootListController : PSListController
@end
@implementation LMDRootListController
- (NSArray *)specifiers {
    if (!_specifiers) _specifiers = [[self loadSpecifiersFromPlistName:@"Root" target:self] mutableCopy];
    return _specifiers;
}
- (void)showAppearance {
    LMDAppearanceController *controller = [LMDAppearanceController new];
    controller.modalPresentationStyle = UIModalPresentationFullScreen;
    [self presentViewController:controller animated:[LMDTheme duration:0.2]>0 completion:nil];
}
- (void)showRecents {
    LMDRecentsController *controller = [LMDRecentsController new];
    controller.modalPresentationStyle = UIModalPresentationFullScreen;
    [self presentViewController:controller animated:[LMDTheme duration:0.2]>0 completion:nil];
}
- (void)showLock {
    LMDLockController *controller = [LMDLockController new];
    controller.modalPresentationStyle = UIModalPresentationFullScreen;
    [self presentViewController:controller animated:[LMDTheme duration:0.2]>0 completion:nil];
}
- (void)showHome {
    LMDHomeController *controller = [LMDHomeController new];
    controller.modalPresentationStyle = UIModalPresentationFullScreen;
    [self presentViewController:controller animated:YES completion:nil];
}
- (void)showStatusBar {
    LMDStatusController *controller = [LMDStatusController new];
    controller.modalPresentationStyle = UIModalPresentationFullScreen;
    [self presentViewController:controller animated:YES completion:nil];
}
- (void)showPreview {
    LMDPreviewController *controller = [LMDPreviewController new];
    controller.modalPresentationStyle = UIModalPresentationFullScreen;
    [self presentViewController:controller animated:YES completion:nil];
}
- (id)readStatus:(id)specifier {
    if ([NSFileManager.defaultManager fileExistsAtPath:[LMDStateDirectory stringByAppendingPathComponent:@"DISABLE"]]) return @"Disabled";
    NSString *status = [NSString stringWithContentsOfFile:[LMDStateDirectory stringByAppendingPathComponent:@"STATUS"] encoding:NSUTF8StringEncoding error:NULL];
    return status ?: @"Waiting for SpringBoard";
}
@end
