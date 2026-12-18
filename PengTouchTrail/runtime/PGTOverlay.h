// 鹏の触摸轨迹 — Pgg. MIT; adapted portions credited in LICENSE.Touch-Viz.
#import <UIKit/UIKit.h>
@class PGTConfig, PGTGIFAnimation;
NS_ASSUME_NONNULL_BEGIN
@interface PGTCanvasView : UIView
@property (nonatomic, copy, nullable) BOOL (^permissionCheck)(void);
@property (nonatomic, copy, nullable) void (^becameIdle)(void);
@property (nonatomic, readonly) BOOL hasActiveTouches;
@property (nonatomic, readonly) BOOL hasContent;
- (void)applyConfiguration:(PGTConfig *)configuration assetsBundle:(nullable NSBundle *)bundle;
- (void)publishAnimation:(nullable PGTGIFAnimation *)animation;
// Synchronous only. Never retains event, UITouch, source window, or their views.
- (void)consumeEvent:(UIEvent *)event sourceWindow:(UIWindow *)source;
- (void)synchronizeGeometry;
- (void)reset;
- (void)resetForPrivacyLoss;
@end
@interface PGTOverlayWindow : UIWindow
@property (nonatomic, strong, readonly) PGTCanvasView *canvas;
@end
NS_ASSUME_NONNULL_END
