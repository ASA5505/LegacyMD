// SPDX-License-Identifier: GPL-3.0-only
#import "LMDTheme.h"
#import <dispatch/dispatch.h>

static NSString *State(NSString *name) { return [LMDStateDirectory stringByAppendingPathComponent:name]; }
static void Status(NSString *message) {
    [message writeToFile:State(@"STATUS") atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    NSLog(@"[LegacyMD] %@",message);
}
__attribute__((constructor)) static void LegacyMDStart(void) {
    @autoreleasepool {
        if (![[UIDevice currentDevice].systemVersion isEqual:@"8.4.1"]) return;
        dispatch_async(dispatch_get_main_queue(), ^{
            NSFileManager *fm = NSFileManager.defaultManager;
            if ([fm fileExistsAtPath:State(@"DISABLE")]) { Status(@"Disabled by kill switch"); return; }
            NSDictionary *last = [NSDictionary dictionaryWithContentsOfFile:State(@"STARTING")];
            NSTimeInterval now = NSDate.date.timeIntervalSince1970, previous = [last[@"time"] doubleValue];
            NSUInteger count = now >= previous && now-previous < 30 ? [last[@"count"] unsignedIntegerValue]+1 : 1;
            if (count >= 3 || ![@{@"time":@(now),@"count":@(count)} writeToFile:State(@"STARTING") atomically:YES]) {
                [@"Startup guard\n" writeToFile:State(@"DISABLE") atomically:YES encoding:NSUTF8StringEncoding error:NULL];
                Status(@"Startup guard disabled LegacyMD"); return;
            }
            @try {
                // Persist migrated module settings on first boot only.
                if ([[NSDictionary dictionaryWithContentsOfFile:State(@"OPTIONS.plist")][@"schema"] integerValue] < 5 && !LMDWriteOptions(@{})) {
                    Status(@"Unable to migrate theme; using defaults or QS settings");
                } else { Status(@"Core ready • 0.9.9"); }
                [LMDTheme start];
                // Snapshot startup-only settings before live preference changes.
                NSDictionary *options = [LMDTheme options];
                LMDPublishAppearance(options);
                NSDictionary *running = @{@"modules":options[@"modules"], @"statusBar":options[@"statusBar"], @"stockStatusBar":options[@"stockStatusBar"]};
                [running writeToFile:State(@"Running.plist") atomically:YES];
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW,30*NSEC_PER_SEC),dispatch_get_main_queue(),^{
                    [fm removeItemAtPath:State(@"STARTING") error:NULL];
                });
            } @catch (NSException *exception) {
                [@"Core exception\n" writeToFile:State(@"DISABLE") atomically:YES encoding:NSUTF8StringEncoding error:NULL];
                Status([NSString stringWithFormat:@"Core disabled: %@",exception.reason]);
            }
        });
    }
}
