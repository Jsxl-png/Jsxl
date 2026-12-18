// 鹏の触摸轨迹 — Pgg. MIT; see LICENSE.Touch-Viz.
#import "PGTGIF.h"
#import "../shared/PGTConfig.h"
#import "../shared/PGTMediaRules.h"
#import <ImageIO/ImageIO.h>
#import <sys/stat.h>
#import <fcntl.h>
#import <unistd.h>
#import <errno.h>
#import <math.h>
#import <string.h>

static const NSUInteger PGTGIFByteLimit = 8 * 1024 * 1024;
static const uint64_t PGTGIFPixelLimit = 12000000;

// O_NONBLOCK prevents a replaced FIFO/device from blocking SpringBoard before fstat.
// Open each managed directory relative to a pinned fd; reject symlink traversal.
static NSData *PGTReadManagedGIF(NSString *filename) {
    if (!PGTValidGIFFilename(filename)) return nil;
    // /var itself is a system symlink on iOS; all components below it are
    // explicitly walked without following a replaceable directory symlink.
    int directory = open("/var", O_RDONLY | O_DIRECTORY | O_CLOEXEC);
    if (directory < 0) return nil;
    for (NSString *part in @[@"mobile", @"Library", @"Application Support", @"PggTouchTrail", @"Media"]) {
        int next = openat(directory, part.UTF8String, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
        close(directory);
        struct stat st;
        if (next < 0) return nil;
        BOOL managed = [part isEqualToString:@"PggTouchTrail"] || [part isEqualToString:@"Media"];
        if (fstat(next, &st) || !S_ISDIR(st.st_mode) || st.st_uid != getuid() || (managed && (st.st_mode & 0022))) { close(next); return nil; }
        directory = next;
    }
    int fd = openat(directory, filename.UTF8String, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC);
    close(directory);
    if (fd < 0) return nil;
    struct stat before;
    if (fstat(fd, &before) || !S_ISREG(before.st_mode) || before.st_uid != getuid() || before.st_nlink != 1 || (before.st_mode & 0022) || before.st_size < 14 || (uint64_t)before.st_size > PGTGIFByteLimit) { close(fd); return nil; }
    NSMutableData *data = [NSMutableData dataWithCapacity:(NSUInteger)before.st_size];
    uint8_t bytes[16384];
    BOOL valid = YES;
    for (;;) {
        ssize_t n = read(fd, bytes, sizeof(bytes));
        if (n < 0 && errno == EINTR) continue;
        if (n < 0) { valid = NO; break; }
        if (!n) break;
        if (data.length + (NSUInteger)n > PGTGIFByteLimit) { valid = NO; break; }
        [data appendBytes:bytes length:(NSUInteger)n];
    }
    struct stat after;
    if (fstat(fd, &after) || after.st_size != before.st_size || after.st_mtimespec.tv_sec != before.st_mtimespec.tv_sec || after.st_mtimespec.tv_nsec != before.st_mtimespec.tv_nsec || after.st_ctimespec.tv_sec != before.st_ctimespec.tv_sec || after.st_ctimespec.tv_nsec != before.st_ctimespec.tv_nsec || data.length != (NSUInteger)before.st_size) valid = NO;
    close(fd);
    return valid ? data : nil;
}

static NSTimeInterval PGTFrameDelay(NSDictionary *properties) {
    NSDictionary *gif = properties[(__bridge NSString *)kCGImagePropertyGIFDictionary];
    if (![gif isKindOfClass:NSDictionary.class]) return .1;
    id value = gif[(__bridge NSString *)kCGImagePropertyGIFUnclampedDelayTime];
    if (![value isKindOfClass:NSNumber.class]) value = gif[(__bridge NSString *)kCGImagePropertyGIFDelayTime];
    double delay = [value isKindOfClass:NSNumber.class] ? [value doubleValue] : .1;
    if (!isfinite(delay) || delay < .02) return .1;
    return MIN(delay, 10.0);
}

@implementation PGTGIFAnimation {
    NSArray<UIImage *> *_frames;
    NSArray<NSNumber *> *_ends;
}
- (NSUInteger)frameCount { return _frames.count; }
+ (instancetype)decodeSelectedFile:(NSString *)filename {
    NSData *data = PGTReadManagedGIF(filename);
    if (!data || data.length < 14) return nil;
    const uint8_t *bytes = data.bytes;
    BOOL gif = !memcmp(bytes, "GIF87a", 6) || !memcmp(bytes, "GIF89a", 6);
    const uint8_t pngMagic[8] = {137,80,78,71,13,10,26,10};
    BOOL png = data.length >= 24 && !memcmp(bytes, pngMagic, 8) && !memcmp(bytes + 12, "IHDR", 4);
    if ((!gif && !png) || (gif && ![filename hasSuffix:@".gif"]) || (png && ![filename hasSuffix:@".png"])) return nil;
    size_t width = gif ? (bytes[6] | ((size_t)bytes[7] << 8)) : (((size_t)bytes[16] << 24) | ((size_t)bytes[17] << 16) | ((size_t)bytes[18] << 8) | bytes[19]);
    size_t height = gif ? (bytes[8] | ((size_t)bytes[9] << 8)) : (((size_t)bytes[20] << 24) | ((size_t)bytes[21] << 16) | ((size_t)bytes[22] << 8) | bytes[23]);
    if (!width || !height || width > 512 || height > 512) return nil;
    NSDictionary *noCache = @{(__bridge NSString *)kCGImageSourceShouldCache:@NO};
    CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)data, (__bridge CFDictionaryRef)noCache);
    if (!source) return nil;
    size_t count = CGImageSourceGetCount(source);
    CFStringRef expectedType = gif ? CFSTR("com.compuserve.gif") : CFSTR("public.png");
    BOOL valid = CGImageSourceGetType(source) && CFEqual(CGImageSourceGetType(source), expectedType) && CGImageSourceGetStatus(source) == kCGImageStatusComplete && PGTMaterialExtentValid(width, height, count, gif) && (uint64_t)width * height * count <= PGTGIFPixelLimit;
    NSMutableArray<UIImage *> *frames = [NSMutableArray array];
    NSMutableArray<NSNumber *> *ends = [NSMutableArray array];
    NSTimeInterval total = 0;
    for (size_t i = 0; valid && i < count; i++) {
        @autoreleasepool {
            NSDictionary *properties = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, i, NULL));
            id pw = properties[(__bridge NSString *)kCGImagePropertyPixelWidth];
            id ph = properties[(__bridge NSString *)kCGImagePropertyPixelHeight];
            double fw = [pw isKindOfClass:NSNumber.class] ? [pw doubleValue] : 0;
            double fh = [ph isKindOfClass:NSNumber.class] ? [ph doubleValue] : 0;
            if (!isfinite(fw) || !isfinite(fh) || fw < 1 || fh < 1 || fw > width || fh > height || fw != floor(fw) || fh != floor(fh)) { valid = NO; break; }
            CGImageRef image = CGImageSourceCreateImageAtIndex(source, i, (__bridge CFDictionaryRef)noCache);
            // ImageIO supplies composited GIF frames. Reject unsupported partial output
            // rather than silently drawing an incorrectly positioned disposal rectangle.
            if (!image || CGImageGetWidth(image) != width || CGImageGetHeight(image) != height) {
                if (image) CGImageRelease(image);
                valid = NO; break;
            }
            CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
            CGContextRef context = CGBitmapContextCreate(NULL, width, height, 8, width * 4, rgb, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
            CGColorSpaceRelease(rgb);
            CGImageRef materialized = NULL;
            if (context) {
                CGContextDrawImage(context, CGRectMake(0, 0, width, height), image);
                materialized = CGBitmapContextCreateImage(context);
                CGContextRelease(context);
            }
            CGImageRelease(image);
            if (!materialized || CGImageSourceGetStatusAtIndex(source, i) != kCGImageStatusComplete) {
                if (materialized) CGImageRelease(materialized);
                valid = NO; break;
            }
            UIImage *frame = [UIImage imageWithCGImage:materialized scale:1 orientation:UIImageOrientationUp];
            CGImageRelease(materialized);
            [frames addObject:frame];
            total += PGTFrameDelay(properties);
            [ends addObject:@(total)];
        }
    }
    CFRelease(source);
    if (!valid || frames.count != count || total <= 0) return nil;
    PGTGIFAnimation *animation = [[self alloc] init];
    animation->_frames = [frames copy];
    animation->_ends = [ends copy];
    animation->_duration = total;
    return animation;
}
- (UIImage *)imageAtElapsedTime:(NSTimeInterval)elapsed speed:(double)speed {
    double t = fmod(MAX(0, elapsed) * MIN(3.0, MAX(.25, speed)), _duration);
    NSUInteger low = 0, high = _ends.count - 1;
    while (low < high) {
        NSUInteger middle = low + (high - low) / 2;
        if (t < [_ends[middle] doubleValue]) high = middle; else low = middle + 1;
    }
    return _frames[low];
}
@end
