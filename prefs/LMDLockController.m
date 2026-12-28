// SPDX-License-Identifier: GPL-3.0-only
#import "LMDLockController.h"
#import "LMDControls.h"
#import "LMDClockView.h"

@implementation LMDLockController {
    NSMutableDictionary *_style;
    LMDClockView *_face;
    UIView *_preview, *_canvas;
    UIScrollView *_list;
    UILabel *_title, *_size, *_status;
    LMDButton *_done, *_reset;
    LMDSlider *_scale;
    NSMutableArray *_rows;
    BOOL _ru, _compact;
}
- (UILabel *)label:(CGFloat)size {
    UILabel *label = [UILabel new];
    label.font = [LMDTheme roundedFont:size semibold:YES];
    label.textColor = [LMDTheme color:@"on_surface"];
    label.adjustsFontSizeToFitWidth = YES;
    return label;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    _ru = [NSLocale.preferredLanguages.firstObject hasPrefix:@"ru"];
    _style = [LMDReadOptions()[@"lock"] mutableCopy];
    self.view.backgroundColor = [LMDTheme color:@"surface"];
    _title = [self label:21]; _title.text = _ru ? @"Экран блокировки" : @"Lock screen"; [self.view addSubview:_title];
    _done = [LMDButton new]; [_done setTitle:_ru ? @"Готово" : @"Done" forState:UIControlStateNormal];
    [_done addTarget:self action:@selector(done) forControlEvents:UIControlEventTouchUpInside]; [self.view addSubview:_done];
    _preview = [UIView new]; _preview.backgroundColor = [UIColor colorWithRed:0.11 green:0.12 blue:0.16 alpha:1];
    _preview.layer.cornerRadius = [LMDTheme radius:24]; _preview.clipsToBounds = YES;
    [_preview addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(togglePreview)]];
    _preview.isAccessibilityElement = YES; _preview.accessibilityTraits = UIAccessibilityTraitButton;
    _preview.accessibilityLabel = _ru ? @"Показать пример зарядки" : @"Toggle charging preview";
    [self.view addSubview:_preview];
    _canvas = [UIView new]; [_preview addSubview:_canvas];
    _face = [[LMDClockView alloc] initWithFrame:CGRectZero]; [_canvas addSubview:_face];
    _status = [self label:16]; _status.textColor = UIColor.whiteColor; _status.textAlignment = NSTextAlignmentCenter;
    _status.text = _ru ? @"Заряжено 98 %" : @"98% Charged"; [_canvas addSubview:_status];
    _list = [UIScrollView new]; [self.view addSubview:_list];
    _size = [self label:15]; [_list addSubview:_size];
    _scale = [LMDSlider new]; _scale.minimumValue = 0.7; _scale.maximumValue = 1; _scale.stepValue = 0.05;
    _scale.continuous = YES; _scale.accessibilityLabel = _ru ? @"Размер часов" : @"Clock size";
    [_scale addTarget:self action:@selector(resize:) forControlEvents:UIControlEventValueChanged]; [_list addSubview:_scale];
    _rows = [NSMutableArray array];
    NSArray *keys = @[@"autoSize",@"force24",@"bold",@"accent",@"date",@"padlock",@"hint"];
    NSArray *titles = _ru ? @[@"Крупные часы при наличии места",@"24-часовой формат",@"Жирный шрифт",@"Цвет темы",@"Дата",@"Значок замка",@"Подсказка свайпа"] :
        @[@"Large clock when space allows",@"Force 24-hour time",@"Bold digits",@"Accent color",@"Date",@"Lock icon",@"Swipe hint"];
    for (NSUInteger i=0;i<keys.count;i++) {
        LMDListRow *row = [LMDListRow new]; row.titleLabel.text = titles[i];
        LMDMaterialSwitch *toggle = [LMDMaterialSwitch new]; toggle.accessibilityIdentifier = keys[i];
        toggle.accessibilityLabel = titles[i]; row.accessoryView = toggle;
        [toggle addTarget:self action:@selector(change:) forControlEvents:UIControlEventValueChanged];
        [_rows addObject:row]; [_list addSubview:row];
    }
    _reset = [LMDButton new]; _reset.tonal = YES;
    [_reset setTitle:_ru ? @"Вернуть исходный вид" : @"Restore defaults" forState:UIControlStateNormal];
    [_reset addTarget:self action:@selector(reset) forControlEvents:UIControlEventTouchUpInside]; [_list addSubview:_reset];
    [self refresh];
}
- (UIStatusBarStyle)preferredStatusBarStyle { return [LMDTheme dark] ? UIStatusBarStyleLightContent : UIStatusBarStyleDefault; }
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat top = self.topLayoutGuide.length, w = self.view.bounds.size.width, h = self.view.bounds.size.height;
    CGFloat previewHeight = MIN(202,round((h-top)*0.34));
    _title.frame = CGRectMake(16,top,w-132,60); _done.frame = CGRectMake(w-108,top+6,92,48);
    _preview.frame = CGRectMake(16,top+64,w-32,previewHeight);
    CGFloat y = CGRectGetMaxY(_preview.frame)+8;
    _list.frame = CGRectMake(0,y,w,MAX(0,h-y));
    _size.frame = CGRectMake(16,4,w-32,28); _scale.frame = CGRectMake(16,32,w-32,48);
    y = 80;
    for (UIView *row in _rows) { row.frame = CGRectMake(16,y,w-32,56); y += 56; }
    _reset.frame = CGRectMake(16,y+8,w-32,48); _list.contentSize = CGSizeMake(w,y+76);
    [self preview];
}
- (void)preview {
    _size.text = [NSString stringWithFormat:@"%@   %.0f%%",_scale.accessibilityLabel,_scale.value*100];
    BOOL small = _compact || ![_style[@"autoSize"] boolValue];
    [_face display:NSDate.date style:_style compact:small screenSize:CGSizeMake(320,480)];
    _status.hidden = !_compact; _status.frame = CGRectMake(8,98,304,24);
    CGFloat height = small ? 124 : 300;
    _canvas.bounds = CGRectMake(0,0,320,height);
    _canvas.center = CGPointMake(_preview.bounds.size.width/2,_preview.bounds.size.height/2);
    CGFloat scale = MIN(_preview.bounds.size.width/320,(_preview.bounds.size.height-12)/height);
    _canvas.transform = CGAffineTransformMakeScale(scale,scale);
}
- (void)refresh {
    _scale.value = [_style[@"clockScale"] floatValue];
    for (LMDListRow *row in _rows) {
        LMDMaterialSwitch *s = (id)row.accessoryView;
        s.on = [_style[s.accessibilityIdentifier] boolValue];
    }
    [self.view setNeedsLayout];
}
- (void)togglePreview { _compact = !_compact; [self preview]; }
- (void)resize:(LMDSlider *)sender { _style[@"clockScale"] = @(sender.value); [self preview]; }
- (void)change:(LMDMaterialSwitch *)sender {
    _style[sender.accessibilityIdentifier] = @(sender.on);
    if ([sender.accessibilityIdentifier isEqual:@"autoSize"]) _compact = NO;
    [self preview];
}
- (void)reset { _style = [LMDDefaultOptions()[@"lock"] mutableCopy]; _compact = NO; [self refresh]; }
- (void)done {
    if (!LMDWriteOptions(@{@"lock":_style})) {
        [[[UIAlertView alloc] initWithTitle:@"LegacyMD" message:_ru ? @"Не удалось сохранить настройки." : @"Could not save options." delegate:nil cancelButtonTitle:@"OK" otherButtonTitles:nil] show];
        return;
    }
    [self dismissViewControllerAnimated:[LMDTheme duration:0.2]>0 completion:nil];
}
@end
