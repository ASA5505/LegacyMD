// SPDX-License-Identifier: GPL-3.0-only
#import "LMDRecentsController.h"
#import "LMDRecentsBackground.h"
#import "LMDControls.h"

@implementation LMDRecentsController {
    NSMutableDictionary *_style;
    UILabel *_title, *_toneLabel;
    LMDButton *_done, *_reset;
    UIView *_preview, *_card;
    CAGradientLayer *_sky;
    LMDRecentsBackground *_background;
    UIScrollView *_list;
    NSArray *_tones, *_names;
    NSMutableArray *_swatches, *_sliders, *_labels;
    BOOL _ru;
}
- (UILabel *)label:(CGFloat)size inView:(UIView *)view {
    UILabel *label = [UILabel new];
    label.font = [LMDTheme roundedFont:size semibold:YES];
    label.textColor = [LMDTheme color:@"on_surface"];
    label.adjustsFontSizeToFitWidth = YES;
    [view addSubview:label];
    return label;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    _ru = [NSLocale.preferredLanguages.firstObject hasPrefix:@"ru"];
    _style = [LMDReadOptions()[@"recents"] mutableCopy];
    self.view.backgroundColor = [LMDTheme color:@"surface"];
    _title = [self label:21 inView:self.view];
    _title.text = _ru ? @"Фон недавних" : @"Recents background";
    _done = [LMDButton new];
    [_done setTitle:_ru ? @"Готово" : @"Done" forState:UIControlStateNormal];
    [_done addTarget:self action:@selector(done) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_done];

    _preview = [UIView new];
    _preview.clipsToBounds = YES;
    _preview.layer.cornerRadius = 20;
    [self.view addSubview:_preview];
    _sky = [CAGradientLayer layer];
    _sky.colors = @[(id)[UIColor colorWithRed:0.19 green:0.36 blue:0.82 alpha:1].CGColor,
                    (id)[UIColor colorWithRed:0.67 green:0.84 blue:1 alpha:1].CGColor,
                    (id)[UIColor colorWithRed:0.27 green:0.61 blue:0.28 alpha:1].CGColor];
    _sky.locations = @[@0,@0.65,@0.67];
    [_preview.layer addSublayer:_sky];
    _background = [[LMDRecentsBackground alloc] initWithFrame:CGRectZero];
    [_preview addSubview:_background];
    _card = [UIView new];
    _card.layer.cornerRadius = 12;
    _card.backgroundColor = [LMDTheme color:@"surface_container"];
    [_preview addSubview:_card];
    for (NSInteger i=0;i<4;i++) {
        UIView *line = [UIView new];
        line.layer.cornerRadius = 3;
        line.backgroundColor = [LMDTheme color:i ? @"outline_variant" : @"primary"];
        line.frame = CGRectMake(10,12+i*13,i==0 ? 34 : i==3 ? 44 : 60,6);
        [_card addSubview:line];
    }
    _list = [UIScrollView new];
    [self.view addSubview:_list];
    _tones = @[@"theme",@"accent",@"black",@"white",@"custom"];
    _names = _ru ? @[@"Тема",@"Акцент",@"Чёрный",@"Белый",@"Свой цвет"] :
                   @[@"Theme",@"Accent",@"Black",@"White",@"Custom"];
    _toneLabel = [self label:16 inView:_list];
    _swatches = [NSMutableArray new];
    for (NSUInteger i=0;i<_tones.count;i++) {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
        button.tag = i;
        button.accessibilityLabel = _names[i];
        button.layer.cornerRadius = 22;
        [button addTarget:self action:@selector(selectTone:) forControlEvents:UIControlEventTouchUpInside];
        [_list addSubview:button];
        [_swatches addObject:button];
    }
    _labels = [NSMutableArray new];
    _sliders = [NSMutableArray new];
    NSArray *keys = @[@"hue",@"blur",@"saturation",@"opacity"];
    NSArray *titles = _ru ? @[@"Оттенок",@"Размытие",@"Насыщенность",@"Непрозрачность заливки"] :
                            @[@"Hue",@"Blur",@"Saturation",@"Tint opacity"];
    NSArray *maximum = @[@360,@100,@200,@100];
    for (NSUInteger i=0;i<keys.count;i++) {
        [_labels addObject:[self label:15 inView:_list]];
        LMDSlider *slider = [LMDSlider new];
        slider.maximumValue = [maximum[i] floatValue];
        slider.stepValue = 1;
        slider.accessibilityIdentifier = keys[i];
        slider.accessibilityLabel = titles[i];
        [slider addTarget:self action:@selector(change:) forControlEvents:UIControlEventValueChanged];
        [_list addSubview:slider];
        [_sliders addObject:slider];
    }
    _reset = [LMDButton new];
    _reset.tonal = YES;
    [_reset setTitle:_ru ? @"Вернуть исходный фон" : @"Restore defaults" forState:UIControlStateNormal];
    [_reset addTarget:self action:@selector(reset) forControlEvents:UIControlEventTouchUpInside];
    [_list addSubview:_reset];
    [self refresh];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat top = self.topLayoutGuide.length, width = self.view.bounds.size.width;
    CGFloat height = self.view.bounds.size.height;
    _title.frame = CGRectMake(16,top,width-132,58);
    _done.frame = CGRectMake(width-108,top+5,92,48);
    _preview.frame = CGRectMake(16,top+62,width-32,MIN(145,MAX(86,height*0.23)));
    _sky.frame = _background.frame = _preview.bounds;
    _card.frame = CGRectMake((width-112)/2,10,80,_preview.bounds.size.height-20);
    CGFloat y = CGRectGetMaxY(_preview.frame)+8;
    _list.frame = CGRectMake(0,y,width,height-y);
    _toneLabel.frame = CGRectMake(16,0,width-32,30);
    for (UIButton *button in _swatches)
        button.frame = CGRectMake(16+button.tag*(width-76)/4,34,44,44);
    y = 90;
    for (NSUInteger i=0;i<_sliders.count;i++) {
        UILabel *label = _labels[i];
        LMDSlider *slider = _sliders[i];
        label.hidden = slider.hidden = i==0 && ![_style[@"tone"] isEqual:@"custom"];
        if (slider.hidden) continue;
        label.frame = CGRectMake(16,y,width-32,24);
        slider.frame = CGRectMake(16,y+24,width-32,44);
        y += 70;
    }
    _reset.frame = CGRectMake(16,y+6,width-32,48);
    _list.contentSize = CGSizeMake(width,y+74);
}
- (void)refresh {
    [_background applyStyle:_style];
    NSUInteger selected = [_tones indexOfObject:_style[@"tone"]];
    _toneLabel.text = [NSString stringWithFormat:@"%@ · %@",_ru ? @"Цвет" : @"Color",_names[selected]];
    for (UIButton *button in _swatches) {
        BOOL active = button.tag==selected;
        NSDictionary *sample = @{@"tone":_tones[button.tag],@"hue":_style[@"hue"]};
        UIColor *color = [LMDRecentsBackground colorForStyle:sample];
        button.backgroundColor = color;
        button.layer.borderWidth = active ? 3 : 1;
        button.layer.borderColor = [LMDTheme color:active ? @"primary" : @"outline"].CGColor;
        [button setTitle:active ? @"✓" : @"" forState:UIControlStateNormal];
        CGFloat r,g,b,a;
        [color getRed:&r green:&g blue:&b alpha:&a];
        [button setTitleColor:0.3*r+0.59*g+0.11*b>0.56 ? UIColor.blackColor : UIColor.whiteColor forState:UIControlStateNormal];
        button.accessibilityTraits = UIAccessibilityTraitButton | (active ? UIAccessibilityTraitSelected : 0);
    }
    for (NSUInteger i=0;i<_sliders.count;i++) {
        LMDSlider *slider = _sliders[i];
        slider.value = [_style[slider.accessibilityIdentifier] floatValue];
        slider.accessibilityValue = [NSString stringWithFormat:@"%.0f%@",slider.value,i ? @"%" : @"°"];
        [(UILabel *)_labels[i] setText:[NSString stringWithFormat:@"%@   %@",slider.accessibilityLabel,slider.accessibilityValue]];
    }
}
- (void)change:(LMDSlider *)slider {
    _style[slider.accessibilityIdentifier] = @(slider.value);
    [self refresh];
}
- (void)selectTone:(UIButton *)button {
    _style[@"tone"] = _tones[button.tag];
    [self refresh];
    [self.view setNeedsLayout];
}
- (void)reset {
    _style = [LMDDefaultOptions()[@"recents"] mutableCopy];
    [self refresh];
    [self.view setNeedsLayout];
}
- (void)done {
    if (LMDWriteOptions(@{@"recents":_style})) {
        [self dismissViewControllerAnimated:[LMDTheme duration:0.2]>0 completion:nil];
    } else {
        [[[UIAlertView alloc] initWithTitle:@"LegacyMD" message:_ru ? @"Ошибка сохранения" : @"Could not save options" delegate:nil cancelButtonTitle:@"OK" otherButtonTitles:nil] show];
    }
}
@end
