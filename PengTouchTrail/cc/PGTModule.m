#import <UIKit/UIKit.h>
#import <CoreFoundation/CoreFoundation.h>
#import <notify.h>

// Minimal declarations of the system CC API; no private framework binary is bundled.
@interface CCUIToggleModule : NSObject
- (BOOL)isSelected;
- (void)setSelected:(BOOL)selected;
- (void)refreshState;
@end

@interface PGTModule : CCUIToggleModule
@end

@implementation PGTModule {
    int _notifyToken;
    BOOL _hasToken;
}
- (instancetype)init {
    self = [super init];
    if (self) {
        __weak PGTModule *weakSelf = self;
        _hasToken = notify_register_dispatch("com.pgg.touchtrail/changed", &_notifyToken, dispatch_get_main_queue(), ^(int token) {
            (void)token;
            [weakSelf refreshState];
        }) == NOTIFY_STATUS_OK;
    }
    return self;
}
- (void)dealloc { if (_hasToken) notify_cancel(_notifyToken); }
- (BOOL)isSelected {
    CFStringRef domain = CFSTR("com.pgg.touchtrail");
    if (!CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)) return NO;
    CFPropertyListRef enabled = CFPreferencesCopyValue(CFSTR("Enabled"), domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    CFPropertyListRef paused = CFPreferencesCopyValue(CFSTR("Paused"), domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    BOOL on = !enabled || (CFGetTypeID(enabled) == CFBooleanGetTypeID() && CFBooleanGetValue(enabled));
    BOOL stop = paused && (CFGetTypeID(paused) != CFBooleanGetTypeID() || CFBooleanGetValue(paused));
    if (enabled) CFRelease(enabled);
    if (paused) CFRelease(paused);
    return on && !stop;
}
- (void)setSelected:(BOOL)selected {
    CFStringRef domain = CFSTR("com.pgg.touchtrail");
    if (!CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)) { [self refreshState]; return; }
    // Capture raw owned keys only. A failed synchronize restores the local cache
    // and retries persistence; no success notification is sent for a failed save.
    CFPropertyListRef enabled = CFPreferencesCopyValue(CFSTR("Enabled"), domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    CFPropertyListRef paused = selected ? CFPreferencesCopyValue(CFSTR("Paused"), domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) : NULL;
    CFPreferencesSetValue(CFSTR("Enabled"), selected ? kCFBooleanTrue : kCFBooleanFalse, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    if (selected) CFPreferencesSetValue(CFSTR("Paused"), kCFBooleanFalse, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    if (CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)) {
        notify_post("com.pgg.touchtrail/changed");
    } else {
        CFPreferencesSetValue(CFSTR("Enabled"), enabled, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
        if (selected) CFPreferencesSetValue(CFSTR("Paused"), paused, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
        CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    }
    if (enabled) CFRelease(enabled);
    if (paused) CFRelease(paused);
    [self refreshState];
}
- (UIColor *)selectedColor { return [UIColor colorWithRed:0.43 green:0.29 blue:0.96 alpha:1]; }
- (UIImage *)iconGlyph {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(24,24), NO, 0);
    [[UIColor whiteColor] setStroke];
    UIBezierPath *trail = [UIBezierPath bezierPath];
    trail.lineWidth = 2.4; trail.lineCapStyle = kCGLineCapRound; trail.lineJoinStyle = kCGLineJoinRound;
    [trail moveToPoint:CGPointMake(3,17)];
    [trail addCurveToPoint:CGPointMake(10,16) controlPoint1:CGPointMake(7,22) controlPoint2:CGPointMake(8,22)];
    [trail addCurveToPoint:CGPointMake(19,6) controlPoint1:CGPointMake(12,7) controlPoint2:CGPointMake(12,5)];
    [trail stroke];
    [[UIColor whiteColor] setFill];
    [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(15,2,8,8)] fill];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}
- (UIImage *)selectedIconGlyph { return [self iconGlyph]; }
@end
