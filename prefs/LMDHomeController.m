// SPDX-License-Identifier: GPL-3.0-only
#import "LMDHomeController.h"
#import "LMDControls.h"
#import "LMDRespring.h"

@implementation LMDHomeController {
    UIScrollView *_list;
    UILabel *_title;
    LMDButton *_back, *_restart;
    BOOL _offeredRestart;
    NSString *_page, *_bundle, *_pickerPack;
    NSInteger _sheet;
    NSDictionary *_options, *_apps;
    NSArray *_ids, *_art;
    CGFloat _y, _width, _offset;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [LMDTheme color:@"surface"];
    _title = [UILabel new]; _title.font = [LMDTheme roundedFont:21 semibold:YES];
    _title.textColor = [LMDTheme color:@"on_surface"]; _title.adjustsFontSizeToFitWidth = YES;
    [self.view addSubview:_title];
    _back = [LMDButton new]; _back.tonal = YES;
    [_back addTarget:self action:@selector(back) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_back];
    _list = [UIScrollView new]; _list.delaysContentTouches = NO; [self.view addSubview:_list];
    _restart = [LMDButton new]; _restart.tonal = YES;
    [_restart setTitle:[NSLocale.preferredLanguages.firstObject hasPrefix:@"ru"] ?
        @"Перезапустить SpringBoard" : @"Restart SpringBoard" forState:UIControlStateNormal];
    [_restart addTarget:self action:@selector(offerRestart) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_restart];
    _apps = [NSDictionary dictionaryWithContentsOfFile:[LMDStateDirectory stringByAppendingPathComponent:@"HomeApps.plist"]] ?: @{};
    _ids = [_apps keysSortedByValueUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
    _options = LMDReadOptions()[@"home"];
}
- (UIStatusBarStyle)preferredStatusBarStyle { return [LMDTheme dark] ? UIStatusBarStyleLightContent : UIStatusBarStyleDefault; }
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat top = self.topLayoutGuide.length, w = self.view.bounds.size.width;
    _title.frame = CGRectMake(16,top,w-120,64); _back.frame = CGRectMake(w-92,top+8,76,48);
    CGFloat bottom = self.view.bounds.size.height;
    _restart.frame = CGRectMake(16,bottom-56,w-32,44);
    _list.frame = CGRectMake(0,top+64,w,MAX(0,bottom-top-128));
    if (_width != w-32) { _width = w-32; [self render]; }
}
- (void)back {
    if (_bundle) { _bundle = nil; [self render]; _list.contentOffset = CGPointMake(0,_offset); }
    else if (_page) { _page = nil; [self render]; }
    else [self dismissViewControllerAnimated:YES completion:nil];
}
- (void)offerRestart {
    _offeredRestart = YES;
    LMDOfferHomeRespring(self);
}
- (BOOL)save:(NSDictionary *)values {
    if (!LMDWriteOptions(@{@"home":values})) {
        [[[UIAlertView alloc] initWithTitle:@"LegacyMD" message:@"Could not save options." delegate:nil cancelButtonTitle:@"OK" otherButtonTitles:nil] show];
        return NO;
    }
    _options = LMDReadOptions()[@"home"];
    return YES;
}
- (void)heading:(NSString *)text {
    UILabel *label = [UILabel new]; label.text = text; label.numberOfLines = 0;
    label.font = [LMDTheme roundedFont:14 semibold:YES]; label.textColor = [LMDTheme color:@"primary"];
    CGFloat h = ceil([label sizeThatFits:CGSizeMake(_width,CGFLOAT_MAX)].height);
    label.frame = CGRectMake(16,_y+14,_width,h); [_list addSubview:label]; _y += h+24;
}
- (void)button:(NSString *)text action:(SEL)action tag:(NSInteger)tag selected:(BOOL)selected {
    LMDButton *b = [LMDButton new]; b.tonal = !selected; b.tag = tag;
    b.frame = CGRectMake(16,_y,_width,48); [b setTitle:text forState:UIControlStateNormal];
    b.titleLabel.adjustsFontSizeToFitWidth = YES;
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [_list addSubview:b]; _y += 56;
}
- (void)toggle:(NSString *)text key:(NSString *)key on:(BOOL)on {
    LMDListRow *row = [[LMDListRow alloc] initWithFrame:CGRectMake(16,_y,_width,56)];
    row.titleLabel.text = text; row.titleLabel.numberOfLines = 2;
    LMDMaterialSwitch *s = [LMDMaterialSwitch new]; s.on = on;
    s.accessibilityIdentifier = key; s.accessibilityLabel = text;
    [s addTarget:self action:@selector(changed:) forControlEvents:UIControlEventValueChanged];
    row.accessoryView = s; [_list addSubview:row]; _y += 56;
}
- (void)render {
    for (UIView *v in _list.subviews) if ([v isKindOfClass:LMDButton.class] || [v isKindOfClass:LMDListRow.class] ||
        [v isKindOfClass:UILabel.class] || [v isKindOfClass:LMDSlider.class] || [v isKindOfClass:UIButton.class]) [v removeFromSuperview];
    _y = 4;
    [_back setTitle:_page ? @"Back" : @"Done" forState:UIControlStateNormal];
    if (_bundle) {
        _title.text = _apps[_bundle];
        NSString *selected = _options[@"overrides"][_bundle];
        [self button:@"Use pack default" action:@selector(pick:) tag:-1 selected:!selected];
        [self button:@"Original iOS icon" action:@selector(pick:) tag:-2 selected:[selected isEqual:@"original"]];
        NSArray *packs = LMDHomePacks();
        for (NSInteger i=0;i<4;i++) {
            LMDButton *tab = [LMDButton new];
            tab.tag = i; tab.tonal = ![packs[i] isEqual:_pickerPack];
            tab.frame = CGRectMake(16+(i%2)*(_width+6)/2,_y+(i/2)*50,(_width-6)/2,44);
            [tab setTitle:packs[i] forState:UIControlStateNormal];
            [tab addTarget:self action:@selector(changePicker:) forControlEvents:UIControlEventTouchUpInside];
            [_list addSubview:tab];
        }
        _y += 104;
        NSString *folder = LMDPackDirectory(_pickerPack);
        NSString *dir = [LMDResourceDirectory stringByAppendingPathComponent:[@"home/" stringByAppendingString:folder]];
        NSArray *files = [NSFileManager.defaultManager contentsOfDirectoryAtPath:dir error:NULL];
        NSArray *sorted = [[files filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"SELF ENDSWITH '.png'"]] sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
            BOOL first = [a hasPrefix:@"com.apple."], second = [b hasPrefix:@"com.apple."];
            if (first != second) return first ? NSOrderedAscending : NSOrderedDescending;
            return [a localizedCaseInsensitiveCompare:b];
        }];
        NSInteger count = sorted.count, pages = MAX(1,(count+19)/20);
        _sheet = MAX(0,MIN(_sheet,pages-1));
        if (pages > 1) {
            for (NSInteger i=0;i<2;i++) {
                LMDButton *nav = [LMDButton new]; nav.tonal = YES; nav.tag = i ? 1 : -1;
                nav.frame = CGRectMake(16+(i ? _width-82 : 0),_y,82,44);
                [nav setTitle:i ? @"Next" : @"Prev" forState:UIControlStateNormal];
                nav.enabled = i ? _sheet+1<pages : _sheet>0;
                [nav addTarget:self action:@selector(flip:) forControlEvents:UIControlEventTouchUpInside];
                [_list addSubview:nav];
            }
            UILabel *number = [[UILabel alloc] initWithFrame:CGRectMake(98,_y,_width-164,44)];
            number.text = [NSString stringWithFormat:@"%ld / %ld",(long)_sheet+1,(long)pages];
            number.textColor = [LMDTheme color:@"on_surface"]; number.textAlignment = NSTextAlignmentCenter;
            number.font = [LMDTheme roundedFont:14 semibold:YES]; [_list addSubview:number]; _y += 52;
        }
        NSMutableArray *keys = [NSMutableArray array];
        CGFloat cell = _width/4;
        for (NSInteger i=0;i<MIN(20,count-_sheet*20);i++) {
            NSString *name = [sorted[_sheet*20+i] stringByDeletingPathExtension];
            NSString *key = [folder isEqual:@"google"] ? name : [NSString stringWithFormat:@"%@:%@",folder,name];
            [keys addObject:key];
            UIButton *icon = [UIButton buttonWithType:UIButtonTypeCustom]; icon.tag = i;
            icon.frame = CGRectMake(16+(i%4)*cell+(cell-52)/2,_y+(i/4)*64+6,52,52);
            icon.imageView.contentMode = UIViewContentModeScaleAspectFit;
            icon.accessibilityLabel = _apps[name] ?: name;
            if ([selected isEqual:key]) {
                icon.layer.cornerRadius = 12; icon.layer.borderWidth = 3;
                icon.layer.borderColor = [LMDTheme color:@"primary"].CGColor;
                icon.accessibilityTraits |= UIAccessibilityTraitSelected;
            }
            [icon setImage:LMDPackImage(folder,name) forState:UIControlStateNormal];
            [icon addTarget:self action:@selector(pick:) forControlEvents:UIControlEventTouchUpInside];
            [_list addSubview:icon];
        }
        _art = [keys copy];
        _y += ((_art.count+3)/4)*64;
    } else if (_page) {
        BOOL hide = [_page isEqual:@"hidden"], edit = [_page isEqual:@"overrides"];
        _title.text = hide ? @"Hidden apps" : edit ? @"Custom icons" : @"Favorites";
        [self heading:!_ids.count ? @"Restart SpringBoard to refresh the app list." :
            hide ? @"Switch on to hide from Home and search. Settings stays visible." :
            edit ? @"Choose an app to change its icon." : @"Select up to four apps in the order you want them shown."];
        for (NSString *key in _ids) {
            if (edit) { [self button:_apps[key] action:@selector(app:) tag:[_ids indexOfObject:key] selected:NO]; continue; }
            if (hide && [key isEqual:@"com.apple.Preferences"]) continue;
            if (!hide && [_options[@"hidden"] containsObject:key]) continue;
            NSUInteger index = [_options[_page] indexOfObject:key];
            NSString *label = !hide && index != NSNotFound ? [NSString stringWithFormat:@"%lu   %@",(unsigned long)index+1,_apps[key]] : _apps[key];
            [self toggle:label key:key on:index != NSNotFound];
        }
    } else {
        _title.text = @"Home screen";
        [self heading:@"Icon pack · iOS & Material Home"];
        NSArray *packs = LMDHomePacks();
        NSString *selected = [_options[@"themedIcons"] boolValue] ? _options[@"pack"] : @"Original";
        for (NSInteger i=0;i<(NSInteger)packs.count;i++) {
            [self button:packs[i] action:@selector(pack:) tag:i selected:[selected isEqual:packs[i]]];
            LMDButton *row = (LMDButton *)_list.subviews.lastObject;
            row.accessibilityTraits = UIAccessibilityTraitButton | ([selected isEqual:packs[i]] ? UIAccessibilityTraitSelected : 0);
            NSString *folder = LMDPackDirectory(packs[i]);
            if (!folder) continue;
            NSArray *samples = i == 0 ? @[@"dialer",@"messages",@"photos"] :
                [folder isEqual:@"lineage"] ? @[@"Dialer",@"Messaging",@"Gallery2"] :
                @[@"com.apple.mobilephone",@"com.apple.MobileSMS",@"com.apple.mobileslideshow"];
            row.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
            row.contentEdgeInsets = UIEdgeInsetsMake(0,20,0,124);
            for (NSInteger j=0;j<3;j++) {
                UIImageView *preview = [[UIImageView alloc] initWithImage:LMDPackImage(folder,samples[j])];
                preview.frame = CGRectMake(_width-122+36*j,8,32,32); [row addSubview:preview];
            }
        }
        [self button:@"Custom icons" action:@selector(page:) tag:2 selected:NO];
        [self heading:@"Material Home only"];
        [self button:@"Hidden apps" action:@selector(page:) tag:0 selected:NO];
        [self button:@"Favorites" action:@selector(page:) tag:1 selected:NO];
        [self heading:@"Icon size"];
        LMDSlider *slider = [[LMDSlider alloc] initWithFrame:CGRectMake(16,_y,_width,48)];
        slider.minimumValue = 0.75; slider.maximumValue = 1; slider.stepValue = 0.05; slider.continuous = NO;
        slider.value = [_options[@"iconScale"] floatValue]; slider.accessibilityLabel = @"Icon size";
        [slider addTarget:self action:@selector(scale:) forControlEvents:UIControlEventValueChanged];
        [_list addSubview:slider]; _y += 56;
        [self toggle:@"App labels" key:@"labels" on:[_options[@"labels"] boolValue]];
        [self heading:@"Clock and date"];
        [self toggle:@"Clock widget (4 × 2)" key:@"clockWidget" on:[_options[@"clockWidget"] boolValue]];
        [self toggle:@"Clock" key:@"showClock" on:[_options[@"showClock"] boolValue]];
        [self toggle:@"Date" key:@"showDate" on:[_options[@"showDate"] boolValue]];
        [self toggle:@"Google Sans Flex" key:@"roundedClock" on:[_options[@"roundedClock"] boolValue]];
    }
    _list.contentSize = CGSizeMake(_width+32,_y+20); _list.contentOffset = CGPointZero;
}
- (void)page:(UIButton *)b { _page = @[@"hidden",@"favorites",@"overrides"][b.tag]; [self render]; }
- (void)app:(UIButton *)b {
    _offset = _list.contentOffset.y; _bundle = _ids[b.tag]; _sheet = 0;
    _pickerPack = _options[@"pack"] ?: @"Google";
    NSString *custom = _options[@"overrides"][_bundle];
    if (custom && ![custom isEqual:@"original"]) {
        _pickerPack = @"Google";
        for (NSString *pack in LMDHomePacks())
            if ([LMDPackDirectory(pack) isEqual:[custom componentsSeparatedByString:@":"].firstObject]) _pickerPack = pack;
    }
    [self render];
}
- (void)changePicker:(UIButton *)b { _pickerPack = LMDHomePacks()[b.tag]; _sheet = 0; [self render]; }
- (void)flip:(UIButton *)b { _sheet += b.tag; [self render]; }
- (void)pick:(UIButton *)b {
    NSMutableDictionary *icons = [_options[@"overrides"] mutableCopy];
    if (b.tag == -1) [icons removeObjectForKey:_bundle];
    else icons[_bundle] = b.tag == -2 ? @"original" : _art[b.tag];
    BOOL changed = ![icons isEqual:_options[@"overrides"]];
    if (changed && ![self save:@{@"overrides":icons}]) return;
    [self back];
    if (changed && !_offeredRestart) [self offerRestart];
}
- (void)pack:(UIButton *)b {
    NSString *pack = LMDHomePacks()[b.tag];
    NSString *current = [_options[@"themedIcons"] boolValue] ? _options[@"pack"] : @"Original";
    if ([pack isEqual:current]) return;
    if (![self save:[pack isEqual:@"Original"] ? @{@"themedIcons":@NO} : @{@"themedIcons":@YES,@"pack":pack}]) return;
    [self render];
    if (!_offeredRestart) [self offerRestart];
}
- (void)scale:(LMDSlider *)s { [self save:@{@"iconScale":@(s.value)}]; }
- (void)changed:(LMDMaterialSwitch *)s {
    NSString *key = s.accessibilityIdentifier;
    if (!_page) { [self save:@{key:@(s.on)}]; return; }
    NSMutableArray *values = [_options[_page] mutableCopy];
    if ([_page isEqual:@"favorites"]) {
        [values removeObjectsInArray:_options[@"hidden"]];
        [values filterUsingPredicate:[NSPredicate predicateWithFormat:@"SELF IN %@",_ids]];
        if (s.on && values.count >= 4) {
            s.on = NO;
            [[[UIAlertView alloc] initWithTitle:@"Favorites" message:@"Remove a favorite to make room." delegate:nil cancelButtonTitle:@"OK" otherButtonTitles:nil] show];
            return;
        }
    }
    if (s.on) [values addObject:key]; else [values removeObject:key];
    [self save:@{_page:values}];
    CGPoint offset = _list.contentOffset; [self render]; _list.contentOffset = offset;
}
@end
