// 鹏の触摸轨迹 — Pgg. MIT; see runtime/LICENSE.Touch-Viz.
#import "PGTConfig.h"
#import "PGTMediaRules.h"
#import <CoreFoundation/CoreFoundation.h>
#import <math.h>

NSString * const PGTConfigDomain = @"com.pgg.touchtrail";
NSString * const PGTConfigChangedNotification = @"com.pgg.touchtrail/changed";
NSString * const PGTConfigMediaDirectory = @"/var/mobile/Library/Application Support/PggTouchTrail/Media";

BOOL PGTValidBundleIdentifier(id value) {
    if (![value isKindOfClass:NSString.class] || [value length] > 255) return NO;
    NSArray *parts = [value componentsSeparatedByString:@"."];
    if (parts.count < 2) return NO;
    static NSCharacterSet *invalid;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ invalid = [[NSCharacterSet characterSetWithCharactersInString:@"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-"] invertedSet]; });
    for (NSString *part in parts) {
        if (!part.length || part.length > 63 || [part rangeOfCharacterFromSet:invalid].location != NSNotFound) return NO;
    }
    return YES;
}
BOOL PGTValidGIFFilename(id value) {
    return [value isKindOfClass:NSString.class] && [value length] == 40 && PGTMediaNameValid([value UTF8String]);
}

@implementation PGTConfig
+ (NSDictionary *)defaults {
    static NSDictionary *defaults;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        defaults = @{@"Enabled":@YES, @"OnlyCaptured":@YES, @"Paused":@NO, @"Language":@"auto",
                     @"Style":@"focus", @"GIFSize":@33, @"GIFSpeed":@.8,
                     @"Position":@"center", @"GestureCaptions":@NO, @"HideTouchCircle":@NO,
                     @"TrailColor":@"theme", @"Multicolor":@NO,
                     @"TrailDuration":@.35, @"LineWidth":@3.5, @"Opacity":@.35, @"MaterialOpacity":@1,
                     @"Blacklist":@[], @"GIFSelected":@""};
    });
    return defaults;
}
+ (BOOL)isValidValue:(id)value forKey:(NSString *)key {
    if (!value || ![self defaults][key]) return NO;
    if ([@[@"Enabled", @"OnlyCaptured", @"Paused", @"GestureCaptions", @"Multicolor", @"HideTouchCircle"] containsObject:key]) {
        return [value isKindOfClass:NSNumber.class] && CFGetTypeID((__bridge CFTypeRef)value) == CFBooleanGetTypeID();
    }
    NSDictionary *ranges = @{@"GIFSize":@[@16,@100], @"GIFSpeed":@[@.25,@3],
                             @"TrailDuration":@[@.05,@2], @"LineWidth":@[@.5,@12], @"Opacity":@[@0.0,@1], @"MaterialOpacity":@[@0.0,@1]};
    NSArray *range = ranges[key];
    if (range) {
        if (![value isKindOfClass:NSNumber.class] || CFGetTypeID((__bridge CFTypeRef)value) == CFBooleanGetTypeID()) return NO;
        double n = [value doubleValue];
        return isfinite(n) && n >= [range[0] doubleValue] && n <= [range[1] doubleValue];
    }
    NSDictionary *enums = @{@"Language":@[@"auto",@"zh",@"en"], @"Style":@[@"focus",@"jellyfish",@"tiger",@"starlight",@"gif"],
                            @"Position":@[@"above",@"center"],
                            @"TrailColor":@[@"theme",@"blue",@"orange",@"purple",@"teal",@"pink",@"slate"]};
    if ([key isEqualToString:@"TrailColor"] && [value isKindOfClass:NSString.class] && PGTHexColorRGB([value UTF8String], NULL)) return YES;
    if (enums[key]) return [value isKindOfClass:NSString.class] && [enums[key] containsObject:value];
    if ([key isEqualToString:@"GIFSelected"]) return [value isKindOfClass:NSString.class] && (![value length] || PGTValidGIFFilename(value));
    if ([key isEqualToString:@"Blacklist"]) {
        if (![value isKindOfClass:NSArray.class] || [value count] > 300) return NO;
        NSMutableSet *seen = [NSMutableSet set];
        for (id item in value) {
            if (!PGTValidBundleIdentifier(item) || [seen containsObject:item]) return NO;
            [seen addObject:item];
        }
        return YES;
    }
    return NO;
}
- (instancetype)initWithValues:(NSDictionary<NSString *,id> *)values {
    self = [super init];
    if (self) {
        NSMutableDictionary *validated = [[[self class] defaults] mutableCopy];
        for (NSString *key in [[self class] defaults]) {
            id value = values[key];
            if ([[self class] isValidValue:value forKey:key]) {
                validated[key] = [key isEqualToString:@"Blacklist"] ? [[NSArray alloc] initWithArray:value copyItems:YES] : [value copy];
            }
        }
        if (!values[@"MaterialOpacity"] && [[self class] isValidValue:values[@"Opacity"] forKey:@"Opacity"]) validated[@"MaterialOpacity"] = [values[@"Opacity"] copy];
        _privacyValid = YES;
        for (NSString *key in @[@"Enabled", @"OnlyCaptured", @"Paused", @"Blacklist"]) {
            if (values[key] && ![[self class] isValidValue:values[key] forKey:key]) _privacyValid = NO;
        }
        _values = [validated copy];
    }
    return self;
}
+ (instancetype)loadCurrent {
    if (!CFPreferencesSynchronize((__bridge CFStringRef)PGTConfigDomain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)) {
        return [[self alloc] initWithValues:@{@"Enabled":@NO}];
    }
    NSMutableDictionary *raw = [NSMutableDictionary dictionary];
    for (NSString *key in [self defaults]) {
        id value = CFBridgingRelease(CFPreferencesCopyValue((__bridge CFStringRef)key, (__bridge CFStringRef)PGTConfigDomain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost));
        if (value) raw[key] = value;
    }
    return [[self alloc] initWithValues:raw];
}
@end
