#import "PGTPrefsSupport.h"
#import "PGTPrefsController.h"
#import <CoreFoundation/CoreFoundation.h>
#import <ImageIO/ImageIO.h>
#import <notify.h>
#import <sys/stat.h>
#import <fcntl.h>
#import <unistd.h>
#import <errno.h>
#import <math.h>
#import <dirent.h>
#import "../shared/PGTMediaRules.h"
#import "../shared/PGTVisualRenderer.h"

NSString * const PGTRollbackConfirmedKey = @"PGTRollbackConfirmed";

NSString * const PGTDomain = @"com.pgg.touchtrail";
NSString * const PGTChangedNotification = @"com.pgg.touchtrail/changed";
NSString * const PGTMediaDirectory = @"/var/mobile/Library/Application Support/PggTouchTrail/Media";
dispatch_queue_t PGTMediaWorkQueue(void) {
    static dispatch_queue_t queue;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ queue = dispatch_queue_create("com.pgg.touchtrail.preferences.media", DISPATCH_QUEUE_SERIAL); });
    return queue;
}
static BOOL PGTFail(NSError **error, NSString *message) {
    if (error) *error = [NSError errorWithDomain:PGTDomain code:1 userInfo:@{NSLocalizedDescriptionKey:message}];
    return NO;
}
UIColor *PGTPurple(void) { return [UIColor colorWithRed:.48 green:.34 blue:.91 alpha:1]; }
UIColor *PGTTrailColor(NSString *name) {
    uint32_t rgb = 0;
    if (PGTHexColorRGB(name.UTF8String, &rgb)) return [UIColor colorWithRed:((rgb >> 16) & 255) / 255.0 green:((rgb >> 8) & 255) / 255.0 blue:(rgb & 255) / 255.0 alpha:1];
    NSDictionary *colors = @{@"theme":PGTPurple(), @"blue":UIColor.systemBlueColor, @"orange":UIColor.systemOrangeColor, @"purple":UIColor.systemPurpleColor, @"teal":UIColor.systemTealColor, @"pink":UIColor.systemPinkColor, @"slate":[UIColor colorWithRed:.49 green:.56 blue:.66 alpha:1]};
    return colors[name] ?: PGTPurple();
}
static NSArray<NSString *> *PGTStyleKeys(void) {
    return @[@"Style",@"GIFSelected",@"GIFSize",@"GIFSpeed",@"Position",@"GestureCaptions",@"TrailColor",@"Multicolor",@"TrailDuration",@"LineWidth",@"Opacity",@"MaterialOpacity",@"HideTouchCircle"];
}
@implementation PGTPreferences
+ (NSDictionary *)defaults {
    static NSDictionary *values; static dispatch_once_t once;
    dispatch_once(&once, ^{ values = @{@"Enabled":@YES,@"OnlyCaptured":@YES,@"Paused":@NO,@"Language":@"auto",@"Style":@"focus",@"GIFSize":@33,@"GIFSpeed":@.8,@"Position":@"center",@"GestureCaptions":@NO,@"HideTouchCircle":@NO,@"TrailColor":@"theme",@"Multicolor":@NO,@"TrailDuration":@.35,@"LineWidth":@3.5,@"Opacity":@.35, @"MaterialOpacity":@1,@"Blacklist":@[],@"GIFSelected":@"",@"GIFItems":@[],@"SavedSlots":@{}}; });
    return values;
}
+ (BOOL)validUUID:(NSString *)text {
    if (![text isKindOfClass:NSString.class] || text.length != 36) return NO;
    NSUUID *uuid = [[NSUUID alloc] initWithUUIDString:text];
    return uuid && [uuid.UUIDString.lowercaseString isEqualToString:text.lowercaseString];
}
+ (BOOL)validBundleID:(NSString *)text {
    if (![text isKindOfClass:NSString.class] || text.length > 255) return NO;
    NSPredicate *test = [NSPredicate predicateWithFormat:@"SELF MATCHES %@", @"[A-Za-z0-9-]+(\\.[A-Za-z0-9-]+)+"];
    if (![test evaluateWithObject:text]) return NO;
    for (NSString *component in [text componentsSeparatedByString:@"."]) if (component.length > 63) return NO;
    return YES;
}
+ (BOOL)valid:(id)value key:(NSString *)key {
    if (![self defaults][key] || !value) return NO;
    if ([@[@"Enabled",@"OnlyCaptured",@"Paused",@"GestureCaptions",@"Multicolor",@"HideTouchCircle"] containsObject:key])
        return [value isKindOfClass:NSNumber.class] && CFGetTypeID((__bridge CFTypeRef)value) == CFBooleanGetTypeID();
    NSDictionary *ranges = @{@"GIFSize":@[@16,@100],@"GIFSpeed":@[@.25,@3],@"TrailDuration":@[@.05,@2],@"LineWidth":@[@.5,@12],@"Opacity":@[@0.0,@1], @"MaterialOpacity":@[@0.0,@1]};
    if (ranges[key]) {
        if (![value isKindOfClass:NSNumber.class] || CFGetTypeID((__bridge CFTypeRef)value) == CFBooleanGetTypeID()) return NO;
        double n = [value doubleValue]; NSArray *r = ranges[key];
        return isfinite(n) && n >= [r[0] doubleValue] && n <= [r[1] doubleValue];
    }
    NSDictionary *enums = @{@"Language":@[@"auto",@"zh",@"en"],@"Style":@[@"focus",@"jellyfish",@"tiger",@"starlight",@"gif"],@"Position":@[@"above",@"center"],@"TrailColor":@[@"theme",@"blue",@"orange",@"purple",@"teal",@"pink",@"slate"]};
    if ([key isEqualToString:@"TrailColor"] && [value isKindOfClass:NSString.class] && PGTHexColorRGB([value UTF8String], NULL)) return YES;
    if (enums[key]) return [value isKindOfClass:NSString.class] && [enums[key] containsObject:value];
    if ([key isEqualToString:@"GIFSelected"]) return [value isKindOfClass:NSString.class] && ([value length] == 0 || ([value length] == 40 && PGTMediaNameValid([value UTF8String])));
    if ([key isEqualToString:@"Blacklist"]) {
        if (![value isKindOfClass:NSArray.class] || [value count] > 300) return NO;
        NSMutableSet *seen = NSMutableSet.new;
        for (id item in value) { if (![self validBundleID:item] || [seen containsObject:item]) return NO; [seen addObject:item]; }
        return YES;
    }
    if ([key isEqualToString:@"GIFItems"]) {
        if (![value isKindOfClass:NSArray.class] || [value count] > 50) return NO;
        NSMutableSet *seen = NSMutableSet.new;
        for (id item in value) {
            if (![item isKindOfClass:NSDictionary.class] || [item count] != 2) return NO;
            NSString *identifier = item[@"id"], *name = item[@"name"];
            if (![self validUUID:identifier] || [seen containsObject:identifier.lowercaseString] || ![name isKindOfClass:NSString.class] || name.length == 0 || name.length > 120 || [name rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location != NSNotFound) return NO;
            [seen addObject:identifier.lowercaseString];
        }
        return YES;
    }
    if ([key isEqualToString:@"SavedSlots"]) {
        if (![value isKindOfClass:NSDictionary.class] || [value count] > 3) return NO;
        for (id slot in value) {
            if (![@[@"1",@"2",@"3"] containsObject:slot]) return NO;
            id snapshot = value[slot];
            // Exact compatible legacy shapes: only the two newer keys may be
            // absent. Missing a core key cannot masquerade as an old snapshot.
            if (![snapshot isKindOfClass:NSDictionary.class]) return NO;
            for (NSString *key in PGTStyleKeys()) {
                BOOL optional = [key isEqualToString:@"MaterialOpacity"] || [key isEqualToString:@"HideTouchCircle"];
                if (!snapshot[key] && !optional) return NO;
            }
            for (id k in snapshot) if (![PGTStyleKeys() containsObject:k] || ![self valid:snapshot[k] key:k]) return NO;
        }
        return YES;
    }
    return NO;
}
+ (void)reload { @synchronized(self) { CFPreferencesSynchronize((__bridge CFStringRef)PGTDomain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost); } }
+ (id)value:(NSString *)key {
    // One-key reads only. A failed read never causes a domain rewrite.
    id raw = CFBridgingRelease(CFPreferencesCopyValue((__bridge CFStringRef)key, (__bridge CFStringRef)PGTDomain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost));
    // Migrate legacy one-slider settings without writing any preference values.
    if (!raw && [key isEqualToString:@"MaterialOpacity"]) raw = CFBridgingRelease(CFPreferencesCopyValue(CFSTR("Opacity"), (__bridge CFStringRef)PGTDomain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost));
    return [self valid:raw key:key] ? raw : [self defaults][key];
}
+ (BOOL)patch:(NSDictionary *)values error:(NSError **)error {
    @synchronized(self) {
        if (!values.count) return YES;
        for (id key in values) {
            if (![key isKindOfClass:NSString.class] || ![self valid:values[key] key:key]) {
                if (error) *error = [NSError errorWithDomain:PGTDomain code:10 userInfo:@{NSLocalizedDescriptionKey:@"Invalid preference key, type or range.",PGTRollbackConfirmedKey:@YES}];
                return NO;
            }
        }
        // Capture raw per-key values, including absence and invalid legacy values.
        // Never snapshot or rewrite the entire domain or touch unrelated keys.
        NSMutableDictionary *before = NSMutableDictionary.new;
        for (NSString *key in values) {
            id raw = CFBridgingRelease(CFPreferencesCopyValue((__bridge CFStringRef)key, (__bridge CFStringRef)PGTDomain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost));
            before[key] = raw ?: NSNull.null;
        }
        for (NSString *key in values) CFPreferencesSetValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)values[key], (__bridge CFStringRef)PGTDomain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
        if (!CFPreferencesSynchronize((__bridge CFStringRef)PGTDomain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)) {
            for (NSString *key in before) {
                id raw = before[key];
                CFPreferencesSetValue((__bridge CFStringRef)key, raw == NSNull.null ? NULL : (__bridge CFPropertyListRef)raw, (__bridge CFStringRef)PGTDomain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
            }
            BOOL confirmed = CFPreferencesSynchronize((__bridge CFStringRef)PGTDomain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
            for (NSString *key in before) {
                id raw = CFBridgingRelease(CFPreferencesCopyValue((__bridge CFStringRef)key, (__bridge CFStringRef)PGTDomain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost));
                if (![(raw ?: NSNull.null) isEqual:before[key]]) confirmed = NO;
            }
            if (error) *error = [NSError errorWithDomain:PGTDomain code:11 userInfo:@{NSLocalizedDescriptionKey:confirmed ? @"Preference save failed; original values were restored and synchronized." : @"Preference save failed and rollback could not be confirmed. Media bytes are protected; recover or retry in Settings.",PGTRollbackConfirmedKey:@(confirmed)}];
            return NO;
        }
        notify_post(PGTChangedNotification.UTF8String);
        return YES;
    }
}
+ (NSDictionary *)styleSnapshot {
    NSMutableDictionary *result = NSMutableDictionary.new;
    for (NSString *key in PGTStyleKeys()) result[key] = [self value:key];
    return result;
}
@end
NSString *PGTText(NSString *zh, NSString *en) {
    NSString *language = [PGTPreferences value:@"Language"];
    BOOL chinese = [language isEqualToString:@"zh"] || ([language isEqualToString:@"auto"] && [NSLocale.preferredLanguages.firstObject hasPrefix:@"zh"]);
    return chinese ? zh : en;
}
UIImage *PGTAsset(NSString *name) {
    NSBundle *bundle = [NSBundle bundleForClass:PGTPrefsController.class];
    for (NSString *directory in @[@"assets",@"assets/styles",@"assets/icons",@"styles",@"icons",@""]) {
        NSString *path = [bundle pathForResource:name ofType:@"png" inDirectory:directory];
        if (path) return [UIImage imageWithContentsOfFile:path];
    }
    return [UIImage systemImageNamed:[name isEqualToString:@"icon"] ? @"hand.draw.fill" : @"sparkle"];
}

// GIF input limits: 30 MB compressed (30 * 1024 * 1024 bytes); 512x512 canvas; 120 frames; 12,000,000
// canvas-pixels across all frames (48 MB RGBA equivalent). No unbounded decode.
static int PGTMediaFD(BOOL create, NSError **error) {
    if (![PGTGIFStore isSettingsHost]) { PGTFail(error, @"GIF file operations are restricted to Settings."); return -1; }
    NSString *support = @"/var/mobile/Library/Application Support";
    if (create && ![[NSFileManager defaultManager] createDirectoryAtPath:support withIntermediateDirectories:YES attributes:nil error:error]) return -1;
    int parent = open(support.fileSystemRepresentation, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    if (parent < 0) { PGTFail(error, @"Cannot open Application Support."); return -1; }
    for (NSString *part in @[@"PggTouchTrail", @"Media"]) {
        if (create && mkdirat(parent, part.UTF8String, 0700) != 0 && errno != EEXIST) { close(parent); PGTFail(error, @"Cannot create managed media directory."); return -1; }
        int next = openat(parent, part.UTF8String, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
        close(parent); struct stat st;
        if (next < 0) { PGTFail(error, @"Cannot open managed media directory."); return -1; }
        if (fstat(next, &st) || !S_ISDIR(st.st_mode) || st.st_uid != getuid() || (st.st_mode & 0022)) { close(next); PGTFail(error, @"Unsafe media directory ownership or permissions."); return -1; }
        parent = next;
    }
    return parent;
}
static NSArray<NSString *> *PGTManagedNames(int directory, NSError **error) {
    // Count every UUID.gif / UUID.png entry (even unsafe entries) conservatively for quota.
    // Enumeration itself follows no file links and never removes anything.
    int copy = dup(directory); DIR *stream = copy < 0 ? NULL : fdopendir(copy);
    if (!stream) { if (copy >= 0) close(copy); PGTFail(error, @"Cannot enumerate managed GIF files."); return nil; }
    NSMutableArray *names = NSMutableArray.new; struct dirent *entry; BOOL failed = NO;
    for (;;) {
        errno = 0; entry = readdir(stream);
        if (!entry) { failed = errno != 0; break; }
        NSString *name = [NSString stringWithUTF8String:entry->d_name];
        if (name.length == 40 && PGTMediaNameValid(name.UTF8String) && [PGTPreferences validUUID:name.stringByDeletingPathExtension]) {
            [names addObject:name];
            if (names.count > 50) break; // reject legacy over-quota stores without unbounded allocation
        }
    }
    closedir(stream);
    if (failed) { PGTFail(error, @"Managed GIF enumeration failed; no files were changed."); return nil; }
    return [names sortedArrayUsingSelector:@selector(compare:)];
}
static NSData *PGTReadFD(int fd, NSError **error) {
    struct stat st;
    if (fstat(fd, &st) || !S_ISREG(st.st_mode) || st.st_size <= 0 || !PGTMediaByteCountValid((uint64_t)st.st_size)) { PGTFail(error, @"Media must be a regular file of at most 30 MB."); return nil; }
    NSMutableData *data = [NSMutableData dataWithCapacity:(NSUInteger)st.st_size];
    uint8_t buffer[16384]; ssize_t size;
    while ((size = read(fd, buffer, sizeof(buffer))) != 0) {
        if (size < 0) { if (errno == EINTR) continue; PGTFail(error, @"Cannot read GIF."); return nil; }
        if (data.length + (NSUInteger)size > PGTMediaByteLimit) { PGTFail(error, @"Media exceeds 30 MB."); return nil; }
        [data appendBytes:buffer length:(NSUInteger)size];
    }
    struct stat after;
    if (fstat(fd, &after) || after.st_size != st.st_size || data.length != (NSUInteger)st.st_size ||
        after.st_mtimespec.tv_sec != st.st_mtimespec.tv_sec || after.st_mtimespec.tv_nsec != st.st_mtimespec.tv_nsec ||
        after.st_ctimespec.tv_sec != st.st_ctimespec.tv_sec || after.st_ctimespec.tv_nsec != st.st_ctimespec.tv_nsec) {
        PGTFail(error, @"Media changed while being read; select it again."); return nil;
    }
    return data;
}
static CGImageSourceRef PGTGIFSource(NSData *data, BOOL fullDecode, NSError **error) CF_RETURNS_RETAINED;
static CGImageSourceRef PGTGIFSource(NSData *data, BOOL fullDecode, NSError **error) {
    if (data.length < 14 || data.length > PGTMediaByteLimit) { PGTFail(error, @"Invalid GIF size."); return NULL; }
    const uint8_t *bytes = data.bytes;
    BOOL gif = !memcmp(bytes, "GIF87a", 6) || !memcmp(bytes, "GIF89a", 6);
    const uint8_t magic[8] = {137,80,78,71,13,10,26,10};
    BOOL png = data.length >= 24 && !memcmp(bytes, magic, 8) && !memcmp(bytes + 12, "IHDR", 4);
    if (!gif && !png) { PGTFail(error, @"Only validated GIF or normalized PNG is accepted in the managed store."); return NULL; }
    NSUInteger w = gif ? (bytes[6] | ((NSUInteger)bytes[7] << 8)) : (((NSUInteger)bytes[16] << 24) | ((NSUInteger)bytes[17] << 16) | ((NSUInteger)bytes[18] << 8) | bytes[19]);
    NSUInteger h = gif ? (bytes[8] | ((NSUInteger)bytes[9] << 8)) : (((NSUInteger)bytes[20] << 24) | ((NSUInteger)bytes[21] << 16) | ((NSUInteger)bytes[22] << 8) | bytes[23]);
    if (!w || !h || w > 512 || h > 512) { PGTFail(error, @"Managed canvas must be 1–512 on each axis."); return NULL; }
    CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)data, (__bridge CFDictionaryRef)@{(__bridge NSString *)kCGImageSourceShouldCache:@NO});
    size_t count = source ? CGImageSourceGetCount(source) : 0;
    if (!source || !CGImageSourceGetType(source) || !CFEqual(CGImageSourceGetType(source), gif ? CFSTR("com.compuserve.gif") : CFSTR("public.png")) || CGImageSourceGetStatus(source) != kCGImageStatusComplete || !PGTMaterialExtentValid(w, h, count, gif)) {
        if (source) CFRelease(source); PGTFail(error, @"Incomplete or oversized media, or over 12M decoded canvas-pixels."); return NULL;
    }
    for (size_t i = 0; i < count; i++) {
        @autoreleasepool {
            NSDictionary *p = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, i, NULL));
            id pw = p[(__bridge NSString *)kCGImagePropertyPixelWidth], ph = p[(__bridge NSString *)kCGImagePropertyPixelHeight];
            double fw = [pw isKindOfClass:NSNumber.class] ? [pw doubleValue] : 0, fh = [ph isKindOfClass:NSNumber.class] ? [ph doubleValue] : 0;
            if (!isfinite(fw) || !isfinite(fh) || fw < 1 || fh < 1 || fw > w || fh > h || fw != floor(fw) || fh != floor(fh)) { CFRelease(source); PGTFail(error, @"Invalid GIF frame dimensions."); return NULL; }
            if (fullDecode) {
                CGImageRef image = CGImageSourceCreateImageAtIndex(source, i, (__bridge CFDictionaryRef)@{(__bridge NSString *)kCGImageSourceShouldCacheImmediately:@YES});
                size_t iw = image ? CGImageGetWidth(image) : 0, ih = image ? CGImageGetHeight(image) : 0;
                CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
                CGContextRef context = (iw == w && ih == h) ? CGBitmapContextCreate(NULL, iw, ih, 8, iw * 4, rgb, kCGImageAlphaPremultipliedLast) : NULL;
                CGColorSpaceRelease(rgb);
                if (context) CGContextDrawImage(context, CGRectMake(0, 0, iw, ih), image);
                BOOL valid = context && CGImageSourceGetStatusAtIndex(source, i) == kCGImageStatusComplete;
                if (context) CGContextRelease(context); if (image) CGImageRelease(image);
                if (!valid) { CFRelease(source); PGTFail(error, @"A GIF frame could not be fully decoded."); return NULL; }
            }
        }
    }
    return source;
}
// Decode only approved still formats, with a metadata pixel cap before any
// materialization. Re-encode an orientation-normalized, metadata-free PNG.
static NSData *PGTNormalizeImport(NSData *data, NSString **extension, NSError **error) {
    if (!PGTMediaByteCountValid(data.length)) { PGTFail(error, @"Media exceeds 30 MB or is empty."); return nil; }
    if (data.length >= 6 && (!memcmp(data.bytes, "GIF87a", 6) || !memcmp(data.bytes, "GIF89a", 6))) {
        CGImageSourceRef checked = PGTGIFSource(data, YES, error);
        if (!checked) return nil;
        CFRelease(checked); *extension = @"gif"; return data;
    }
    NSDictionary *options = @{(__bridge NSString *)kCGImageSourceShouldCache:@NO};
    CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)data, (__bridge CFDictionaryRef)options);
    NSString *type = source ? (__bridge NSString *)CGImageSourceGetType(source) : nil;
    NSDictionary *properties = source ? CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, 0, NULL)) : nil;
    double width = [properties[(__bridge NSString *)kCGImagePropertyPixelWidth] doubleValue];
    double height = [properties[(__bridge NSString *)kCGImagePropertyPixelHeight] doubleValue];
    BOOL valid = source && [@[@"public.png", @"public.jpeg", @"public.heic", @"public.heif"] containsObject:type] && CGImageSourceGetCount(source) == 1 && CGImageSourceGetStatus(source) == kCGImageStatusComplete && isfinite(width) && isfinite(height) && width >= 1 && height >= 1 && width <= 50000000 && height <= 50000000 && width * height <= 12000000 && floor(width) == width && floor(height) == height;
    CGImageRef thumb = valid ? CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)@{(__bridge NSString *)kCGImageSourceCreateThumbnailFromImageAlways:@YES, (__bridge NSString *)kCGImageSourceCreateThumbnailWithTransform:@YES, (__bridge NSString *)kCGImageSourceThumbnailMaxPixelSize:@512, (__bridge NSString *)kCGImageSourceShouldCacheImmediately:@YES}) : NULL;
    if (source) CFRelease(source);
    if (!thumb) { PGTFail(error, @"Select a complete GIF, PNG, JPEG or HEIC image (≤30 MB, ≤12M input pixels)."); return nil; }
    size_t w = CGImageGetWidth(thumb), h = CGImageGetHeight(thumb);
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = PGTMaterialExtentValid(w,h,1,false) ? CGBitmapContextCreate(NULL,w,h,8,w*4,rgb,kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big) : NULL;
    CGColorSpaceRelease(rgb);
    if (context) CGContextDrawImage(context,CGRectMake(0,0,w,h),thumb);
    CGImageRef image = context ? CGBitmapContextCreateImage(context) : NULL;
    if (context) CGContextRelease(context); CGImageRelease(thumb);
    NSMutableData *output = NSMutableData.new;
    CGImageDestinationRef destination = image ? CGImageDestinationCreateWithData((__bridge CFMutableDataRef)output,CFSTR("public.png"),1,NULL) : NULL;
    if (destination) CGImageDestinationAddImage(destination,image,NULL);
    BOOL ok = destination && CGImageDestinationFinalize(destination);
    if (destination) CFRelease(destination); if (image) CGImageRelease(image);
    CGImageSourceRef checked = ok ? PGTGIFSource(output,YES,error) : NULL;
    if (!checked) { PGTFail(error,@"Image normalization failed; no managed file was created."); return nil; }
    CFRelease(checked); *extension = @"png"; return output;
}
// Resolve actual extension without following links. A duplicated UUID is
// ambiguous and is neither selected nor deleted automatically.
static NSString *PGTResolveName(int directory, NSString *identifier) {
    NSString *found = nil;
    for (NSString *ext in @[@"gif",@"png"]) {
        NSString *name = [identifier stringByAppendingPathExtension:ext]; struct stat st;
        if (!fstatat(directory,name.UTF8String,&st,AT_SYMLINK_NOFOLLOW)) {
            if (found || !S_ISREG(st.st_mode) || st.st_uid != getuid() || st.st_nlink != 1 || (st.st_mode & 0022)) return nil;
            found = name;
        } else if (errno != ENOENT) return nil;
    }
    return found;
}

static NSData *PGTManagedData(NSString *identifier) {
    if (![PGTPreferences validUUID:identifier]) return nil;
    int directory = PGTMediaFD(NO, NULL); if (directory < 0) return nil;
    NSString *filename = PGTResolveName(directory,identifier);
    int fd = filename ? openat(directory, filename.UTF8String, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC) : -1; close(directory);
    if (fd < 0) return nil;
    struct stat st; NSData *data = nil;
    if (fstat(fd, &st) == 0 && st.st_uid == getuid() && st.st_nlink == 1) data = PGTReadFD(fd, NULL);
    close(fd); return data;
}
@implementation PGTGIFStore
+ (BOOL)isSettingsHost { return [NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.Preferences"]; }
+ (NSDictionary *)importURL:(NSURL *)url error:(NSError **)error {
    if (![self isSettingsHost] || !url.isFileURL) { PGTFail(error, @"Import is only available inside Settings."); return nil; }
    __block NSData *data; __block NSError *readError;
    BOOL scoped = [url startAccessingSecurityScopedResource];
    NSFileCoordinator *coordinator = [[NSFileCoordinator alloc] initWithFilePresenter:nil];
    [coordinator coordinateReadingItemAtURL:url options:0 error:&readError byAccessor:^(NSURL *newURL) {
        int fd = open(newURL.fileSystemRepresentation, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC);
        if (fd < 0) { PGTFail(&readError, @"Cannot open the selected GIF."); return; }
        data = PGTReadFD(fd, &readError); close(fd);
    }];
    if (scoped) [url stopAccessingSecurityScopedResource];
    if (!data) { if (error) *error = readError; return nil; }
    NSString *extension; data = PGTNormalizeImport(data, &extension, error); if (!data) return nil;
    @synchronized(self) {
    int directory = PGTMediaFD(YES, error); if (directory < 0) return nil;
    NSArray *physical = PGTManagedNames(directory, error);
    if (!physical || physical.count >= 50) {
        close(directory);
        if (physical) PGTFail(error, PGTText(@"素材库已达到 50 项上限。请先使用“扫描已有素材”，再从列表中确认删除不需要的素材后重新导入。未列出的文件不会被直接删除。", @"The media folder has reached the 50-item limit. Use “Scan existing media”, then confirm removal of unwanted items from the list before importing again. Unlisted files are not deleted directly."));
        return nil;
    }
    NSString *identifier = NSUUID.UUID.UUIDString, *filename = [identifier stringByAppendingPathExtension:extension];
    int fd = openat(directory, filename.UTF8String, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0600);
    BOOL created = fd >= 0, ok = created; NSUInteger offset = 0;
    while (ok && offset < data.length) {
        ssize_t written = write(fd, (const uint8_t *)data.bytes + offset, data.length - offset);
        if (written < 0 && errno == EINTR) continue;
        if (written <= 0) ok = NO; else offset += (NSUInteger)written;
    }
    if (fd >= 0) { if (ok) ok = fsync(fd) == 0; if (close(fd)) ok = NO; }
    if (!ok && created) unlinkat(directory, filename.UTF8String, 0);
    close(directory);
    if (!ok) { PGTFail(error, @"Cannot save the managed GIF."); return nil; }
    NSString *name = url.lastPathComponent.stringByDeletingPathExtension;
    name = [[name componentsSeparatedByCharactersInSet:NSCharacterSet.controlCharacterSet] componentsJoinedByString:@" "];
    if (name.length > 120) name = [name substringToIndex:120];
    return @{@"id":identifier,@"name":name.length ? name : @"GIF"};
    } // Serialize quota check and creation across Settings controller instances.
}
+ (NSArray<NSDictionary *> *)recoverableItems:(NSError **)error {
    if (![self isSettingsHost]) { PGTFail(error, @"Recovery is only available inside Settings."); return nil; }
    @synchronized(self) {
        int directory = PGTMediaFD(YES, error); if (directory < 0) return nil;
        NSArray<NSString *> *names = PGTManagedNames(directory, error);
        if (!names) { close(directory); return nil; }
        if (names.count > 50) { close(directory); PGTFail(error, @"Legacy media directory exceeds 50 entries. No unknown files were removed; administrator review is required."); return nil; }
        NSMutableArray *result = NSMutableArray.new;
        for (NSString *name in names) {
            @autoreleasepool {
                if (![PGTResolveName(directory,name.stringByDeletingPathExtension) isEqualToString:name]) continue;
                int fd = openat(directory, name.UTF8String, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC);
                if (fd < 0) continue;
                struct stat st; NSData *data = nil;
                if (!fstat(fd, &st) && S_ISREG(st.st_mode) && st.st_uid == getuid() && st.st_nlink == 1) data = PGTReadFD(fd, NULL);
                close(fd); if (!data) continue;
                CGImageSourceRef source = PGTGIFSource(data, YES, NULL); if (!source) continue;
                CFRelease(source); NSString *identifier = name.stringByDeletingPathExtension;
                [result addObject:@{@"id":identifier,@"name":[@"Recovered " stringByAppendingString:[identifier substringToIndex:8]]}];
            }
        }
        close(directory); return result;
    }
}
+ (BOOL)deleteID:(NSString *)identifier error:(NSError **)error {
    if (![self isSettingsHost] || ![PGTPreferences validUUID:identifier]) return PGTFail(error, @"Invalid managed GIF identifier.");
    int directory = PGTMediaFD(NO, error); if (directory < 0) return NO;
    NSString *filename = PGTResolveName(directory,identifier); struct stat st;
    if (!filename) {
        BOOL missing = YES;
        for (NSString *ext in @[@"gif",@"png"]) if (!fstatat(directory, [[identifier stringByAppendingPathExtension:ext] UTF8String], &st, AT_SYMLINK_NOFOLLOW) || errno != ENOENT) missing = NO;
        close(directory); return missing ? YES : PGTFail(error,@"Unsafe or ambiguous media UUID; no files removed.");
    }
    int result = fstatat(directory, filename.UTF8String, &st, AT_SYMLINK_NOFOLLOW);
    BOOL missing = result < 0 && errno == ENOENT;
    BOOL ok = missing || (result == 0 && S_ISREG(st.st_mode) && st.st_uid == getuid() && st.st_nlink == 1 && unlinkat(directory, filename.UTF8String, 0) == 0);
    close(directory); return ok ? YES : PGTFail(error, @"Cannot delete this managed GIF; no external path was followed.");
}
+ (NSString *)filenameForID:(NSString *)identifier {
    if (![PGTPreferences validUUID:identifier]) return nil;
    int directory = PGTMediaFD(NO,NULL); if (directory < 0) return nil;
    NSString *name = PGTResolveName(directory,identifier); close(directory);
    return name && [self containsID:identifier] ? name : nil;
}
+ (BOOL)containsID:(NSString *)identifier {
    NSData *data = PGTManagedData(identifier); if (!data) return NO;
    CGImageSourceRef source = PGTGIFSource(data, NO, NULL); if (!source) return NO;
    CFRelease(source); return YES;
}
+ (UIImage *)thumbnailForID:(NSString *)identifier {
    NSData *data = PGTManagedData(identifier); if (!data) return nil;
    CGImageSourceRef source = PGTGIFSource(data, NO, NULL); if (!source) return nil;
    CGImageRef cg = CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)@{(__bridge NSString *)kCGImageSourceCreateThumbnailFromImageAlways:@YES,(__bridge NSString *)kCGImageSourceThumbnailMaxPixelSize:@88,(__bridge NSString *)kCGImageSourceShouldCacheImmediately:@YES});
    CFRelease(source); if (!cg) return nil;
    UIImage *image = [UIImage imageWithCGImage:cg scale:2 orientation:UIImageOrientationUp]; CGImageRelease(cg); return image;
}
+ (UIImage *)previewForID:(NSString *)identifier speed:(CGFloat)speed {
    NSData *data = PGTManagedData(identifier); if (!data) return nil;
    CGImageSourceRef source = PGTGIFSource(data, NO, NULL); if (!source) return nil;
    NSMutableArray<UIImage *> *images = NSMutableArray.new; NSTimeInterval duration = 0;
    for (size_t i = 0; i < CGImageSourceGetCount(source); i++) {
        CGImageRef cg = CGImageSourceCreateThumbnailAtIndex(source, i, (__bridge CFDictionaryRef)@{(__bridge NSString *)kCGImageSourceCreateThumbnailFromImageAlways:@YES,(__bridge NSString *)kCGImageSourceThumbnailMaxPixelSize:@128,(__bridge NSString *)kCGImageSourceShouldCacheImmediately:@YES});
        if (!cg) { CFRelease(source); return nil; }
        UIImage *frame = PGTArtworkImageFromCGImage(cg, 3.0); CGImageRelease(cg);
        if (!frame.CGImage) { CFRelease(source); return nil; }
        [images addObject:frame];
        NSDictionary *props = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, i, NULL));
        NSDictionary *gif = props[(__bridge NSString *)kCGImagePropertyGIFDictionary];
        double delay = [gif[(__bridge NSString *)kCGImagePropertyGIFUnclampedDelayTime] doubleValue];
        if (!isfinite(delay) || delay < .02) delay = .1;
        duration += MIN(delay, 10);
    }
    CFRelease(source);
    if (images.count == 1) return images.firstObject;
    return [UIImage animatedImageWithImages:images duration:duration / MAX(.25, MIN(3, speed))];
}
@end

@interface PGTPreviewView ()
@property(nonatomic) NSMutableDictionary<NSValue *, NSMutableDictionary *> *contacts;
@property(nonatomic) NSTimer *timer;
@property(nonatomic) NSDictionary *configuration;
@property(nonatomic) UIImage *art;
@property(nonatomic) NSString *artKey;
@property(nonatomic) NSUInteger artworkGeneration;
@property(nonatomic) NSTimeInterval demoStart;
@property(nonatomic) NSUInteger nextColor;
@end
@implementation PGTPreviewView
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.multipleTouchEnabled = YES; self.clipsToBounds = YES; self.layer.cornerRadius = 22;
        self.backgroundColor = [UIColor colorWithRed:.94 green:.94 blue:1 alpha:1];
        self.contacts = NSMutableDictionary.new;
        self.isAccessibilityElement = YES;
        [self refresh];
    }
    return self;
}
- (void)refresh {
    self.configuration = [PGTPreferences styleSnapshot];
    NSMutableDictionary *config = self.configuration.mutableCopy;
    config[@"Enabled"] = [PGTPreferences value:@"Enabled"]; config[@"Paused"] = [PGTPreferences value:@"Paused"]; self.configuration = config;
    NSString *style = [config[@"Style"] copy], *selected = [config[@"GIFSelected"] copy];
    NSString *key = [NSString stringWithFormat:@"%@/%@",style,selected];
    if (![config[@"Enabled"] boolValue] || [config[@"Paused"] boolValue]) { [self.contacts removeAllObjects]; self.demoStart = 0; }
    if (![key isEqualToString:self.artKey]) {
        self.artKey = key;
        NSUInteger generation = ++self.artworkGeneration;
        self.art = nil;
        NSBundle *bundle = [NSBundle bundleForClass:PGTPrefsController.class];
        __weak typeof(self) weakSelf = self;
        dispatch_async(PGTMediaWorkQueue(), ^{
            @autoreleasepool {
                UIImage *art = [style isEqualToString:@"gif"] ? [PGTGIFStore previewForID:selected.stringByDeletingPathExtension speed:1] : PGTVisualArtwork(bundle, style);
                dispatch_async(dispatch_get_main_queue(), ^{
                    __strong typeof(weakSelf) self = weakSelf;
                    if (!self || self.artworkGeneration != generation || ![self.artKey isEqualToString:key]) return;
                    self.art = art;
                    [self setNeedsDisplay];
                });
            }
        });
    }
    self.accessibilityLabel = PGTText(@"本地试画区。仅在此区域接收触摸；不代表系统运行时。", @"Local drawing preview. Touches are limited to this area; this is not the system runtime.");
    [self setNeedsDisplay];
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!self.window) { [self.timer invalidate]; self.timer = nil; [self.contacts removeAllObjects]; self.demoStart = 0; }
}
- (void)startTimer {
    if (self.timer) return;
    __weak typeof(self) weak = self;
    self.timer = [NSTimer timerWithTimeInterval:1.0/60.0 repeats:YES block:^(NSTimer *timer) { (void)timer; [weak tick]; }];
    [NSRunLoop.mainRunLoop addTimer:self.timer forMode:NSRunLoopCommonModes];
    [self setNeedsDisplay];
}
- (void)addPoint:(CGPoint)point key:(NSValue *)key ended:(BOOL)ended {
    if (self.configuration && (![self.configuration[@"Enabled"] boolValue] || [self.configuration[@"Paused"] boolValue])) return;
    NSMutableDictionary *contact = self.contacts[key];
    if (!contact) {
        if (self.contacts.count >= 10) return;
        contact = [@{@"points":NSMutableArray.new,@"color":@(self.nextColor++ % 6),@"ended":@NO,@"began":@(NSProcessInfo.processInfo.systemUptime)} mutableCopy]; self.contacts[key] = contact;
    }
    NSMutableArray *points = contact[@"points"];
    [points addObject:@{ @"point":[NSValue valueWithCGPoint:point], @"time":@(NSProcessInfo.processInfo.systemUptime)}];
    if (points.count > PGTVisualMaximumSamples) [points removeObjectAtIndex:0];
    contact[@"ended"] = @(ended); [self startTimer];
}
- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    (void)event; self.demoStart = 0;
    for (UITouch *touch in touches) {
        NSValue *key = [NSValue valueWithNonretainedObject:touch]; [self.contacts removeObjectForKey:key];
        [self addPoint:[touch locationInView:self] key:key ended:NO];
    }
}
- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    (void)event;
    for (UITouch *touch in touches) [self addPoint:[touch locationInView:self] key:[NSValue valueWithNonretainedObject:touch] ended:NO];
}
- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    (void)event;
    for (UITouch *touch in touches) [self addPoint:[touch locationInView:self] key:[NSValue valueWithNonretainedObject:touch] ended:YES];
}
- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event { [self touchesEnded:touches withEvent:event]; }
- (void)demonstrate {
    [self.contacts removeAllObjects]; self.demoStart = NSProcessInfo.processInfo.systemUptime; [self startTimer];
}
- (void)tick {
    NSTimeInterval now = NSProcessInfo.processInfo.systemUptime, duration = [self.configuration[@"TrailDuration"] doubleValue];
    if (self.demoStart > 0) {
        double t = now - self.demoStart;
        static int demoToken; NSValue *key = [NSValue valueWithPointer:&demoToken];
        CGPoint p = CGPointMake(28 + MIN(t/1.8, 1) * MAX(0, self.bounds.size.width-56), self.bounds.size.height*.56 + sin(t*4)*28);
        [self addPoint:p key:key ended:t >= 1.8];
        if (t >= 1.8) self.demoStart = 0;
    }
    for (NSValue *key in self.contacts.allKeys) {
        NSMutableDictionary *contact = self.contacts[key]; NSMutableArray *points = contact[@"points"];
        while (points.count > 1 && now - [points[0][@"time"] doubleValue] >= duration) [points removeObjectAtIndex:0];
        if ([contact[@"ended"] boolValue] && points.count && now - [points.lastObject[@"time"] doubleValue] >= MAX(.2,duration)) [points removeAllObjects];
        if (!points.count) [self.contacts removeObjectForKey:key];
    }
    [self setNeedsDisplay];
    if (!self.contacts.count && !self.demoStart) { [self.timer invalidate]; self.timer = nil; }
}
- (void)drawRect:(CGRect)rect {
    (void)rect;
    CGContextRef context = UIGraphicsGetCurrentContext();
    [[UIColor colorWithRed:.79 green:.78 blue:.9 alpha:.6] setFill];
    for (CGFloat x = 14; x < self.bounds.size.width; x += 17) for (CGFloat y = 14; y < self.bounds.size.height; y += 17) CGContextFillEllipseInRect(context, CGRectMake(x,y,1.5,1.5));
    NSString *hint = ![self.configuration[@"Enabled"] boolValue] ? PGTText(@"请先启用插件",@"Enable the plugin first") : ([self.configuration[@"Paused"] boolValue] ? PGTText(@"已暂停 · 点击恢复后试画",@"Paused · resume to draw") : PGTText(@"在此滑动 · 本地简化演示",@"Draw here · simplified local demo"));
    [hint drawInRect:CGRectMake(14,12,MAX(0,self.bounds.size.width-28),40) withAttributes:@{NSFontAttributeName:[UIFont preferredFontForTextStyle:UIFontTextStyleFootnote],NSForegroundColorAttributeName:UIColor.secondaryLabelColor}];
    if (!context) return;
    NSDictionary *settings = self.configuration;
    NSTimeInterval now = NSProcessInfo.processInfo.systemUptime;
    NSTimeInterval duration = [settings[@"TrailDuration"] doubleValue];
    PGTVisualStyle style = PGTVisualStyleForName(settings[@"Style"]);
    BOOL multicolor = [settings[@"Multicolor"] boolValue];
    BOOL theme = !multicolor && [settings[@"TrailColor"] isEqualToString:@"theme"];
    for (NSDictionary *contact in self.contacts.allValues) {
        NSArray *samples = contact[@"points"];
        NSUInteger count = MIN(samples.count, (NSUInteger)PGTVisualMaximumSamples);
        if (!count) continue;
        CGPoint points[PGTVisualMaximumSamples];
        CFTimeInterval times[PGTVisualMaximumSamples];
        for (NSUInteger i=0;i<count;i++) {
            NSDictionary *sample = samples[samples.count-count+i];
            points[i] = [sample[@"point"] CGPointValue]; times[i] = [sample[@"time"] doubleValue];
        }
        UIColor *color = PGTVisualColor(settings[@"TrailColor"], [contact[@"color"] unsignedIntegerValue], multicolor, style);
        CGFloat width = [settings[@"LineWidth"] doubleValue];
        PGTDrawVisualTrail(context, points, times, count, now, duration, width, [settings[@"Opacity"] doubleValue], color, style, theme);
        CGFloat endFade = [contact[@"ended"] boolValue] ? MAX(0,1-(now-times[count-1])/.2) : 1;
        CGFloat materialAlpha = [settings[@"MaterialOpacity"] doubleValue] * endFade;
        CGPoint last = points[count-1];
        CGFloat size = [settings[@"GIFSize"] doubleValue];
        PGTDrawExtraTouchRing(context, last, size, width, materialAlpha, color, [settings[@"HideTouchCircle"] boolValue]);
        UIImage *image = self.art;
        if (image.images.count && image.duration > 0) {
            NSTimeInterval elapsed = MAX(0,now-[contact[@"began"] doubleValue]);
            image = image.images[(NSUInteger)(fmod(elapsed * [settings[@"GIFSpeed"] doubleValue], image.duration)/image.duration*image.images.count) % image.images.count];
        }
        PGTDrawVisualArtwork(image, last, size, [settings[@"Position"] isEqualToString:@"above"], materialAlpha);
        if ([settings[@"GestureCaptions"] boolValue]) [PGTText(@"滑动",@"Swipe") drawAtPoint:CGPointMake(last.x+16,last.y+16) withAttributes:@{NSFontAttributeName:[UIFont preferredFontForTextStyle:UIFontTextStyleCaption1],NSForegroundColorAttributeName:color}];
    }
}
@end
