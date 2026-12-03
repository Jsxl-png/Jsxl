#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <objc/message.h>
#import "PLWCommon.h"

// Private API use is guarded: unsupported systems fail closed, not into a new overlay window.
static id PLWObject(id object, NSString *name) {
    SEL sel = NSSelectorFromString(name);
    return [object respondsToSelector:sel] ? ((id(*)(id, SEL))objc_msgSend)(object, sel) : nil;
}
static BOOL PLWFlag(id object, NSString *name, BOOL fallback) {
    SEL sel = NSSelectorFromString(name);
    return [object respondsToSelector:sel] ? ((BOOL(*)(id, SEL))objc_msgSend)(object, sel) : fallback;
}
static id PLWShared(NSString *name) { return PLWObject(NSClassFromString(name), @"sharedInstance"); }
static BOOL PLWVisible(UIView *view) {
    if (!view.window || CGRectIsEmpty(view.bounds)) return NO;
    for (UIView *v = view; v; v = v.superview) if (v.hidden || v.alpha < 0.01) return NO;
    return !CGRectIsEmpty(CGRectIntersection([view convertRect:view.bounds toView:view.window], view.window.bounds));
}

@interface PLWMediaView : UIView
@property(nonatomic, strong) UIImageView *photo;
@property(nonatomic, strong) AVQueuePlayer *player;
@property(nonatomic, strong) AVPlayerLooper *looper;
@property(nonatomic, strong) AVPlayerLayer *videoLayer;
@property(nonatomic, copy) NSString *loadedPath;
@property(nonatomic, copy) NSString *loadedKind;
- (void)loadPath:(NSString *)path kind:(NSString *)kind;
- (void)stopAndClear;
@end
@implementation PLWMediaView
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.userInteractionEnabled = NO;
        self.isAccessibilityElement = NO;
        self.accessibilityElementsHidden = YES;
        self.clipsToBounds = YES;
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    self.photo.frame = self.bounds;
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    self.videoLayer.frame = self.bounds;
    [CATransaction commit];
}
- (void)stopAndClear {
    [self.player pause];
    [self.looper disableLooping]; self.looper = nil;
    [self.player removeAllItems]; self.player = nil;
    [self.videoLayer removeFromSuperlayer]; self.videoLayer = nil;
    [self.photo removeFromSuperview]; self.photo = nil;
    self.loadedPath = nil; self.loadedKind = nil;
}
- (void)loadPath:(NSString *)path kind:(NSString *)kind {
    if ([path isEqual:self.loadedPath] && [kind isEqual:self.loadedKind]) return;
    [self stopAndClear];
    if (!path || ![[NSFileManager defaultManager] isReadableFileAtPath:path]) return;
    if ([kind isEqual:@"video"]) {
        AVPlayerItem *item = [AVPlayerItem playerItemWithURL:[NSURL fileURLWithPath:path]];
        self.player = [AVQueuePlayer queuePlayerWithItems:@[]];
        self.player.muted = YES; self.player.volume = 0;
        self.player.preventsDisplaySleepDuringVideoPlayback = NO;
        self.player.actionAtItemEnd = AVPlayerActionAtItemEndNone;
        self.looper = [AVPlayerLooper playerLooperWithPlayer:self.player templateItem:item];
        self.videoLayer = [AVPlayerLayer playerLayerWithPlayer:self.player];
        self.videoLayer.videoGravity = AVLayerVideoGravityResizeAspectFill;
        [self.layer addSublayer:self.videoLayer];
    } else if ([kind isEqual:@"photo"]) {
        UIImage *image = [UIImage imageWithContentsOfFile:path];
        if (!image) return;
        self.photo = [[UIImageView alloc] initWithImage:image];
        self.photo.contentMode = UIViewContentModeScaleAspectFill;
        [self addSubview:self.photo];
    } else return;
    self.loadedPath = path; self.loadedKind = kind;
    [self setNeedsLayout];
}
@end

@interface PLWCoordinator : NSObject
@property(nonatomic, strong) PLWMediaView *media;
@property(nonatomic, copy) NSDictionary *prefs;
@property(nonatomic, strong) NSTimer *timer;
+ (instancetype)shared;
- (void)reload;
- (void)tick;
@end
@implementation PLWCoordinator
+ (instancetype)shared {
    static PLWCoordinator *value; static dispatch_once_t once;
    dispatch_once(&once, ^{ value = [self new]; }); return value;
}
- (instancetype)init {
    if ((self = [super init])) {
        _prefs = PLWReadPrefs();
        _media = [[PLWMediaView alloc] initWithFrame:CGRectZero];
        // Backup visibility check covers ancestor hiding and application/switcher transitions.
        __weak PLWCoordinator *weakSelf = self;
        _timer = [NSTimer timerWithTimeInterval:0.75 repeats:YES block:^(NSTimer *timer) { [weakSelf tick]; }];
        [[NSRunLoop mainRunLoop] addTimer:_timer forMode:NSRunLoopCommonModes];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(reload)
            name:NSProcessInfoPowerStateDidChangeNotification object:nil];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(reload)
            name:NSProcessInfoThermalStateDidChangeNotification object:nil];
    } return self;
}
- (void)reload { self.prefs = PLWReadPrefs(); [self tick]; }
- (void)tick {
    if (!PLWBool(self.prefs, @"enabled", NO)) {
        [self.media stopAndClear]; [self.media removeFromSuperview]; return;
    }
    id wallpaper = PLWShared(@"SBWallpaperController");
    id lockManager = PLWShared(@"SBLockScreenManager");
    if (![lockManager respondsToSelector:NSSelectorFromString(@"isUILocked")]) {
        [self.media.player pause]; [self.media removeFromSuperview]; return;
    }
    BOOL locked = PLWFlag(lockManager, @"isUILocked", YES);
    NSString *slot = locked ? @"lock" : @"home";
    NSDictionary *selection = self.prefs[slot];
    if (![selection isKindOfClass:NSDictionary.class]) selection = nil;
    if (!PLWBool(self.prefs, [slot stringByAppendingString:@"Enabled"], YES) || !selection) {
        [self.media stopAndClear]; [self.media removeFromSuperview]; return;
    }
    // iOS wallpaper variants: lock = 0, home = 1. No arbitrary SpringBoard root view fallback.
    SEL selector = NSSelectorFromString(@"_wallpaperViewForVariant:");
    UIView *host = [wallpaper respondsToSelector:selector] ?
        ((id(*)(id, SEL, NSInteger))objc_msgSend)(wallpaper, selector, locked ? 0 : 1) : nil;
    if (![host isKindOfClass:UIView.class] || host == self.media) {
        [self.media.player pause]; [self.media removeFromSuperview]; return;
    }
    if (self.media.superview != host) { [self.media removeFromSuperview]; [host addSubview:self.media]; }
    self.media.frame = host.bounds;
    [self.media loadPath:PLWMediaPath(selection[@"file"]) kind:selection[@"kind"]];
    // Do not change any system subview, icon, widget, clock, gesture or window level.
    BOOL screenOn = PLWFlag(PLWShared(@"SBBacklightController"), @"screenIsOn", NO);
    BOOL visible = screenOn && PLWVisible(host);
    if (!locked) {
        SEL front = NSSelectorFromString(@"_accessibilityFrontMostApplication");
        UIApplication *app = UIApplication.sharedApplication;
        if (![app respondsToSelector:front]) visible = NO;
        else {
            id foreground = PLWObject(app, @"_accessibilityFrontMostApplication");
            NSString *bundle = PLWObject(foreground, @"bundleIdentifier");
            if (foreground && ![bundle isEqual:@"com.apple.springboard"]) visible = NO;
        }
        id switcher = PLWShared(@"SBMainSwitcherViewController");
        if (PLWFlag(switcher, @"isMainSwitcherVisible", NO)) visible = NO;
    }
    if (PLWBool(self.prefs, @"pauseLowPower", YES) && NSProcessInfo.processInfo.lowPowerModeEnabled) visible = NO;
    if (NSProcessInfo.processInfo.thermalState >= NSProcessInfoThermalStateSerious) visible = NO;
    if (visible) [self.media.player play]; else [self.media.player pause];
}
@end

static void PLWChanged(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef info) {
    dispatch_async(dispatch_get_main_queue(), ^{ [[PLWCoordinator shared] reload]; });
}

%hook SBWallpaperController
- (void)setActiveVariant:(NSInteger)variant {
    %orig;
    dispatch_async(dispatch_get_main_queue(), ^{ [[PLWCoordinator shared] tick]; });
}
- (void)_updateScreenBlanked {
    %orig;
    dispatch_async(dispatch_get_main_queue(), ^{ [[PLWCoordinator shared] tick]; });
}
%end

%ctor {
    @autoreleasepool {
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, PLWChanged,
            (__bridge CFStringRef)PLWNotification, NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
        dispatch_async(dispatch_get_main_queue(), ^{ [[PLWCoordinator shared] tick]; });
    }
}
