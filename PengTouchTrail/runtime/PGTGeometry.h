// 鹏の触摸轨迹 — Pgg. MIT; see LICENSE.Touch-Viz.
#import <UIKit/UIKit.h>
#import <math.h>
#import <stdint.h>

// Value-only coordinate epoch. Tokens are compared, never dereferenced/retained.
typedef struct {
    uintptr_t screenToken;
    uintptr_t sceneToken;
    UIInterfaceOrientation orientation;
    CGRect bounds;
    CGRect sceneBounds;
    CGRect fixedBounds;
    CGPoint basis[3];
} PGTGeometryEpoch;

static inline BOOL PGTGeometryCapture(UIView *view, PGTGeometryEpoch *epoch) {
    UIWindow *window = [view isKindOfClass:UIWindow.class] ? (UIWindow *)view : view.window;
    UIScreen *screen = window.screen;
    UIWindowScene *scene = window.windowScene;
    if (!view || !window || !screen || !scene) return NO;
    PGTGeometryEpoch current = {0};
    current.screenToken = (uintptr_t)(__bridge void *)screen;
    current.sceneToken = (uintptr_t)(__bridge void *)scene;
    current.orientation = scene.interfaceOrientation;
    current.bounds = view.bounds;
    current.sceneBounds = scene.coordinateSpace.bounds;
    current.fixedBounds = screen.fixedCoordinateSpace.bounds;
    const CGPoint input[3] = {{0, 0}, {128, 0}, {0, 128}};
    for (NSUInteger i = 0; i < 3; i++) {
        current.basis[i] = [view convertPoint:input[i] toCoordinateSpace:screen.fixedCoordinateSpace];
        if (!isfinite(current.basis[i].x) || !isfinite(current.basis[i].y)) return NO;
    }
    if (CGRectIsEmpty(current.bounds) || CGRectIsEmpty(current.sceneBounds) || CGRectIsEmpty(current.fixedBounds)) return NO;
    *epoch = current;
    return YES;
}
static inline BOOL PGTGeometryEqual(PGTGeometryEpoch a, PGTGeometryEpoch b) {
    if (a.screenToken != b.screenToken || a.sceneToken != b.sceneToken || a.orientation != b.orientation || !CGRectEqualToRect(a.bounds, b.bounds) || !CGRectEqualToRect(a.sceneBounds, b.sceneBounds) || !CGRectEqualToRect(a.fixedBounds, b.fixedBounds)) return NO;
    for (NSUInteger i = 0; i < 3; i++) {
        // Ignore conversion roundoff, not physical subpixel geometry changes.
        if (fabs(a.basis[i].x - b.basis[i].x) > .0001 || fabs(a.basis[i].y - b.basis[i].y) > .0001) return NO;
    }
    return YES;
}
