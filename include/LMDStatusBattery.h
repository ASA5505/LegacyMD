// Adapted from LegacyQS and LineageQS. See NOTICE.
#import <UIKit/UIKit.h>
@interface LMDStatusBattery : UIView
@property (nonatomic) NSInteger level;  // 0...100
@property (nonatomic) BOOL charging;
@property (nonatomic) BOOL powerSave;
@property (nonatomic) BOOL showPercent; // percent glyphs inside the body
@property (nonatomic) BOOL darkBackground; // DarkTheme colours (white) vs LightTheme
@end
