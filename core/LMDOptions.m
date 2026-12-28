// SPDX-License-Identifier: GPL-3.0-only
#import "LMDTheme.h"
#import "../modules/qs/shared/LSOptions.h"
#import <CoreFoundation/CoreFoundation.h>
#import <sys/file.h>
#import <sys/stat.h>
#import <fcntl.h>
#import <unistd.h>
#import <notify.h>

NSString *const LMDStateDirectory = @"/var/mobile/Library/LegacyMD";
NSString *const LMDResourceDirectory = @"/Library/Application Support/LegacyMD";
NSString *const LMDThemeDidChangeNotification = @"org.sasa.legacymd.theme.changed";

NSArray *LMDStyles(void) { return @[@"neutral", @"tonal_spot", @"vibrant", @"expressive"]; }
NSArray *LMDModules(void) {
    return @[@"quickSettings", @"recents", @"springboard", @"lockScreen", @"systemUI", @"apps", @"statusBar", @"volume", @"gestures"];
}
NSDictionary *LMDDefaultStatusOptions(void) {
    return @{@"clock":@"left", @"batteryPercent":@"inside", @"carrier":@NO,
             @"wifi":@YES, @"cellular":@YES, @"battery":@YES, @"networkType":@YES,
             @"other":@YES, @"location":@YES, @"rotation":@YES, @"alarm":@YES, @"bluetooth":@YES, @"vpn":@YES, @"dnd":@YES, @"airplane":@YES, @"scale":@1.0, @"padding":@8, @"spacing":@4, @"revision":@2};
}
static NSDictionary *NormalizeStatus(NSDictionary *stored) {
    NSMutableDictionary *status = [LMDDefaultStatusOptions() mutableCopy];
    if (![stored isKindOfClass:NSDictionary.class]) return [status copy];
    for (NSString *key in @[@"carrier",@"wifi",@"cellular",@"battery",@"networkType",@"other",@"location",@"rotation",@"alarm",@"bluetooth",@"vpn",@"dnd",@"airplane"]) {
        if ([stored[key] isKindOfClass:NSNumber.class]) status[key] = @([stored[key] boolValue]);
    }
    if ([@[@"left",@"center",@"right",@"hidden"] containsObject:stored[@"clock"] ?: NSNull.null]) status[@"clock"] = stored[@"clock"];
    if ([@[@"inside",@"outside",@"hidden"] containsObject:stored[@"batteryPercent"] ?: NSNull.null]) status[@"batteryPercent"] = stored[@"batteryPercent"];
    if ([stored[@"scale"] isKindOfClass:NSNumber.class]) status[@"scale"] = @(MAX(0.8,MIN(1.2,[stored[@"scale"] doubleValue])));
    if ([stored[@"padding"] isKindOfClass:NSNumber.class]) status[@"padding"] = @(MAX(2,MIN(16,[stored[@"padding"] integerValue])));
    if ([stored[@"spacing"] isKindOfClass:NSNumber.class]) status[@"spacing"] = @(MAX(0,MIN(8,[stored[@"spacing"] integerValue])));
    if ([stored[@"revision"] integerValue] < 2 && [status[@"spacing"] integerValue] == 3) status[@"spacing"] = @4;
    return [status copy];
}
// This order is also the wire format for sandboxed clients.
NSArray *LMDStockStatusKeys(void) {
    return @[@"clock",@"carrier",@"cellular",@"wifi",@"networkType",@"battery",@"percent",
             @"location",@"rotation",@"alarm",@"bluetooth",@"vpn",@"dnd",@"airplane"];
}
static NSArray *StockPositions(void) { return @[@"system",@"left",@"right",@"hidden"]; }
static NSDictionary *NormalizeStock(NSDictionary *stored) {
    if (![stored isKindOfClass:NSDictionary.class]) stored = nil;
    NSMutableDictionary *result = [NSMutableDictionary dictionary];
    for (NSString *key in LMDStockStatusKeys()) {
        id position = stored[key];
        // Preserve the side selected in 0.3.30 when changing the anchor.
        if ([key isEqual:@"percent"]) {
            if ([position isEqual:@"clockLeft"]) position = @"batteryLeft";
            if ([position isEqual:@"clockRight"]) position = @"batteryRight";
        }
        BOOL besideBattery = [key isEqual:@"percent"] && ([position isEqual:@"batteryLeft"] || [position isEqual:@"batteryRight"]);
        result[key] = besideBattery || (position && [StockPositions() containsObject:position]) ? position : @"system";
    }
    return [result copy];
}
NSDictionary *LMDDefaultStockStatusOptions(void) { return NormalizeStock(nil); }

NSDictionary *LMDDefaultOptions(void) {
    NSMutableDictionary *modules = [NSMutableDictionary dictionary];
    for (NSString *module in LMDModules()) modules[module] = @NO;
    modules[@"statusBar"] = @YES;
    modules[@"gestures"] = @YES;
    modules[@"volume"] = @YES;
    modules[@"quickSettings"] = @YES;
    modules[@"recents"] = @YES;
    modules[@"springboard"] = @YES;
    modules[@"lockScreen"] = @YES;
    modules[@"apps"] = @YES;
    return @{@"recents":@{@"blur":@45, @"opacity":@28, @"saturation":@100, @"tone":@"theme", @"hue":@215},
             @"schema":@5, @"lock":@{@"autoSize":@YES,@"clockScale":@1.0,@"accent":@YES,
            @"date":@YES,@"padlock":@YES,@"hint":@YES,@"bold":@YES,@"force24":@NO}, @"theme":@"dark", @"monetHue":@270, @"monetStyle":@"tonal_spot",
             @"shape":@"expressive", @"animations":@YES, @"modules":[modules copy], @"statusBar":LMDDefaultStatusOptions(), @"stockStatusBar":LMDDefaultStockStatusOptions(), @"home":@{@"themedIcons":@YES,@"pack":@"Google",@"iconScale":@1.0,
             @"clockWidget":@YES,@"showClock":@YES,@"showDate":@YES,@"labels":@YES,@"roundedClock":@YES,@"hidden":@[],@"overrides":@{},
             @"favorites":@[@"com.apple.mobilephone",@"com.apple.MobileSMS",@"com.apple.mobilesafari",@"com.apple.camera"]}};
}
static NSString *OptionsPath(void) { return [LMDStateDirectory stringByAppendingPathComponent:@"OPTIONS.plist"]; }

static NSDictionary *Normalize(NSDictionary *stored) {
    NSMutableDictionary *result = [LMDDefaultOptions() mutableCopy];
    result[@"stockStatusBar"] = NormalizeStock(stored[@"stockStatusBar"]);
    result[@"statusBar"] = NormalizeStatus(stored[@"statusBar"]);
    NSDictionary *recents = [stored[@"recents"] isKindOfClass:NSDictionary.class] ? stored[@"recents"] : nil;
    NSMutableDictionary *background = [result[@"recents"] mutableCopy];
    NSDictionary *limits = @{@"blur":@100, @"opacity":@100, @"saturation":@200, @"hue":@360};
    for (NSString *key in limits) {
        if (![recents[key] isKindOfClass:NSNumber.class]) continue;
        double value = [recents[key] doubleValue];
        if (isfinite(value)) background[key] = @(MAX(0,MIN([limits[key] doubleValue],value)));
    }
    if ([@[@"theme",@"accent",@"black",@"white",@"custom"] containsObject:recents[@"tone"] ?: @""])
        background[@"tone"] = recents[@"tone"];
    result[@"recents"] = [background copy];
    NSDictionary *lock = [stored[@"lock"] isKindOfClass:NSDictionary.class] ? stored[@"lock"] : nil;
    NSMutableDictionary *style = [result[@"lock"] mutableCopy];
    for (NSString *key in style.allKeys) {
        if (![lock[key] isKindOfClass:NSNumber.class]) continue;
        if ([key isEqual:@"clockScale"]) {
            double scale = [lock[key] doubleValue];
            if (isfinite(scale)) style[key] = @(MAX(0.7,MIN(1.0,scale)));
        } else style[key] = @([lock[key] boolValue]);
    }
    result[@"lock"] = [style copy];
    NSDictionary *home = [stored[@"home"] isKindOfClass:NSDictionary.class] ? stored[@"home"] : nil;
    NSMutableDictionary *homeOptions = [result[@"home"] mutableCopy];
    if ([home[@"themedIcons"] isKindOfClass:NSNumber.class]) homeOptions[@"themedIcons"] = @([home[@"themedIcons"] boolValue]);
    if ([home[@"iconScale"] isKindOfClass:NSNumber.class] && fabs([home[@"iconScale"] doubleValue]-0.94) > 0.001) homeOptions[@"iconScale"] = @(MAX(0.75,MIN(1,[home[@"iconScale"] doubleValue])));
    if (LMDPackDirectory(home[@"pack"] ?: @"")) homeOptions[@"pack"] = home[@"pack"];
    for (NSString *key in @[@"clockWidget",@"showClock",@"showDate",@"labels",@"roundedClock"])
        if ([home[key] isKindOfClass:NSNumber.class]) homeOptions[key] = @([home[key] boolValue]);
    for (NSString *key in @[@"hidden",@"favorites"]) {
        if (![home[key] isKindOfClass:NSArray.class]) continue;
        NSMutableOrderedSet *ids = [NSMutableOrderedSet orderedSet];
        for (NSString *item in home[key]) {
            if (![item isKindOfClass:NSString.class] || !item.length || item.length > 255) continue;
            if ([key isEqual:@"hidden"] && [item isEqual:@"com.apple.Preferences"]) continue;
            [ids addObject:item];
            if ([key isEqual:@"favorites"] && ids.count == 4) break;
        }
        homeOptions[key] = ids.array;
    }
    // Slots 0–3 are the favorites row. Keep its explicit gaps when the
    // selected apps have not changed in Preferences.
    NSArray *saved = [home[@"slots"] isKindOfClass:NSArray.class] ? home[@"slots"] : @[];
    NSMutableArray *slots = [NSMutableArray array], *bottom = [NSMutableArray array];
    NSArray *favorites = homeOptions[@"favorites"];
    for (NSUInteger i=0;i<20;i++) {
        NSString *item = i<saved.count ? saved[i] : @"";
        if (![item isKindOfClass:NSString.class] || item.length>255 || [slots containsObject:item] ||
            (i>=4 && [favorites containsObject:item])) item = @"";
        if (i<4 && item.length) [bottom addObject:item];
        [slots addObject:item];
    }
    if (![bottom isEqual:favorites]) {
        for (NSUInteger i=0;i<4;i++) slots[i] = i<favorites.count ? favorites[i] : @"";
    }
    homeOptions[@"slots"] = [slots copy];
    if ([home[@"overrides"] isKindOfClass:NSDictionary.class]) {
        NSMutableDictionary *icons = [NSMutableDictionary dictionary];
        NSCharacterSet *invalid = [[NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_0123456789.-:"] invertedSet];
        for (NSString *bundle in home[@"overrides"]) {
            NSString *name = home[@"overrides"][bundle];
            if ([bundle isKindOfClass:NSString.class] && [name isKindOfClass:NSString.class] && name.length && name.length < 96 &&
                [name rangeOfCharacterFromSet:invalid].location == NSNotFound) icons[bundle] = name;
        }
        homeOptions[@"overrides"] = [icons copy];
    }
    result[@"home"] = [homeOptions copy];
    BOOL migrating = [stored[@"schema"] integerValue] < 2;
    NSDictionary *oldQS = migrating ? [NSDictionary dictionaryWithContentsOfFile:@"/var/mobile/Library/LegacyQS/OPTIONS.plist"] : nil;
    NSDictionary *qsDefaults = LSDefaultOptions();
    for (NSString *key in @[@"tileOrder", @"hiddenTiles", @"smallTiles", @"compactRows", @"showNotifications", @"showMedia", @"flashlightLevel"]) {
        id value = stored[key] ?: oldQS[key] ?: qsDefaults[key];
        if ([qsDefaults[key] isKindOfClass:NSArray.class] && [value isKindOfClass:NSArray.class]) result[key] = value;
        else if ([qsDefaults[key] isKindOfClass:NSNumber.class] && [value isKindOfClass:NSNumber.class]) result[key] = value;
        else result[key] = qsDefaults[key];
    }
    NSDictionary *choices = @{@"theme":@[@"light",@"dark",@"black"], @"monetStyle":LMDStyles(),
                              @"shape":@[@"expressive",@"rounded",@"square"]};
    for (NSString *key in choices) {
        if ([choices[key] containsObject:stored[key] ?: NSNull.null]) result[key] = stored[key];
    }
    if ([stored[@"monetHue"] isKindOfClass:NSNumber.class]) {
        result[@"monetHue"] = @(MAX(0, MIN(359, [stored[@"monetHue"] integerValue])));
    } else if ([stored[@"accent"] isKindOfClass:NSString.class]) {
        NSDictionary *hues = @{@"mint":@165, @"lavender":@300, @"rose":@350, @"amber":@65};
        result[@"monetHue"] = hues[stored[@"accent"]] ?: @270;
        if ([stored[@"accent"] isEqual:@"mono"]) result[@"monetStyle"] = @"neutral";
    }
    if ([stored[@"animations"] isKindOfClass:NSNumber.class]) result[@"animations"] = @([stored[@"animations"] boolValue]);
    if ([stored[@"modules"] isKindOfClass:NSDictionary.class]) {
        NSMutableDictionary *modules = [result[@"modules"] mutableCopy];
        for (NSString *key in LMDModules()) {
            if ([stored[@"schema"] integerValue] < 5 && [key isEqual:@"apps"]) continue;
            if ([stored[@"schema"] integerValue] < 4 && [key isEqual:@"lockScreen"]) continue;
            if ([stored[@"schema"] integerValue] < 3 && [key isEqual:@"springboard"]) continue;
            if (migrating && ([key isEqual:@"quickSettings"] || [key isEqual:@"recents"])) continue;
            id value = stored[@"modules"][key];
            if ([value isKindOfClass:NSNumber.class]) modules[key] = @([value boolValue]);
        }
        result[@"modules"] = [modules copy];
    }
    return [result copy];
}
// App sandboxes may not be able to read the preferences plist. Share only
// appearance and status item positions, never launcher or notification data.
static int StatusToken(void) {
    static int token = -1;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        if (notify_register_check("org.sasa.legacymd.status.v1",&token) != NOTIFY_STATUS_OK) token = -1;
    });
    return token;
}
static void PublishStatus(NSDictionary *settings) {
    int token = StatusToken();
    if (token < 0) return;
    uint64_t bits = 0x4D4400000000ULL;
    if ([settings[@"modules"][@"statusBar"] boolValue]) bits |= 1ULL<<31;
    NSUInteger shift = 0;
    for (NSString *key in LMDStockStatusKeys()) {
        NSString *position = settings[@"stockStatusBar"][key] ?: @"system";
        // Keep the original side in the low bits for older readers.
        if ([key isEqual:@"percent"] && ([position isEqual:@"batteryLeft"] || [position isEqual:@"batteryRight"])) {
            bits |= 1ULL<<28;
            position = [position isEqual:@"batteryLeft"] ? @"left" : @"right";
        }
        NSUInteger pos = [StockPositions() indexOfObject:position];
        if (pos < 4) bits |= (uint64_t)pos << shift;
        shift += 2;
    }
    notify_set_state(token,bits);
}
static int PaletteToken(void) {
    static int token = -1;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        if (notify_register_check("org.sasa.legacymd.appearance.v1",&token) != NOTIFY_STATUS_OK) token = -1;
    });
    return token;
}
void LMDPublishAppearance(NSDictionary *settings) {
    PublishStatus(settings);
    int token = PaletteToken();
    if (token < 0) return;
    NSUInteger style = [LMDStyles() indexOfObject:settings[@"monetStyle"]];
    NSUInteger theme = [@[@"dark",@"light",@"black"] indexOfObject:settings[@"theme"]];
    if (style>=4 || theme>=3) return;
    uint64_t value = 0x4D440000ULL | [settings[@"monetHue"] unsignedIntValue] | (style<<9) | (theme<<11);
    if ([settings[@"modules"][@"apps"] boolValue]) value |= 1<<13;
    notify_set_state(token,value);
}
static NSDictionary *SharedAppearance(void) {
    int token = PaletteToken();
    uint64_t value = 0;
    if (token<0 || notify_get_state(token,&value)!=NOTIFY_STATUS_OK || (value>>16)!=0x4D44) return nil;
    NSUInteger hue = value&511, style = (value>>9)&3, theme = (value>>11)&3;
    if (hue>=360 || style>=LMDStyles().count || theme>=3) return nil;
    NSMutableDictionary *modules = [@{@"apps":@((value & (1<<13))!=0)} mutableCopy];
    NSMutableDictionary *stock = [NSMutableDictionary dictionary];
    uint64_t bits = 0;
    int status = StatusToken();
    if (status >= 0 && notify_get_state(status,&bits)==NOTIFY_STATUS_OK && (bits>>32)==0x4D44) {
        modules[@"statusBar"] = @((bits & (1ULL<<31)) != 0);
        BOOL besideBattery = (bits & (1ULL<<28)) != 0;
        for (NSString *key in LMDStockStatusKeys()) {
            stock[key] = StockPositions()[bits & 3];
            bits >>= 2;
        }
        if (besideBattery) stock[@"percent"] = [stock[@"percent"] isEqual:@"left"] ? @"batteryLeft" : @"batteryRight";
    }
    return @{@"schema":@5,@"monetHue":@(hue),@"monetStyle":LMDStyles()[style],
        @"theme":@[@"dark",@"light",@"black"][theme],@"modules":modules,@"stockStatusBar":stock};
}
NSDictionary *LMDReadOptions(void) {
    // Atomic plist replacements change the inode. Never cache sandbox
    // fallbacks or migrations, which also depend on other sources.
    static struct stat previous;
    static NSDictionary *snapshot;
    NSString *path = OptionsPath();
    struct stat current;
    BOOL local = NSThread.isMainThread && stat(path.fileSystemRepresentation,&current) == 0;
    if (local && snapshot && current.st_dev == previous.st_dev && current.st_ino == previous.st_ino &&
        current.st_size == previous.st_size && current.st_mtimespec.tv_sec == previous.st_mtimespec.tv_sec &&
        current.st_mtimespec.tv_nsec == previous.st_mtimespec.tv_nsec) return snapshot;
    NSDictionary *stored = [NSDictionary dictionaryWithContentsOfFile:path];
    if (local && [stored[@"schema"] integerValue] >= 2) {
        snapshot = Normalize(stored);
        previous = current;
        return snapshot;
    }
    if (!stored && ![NSBundle.mainBundle.bundleIdentifier isEqual:@"com.apple.springboard"] &&
        ![NSBundle.mainBundle.bundleIdentifier isEqual:@"com.apple.Preferences"]) stored = SharedAppearance();
    if (!stored && ![[NSFileManager defaultManager] fileExistsAtPath:OptionsPath()]) {
        stored = [NSDictionary dictionaryWithContentsOfFile:@"/var/mobile/Library/LegacyQS/OPTIONS.plist"];
    }
    return Normalize(stored);
}
static BOOL Save(NSDictionary *changes, BOOL reset) {
    NSFileManager *fm = NSFileManager.defaultManager;
    if (![fm createDirectoryAtPath:LMDStateDirectory withIntermediateDirectories:YES attributes:nil error:NULL]) return NO;
    int fd = open([[LMDStateDirectory stringByAppendingPathComponent:@"OPTIONS.lock"] fileSystemRepresentation], O_CREAT|O_RDWR, 0600);
    if (fd < 0) return NO;
    if (flock(fd, LOCK_EX) != 0) { close(fd); return NO; }
    NSMutableDictionary *options = [(reset ? LMDDefaultOptions() : LMDReadOptions()) mutableCopy];
    NSMutableDictionary *modules = [options[@"modules"] mutableCopy];
    if ([changes[@"modules"] isKindOfClass:NSDictionary.class]) [modules addEntriesFromDictionary:changes[@"modules"]];
    NSMutableDictionary *home = [options[@"home"] mutableCopy];
    if ([changes[@"home"] isKindOfClass:NSDictionary.class]) [home addEntriesFromDictionary:changes[@"home"]];
    NSMutableDictionary *lock = [options[@"lock"] mutableCopy];
    if ([changes[@"lock"] isKindOfClass:NSDictionary.class]) [lock addEntriesFromDictionary:changes[@"lock"]];
    NSMutableDictionary *recents = [options[@"recents"] mutableCopy];
    if ([changes[@"recents"] isKindOfClass:NSDictionary.class]) [recents addEntriesFromDictionary:changes[@"recents"]];
    [options addEntriesFromDictionary:changes];
    options[@"recents"] = recents;
    options[@"lock"] = lock;
    options[@"home"] = home;
    options[@"modules"] = modules;
    NSDictionary *updated = Normalize(options);
    BOOL ok = [updated writeToFile:OptionsPath() atomically:YES];
    if (ok) LMDPublishAppearance(updated);
    flock(fd, LOCK_UN);
    close(fd);
    if (ok) CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
        (__bridge CFStringRef)LMDThemeDidChangeNotification, NULL, NULL, YES);
    return ok;
}
BOOL LMDWriteOptions(NSDictionary *changes) { return Save(changes ?: @{}, NO); }
BOOL LMDResetOptions(void) { return Save(@{}, YES); }
BOOL LMDModuleEnabled(NSString *module) {
    NSString *disabled = [LMDStateDirectory stringByAppendingPathComponent:@"DISABLE"];
    return ![NSFileManager.defaultManager fileExistsAtPath:disabled] && [LMDReadOptions()[@"modules"][module] boolValue];
}
