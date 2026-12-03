#import <Foundation/Foundation.h>
#import <sys/stat.h>

static NSString * const PLWDomain = @"com.peng.livewallpaper";
static NSString * const PLWNotification = @"com.peng.livewallpaper/changed";
static NSString * const PLWPrefsPath = @"/var/mobile/Library/Preferences/com.peng.livewallpaper.plist";
static NSString * const PLWMediaDirectory = @"/var/mobile/Library/PengLiveWallpaper";

static inline NSDictionary *PLWReadPrefs(void) {
    id prefs = [NSDictionary dictionaryWithContentsOfFile:PLWPrefsPath];
    return [prefs isKindOfClass:NSDictionary.class] ? prefs : @{};
}
static inline BOOL PLWBool(NSDictionary *p, NSString *key, BOOL fallback) {
    id value = p[key];
    return [value isKindOfClass:NSNumber.class] ? [value boolValue] : fallback;
}
// A previous enabled=YES is never silently re-enabled on upgrading from 1.0.0.
// Keep all media selections; only an explicit 1.0.1 Settings toggle grants consent.
static inline BOOL PLWEnabled(NSDictionary *p) {
    id revision = p[@"safetyRevision"];
    return [revision isKindOfClass:NSNumber.class] && [revision integerValue] == 101 && PLWBool(p, @"enabled", NO);
}
static inline NSString *PLWMediaPath(id filename) {
    if (![filename isKindOfClass:NSString.class] || ![filename length] ||
        ![[filename lastPathComponent] isEqual:filename] || [filename hasPrefix:@"."]) return nil;
    return [PLWMediaDirectory stringByAppendingPathComponent:filename];
}
static inline BOOL PLWWritePrefs(NSDictionary *prefs) {
    BOOL ok = [prefs writeToFile:PLWPrefsPath atomically:YES];
    if (ok) {
        chmod(PLWPrefsPath.fileSystemRepresentation, 0600);
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
            (__bridge CFStringRef)PLWNotification, NULL, NULL, YES);
    }
    return ok;
}
