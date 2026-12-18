// 鹏の触摸轨迹 — Pgg. MIT; see LICENSE.Touch-Viz.
#import <UIKit/UIKit.h>
NS_ASSUME_NONNULL_BEGIN
// Fully materialized, immutable, bounded frames; never decodes in the display link.
@interface PGTGIFAnimation : NSObject
@property (nonatomic, readonly) NSTimeInterval duration;
@property (nonatomic, readonly) NSUInteger frameCount;
+ (nullable instancetype)decodeSelectedFile:(NSString *)filename;
- (UIImage *)imageAtElapsedTime:(NSTimeInterval)elapsed speed:(double)speed;
@end
NS_ASSUME_NONNULL_END
