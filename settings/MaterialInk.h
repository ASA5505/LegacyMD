// SPDX-License-Identifier: GPL-3.0-only
#import <UIKit/UIKit.h>
void LMDTintGlyph(UIImageView *image, UIColor *color, BOOL knownGlyph);
UIColor *LMDReadableInk(UIColor *ink, UIColor *surface);
UIImage *LMDCheckImage(UIImage *image, UIColor *color);
BOOL LMDIsCheckImage(UIImage *image);
BOOL LMDIsMonochromeGlyph(UIImage *image);
