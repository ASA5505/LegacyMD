// SPDX-License-Identifier: GPL-3.0-only
#import "LMDStatusController.h"
#import "LMDControls.h"
#import "LMDVectorIcon.h"
#import "LMDStatusBattery.h"
#import "LMDRespring.h"

@implementation LMDStatusController {
    BOOL _stock;
    NSMutableDictionary *_draft;
    UIScrollView *_scroll;
    NSMutableArray *_rows;
    NSMutableDictionary *_switches, *_groups, *_sliders, *_values;
    LMDCard *_preview;
    UILabel *_clock, *_carrier, *_network, *_percent;
    UIImageView *_wifi, *_cell, *_dnd;
    NSMutableDictionary *_extraIcons;
    LMDStatusBattery *_battery;
    LMDButton *_cancel, *_apply;
}

- (UILabel *)label:(NSString *)text size:(CGFloat)size {
    UILabel *label = [UILabel new];
    label.text = text; label.font = [LMDTheme roundedFont:size semibold:NO];
    label.textColor = [LMDTheme color:@"on_surface"]; label.numberOfLines = 0;
    return label;
}
- (void)row:(UIView *)view height:(CGFloat)height {
    [_scroll addSubview:view]; [_rows addObject:@{@"view":view,@"height":@(height)}];
}
- (void)section:(NSString *)title {
    UILabel *label = [self label:title size:18]; label.font = [LMDTheme roundedFont:18 semibold:YES];
    [self row:label height:32];
}
- (void)choices:(NSString *)key titles:(NSArray *)titles values:(NSArray *)values {
    UIView *row = [UIView new]; NSMutableArray *buttons = [NSMutableArray array];
    for (NSUInteger i=0;i<titles.count;i++) {
        LMDButton *button = [LMDButton new];
        [button setTitle:titles[i] forState:UIControlStateNormal];
        button.accessibilityIdentifier = key; button.tag = i;
        [button addTarget:self action:@selector(pick:) forControlEvents:UIControlEventTouchUpInside];
        [row addSubview:button]; [buttons addObject:button];
    }
    _groups[key] = @{@"buttons":buttons,@"values":values};
    [self row:row height:buttons.count == 5 ? 92 : 44];
}
- (void)toggle:(NSString *)key title:(NSString *)title {
    LMDListRow *row = [LMDListRow new]; row.titleLabel.text = title;
    LMDMaterialSwitch *control = [LMDMaterialSwitch new]; control.accessibilityLabel = title;
    control.accessibilityIdentifier = key; control.on = [_draft[key] boolValue];
    [control addTarget:self action:@selector(toggleChanged:) forControlEvents:UIControlEventValueChanged];
    row.accessoryView = control; _switches[key] = control;
    [self row:row height:52];
}
- (void)slider:(NSString *)key title:(NSString *)title min:(float)min max:(float)max {
    UILabel *label = [self label:title size:15]; _values[key] = label;
    label.accessibilityIdentifier = title; [self row:label height:28];
    LMDSlider *slider = [LMDSlider new]; slider.minimumValue = min; slider.maximumValue = max;
    slider.stepValue = [key isEqual:@"scale"] ? 0.05 : 1;
    slider.value = [_draft[key] floatValue]; slider.accessibilityLabel = title; slider.accessibilityIdentifier = key;
    [slider addTarget:self action:@selector(sliderChanged:) forControlEvents:UIControlEventValueChanged]; _sliders[key] = slider;
    [self row:slider height:48];
}
- (void)viewDidLoad {
    [super viewDidLoad]; [LMDTheme start];
    NSDictionary *options = LMDReadOptions();
    _stock = ![options[@"modules"][@"statusBar"] boolValue];
    _draft = [options[_stock ? @"stockStatusBar" : @"statusBar"] mutableCopy];
    _rows = [NSMutableArray new]; _switches = [NSMutableDictionary new]; _groups = [NSMutableDictionary new];
    _sliders = [NSMutableDictionary new]; _values = [NSMutableDictionary new];
    self.view.backgroundColor = [LMDTheme color:@"surface"];
    self.automaticallyAdjustsScrollViewInsets = NO;
    _scroll = [UIScrollView new]; _scroll.delaysContentTouches = NO; [self.view addSubview:_scroll];
    _cancel = [LMDButton new]; _cancel.tonal = YES; [_cancel setTitle:@"Cancel" forState:UIControlStateNormal];
    [_cancel addTarget:self action:@selector(cancel) forControlEvents:UIControlEventTouchUpInside]; [self.view addSubview:_cancel];
    _apply = [LMDButton new]; [_apply setTitle:@"Apply" forState:UIControlStateNormal];
    [_apply addTarget:self action:@selector(apply) forControlEvents:UIControlEventTouchUpInside]; [self.view addSubview:_apply];
    if (_stock) {
        [self section:@"iOS status bar"];
        [self row:[self label:@"iOS follows system settings. Left and Right also enable battery percentage." size:14] height:50];
        NSDictionary *titles = @{@"clock":@"Clock", @"carrier":@"Carrier name", @"cellular":@"Mobile signal",
            @"wifi":@"Wi-Fi", @"networkType":@"Mobile data type", @"battery":@"Battery icon",
            @"percent":@"Battery percentage", @"location":@"Location", @"rotation":@"Rotation lock",
            @"alarm":@"Alarm", @"bluetooth":@"Bluetooth", @"vpn":@"VPN", @"dnd":@"Do Not Disturb",
            @"airplane":@"Airplane mode"};
        for (NSString *key in LMDStockStatusKeys()) {
            if ([key isEqual:@"percent"]) {
                [self toggle:@"showPercent" title:@"Battery percentage"];
                [self choices:key titles:@[@"iOS",@"Left",@"Right",@"Left of battery",@"Right of battery"]
                         values:@[@"system",@"left",@"right",@"batteryLeft",@"batteryRight"]];
                for (LMDButton *button in _groups[key][@"buttons"])
                    button.accessibilityLabel = [NSString stringWithFormat:@"Battery percentage, %@",button.currentTitle];
                continue;
            }
            [self section:titles[key]];
            [self choices:key titles:@[[key isEqual:@"clock"] ? @"Center" : @"iOS",@"Left",@"Right",@"Hide"]
                     values:@[@"system",@"left",@"right",@"hidden"]];
            for (LMDButton *button in _groups[key][@"buttons"])
                button.accessibilityLabel = [NSString stringWithFormat:@"%@, %@",titles[key],button.currentTitle];
        }
    } else {
        [self section:@"Status bar"];
        _preview = [LMDCard new]; [self row:_preview height:52];
        _clock = [self label:@"9:41" size:13]; _clock.font = [LMDTheme roundedFont:13 semibold:YES];
        _carrier = [self label:@"Carrier" size:11]; _network = [self label:@"3G" size:10]; _percent = [self label:@"87%" size:11];
        _wifi = [UIImageView new]; _cell = [UIImageView new]; _dnd = [UIImageView new];
        _wifi.image = [LMDVectorIcon imageNamed:@"ic_wifi_3" height:12.58]; _cell.image = [LMDVectorIcon imageNamed:@"ic_mobile_4_4_bar" height:12];
        _dnd.image = [LMDVectorIcon imageNamed:@"qs_dnd_icon_on" height:14];
        _extraIcons = [NSMutableDictionary dictionary];
        NSDictionary *names = @{@"location":@"qs_location_icon_on",@"rotation":@"qs_auto_rotate_icon_off",
          @"alarm":@"ic_alarm",@"bluetooth":@"qs_bluetooth_icon_on",@"vpn":@"ic_qs_vpn",@"airplane":@"qs_airplane_icon_on"};
        for (NSString *key in names) {
            UIImageView *icon = [UIImageView new]; icon.image = [LMDVectorIcon imageNamed:names[key] height:13];
            _extraIcons[key] = icon; [_preview addSubview:icon];
        }
        _battery = [LMDStatusBattery new]; _battery.level = 87;
        for (UIView *view in @[_clock,_carrier,_network,_percent,_wifi,_cell,_dnd,_battery]) [_preview addSubview:view];
        [self section:@"Clock"];
        [self choices:@"clock" titles:@[@"Left",@"Center",@"Right",@"Hide"] values:@[@"left",@"center",@"right",@"hidden"]];
        [self toggle:@"carrier" title:@"Carrier name"];
        [self section:@"Battery"];
        [self toggle:@"battery" title:@"Battery icon"];
        [self choices:@"batteryPercent" titles:@[@"Inside",@"Outside",@"Hide"] values:@[@"inside",@"outside",@"hidden"]];
        [self section:@"Indicators"];
        [self toggle:@"wifi" title:@"Wi-Fi"];
        [self toggle:@"cellular" title:@"Mobile signal"];
        [self toggle:@"networkType" title:@"Mobile data type"];
        [self toggle:@"location" title:@"Location"];
        [self toggle:@"rotation" title:@"Rotation lock"];
        [self toggle:@"alarm" title:@"Alarm"];
        [self toggle:@"bluetooth" title:@"Bluetooth"];
        [self toggle:@"vpn" title:@"VPN"];
        [self toggle:@"dnd" title:@"Do Not Disturb"];
        [self toggle:@"airplane" title:@"Airplane mode"];
        [self toggle:@"other" title:@"Other status icons"];
        [self section:@"Size & spacing"];
        [self slider:@"scale" title:@"Icon scale" min:0.8 max:1.2];
        [self slider:@"padding" title:@"Edge inset" min:2 max:16];
        [self slider:@"spacing" title:@"Icon spacing" min:0 max:8];
    }
    LMDButton *reset = [LMDButton new]; reset.tonal = YES; [reset setTitle:@"Restore defaults" forState:UIControlStateNormal];
    [reset addTarget:self action:@selector(reset) forControlEvents:UIControlEventTouchUpInside]; [self row:reset height:44];
    [self refresh];
}
- (void)layoutPreview {
    if (_stock) return;
    CGFloat w = _preview.bounds.size.width, h = _preview.bounds.size.height;
    if (w <= 0) return;
    CGFloat scale = [_draft[@"scale"] floatValue], pad = [_draft[@"padding"] floatValue], gap = [_draft[@"spacing"] floatValue];
    UIColor *ink = [LMDTheme color:@"on_surface"];
    for (UIImageView *v in @[_wifi,_cell,_dnd]) v.tintColor = ink;
    _wifi.hidden = ![_draft[@"wifi"] boolValue]; _cell.hidden = ![_draft[@"cellular"] boolValue];
    _network.hidden = ![_draft[@"networkType"] boolValue]; _dnd.hidden = ![_draft[@"dnd"] boolValue];
    _battery.hidden = ![_draft[@"battery"] boolValue]; _battery.showPercent = [_draft[@"batteryPercent"] isEqual:@"inside"];
    _battery.darkBackground = [LMDTheme dark]; _percent.hidden = _battery.hidden || ![_draft[@"batteryPercent"] isEqual:@"outside"];
    _clock.hidden = [_draft[@"clock"] isEqual:@"hidden"]; _carrier.hidden = ![_draft[@"carrier"] boolValue];
    NSMutableArray *right = [@[_percent,_battery,_cell,_wifi,_network,_dnd] mutableCopy];
    for (NSString *key in @[@"location",@"rotation",@"alarm",@"bluetooth",@"vpn",@"airplane"]) {
        UIImageView *icon = _extraIcons[key];
        icon.tintColor = ink; icon.hidden = ![_draft[key] boolValue]; [right addObject:icon];
    }
    CGFloat needed = 0;
    for (UIView *v in right) if (!v.hidden) {
        CGSize size = v == _battery ? [_battery sizeThatFits:CGSizeMake(0,13)] :
            [v isKindOfClass:UIImageView.class] ? ((UIImageView *)v).image.size : [(UILabel *)v sizeThatFits:CGSizeMake(100,24)];
        needed += size.width*scale+gap;
    }
    if (needed > w-2*pad-45) {
        for (NSString *key in @[@"airplane",@"vpn",@"bluetooth",@"alarm"]) {
            UIImageView *icon = _extraIcons[key];
            if (!icon.hidden && needed > w-2*pad-45) { icon.hidden = YES; needed -= icon.image.size.width*scale+gap; }
        }
    }
    CGFloat rightX = w-pad;
    for (UIView *v in right) {
        if (v.hidden) continue;
        CGSize size;
        if (v == _battery) size = [_battery sizeThatFits:CGSizeMake(0,13)];
        else if ([v isKindOfClass:UIImageView.class]) size = ((UIImageView *)v).image.size;
        else size = [(UILabel *)v sizeThatFits:CGSizeMake(100,24)];
        size.width *= scale; size.height *= scale;
        v.frame = CGRectMake(rightX-size.width,(h-size.height)/2,size.width,size.height);
        rightX -= size.width+gap;
    }
    CGSize cs = [_clock sizeThatFits:CGSizeMake(100,24)]; cs.width*=scale; cs.height*=scale;
    NSString *position = _draft[@"clock"];
    CGFloat x = [position isEqual:@"center"] ? MIN((w-cs.width)/2,rightX-cs.width) :
        [position isEqual:@"right"] ? rightX-cs.width : pad;
    _clock.frame = CGRectMake(MAX(pad,x),(h-cs.height)/2,cs.width,cs.height);
    CGSize carrier = [_carrier sizeThatFits:CGSizeMake(80,24)];
    CGFloat carrierX = [position isEqual:@"left"] && !_clock.hidden ? CGRectGetMaxX(_clock.frame)+gap : pad;
    _carrier.frame = CGRectMake(carrierX,(h-carrier.height)/2,MAX(0,MIN(carrier.width,rightX-carrierX)),carrier.height);
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews]; CGFloat w = self.view.bounds.size.width, top = self.topLayoutGuide.length;
    _cancel.frame = CGRectMake(16,top+6,84,44); _apply.frame = CGRectMake(w-100,top+6,84,44);
    _scroll.frame = CGRectMake(0,top+58,w,self.view.bounds.size.height-top-58);
    CGFloat y = 8, content = w-32;
    for (NSDictionary *row in _rows) {
        UIView *v = row[@"view"]; CGFloat height = [row[@"height"] doubleValue]; v.frame = CGRectMake(16,y,content,height); y += height+5;
        for (NSDictionary *group in _groups.allValues) {
            NSArray *buttons = group[@"buttons"];
            if ([buttons.firstObject superview] != v) continue;
            for (NSUInteger i=0;i<buttons.count;i++) {
                BOOL second = buttons.count == 5 && i >= 3;
                NSUInteger columns = buttons.count == 5 ? (second ? 2 : 3) : buttons.count;
                CGFloat bw = (content-4*(columns-1))/columns;
                [buttons[i] setFrame:CGRectMake((second ? i-3 : i)*(bw+4),second ? 48 : 0,bw,44)];
            }
        }
    }
    _scroll.contentSize = CGSizeMake(w,y+16); [self layoutPreview];
}
- (void)refresh {
    for (NSString *key in _groups) {
        NSDictionary *group = _groups[key]; NSArray *buttons = group[@"buttons"], *values = group[@"values"];
        for (NSUInteger i=0;i<buttons.count;i++) {
            LMDButton *button = buttons[i]; BOOL selected = [_draft[key] isEqual:values[i]];
            button.tonal = !selected; button.accessibilityTraits = UIAccessibilityTraitButton | (selected ? UIAccessibilityTraitSelected : 0);
        }
    }
    for (NSString *key in _switches) {
        BOOL on = [_draft[key] boolValue];
        if ([key isEqual:@"showPercent"]) {
            NSString *position = _draft[@"percent"];
            on = ![position isEqual:@"hidden"];
            if ([position isEqual:@"system"]) {
                on = CFPreferencesGetAppBooleanValue(CFSTR("SBShowBatteryPercentage"), CFSTR("com.apple.springboard"), NULL) ||
                     CFPreferencesGetAppBooleanValue(CFSTR("SBShowBatteryLevel"), CFSTR("com.apple.springboard"), NULL);
            }
        }
        [(LMDMaterialSwitch *)_switches[key] setOn:on];
    }
    for (NSString *key in _sliders) {
        LMDSlider *slider = _sliders[key]; slider.value = [_draft[key] floatValue];
        UILabel *label = _values[key];
        label.text = [NSString stringWithFormat:@"%@  %@",label.accessibilityIdentifier,[key isEqual:@"scale"] ? [NSString stringWithFormat:@"%.0f%%",slider.value*100] : [NSString stringWithFormat:@"%.0f pt",slider.value]];
    }
    [self layoutPreview];
}
- (void)pick:(LMDButton *)sender { NSString *key = sender.accessibilityIdentifier; _draft[key] = _groups[key][@"values"][sender.tag]; [self refresh]; }
- (void)toggleChanged:(LMDMaterialSwitch *)sender {
    if ([sender.accessibilityIdentifier isEqual:@"showPercent"])
        _draft[@"percent"] = sender.on ? @"right" : @"hidden";
    else _draft[sender.accessibilityIdentifier] = @(sender.on);
    [self refresh];
}
- (void)sliderChanged:(LMDSlider *)sender { NSString *key = sender.accessibilityIdentifier; _draft[key] = @([key isEqual:@"scale"] ? roundf(sender.value*20)/20 : roundf(sender.value)); [self refresh]; }
- (void)reset { _draft = [(_stock ? LMDDefaultStockStatusOptions() : LMDDefaultStatusOptions()) mutableCopy]; [self refresh]; }
- (void)cancel { [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)apply {
    if (!LMDWriteOptions(@{(_stock ? @"stockStatusBar" : @"statusBar"):_draft})) {
        [[[UIAlertView alloc] initWithTitle:@"LegacyMD" message:@"Could not save options." delegate:nil cancelButtonTitle:@"OK" otherButtonTitles:nil] show]; return;
    }
    if (LMDNeedsRespring(LMDReadOptions())) LMDOfferRespring(self);
    else [self cancel];
}
@end
