#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import "PLWCommon.h"

// No SpringBoard hooks, replacement IMPs, objc_msgSend casts or Substrate linkage.
// Private getters are invoked only after validating their runtime ABI.
static const char *PLWType(const char *type) {
    while (type && *type && strchr("rnNoORV", *type)) type++;
    return type;
}
static NSInvocation *PLWInvocation(id object, NSString *name, NSUInteger arguments) {
    if (!object || ![object respondsToSelector:NSSelectorFromString(name)]) return nil;
    NSMethodSignature *signature = [object methodSignatureForSelector:NSSelectorFromString(name)];
    if (!signature || signature.numberOfArguments != arguments) return nil;
    NSInvocation *call = [NSInvocation invocationWithMethodSignature:signature];
    call.target = object; call.selector = NSSelectorFromString(name); return call;
}
static id PLWObject(id object, NSString *name) {
    NSInvocation *call = PLWInvocation(object, name, 2);
    if (!call || PLWType(call.methodSignature.methodReturnType)[0] != '@') return nil;
    [call invoke]; __unsafe_unretained id result = nil;
    [call getReturnValue:&result]; return result;
}
static BOOL PLWFlag(id object, NSString *name, BOOL fallback) {
    NSInvocation *call = PLWInvocation(object, name, 2);
    if (!call) return fallback;
    const char *type = PLWType(call.methodSignature.methodReturnType);
    if (strcmp(type, @encode(BOOL)) && strcmp(type, "c")) return fallback;
    [call invoke]; unsigned char result = 0; [call getReturnValue:&result]; return result != 0;
}
static id PLWShared(NSString *name) { return PLWObject(NSClassFromString(name), @"sharedInstance"); }
static UIView *PLWWallpaperHost(id wallpaper, BOOL locked) {
    NSInvocation *call = PLWInvocation(wallpaper, @"_wallpaperViewForVariant:", 3);
    if (!call || PLWType(call.methodSignature.methodReturnType)[0] != '@') return nil;
    const char *type = PLWType([call.methodSignature getArgumentTypeAtIndex:2]);
    if (!strcmp(type, @encode(NSInteger))) {
        NSInteger variant = locked ? 0 : 1; [call setArgument:&variant atIndex:2];
    } else if (!strcmp(type, @encode(int))) {
        int variant = locked ? 0 : 1; [call setArgument:&variant atIndex:2];
    } else return nil;
    [call invoke]; __unsafe_unretained id result = nil; [call getReturnValue:&result];
    return [result isKindOfClass:UIView.class] ? result : nil;
}
static BOOL PLWVisible(UIView *view) {
    if (!view.window || CGRectIsEmpty(view.bounds)) return NO;
    for (UIView *v = view; v; v = v.superview) if (v.hidden || v.alpha < 0.01) return NO;
    return !CGRectIsEmpty(CGRectIntersection([view convertRect:view.bounds toView:view.window], view.window.bounds));
}

@interface PengLiveWallpaper101MediaView : UIView
@property(nonatomic, strong) UIImageView *photo;
@property(nonatomic, strong) AVQueuePlayer *player;
@property(nonatomic, strong) AVPlayerLooper *looper;
@property(nonatomic, strong) AVPlayerLayer *videoLayer;
@property(nonatomic, copy) NSString *loadedPath;
@property(nonatomic, copy) NSString *loadedKind;
- (void)loadPath:(NSString *)path kind:(NSString *)kind;
- (void)stopAndClear;
@end
@implementation PengLiveWallpaper101MediaView
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.userInteractionEnabled = NO; self.isAccessibilityElement = NO;
        self.accessibilityElementsHidden = YES; self.clipsToBounds = YES;
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    } return self;
}
- (void)layoutSubviews {
    [super layoutSubviews]; self.photo.frame = self.bounds;
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    self.videoLayer.frame = self.bounds; [CATransaction commit];
}
- (void)stopAndClear {
    [self.player pause]; [self.looper disableLooping]; self.looper = nil;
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
        UIImage *image = [UIImage imageWithContentsOfFile:path]; if (!image) return;
        self.photo = [[UIImageView alloc] initWithImage:image];
        self.photo.contentMode = UIViewContentModeScaleAspectFill; [self addSubview:self.photo];
    } else return;
    self.loadedPath = path; self.loadedKind = kind; [self setNeedsLayout];
}
@end

@interface PengLiveWallpaper101Coordinator : NSObject
@property(nonatomic, strong) PengLiveWallpaper101MediaView *media;
@property(nonatomic, copy) NSDictionary *prefs;
@property(nonatomic, strong) NSTimer *timer;
- (void)stop;
- (void)tick;
@end
@implementation PengLiveWallpaper101Coordinator
- (instancetype)init {
    NSAssert(NSThread.isMainThread, @"Wallpaper must run on main thread");
    if ((self = [super init])) {
        _prefs = PLWReadPrefs();
        __weak PengLiveWallpaper101Coordinator *weakSelf = self;
        _timer = [NSTimer timerWithTimeInterval:0.75 repeats:YES block:^(NSTimer *timer) { [weakSelf tick]; }];
        [[NSRunLoop mainRunLoop] addTimer:_timer forMode:NSRunLoopCommonModes];
    } return self;
}
- (void)stop {
    [self.timer invalidate]; self.timer = nil;
    [self.media stopAndClear]; [self.media removeFromSuperview]; self.media = nil;
}
- (void)updateWallpaper {
    if (!NSThread.isMainThread || !PLWEnabled(self.prefs)) return;
    id lockManager = PLWShared(@"SBLockScreenManager");
    // Unknown lock state must not expose a home selection on the lock screen.
    if (!PLWInvocation(lockManager, @"isUILocked", 2)) { [self.media stopAndClear]; [self.media removeFromSuperview]; return; }
    BOOL locked = PLWFlag(lockManager, @"isUILocked", YES);
    NSString *slot = locked ? @"lock" : @"home";
    NSDictionary *selection = self.prefs[slot];
    if (![selection isKindOfClass:NSDictionary.class]) selection = nil;
    if (!PLWBool(self.prefs, [slot stringByAppendingString:@"Enabled"], YES) || !selection) {
        [self.media stopAndClear]; [self.media removeFromSuperview]; return;
    }
    UIView *host = PLWWallpaperHost(PLWShared(@"SBWallpaperController"), locked);
    if (!host || host == self.media) {
        [self.media stopAndClear]; [self.media removeFromSuperview]; return;
    }
    // iOS 16 PosterBoard/AOD: no arbitrary window fallback; unknown screen state pauses.
    if (!self.media) self.media = [[PengLiveWallpaper101MediaView alloc] initWithFrame:host.bounds];
    if (self.media.superview != host) { [self.media removeFromSuperview]; [host addSubview:self.media]; }
    self.media.frame = host.bounds;
    id kind = selection[@"kind"];
    if (![kind isKindOfClass:NSString.class]) kind = nil;
    [self.media loadPath:PLWMediaPath(selection[@"file"]) kind:kind];
    BOOL visible = PLWFlag(PLWShared(@"SBBacklightController"), @"screenIsOn", NO) && PLWVisible(host);
    // Do not continue animation on an Always-On dimmed lock screen.
    if (UIScreen.mainScreen.brightness < 0.05 || UIApplication.sharedApplication.applicationState != UIApplicationStateActive) visible = NO;
    if (!locked) {
        UIApplication *app = UIApplication.sharedApplication;
        NSInvocation *front = PLWInvocation(app, @"_accessibilityFrontMostApplication", 2);
        if (!front) visible = NO;
        else {
            id foreground = PLWObject(app, @"_accessibilityFrontMostApplication");
            id bundle = PLWObject(foreground, @"bundleIdentifier");
            if (foreground && ![bundle isEqual:@"com.apple.springboard"]) visible = NO;
        }
        if (PLWFlag(PLWShared(@"SBMainSwitcherViewController"), @"isMainSwitcherVisible", NO)) visible = NO;
    }
    if (PLWBool(self.prefs, @"pauseLowPower", YES) && NSProcessInfo.processInfo.lowPowerModeEnabled) visible = NO;
    if (NSProcessInfo.processInfo.thermalState >= NSProcessInfoThermalStateSerious) visible = NO;
    if (visible) [self.media.player play]; else [self.media.player pause];
}
- (void)tick {
    if (!NSThread.isMainThread) return;
    @try { [self updateWallpaper]; }
    @catch (NSException *exception) {
        NSLog(@"[PengLiveWallpaper 1.0.1] Disabled this session after %@", exception.name);
        [self stop];
    }
}
@end

static BOOL PLWLaunched = NO;
static PengLiveWallpaper101Coordinator *PLWActive;
static void PLWApply(void) {
    if (!NSThread.isMainThread || !PLWLaunched) return;
    NSDictionary *prefs = PLWReadPrefs();
    if (!PLWEnabled(prefs)) { [PLWActive stop]; PLWActive = nil; return; }
    if (!PLWActive) PLWActive = [PengLiveWallpaper101Coordinator new];
    PLWActive.prefs = prefs; [PLWActive tick];
}
static void PLWChanged(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef info) {
    dispatch_async(dispatch_get_main_queue(), ^{ PLWApply(); });
}
__attribute__((constructor)) static void PLWInitialize(void) {
    @autoreleasepool {
        // Loading performs registration ONLY: no hooks, UIKit objects, player or timer.
        if (![NSProcessInfo.processInfo.processName isEqual:@"SpringBoard"]) return;
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, PLWChanged,
            (__bridge CFStringRef)PLWNotification, NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidFinishLaunchingNotification object:nil
            queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
                    PLWLaunched = YES; PLWApply();
                });
            }];
    }
}
