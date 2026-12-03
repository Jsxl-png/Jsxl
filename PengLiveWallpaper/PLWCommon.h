#import <Foundation/Foundation.h>
#import <sys/stat.h>

static NSString * const PLWDomain = @"com.peng.livewallpaper";
static NSString * const PLWNotification = @"com.peng.livewallpaper/changed";
static NSString * const PLWPrefsPath = @"/var/mobile/Library/Preferences/com.peng.livewallpaper.plist";
static NSString * const PLWMediaDirectory = @"/var/mobile/Library/PengLiveWallpaper";

static inline NSDictionary *PLWReadPrefs(void) {
    return [NSDictionary dictionaryWithContentsOfFile:PLWPrefsPath] ?: @{};
}
static inline BOOL PLWBool(NSDictionary *p, NSString *key, BOOL fallback) {
    return p[key] ? [p[key] boolValue] : fallback;
}
// Accept only our generated basenames: never load arbitrary user-supplied paths.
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
