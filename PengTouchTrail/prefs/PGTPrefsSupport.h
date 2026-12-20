#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN
FOUNDATION_EXPORT NSString * const PGTDomain;
FOUNDATION_EXPORT NSString * const PGTChangedNotification;
FOUNDATION_EXPORT NSString * const PGTMediaDirectory;
// Present on patch failures: YES only when no write occurred or raw rollback synced and read back.
FOUNDATION_EXPORT NSString * const PGTRollbackConfirmedKey;
FOUNDATION_EXPORT NSString *PGTText(NSString *zh, NSString *en);
FOUNDATION_EXPORT UIImage * _Nullable PGTAsset(NSString *name);
FOUNDATION_EXPORT UIColor *PGTPurple(void);
FOUNDATION_EXPORT UIColor *PGTTrailColor(NSString *name);
// Shared serial queue for Settings media I/O and preview decoding. Keeping
// thumbnail, selection validation, saved-slot validation and preview work on
// one bounded queue avoids overlapping decoders and reduces thermal spikes.
FOUNDATION_EXPORT dispatch_queue_t PGTMediaWorkQueue(void);

@interface PGTPreferences : NSObject
+ (NSDictionary<NSString *, id> *)defaults;
+ (id)value:(NSString *)key;
+ (void)reload;
+ (BOOL)patch:(NSDictionary<NSString *, id> *)values error:(NSError **)error;
+ (BOOL)validBundleID:(NSString *)text;
+ (BOOL)validUUID:(NSString *)text;
+ (NSDictionary *)styleSnapshot;
@end

@interface PGTGIFStore : NSObject
+ (BOOL)isSettingsHost;
+ (nullable NSDictionary *)importURL:(NSURL *)url error:(NSError **)error;
+ (BOOL)deleteID:(NSString *)identifier error:(NSError **)error;
+ (nullable UIImage *)thumbnailForID:(NSString *)identifier;
+ (nullable UIImage *)previewForID:(NSString *)identifier speed:(CGFloat)speed;
+ (BOOL)containsID:(NSString *)identifier;
+ (nullable NSString *)filenameForID:(NSString *)identifier;
// Fixed-directory, no-follow, fully validated candidates; never deletes unknown files.
+ (nullable NSArray<NSDictionary *> *)recoverableItems:(NSError **)error;
@end

// A deliberately local, simplified demonstration; never hooks or intercepts other views.
@interface PGTPreviewView : UIView
- (void)refresh;
- (void)demonstrate;
@end
NS_ASSUME_NONNULL_END
