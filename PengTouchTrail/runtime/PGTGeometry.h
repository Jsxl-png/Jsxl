// 鹏の触摸轨迹 — Pgg. MIT; see LICENSE.Touch-Viz.
#import <UIKit/UIKit.h>
#import <math.h>
#import <stdint.h>
#import "PGTGeometryRules.h"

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
    // Scene origins can translate continuously during a system full-screen swipe.
    // Compare geometry sizes and basis vectors, not absolute scene/screen offsets.
    if (a.screenToken != b.screenToken || a.sceneToken != b.sceneToken || a.orientation != b.orientation || !CGRectEqualToRect(a.bounds, b.bounds) || fabs(CGRectGetWidth(a.sceneBounds)-CGRectGetWidth(b.sceneBounds)) > .0001 || fabs(CGRectGetHeight(a.sceneBounds)-CGRectGetHeight(b.sceneBounds)) > .0001 || !CGRectEqualToRect(a.fixedBounds, b.fixedBounds)) return NO;
    return PGTGeometryRelativeBasisEqual(a.basis[0].x,a.basis[0].y,a.basis[1].x,a.basis[1].y,a.basis[2].x,a.basis[2].y,b.basis[0].x,b.basis[0].y,b.basis[1].x,b.basis[1].y,b.basis[2].x,b.basis[2].y,.0001);
}
