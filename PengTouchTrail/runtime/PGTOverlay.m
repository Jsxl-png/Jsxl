// 鹏の触摸轨迹 — Pgg. MIT; see LICENSE.Touch-Viz.
// Window pass-through / fixed-space conversion are adapted from Touch-Viz
// fixed1b536314d4b10fbb7949f0a532671c6c0c98a29e, OwnGoal Studio 2024–2026,
// and LNTouchVisualizer, Copyright (c) 2014 / 2017 conopsys, Joe / Joseph Blau.
#import "PGTOverlay.h"
#import "PGTGeometry.h"
#import "PGTContinuityRules.h"
#import "PGTGIF.h"
#import "../shared/PGTConfig.h"
#import "../shared/PGTMediaRules.h"
#import <QuartzCore/QuartzCore.h>
#import <math.h>
#import <string.h>

static const NSUInteger PGTMaximumFingers = 10;
static const NSUInteger PGTMaximumSamples = 128;
static const NSTimeInterval PGTLostEndTimeout = 15;

// Only a non-dereferenceable pointer token and visual samples survive an event.
@interface PGTFinger : NSObject {
@public
    CGPoint points[128];
    CFTimeInterval times[128];
    NSUInteger count;
}
@property (nonatomic) uintptr_t token;
@property (nonatomic) CGPoint location;
@property (nonatomic) CGPoint origin;
@property (nonatomic) CFTimeInterval began;
@property (nonatomic) CFTimeInterval updated;
@property (nonatomic) CFTimeInterval ended;
@property (nonatomic) CGFloat displacement;
@property (nonatomic) BOOL beganFromMove;
@property (nonatomic) BOOL holdShown;
@property (nonatomic) NSUInteger colorSlot;
@property (nonatomic) NSTimeInterval eventTimestamp;
@property (nonatomic) UITouchPhase eventPhase;
@end
@implementation PGTFinger
@end

@class PGTCanvasView;
@interface PGTDisplayProxy : NSObject
@property (nonatomic, weak) PGTCanvasView *canvas;
- (void)tick:(CADisplayLink *)link;
@end
@interface PGTCanvasView ()
- (void)displayTick:(CADisplayLink *)link;
@end
@implementation PGTDisplayProxy
- (void)tick:(CADisplayLink *)link { [self.canvas displayTick:link]; }
@end

@interface PGTOverlayController : UIViewController
@end
@implementation PGTOverlayController
- (void)loadView {
    self.view = [[PGTCanvasView alloc] initWithFrame:CGRectZero];
    self.view.backgroundColor = UIColor.clearColor;
    self.view.userInteractionEnabled = NO;
}
- (BOOL)shouldAutorotate { return YES; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskAll; }
@end

@implementation PGTOverlayWindow
- (instancetype)initWithWindowScene:(UIWindowScene *)scene {
    self = [super initWithWindowScene:scene];
    if (self) {
        self.frame = scene.coordinateSpace.bounds;
        self.backgroundColor = UIColor.clearColor;
        self.opaque = NO;
        self.windowLevel = CGFLOAT_MAX; // Upstream system-overlay ordering above apps and CC.
        self.userInteractionEnabled = NO;
        self.rootViewController = [[PGTOverlayController alloc] init];
        _canvas = (PGTCanvasView *)self.rootViewController.view;
        self.hidden = YES; // Never call makeKeyAndVisible.
        self.accessibilityElementsHidden = YES;
    }
    return self;
}
+ (BOOL)_isSystemWindow { return YES; }
- (BOOL)canBecomeKeyWindow { return NO; }
- (BOOL)_canBecomeKeyWindow { return NO; }
- (BOOL)_canAffectStatusBarAppearance { return NO; }
- (BOOL)_ignoresHitTest { return YES; }
- (BOOL)canBecomeFirstResponder { return NO; }
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event { (void)point; (void)event; return NO; }
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event { (void)point; (void)event; return nil; }
// Unlike upstream, do NOT request a secure context: artwork must appear in captures.
@end

static UIColor *PGTColor(NSString *name, NSUInteger index, BOOL multicolor) {
    NSArray<NSString *> *names = @[@"purple",@"blue",@"orange",@"teal",@"pink",@"slate"];
    if (multicolor) name = names[index % names.count];
    uint32_t custom = 0;
    if (PGTHexColorRGB(name.UTF8String, &custom)) return [UIColor colorWithRed:((custom >> 16) & 255) / 255.0 green:((custom >> 8) & 255) / 255.0 blue:(custom & 255) / 255.0 alpha:1];
    NSDictionary<NSString *, NSArray<NSNumber *> *> *colors = @{
        @"theme":@[@.48,@.34,@.91], @"purple":@[@.60,@.36,@.96],
        @"blue":@[@.20,@.56,@1], @"orange":@[@1,@.57,@.21],
        @"teal":@[@.16,@.78,@.73], @"pink":@[@1,@.38,@.66], @"slate":@[@.49,@.56,@.66]};
    NSArray *rgb = colors[name] ?: colors[@"theme"];
    return [UIColor colorWithRed:[rgb[0] doubleValue] green:[rgb[1] doubleValue] blue:[rgb[2] doubleValue] alpha:1];
}
static CGFloat PGTDistance(CGPoint a, CGPoint b) { return hypot(a.x - b.x, a.y - b.y); }
static NSString *PGTCaption(PGTConfig *config, NSString *english, NSString *chinese) {
    NSString *language = config.values[@"Language"];
    BOOL chineseSelected = [language isEqualToString:@"zh"] || ([language isEqualToString:@"auto"] && [NSLocale.preferredLanguages.firstObject hasPrefix:@"zh"]);
    return chineseSelected ? chinese : english;
}

@implementation PGTCanvasView {
    NSMutableDictionary<NSNumber *, PGTFinger *> *_fingers;
    PGTConfig *_configuration;
    UIImage *_styleImage;
    PGTGIFAnimation *_animation;
    CADisplayLink *_displayLink;
    NSUInteger _colorIndex;
    PGTGeometryEpoch _geometryEpoch;
    BOOL _geometryValid;
    NSString *_caption;
    CFTimeInterval _captionUntil;
    CGFloat _pinchBaseline;
    BOOL _pinchShown;
    BOOL _mayResumeMovedTouch;
}
- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        _fingers = [NSMutableDictionary dictionary];
        _mayResumeMovedTouch = YES;
        self.opaque = NO;
        self.userInteractionEnabled = NO;
        self.accessibilityElementsHidden = YES;
        self.contentMode = UIViewContentModeRedraw;
    }
    return self;
}
- (void)dealloc { [_displayLink invalidate]; }
- (BOOL)hasActiveTouches {
    for (PGTFinger *finger in _fingers.allValues) if (!finger.ended) return YES;
    return NO;
}
- (BOOL)hasContent { return _fingers.count > 0 || _captionUntil > CACurrentMediaTime(); }
- (void)synchronizeGeometry {
    PGTGeometryEpoch current = {0};
    BOOL valid = PGTGeometryCapture(self, &current);
    BOOL changed = valid != _geometryValid || (valid && !PGTGeometryEqual(current, _geometryEpoch));
    _geometryValid = valid;
    if (valid) _geometryEpoch = current;
    if (changed) [self reset]; // Includes equal-size 180-degree rotations.
}
- (void)layoutSubviews {
    [super layoutSubviews];
    [self synchronizeGeometry];
}
- (void)applyConfiguration:(PGTConfig *)configuration assetsBundle:(NSBundle *)bundle {
    // Runtime decides whether privacy/media ownership requires a reset. Merely
    // moving an appearance slider must not discard a still-valid touch stream.
    _configuration = configuration;
    _animation = nil;
    NSString *style = configuration.values[@"Style"];
    if (![@[@"focus", @"jellyfish", @"tiger", @"starlight"] containsObject:style]) style = @"focus";
    // Explicit file lookup avoids imageNamed's idiom/scale/cache resolution
    // ambiguity for a dynamically found, non-main resource bundle.
    NSString *path = [bundle pathForResource:style ofType:@"png" inDirectory:@"styles"];
    _styleImage = path ? [UIImage imageWithContentsOfFile:path] : nil;
    if (!_styleImage && bundle) {
        path = [bundle pathForResource:@"focus" ofType:@"png" inDirectory:@"assets/styles"];
        _styleImage = path ? [UIImage imageWithContentsOfFile:path] : nil;
    }
    [self setNeedsDisplay];
}
- (void)publishAnimation:(PGTGIFAnimation *)animation {
    _animation = animation;
    [self setNeedsDisplay];
}
- (void)reset {
    [_displayLink invalidate];
    _displayLink = nil;
    [_fingers removeAllObjects];
    _caption = nil;
    _captionUntil = 0;
    _pinchBaseline = 0;
    _pinchShown = NO;
    [self setNeedsDisplay];
    if (self.becameIdle) self.becameIdle();
}
- (void)resetForPrivacyLoss {
    _mayResumeMovedTouch = NO;
    [self reset];
}
- (void)startDisplayLink {
    if (_displayLink || !self.hasContent) return;
    PGTDisplayProxy *proxy = [[PGTDisplayProxy alloc] init];
    proxy.canvas = self;
    _displayLink = [CADisplayLink displayLinkWithTarget:proxy selector:@selector(tick:)];
    _displayLink.preferredFramesPerSecond = 60;
    [_displayLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}
- (void)caption:(NSString *)caption now:(CFTimeInterval)now {
    if (![_configuration.values[@"GestureCaptions"] boolValue]) return;
    _caption = caption;
    _captionUntil = now + .7;
}
- (void)appendPoint:(CGPoint)point toFinger:(PGTFinger *)finger now:(CFTimeInterval)now {
    if (finger->count && PGTDistance(finger->points[finger->count - 1], point) < .5) return;
    if (finger->count == PGTMaximumSamples) {
        memmove(finger->points, finger->points + 1, (PGTMaximumSamples - 1) * sizeof(CGPoint));
        memmove(finger->times, finger->times + 1, (PGTMaximumSamples - 1) * sizeof(CFTimeInterval));
        finger->count--;
    }
    finger->points[finger->count] = point;
    finger->times[finger->count++] = now;
}
- (void)consumeEvent:(UIEvent *)event sourceWindow:(UIWindow *)source {
    if (!NSThread.isMainThread || event.type != UIEventTypeTouches || !_configuration) return;
    [self synchronizeGeometry];
    if (!_geometryValid || !self.permissionCheck || !self.permissionCheck()) { [self resetForPrivacyLoss]; return; }
    CFTimeInterval now = CACurrentMediaTime();
    for (UITouch *touch in event.allTouches) {
        if (touch.type != UITouchTypeDirect) continue;
        UITouchPhase phase = touch.phase;
        if (phase != UITouchPhaseBegan && phase != UITouchPhaseMoved && phase != UITouchPhaseStationary && phase != UITouchPhaseEnded && phase != UITouchPhaseCancelled) continue;
        uintptr_t token = (uintptr_t)(__bridge void *)touch;
        NSNumber *key = @(token);
        PGTFinger *finger = _fingers[key];
        if (phase == UITouchPhaseBegan && finger && (finger.ended || finger.eventTimestamp != touch.timestamp)) { [_fingers removeObjectForKey:key]; finger = nil; }
        // Some system dispatch paths forward the same began/move twice. Consume
        // each touch timestamp/phase once, without discarding its earlier trail.
        if (finger && PGTDuplicateTouch(finger.eventTimestamp, finger.eventPhase, touch.timestamp, phase)) continue;
        UIWindow *touchWindow = touch.window;
        UIScreen *screen = source.screen;
        if (touchWindow && touchWindow.screen != screen) continue;
        // UIKit performs orientation, screen and scene conversion. Global stream
        // touches without a view use fixed portrait coordinates, as in upstream's
        // locationOfTouch: orientation switch; the coordinate-space API replaces
        // its manual width/height rotations and also handles iPad scene origins.
        CGPoint fixed = touchWindow ? [touchWindow convertPoint:[touch locationInView:touchWindow] toCoordinateSpace:screen.fixedCoordinateSpace] : [touch locationInView:nil];
        CGPoint point = [self convertPoint:fixed fromCoordinateSpace:screen.fixedCoordinateSpace];
        BOOL validPoint = isfinite(point.x) && isfinite(point.y) && CGRectContainsPoint(CGRectInset(self.bounds, -120, -120), point);
        if (!validPoint) {
            if (finger && (phase == UITouchPhaseEnded || phase == UITouchPhaseCancelled)) finger.ended = now;
            continue;
        }
        if (!finger) {
            // A direct Moved touch proves an active physical contact even if SpringBoard's gesture handoff omitted Began.
            if (!PGTMayStartTouch(NO, phase == UITouchPhaseBegan, phase == UITouchPhaseMoved, _mayResumeMovedTouch)) continue;
            if (phase == UITouchPhaseBegan) _mayResumeMovedTouch = YES;
            if (_fingers.count >= PGTMaximumFingers) {
                NSNumber *oldest = nil;
                CFTimeInterval oldestTime = INFINITY;
                for (NSNumber *candidate in _fingers) {
                    PGTFinger *ended = _fingers[candidate];
                    if (ended.ended && ended.ended < oldestTime) { oldest = candidate; oldestTime = ended.ended; }
                }
                if (oldest) [_fingers removeObjectForKey:oldest]; else continue;
            }
            finger = [[PGTFinger alloc] init];
            finger.token = token;
            finger.origin = point;
            finger.began = now;
            finger.beganFromMove = phase == UITouchPhaseMoved;
            finger.colorSlot = _colorIndex++;
            _fingers[key] = finger;
        }
        if (finger.ended) continue;
        finger.eventTimestamp = touch.timestamp;
        finger.eventPhase = phase;
        finger.updated = now;
        finger.location = point;
        finger.displacement = MAX(finger.displacement, PGTDistance(finger.origin, point));
        [self appendPoint:point toFinger:finger now:now];
        if (phase == UITouchPhaseEnded || phase == UITouchPhaseCancelled) {
            finger.ended = now;
            if (phase != UITouchPhaseCancelled && !_pinchShown) {
                if (!finger.beganFromMove && finger.displacement < 10 && now - finger.began < .35) [self caption:PGTCaption(_configuration, @"Tap", @"轻点") now:now];
                else if (finger.displacement > 30) [self caption:PGTCaption(_configuration, @"Swipe", @"滑动") now:now];
            }
        }
    }
    [self updateGesturesAtTime:now];
    [self setNeedsDisplay];
    [self startDisplayLink];
}
- (void)updateGesturesAtTime:(CFTimeInterval)now {
    NSMutableArray<PGTFinger *> *active = [NSMutableArray arrayWithCapacity:PGTMaximumFingers];
    for (PGTFinger *finger in _fingers.allValues) {
        if (finger.ended) continue;
        [active addObject:finger];
        if (!finger.holdShown && finger.displacement < 10 && now - finger.began >= .5) {
            finger.holdShown = YES;
            [self caption:PGTCaption(_configuration, @"Hold", @"长按") now:now];
        }
    }
    if (active.count == 2) {
        CGFloat distance = PGTDistance(active[0].location, active[1].location);
        if (_pinchBaseline <= 0) _pinchBaseline = MAX(1, distance);
        if (!_pinchShown && fabs(distance - _pinchBaseline) > MAX(14, _pinchBaseline * .18)) {
            _pinchShown = YES;
            [self caption:PGTCaption(_configuration, @"Pinch", @"缩放") now:now];
        }
    } else {
        _pinchBaseline = 0;
        if (!active.count) _pinchShown = NO;
    }
}
- (void)displayTick:(CADisplayLink *)link {
    (void)link;
    [self synchronizeGeometry];
    if (!_geometryValid || !self.permissionCheck || !self.permissionCheck()) { [self resetForPrivacyLoss]; return; }
    CFTimeInterval now = CACurrentMediaTime();
    NSTimeInterval duration = [_configuration.values[@"TrailDuration"] doubleValue];
    for (NSNumber *key in _fingers.allKeys) {
        PGTFinger *finger = _fingers[key];
        // A lost cancel/end, scene disappearance or pointer reuse cannot leave an
        // immortal display link. A fresh began event is required after timeout.
        if (!finger.ended && now - finger.updated > PGTLostEndTimeout) finger.ended = now;
        if (finger.ended && now - finger.ended >= MAX(.2, duration)) { [_fingers removeObjectForKey:key]; continue; }
        NSUInteger expired = 0;
        while (expired < finger->count && now - finger->times[expired] >= duration) expired++;
        if (expired) {
            finger->count -= expired;
            memmove(finger->points, finger->points + expired, finger->count * sizeof(CGPoint));
            memmove(finger->times, finger->times + expired, finger->count * sizeof(CFTimeInterval));
        }
    }
    if (_captionUntil && now >= _captionUntil) { _caption = nil; _captionUntil = 0; }
    [self updateGesturesAtTime:now];
    [self setNeedsDisplay];
    if (!self.hasContent) {
        [_displayLink invalidate];
        _displayLink = nil;
        if (self.becameIdle) self.becameIdle();
    }
}
- (void)drawRect:(CGRect)rect {
    (void)rect;
    [self synchronizeGeometry];
    CGContextRef context = UIGraphicsGetCurrentContext();
    if (!context || !_configuration || !_geometryValid || !self.permissionCheck || !self.permissionCheck()) return;
    CFTimeInterval now = CACurrentMediaTime();
    NSDictionary *settings = _configuration.values;
    CGFloat opacity = [settings[@"Opacity"] doubleValue];
    CGFloat materialOpacity = [settings[@"MaterialOpacity"] doubleValue];
    CGFloat size = [settings[@"GIFSize"] doubleValue];
    CGFloat width = [settings[@"LineWidth"] doubleValue];
    NSTimeInterval duration = [settings[@"TrailDuration"] doubleValue];
    BOOL above = [settings[@"Position"] isEqualToString:@"above"];
    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextSetLineJoin(context, kCGLineJoinRound);
    for (PGTFinger *finger in _fingers.allValues) {
        UIColor *color = PGTColor(settings[@"TrailColor"], finger.colorSlot, [settings[@"Multicolor"] boolValue]);
        for (NSUInteger i = 1; i < finger->count; i++) {
            CGFloat fade = MAX(0, 1 - (now - finger->times[i]) / duration);
            CGContextSetStrokeColorWithColor(context, [color colorWithAlphaComponent:opacity * fade].CGColor);
            CGContextSetLineWidth(context, width);
            CGContextMoveToPoint(context, finger->points[i - 1].x, finger->points[i - 1].y);
            CGContextAddLineToPoint(context, finger->points[i].x, finger->points[i].y);
            CGContextStrokePath(context);
        }
        CGFloat endFade = finger.ended ? MAX(0, 1 - (now - finger.ended) / .2) : 1;
        if (endFade <= 0) continue;
        if (materialOpacity <= 0) continue; // No artwork, ring or fallback at zero.
        // The touch ring belongs to the artwork, not to the trailing line.
        CGContextSetStrokeColorWithColor(context, [color colorWithAlphaComponent:materialOpacity * endFade].CGColor);
        CGContextSetLineWidth(context, MAX(1, width * .6));
        CGFloat radius = MAX(7, size * .24);
        CGContextStrokeEllipseInRect(context, CGRectMake(finger.location.x - radius, finger.location.y - radius, radius * 2, radius * 2));
        if (materialOpacity <= 0) continue; // No artwork or fallback at zero.
        UIImage *image = _animation ? [_animation imageAtElapsedTime:now - finger.began speed:[settings[@"GIFSpeed"] doubleValue]] : _styleImage;
        CGPoint center = finger.location;
        if (above) center.y -= size * .5 + 14;
        if (image && image.size.width > 0 && image.size.height > 0) {
            CGFloat scale = size / MAX(image.size.width, image.size.height);
            CGSize fitted = CGSizeMake(image.size.width * scale, image.size.height * scale);
            [image drawInRect:CGRectMake(center.x - fitted.width * .5, center.y - fitted.height * .5, fitted.width, fitted.height) blendMode:kCGBlendModeNormal alpha:materialOpacity * endFade];
        } else {
            // Vector focus fallback also works when resource discovery fails.
            CGContextSetStrokeColorWithColor(context, [UIColor.whiteColor colorWithAlphaComponent:materialOpacity * endFade].CGColor);
            CGContextSetLineWidth(context, 2);
            CGContextStrokeEllipseInRect(context, CGRectMake(center.x - size * .35, center.y - size * .35, size * .7, size * .7));
            CGContextSetFillColorWithColor(context, [color colorWithAlphaComponent:materialOpacity * endFade * .5].CGColor);
            CGContextFillEllipseInRect(context, CGRectMake(center.x - 3, center.y - 3, 6, 6));
        }
    }
    if (_caption && now < _captionUntil) {
        NSDictionary *attributes = @{NSFontAttributeName:[UIFont systemFontOfSize:16 weight:UIFontWeightSemibold], NSForegroundColorAttributeName:UIColor.whiteColor};
        CGSize text = [_caption sizeWithAttributes:attributes];
        CGRect box = CGRectMake((CGRectGetWidth(self.bounds) - text.width) * .5 - 15, self.safeAreaInsets.top + 54, text.width + 30, text.height + 16);
        [[UIColor.blackColor colorWithAlphaComponent:.7] setFill];
        [[UIBezierPath bezierPathWithRoundedRect:box cornerRadius:12] fill];
        [_caption drawAtPoint:CGPointMake(CGRectGetMinX(box) + 15, CGRectGetMinY(box) + 8) withAttributes:attributes];
    }
}
@end
