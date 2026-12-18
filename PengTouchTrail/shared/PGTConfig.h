// 鹏の触摸轨迹 — Pgg. MIT; see runtime/LICENSE.Touch-Viz.
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
FOUNDATION_EXPORT NSString * const PGTConfigDomain;
FOUNDATION_EXPORT NSString * const PGTConfigChangedNotification;
FOUNDATION_EXPORT NSString * const PGTConfigMediaDirectory;
FOUNDATION_EXPORT BOOL PGTValidBundleIdentifier(id _Nullable value);
FOUNDATION_EXPORT BOOL PGTValidGIFFilename(id _Nullable value);

// Immutable validated snapshot. UI-only keys are deliberately not interpreted.
@interface PGTConfig : NSObject
@property (nonatomic, copy, readonly) NSDictionary<NSString *, id> *values;
// A malformed blacklist is never silently converted to an unrestricted list.
@property (nonatomic, readonly) BOOL privacyValid;
+ (NSDictionary<NSString *, id> *)defaults;
+ (BOOL)isValidValue:(nullable id)value forKey:(NSString *)key;
+ (instancetype)loadCurrent;
- (instancetype)initWithValues:(NSDictionary<NSString *, id> *)values;
@end
NS_ASSUME_NONNULL_END
