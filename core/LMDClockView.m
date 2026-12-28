// SPDX-License-Identifier: GPL-3.0-only
#import "LMDClockView.h"
#import "LMDTheme.h"

static UILabel *Text(CGFloat size) {
    UILabel *label = [UILabel new];
    label.font = [LMDTheme roundedFont:size semibold:YES];
    label.textAlignment = NSTextAlignmentCenter;
    label.adjustsFontSizeToFitWidth = YES;
    label.minimumScaleFactor = 0.58;
    return label;
}
@implementation LMDClockView {
    UILabel *_hours, *_minutes, *_date;
    UIImageView *_lock;
    NSDateFormatter *_dayFormat, *_hourFormat, *_minuteFormat, *_shortFormat;
    NSDateFormatter *_military, *_hours24;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.userInteractionEnabled = NO; self.accessibilityElementsHidden = YES;
        _hours = Text(57); _minutes = Text(57); _date = Text(16);
        UIImage *art = [UIImage imageWithContentsOfFile:[LMDResourceDirectory stringByAppendingPathComponent:@"lock/lock.png"]];
        _lock = [[UIImageView alloc] initWithImage:[art imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate]];
        for (UIView *v in @[_hours,_minutes,_date,_lock]) {
            v.layer.shadowColor = UIColor.blackColor.CGColor;
            v.layer.shadowRadius = 4; v.layer.shadowOpacity = 0.55; v.layer.shadowOffset = CGSizeMake(0,1);
            [self addSubview:v];
        }
        [self resetFormats];
    }
    return self;
}
- (void)resetFormats {
    _dayFormat = [NSDateFormatter new];
    _dayFormat.dateFormat = [NSDateFormatter dateFormatFromTemplate:@"EEE d MMM" options:0 locale:NSLocale.currentLocale];
    _shortFormat = [NSDateFormatter new]; _shortFormat.timeStyle = NSDateFormatterShortStyle;
    _hourFormat = [NSDateFormatter new];
    _hourFormat.dateFormat = [_shortFormat.dateFormat containsString:@"a"] ? @"hh" : @"HH";
    _military = [NSDateFormatter new]; _hours24 = [NSDateFormatter new];
    _military.locale = _hours24.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    _military.dateFormat = @"HH:mm"; _hours24.dateFormat = @"HH";
    _minuteFormat = [NSDateFormatter new]; _minuteFormat.dateFormat = @"mm";
}
- (void)display:(NSDate *)now style:(NSDictionary *)style compact:(BOOL)compact screenSize:(CGSize)screen {
    CGFloat w = screen.width, h = screen.height;
    BOOL force24 = [style[@"force24"] boolValue];
    _date.text = [_dayFormat stringFromDate:now];
    NSDateFormatter *time = compact ? (force24 ? _military : _shortFormat) : (force24 ? _hours24 : _hourFormat);
    _hours.text = [time stringFromDate:now];
    _minutes.text = [_minuteFormat stringFromDate:now];
    UIColor *accent = [LMDTheme color:[LMDTheme dark] ? @"primary" : @"primary_container"];
    _date.textColor = _lock.tintColor = _minutes.textColor = UIColor.whiteColor;
    _hours.textColor = [style[@"accent"] boolValue] ? accent : UIColor.whiteColor;
    _date.hidden = ![style[@"date"] boolValue];
    _lock.hidden = ![style[@"padlock"] boolValue];
    _minutes.hidden = compact;
    CGFloat scale = [style[@"clockScale"] floatValue];
    CGFloat size = (compact ? 68 : MIN(138,MIN(w*0.4,(h-242)/2))) * scale;
    _hours.font = [LMDTheme roundedFont:size semibold:[style[@"bold"] boolValue]];
    _minutes.font = _hours.font;
    // The system owns the charging/status line at y=98 and below.
    // Keep both the date and lock above the time, even during a fade.
    CGFloat top = compact ? 0 : MAX(12,round((h-148-1.72*size)/2)-32);
    CGFloat dateWidth = _date.hidden ? 0 : MIN(w-64,ceil([_date sizeThatFits:CGSizeMake(w,24)].width)+2);
    CGFloat iconWidth = _lock.hidden ? 0 : (_date.hidden ? 18 : 24);
    CGFloat x = round((w-dateWidth-iconWidth)/2);
    _lock.frame = CGRectMake(x,top+3,18,18);
    _date.frame = CGRectMake(x+iconWidth,top,dateWidth,24);
    if (compact) {
        self.frame = CGRectMake(0,0,w,96);
        CGFloat y = _lock.hidden && _date.hidden ? 0 : 23;
        _hours.frame = CGRectMake(12,y,w-24,96-y);
    } else {
        CGFloat y = top+25;
        self.frame = CGRectMake(0,0,w,y+1.96*size);
        _hours.frame = CGRectMake(12,y,w-24,size*1.1);
        _minutes.frame = CGRectMake(12,y+size*0.86,w-24,size*1.1);
    }
}
@end
