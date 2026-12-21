// 鹏の触摸轨迹 — Pgg. MIT; see LICENSE.Touch-Viz.
// Adapted system event forwarding, HomeButtonType == 1 dispatch-mode workaround,
// and application-role scene preference from owngoal-dev/Touch-Viz
// fixed1b536314d4b10fbb7949f0a532671c6c0c98a29e, Copyright 2024–2026 OwnGoal Studio.
#import <UIKit/UIKit.h>
#import <CoreFoundation/CoreFoundation.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <mach-o/dyld.h>
#import <dlfcn.h>
#import <notify.h>
#import <string.h>
#import "PGTOverlay.h"
#import "PGTGIF.h"
#import "PGTGeometry.h"
#import "PGTContinuityRules.h"
#import <QuartzCore/QuartzCore.h>
#import "../shared/PGTConfig.h"

// All private selectors are queried only after exact ABI checks. No guessed ivars.
static const char *PGTSkipQualifiers(const char *type) {
    while (*type && strchr("rnNoORV", *type)) type++;
    return type;
}
static BOOL PGTTypeIs(const char *type, char expected) {
    type = PGTSkipQualifiers(type);
    if (type[0] != expected) return NO;
    return type[1] == '\0' || (expected == '@' && type[1] == '"');
}
static BOOL PGTMethodMatches(Method method, char result, unsigned int arguments) {
    if (!method || method_getNumberOfArguments(method) != arguments) return NO;
    char *type = method_copyReturnType(method);
    BOOL matches = type && PGTTypeIs(type, result);
    free(type);
    for (unsigned int i = 0; matches && i < arguments; i++) {
        type = method_copyArgumentType(method, i);
        matches = type && PGTTypeIs(type, i == 1 ? ':' : '@');
        free(type);
    }
    return matches;
}
static id PGTObjectGetter(id receiver, NSString *name) {
    if (!receiver) return nil;
    SEL selector = NSSelectorFromString(name);
    Method method = class_getInstanceMethod(object_getClass(receiver), selector);
    if (!PGTMethodMatches(method, '@', 2)) return nil;
    return ((id (*)(id, SEL))objc_msgSend)(receiver, selector);
}
static BOOL PGTBoolGetter(id receiver, NSString *name, BOOL *value) {
    if (!receiver) return NO;
    SEL selector = NSSelectorFromString(name);
    Method method = class_getInstanceMethod(object_getClass(receiver), selector);
    if (PGTMethodMatches(method, 'B', 2)) {
        *value = ((bool (*)(id, SEL))objc_msgSend)(receiver, selector); return YES;
    }
    if (PGTMethodMatches(method, 'c', 2)) {
        *value = ((signed char (*)(id, SEL))objc_msgSend)(receiver, selector) != 0; return YES;
    }
    return NO;
}
static NSString *PGTFrontmostBundleIdentifier(void) {
    // Different supported releases expose this on different controllers. Unknown
    // is intentionally NOT treated as SpringBoard when a blacklist is configured.
    for (NSString *name in @[@"SBApplicationController", @"SBUIController"]) {
        id controller = PGTObjectGetter((id)NSClassFromString(name), @"sharedInstance");
        for (NSString *getter in @[@"frontmostApplication", @"_accessibilityFrontMostApplication"]) {
            id application = PGTObjectGetter(controller, getter);
            id identifier = PGTObjectGetter(application, @"bundleIdentifier");
            if (PGTValidBundleIdentifier(identifier)) return identifier;
        }
    }
    id application = PGTObjectGetter(UIApplication.sharedApplication, @"_accessibilityFrontMostApplication");
    id identifier = PGTObjectGetter(application, @"bundleIdentifier");
    if (PGTValidBundleIdentifier(identifier)) return identifier;
    id controller = PGTObjectGetter((id)NSClassFromString(@"SBUIController"), @"sharedInstance");
    BOOL home = NO;
    if (PGTBoolGetter(controller, @"isOnHomeScreen", &home) && home) return @"com.apple.springboard";
    return nil;
}
static BOOL PGTCopyPrivateLockState(BOOL *locked) {
    BOOL known = NO;
    *locked = NO;
    for (NSString *name in @[@"SBLockScreenManager", @"SBAwayController"]) {
        id controller = PGTObjectGetter((id)NSClassFromString(name), [name isEqualToString:@"SBAwayController"] ? @"sharedAwayController" : @"sharedInstance");
        for (NSString *getter in @[@"isUILocked", @"isLocked", @"isLockScreenVisible"]) {
            BOOL value = YES;
            if (PGTBoolGetter(controller, getter, &value)) {
                known = YES;
                if (value) { *locked = YES; return YES; }
            }
        }
    }
    return known;
}
static BOOL PGTAnyScreenCaptured(void) {
    for (UIScreen *screen in UIScreen.screens) {
        if (screen.isCaptured || screen.mirroredScreen != nil) return YES;
    }
    return NO;
}
static NSBundle *PGTAssetsBundle(void) {
    Dl_info info = {0};
    if (!dladdr((const void *)&PGTAssetsBundle, &info) || !info.dli_fname) return nil;
    NSString *path = [NSString stringWithUTF8String:info.dli_fname];
    NSString *suffix = @"/Library/MobileSubstrate/DynamicLibraries/";
    NSRange marker = [path rangeOfString:suffix options:NSBackwardsSearch];
    if (marker.location == NSNotFound || ![path.pathExtension isEqualToString:@"dylib"]) return nil;
    NSString *prefix = [path substringToIndex:marker.location];
    NSString *bundlePath = [prefix stringByAppendingString:@"/Library/Application Support/PggTouchTrail.bundle"];
    return [NSBundle bundleWithPath:bundlePath];
}

@interface PGTDecodeCancellation : NSObject
@property (atomic) BOOL cancelled;
@end
@implementation PGTDecodeCancellation
@end

@interface PGTRuntime : NSObject
- (void)consumeEvent:(UIEvent *)event sourceWindow:(UIWindow *)source;
- (void)prepareSelectedArtworkIfAllowed;
- (void)cancelDecodeTask;
- (BOOL)keepGestureStream;
@end
@implementation PGTRuntime {
    PGTConfig *_configuration;
    PGTOverlayWindow *_window;
    NSBundle *_assets;
    PGTGIFAnimation *_animation;
    dispatch_queue_t _decodeQueue;
    dispatch_block_t _decodeTask;
    PGTDecodeCancellation *_decodeCancellation;
    NSUInteger _revision;
    NSUInteger _decodeAttemptRevision;
    BOOL _gifDirty;
    CFTimeInterval _decodeNotBefore;
    // Global gesture windows are allowed to have no UIWindowScene. Their local
    // frame/lifetime is not the coordinate space in which our samples are stored.
    __weak UIScreen *_sourceScreen;
    int _preferencesToken;
    int _lockToken;
    BOOL _darwinLockKnown;
    BOOL _darwinLocked;
    NSUInteger _gateGeneration;
    BOOL _gateWasPermitted;
}
- (instancetype)init {
    self = [super init];
    if (self) {
        _preferencesToken = -1;
        _lockToken = -1;
        _assets = PGTAssetsBundle();
        _decodeQueue = dispatch_queue_create("com.pgg.touchtrail.gif-decode", DISPATCH_QUEUE_SERIAL);
        __weak typeof(self) weakSelf = self;
        int token = -1;
        if (notify_register_dispatch("com.apple.springboard.lockstate", &token, dispatch_get_main_queue(), ^(int notificationToken) {
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) return;
            uint64_t state = 1;
            self->_darwinLockKnown = notify_get_state(notificationToken, &state) == NOTIFY_STATUS_OK;
            self->_darwinLocked = !self->_darwinLockKnown || state != 0;
            [self refreshGate];
        }) == NOTIFY_STATUS_OK) {
            _lockToken = token;
            uint64_t state = 1;
            // An unpublished notification name also reads zero: without a checked
            // private getter, initial zero is unknown until an actual lock update.
            if (notify_get_state(token, &state) == NOTIFY_STATUS_OK && state != 0) { _darwinLockKnown = YES; _darwinLocked = YES; }
        }
        token = -1;
        if (notify_register_dispatch(PGTConfigChangedNotification.UTF8String, &token, dispatch_get_main_queue(), ^(int notificationToken) {
            (void)notificationToken;
            [weakSelf reloadConfiguration];
        }) == NOTIFY_STATUS_OK) _preferencesToken = token;
        NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
        for (NSString *name in @[UIScreenCapturedDidChangeNotification, UIScreenDidConnectNotification, UIScreenDidDisconnectNotification, UISceneDidActivateNotification, UISceneWillDeactivateNotification, UISceneDidDisconnectNotification, UIApplicationDidBecomeActiveNotification]) {
            [center addObserver:self selector:@selector(environmentChanged:) name:name object:nil];
        }
        [center addObserver:self selector:@selector(memoryWarning:) name:UIApplicationDidReceiveMemoryWarningNotification object:nil];
        [self reloadConfiguration];
    }
    return self;
}
- (void)cancelDecodeTask {
    _decodeCancellation.cancelled = YES;
    if (_decodeTask) dispatch_block_cancel(_decodeTask);
    _decodeTask = nil;
    _decodeCancellation = nil;
}
- (void)dealloc {
    [self cancelDecodeTask];
    if (_preferencesToken >= 0) notify_cancel(_preferencesToken);
    if (_lockToken >= 0) notify_cancel(_lockToken);
    [NSNotificationCenter.defaultCenter removeObserver:self];
    [_window.canvas reset];
    _window.hidden = YES;
}
- (BOOL)permitted {
    if (!NSThread.isMainThread || !_configuration || !_configuration.privacyValid || _preferencesToken < 0) return NO;
    NSDictionary *values = _configuration.values;
    if (![values[@"Enabled"] boolValue] || [values[@"Paused"] boolValue]) return NO;
    BOOL locked = YES;
    BOOL lockKnown = PGTCopyPrivateLockState(&locked);
    if (!lockKnown) {
        lockKnown = _darwinLockKnown;
        locked = _darwinLocked;
    }
    if (!lockKnown || locked || (_darwinLockKnown && _darwinLocked)) return NO;
    if ([values[@"OnlyCaptured"] boolValue] && !PGTAnyScreenCaptured()) return NO;
    NSArray *blacklist = values[@"Blacklist"];
    if (blacklist.count) {
        NSString *foreground = PGTFrontmostBundleIdentifier();
        if (!foreground || [blacklist containsObject:foreground]) return NO;
    }
    return YES;
}
- (void)hideAndClear {
    [_window.canvas resetForPrivacyLoss];
    _window.hidden = YES;
}
- (void)refreshGate {
    BOOL allowed = [self permitted];
    if (_gateWasPermitted && !allowed) {
        _gateGeneration++;
        [self cancelDecodeTask];
        _revision++;
        _decodeAttemptRevision = 0;
        _gifDirty = [self selectedGIFIsValid];
    }
    _gateWasPermitted = allowed;
    if (!allowed) [self hideAndClear];
    if (_window && ![UIApplication.sharedApplication.connectedScenes containsObject:_window.windowScene]) {
        [self hideAndClear]; _window = nil;
    }
    // Decode selected user artwork only while the full privacy gate is open.
    // This prepares its first image before a touch without doing file I/O in draw.
    if (allowed) [self prepareSelectedArtworkIfAllowed];
}
- (void)environmentChanged:(NSNotification *)notification {
    (void)notification;
    if (NSThread.isMainThread) [self refreshGate];
    else { __weak typeof(self) weakSelf = self; dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf refreshGate]; }); }
}
- (void)memoryWarning:(NSNotification *)notification {
    (void)notification;
    if (!NSThread.isMainThread) { __weak typeof(self) weakSelf = self; dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf memoryWarning:nil]; }); return; }
    [self cancelDecodeTask];
    _revision++; // Also invalidate an in-flight decoded publication.
    _gifDirty = [self selectedGIFIsValid];
    _decodeNotBefore = CACurrentMediaTime() + 2.0;
    _animation = nil;
    [_window.canvas publishAnimation:nil];
    // Release large decoded frames, not the small accepted touch/path state.
    // While media recovery waits for the next real event, only trail/ring remain;
    // never display an unrelated built-in image for the selected GIF/PNG.
    // Privacy loss still immediately clears everything.
    if (![self permitted]) [self hideAndClear];
}
- (void)reloadConfiguration {
    NSAssert(NSThread.isMainThread, @"Configuration publication is main-thread only");
    PGTConfig *previous = _configuration;
    BOOL wasPermitted = [self permitted];
    PGTGIFAnimation *previousAnimation = _animation;
    NSString *previousSelection = previous.values[@"GIFSelected"];
    [self cancelDecodeTask];
    _revision++;
    _configuration = [PGTConfig loadCurrent];
    BOOL samePrivacy = YES;
    for (NSString *key in @[@"Enabled", @"Paused", @"OnlyCaptured", @"Blacklist"]) {
        if (![previous.values[key] isEqual:_configuration.values[key]]) samePrivacy = NO;
    }
    if (!PGTKeepAppearanceTouches(wasPermitted, [self permitted], samePrivacy)) [self hideAndClear];
    BOOL sameMedia = [self selectedGIFIsValid] && [previous.values[@"Style"] isEqualToString:@"gif"] && [previousSelection isEqual:_configuration.values[@"GIFSelected"]];
    _animation = sameMedia ? previousAnimation : nil;
    _gifDirty = [self selectedGIFIsValid] && !_animation;
    // Appearance-only edits keep already accepted fingers and a matching decoded
    // selection. A changed/broken selection never reuses a previous item's pixels.
    [_window.canvas applyConfiguration:_configuration assetsBundle:_assets];
    [_window.canvas publishAnimation:_animation];
    [self refreshGate];
}
- (BOOL)selectedGIFIsValid {
    NSDictionary *values = _configuration.values;
    return _configuration.privacyValid && [values[@"Enabled"] boolValue] && ![values[@"Paused"] boolValue] && [values[@"Style"] isEqualToString:@"gif"] && PGTValidGIFFilename(values[@"GIFSelected"]);
}
- (void)prepareSelectedArtworkIfAllowed {
    // Selected GIF/PNG uses the same scale-aware UIImage contract as bundled
    // artwork. Decode runs only on the serial worker while the full privacy gate
    // is open; no timer, display-link or draw path performs file I/O.
    if (!_gifDirty || _decodeTask || _decodeAttemptRevision == _revision || CACurrentMediaTime() < _decodeNotBefore || ![self selectedGIFIsValid] || ![self permitted]) return;
    NSUInteger revision = _revision;
    NSUInteger gateGeneration = _gateGeneration;
    _decodeAttemptRevision = revision;
    NSString *filename = [_configuration.values[@"GIFSelected"] copy];
    __weak typeof(self) weakSelf = self;
    PGTDecodeCancellation *cancellation = [PGTDecodeCancellation new];
    _decodeCancellation = cancellation;
    // The worker captures only an independent token, never a block that owns itself.
    // If GCD skips a canceled block body, there is no byref/block retain cycle.
    _decodeTask = dispatch_block_create(0, ^{
        if (cancellation.cancelled) return;
        @autoreleasepool {
            PGTGIFAnimation *animation = [PGTGIFAnimation decodeSelectedFile:filename];
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) self = weakSelf;
                if (!self || self->_revision != revision || self->_gateGeneration != gateGeneration) return;
                self->_decodeTask = nil;
                if (self->_decodeCancellation == cancellation) self->_decodeCancellation = nil;
                if (![self permitted]) {
                    // Keep a fresh dirty revision for a future allowed touch;
                    // never publish a result after a privacy gate went away.
                    self->_revision++;
                    self->_gifDirty = [self selectedGIFIsValid];
                    [self hideAndClear];
                    return;
                }
                self->_gifDirty = NO; // Failure does not start a retry loop or change selection.
                self->_animation = animation; // nil never shows a previous GIF or unrelated built-in art.
                [self->_window.canvas publishAnimation:animation];
                [self refreshGate];
            });
        }
    });
    dispatch_async(_decodeQueue, _decodeTask);
}
- (UIWindowScene *)sceneForSource:(UIWindow *)source {
    UIWindowScene *best = nil;
    NSInteger bestScore = NSIntegerMin;
    for (UIScene *candidate in UIApplication.sharedApplication.connectedScenes) {
        if (![candidate isKindOfClass:UIWindowScene.class]) continue;
        UIWindowScene *scene = (UIWindowScene *)candidate;
        // Dynamic Island and other SpringBoard-owned non-application scenes must
        // never replace the main application scene, even when recently visible.
        if (![scene.session.role isEqualToString:UIWindowSceneSessionRoleApplication] || scene.screen != source.screen || scene.activationState == UISceneActivationStateUnattached) continue;
        NSInteger score = 0;
        if (scene.activationState == UISceneActivationStateForegroundActive) score += 100;
        else if (scene.activationState == UISceneActivationStateForegroundInactive) score += 10;
        if (scene == source.windowScene) score += 80;
        if (scene == _window.windowScene && scene.activationState == UISceneActivationStateForegroundActive) score += 20;
        if (scene.screen == UIScreen.mainScreen) score += 5;
        if (!best || score > bestScore) { best = scene; bestScore = score; }
    }
    return best;
}
- (BOOL)synchronizeSourceGeometry {
    BOOL valid = _sourceScreen && _sourceScreen == _window.screen;
    if (!valid) { [_window.canvas resetForPrivacyLoss]; return NO; }
    // The canvas owns the view epoch and performs the single reset when it truly
    // changes. The runtime only gates screen ownership; duplicate epochs here
    // caused layout/permission/draw paths to clear the same stream twice.
    [_window.canvas synchronizeGeometry];
    return YES;
}
- (BOOL)prepareWindowForSource:(UIWindow *)source {
    UIWindowScene *scene = [self sceneForSource:source];
    if (!scene) { [self hideAndClear]; return NO; }
    if (!_window || _window.windowScene != scene) {
        [self hideAndClear];
        _window = [[PGTOverlayWindow alloc] initWithWindowScene:scene];
        [_window.canvas applyConfiguration:_configuration assetsBundle:_assets];
        [_window.canvas publishAnimation:_animation];
        __weak typeof(self) weakSelf = self;
        _window.canvas.permissionCheck = ^BOOL{
            __strong typeof(weakSelf) self = weakSelf;
            return self && [self synchronizeSourceGeometry] && [self permitted];
        };
        _window.canvas.becameIdle = ^{ __strong typeof(weakSelf) self = weakSelf; if (self) self->_window.hidden = YES; };
    }
    _window.frame = scene.coordinateSpace.bounds;
    _window.rootViewController.view.frame = _window.bounds;
    [_window layoutIfNeeded];
    [_window.rootViewController.view layoutIfNeeded];
    return YES;
}
- (void)consumeEvent:(UIEvent *)event sourceWindow:(UIWindow *)source {
    if (!NSThread.isMainThread || event.type != UIEventTypeTouches || ![source isKindOfClass:UIWindow.class]) return;
    if (![self permitted]) { [self hideAndClear]; return; }
    // Set screen before any layout or permission callback. UIKit's global
    // _UISystemGestureWindow need not belong to an application scene.
    _sourceScreen = source.screen;
    if (![self prepareWindowForSource:source]) return;
    if (![self synchronizeSourceGeometry]) { [self hideAndClear]; return; }
    _window.hidden = NO;
    [_window.canvas consumeEvent:event sourceWindow:source];
    [self prepareSelectedArtworkIfAllowed];
    _window.hidden = !_window.canvas.hasContent;
}
- (BOOL)keepGestureStream {
    if (!NSThread.isMainThread) return NO;
    if (![self permitted]) { [self hideAndClear]; return NO; }
    // Continuing the stream is allowed only inside the same privacy gate.
    return [_configuration.values[@"Enabled"] boolValue] || _window.canvas.hasActiveTouches;
}
@end

static PGTRuntime *PGTController;
static void (*PGTOriginalSendEvent)(id, SEL, UIEvent *);
static unsigned char (*PGTOriginalDispatchMode)(id, SEL);
static void PGTSendEvent(id receiver, SEL selector, UIEvent *event) {
    // Original first, exactly once. No interception, synthesis or event mutation.
    PGTOriginalSendEvent(receiver, selector, event);
    if (event.type == UIEventTypeTouches && NSThread.isMainThread) [PGTController consumeEvent:event sourceWindow:receiver];
}
static unsigned char PGTDispatchMode(id receiver, SEL selector) {
    unsigned char mode = PGTOriginalDispatchMode(receiver, selector);
    return mode == 1 && [PGTController keepGestureStream] ? 2 : mode;
}

typedef void (*PGTHookMessageFunction)(Class, SEL, IMP, IMP *);
static PGTHookMessageFunction PGTHookFunction(void) {
    PGTHookMessageFunction hook = (PGTHookMessageFunction)dlsym(RTLD_DEFAULT, "MSHookMessageEx");
    if (hook) return hook;
    // Only try compatibility exports in images already loaded by the injector.
    // No jailbreak prefix assumptions and no loading arbitrary hook libraries.
    for (uint32_t i = 0; i < _dyld_image_count(); i++) {
        const char *name = _dyld_get_image_name(i);
        if (!name) continue;
        NSString *lowercase = [[NSString stringWithUTF8String:name] lowercaseString];
        if (![lowercase containsString:@"substrate"] && ![lowercase containsString:@"libhooker"] && ![lowercase containsString:@"ellekit"]) continue;
        void *handle = dlopen(name, RTLD_LAZY | RTLD_NOLOAD);
        if (!handle) continue;
        hook = (PGTHookMessageFunction)dlsym(handle, "MSHookMessageEx");
        if (hook) return hook; // Keep the successful handle pinned for process life.
        dlclose(handle);
    }
    return NULL;
}
static BOOL PGTHomeButtonType(NSInteger *type) {
    typedef CFTypeRef (*PGTMGCopyAnswerFunction)(CFStringRef);
    PGTMGCopyAnswerFunction copyAnswer = (PGTMGCopyAnswerFunction)dlsym(RTLD_DEFAULT, "MGCopyAnswer");
    if (!copyAnswer) return NO;
    CFTypeRef answer = copyAnswer(CFSTR("HomeButtonType"));
    if (!answer) return NO;
    BOOL valid = CFGetTypeID(answer) == CFNumberGetTypeID() && CFNumberGetValue((CFNumberRef)answer, kCFNumberNSIntegerType, type);
    CFRelease(answer);
    return valid;
}
static BOOL PGTSupportedProcess(void) {
    if (![NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.springboard"] || ![NSProcessInfo.processInfo.processName isEqualToString:@"SpringBoard"]) return NO;
    NSOperatingSystemVersion version = NSProcessInfo.processInfo.operatingSystemVersion;
    if (version.majorVersion < 15 || version.majorVersion > 17) return NO;
    if (version.majorVersion == 17 && (version.minorVersion > 3 || (version.minorVersion == 3 && version.patchVersion > 1))) return NO;
    return YES;
}
__attribute__((constructor)) static void PGTInitialize(void) {
    @autoreleasepool {
        if (!PGTSupportedProcess()) return;
        dispatch_async(dispatch_get_main_queue(), ^{
            PGTHookMessageFunction hook = PGTHookFunction();
            if (!hook) return;
            NSInteger homeButtonType = 0;
            BOOL homeButtonTypeKnown = PGTHomeButtonType(&homeButtonType);
            BOOL installLegacyDispatch = PGTLegacyDispatchHookRequired(homeButtonTypeKnown, homeButtonType);
            Class gestureWindow = NSClassFromString(@"_UISystemGestureWindow");
            if (!gestureWindow || ![gestureWindow isSubclassOfClass:UIWindow.class]) return;
            SEL send = @selector(sendEvent:);
            Method sendMethod = class_getInstanceMethod(gestureWindow, send);
            if (!PGTMethodMatches(sendMethod, 'v', 3)) return;

            // This is the primary runtime path and does not depend on the optional
            // physical-Home-button workaround or MobileGestalt being readable.
            PGTOriginalSendEvent = (void (*)(id, SEL, UIEvent *))method_getImplementation(sendMethod);
            hook(gestureWindow, send, (IMP)PGTSendEvent, (IMP *)&PGTOriginalSendEvent);
            PGTController = [[PGTRuntime alloc] init];

            // Match upstream: query the legacy dispatch hook only for a known
            // HomeButtonType == 1 device. Missing/changed private API disables
            // this optional workaround, without suppressing sendEvent forwarding.
            if (installLegacyDispatch) {
                Class gestureManager = NSClassFromString(@"__UISystemGestureManager");
                SEL dispatch = NSSelectorFromString(@"_dispatchModeForExternalGestureCompletion");
                Method dispatchMethod = gestureManager ? class_getInstanceMethod(gestureManager, dispatch) : NULL;
                if (PGTMethodMatches(dispatchMethod, 'C', 2)) {
                    PGTOriginalDispatchMode = (unsigned char (*)(id, SEL))method_getImplementation(dispatchMethod);
                    hook(gestureManager, dispatch, (IMP)PGTDispatchMode, (IMP *)&PGTOriginalDispatchMode);
                }
            }
        });
    }
}
