#ifndef PGT_ARTWORK_IMAGE_H
#define PGT_ARTWORK_IMAGE_H
#import <UIKit/UIKit.h>
#import <ImageIO/ImageIO.h>
#import <math.h>

// All bundled, PNG, and GIF-frame artwork uses the same RGBA materialization
// and 3x UIImage scale; GIF timing remains owned by PGTGIFAnimation.
static inline UIImage *PGTArtworkImageFromCGImage(CGImageRef source, CGFloat scale) {
    if (!source || !isfinite(scale) || scale <= 0) return nil;
    size_t width = CGImageGetWidth(source), height = CGImageGetHeight(source);
    if (!width || !height || width > 512 || height > 512) return nil;
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    if (!colorSpace) return nil;
    CGContextRef context = CGBitmapContextCreate(NULL, width, height, 8, width * 4, colorSpace, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(colorSpace);
    if (!context) return nil;
    CGContextDrawImage(context, CGRectMake(0, 0, width, height), source);
    CGImageRef materialized = CGBitmapContextCreateImage(context);
    CGContextRelease(context);
    if (!materialized) return nil;
    UIImage *result = [UIImage imageWithCGImage:materialized scale:scale orientation:UIImageOrientationUp];
    CGImageRelease(materialized);
    return result;
}

static inline UIImage *PGTArtworkImageFromData(NSData *data) {
    if (![data isKindOfClass:NSData.class] || data.length == 0) return nil;
    CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
    if (!source) return nil;
    CGImageRef image = CGImageSourceCreateImageAtIndex(source, 0, NULL);
    CFRelease(source);
    UIImage *result = PGTArtworkImageFromCGImage(image, 3.0);
    if (image) CGImageRelease(image);
    return result;
}
#endif
