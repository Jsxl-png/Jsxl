// Pgg original Beta3 visuals. Header-only: Settings and SpringBoard use the
// same bounded drawing paths, colors, image fitting, and extra-ring policy.
#ifndef PGT_VISUAL_RENDERER_H
#define PGT_VISUAL_RENDERER_H
#import <UIKit/UIKit.h>
#import "PGTMediaRules.h"
#import "PGTVisualRules.h"
#import "PGTBuiltinArtworkData.h"
#import "PGTArtworkImage.h"
#include <math.h>

typedef NS_ENUM(NSUInteger, PGTVisualStyle) {
    PGTVisualFocus, PGTVisualJellyfish, PGTVisualTiger, PGTVisualStarlight
};
static inline PGTVisualStyle PGTVisualStyleForName(NSString *name) {
    if ([name isEqualToString:@"jellyfish"]) return PGTVisualJellyfish;
    if ([name isEqualToString:@"tiger"]) return PGTVisualTiger;
    if ([name isEqualToString:@"starlight"]) return PGTVisualStarlight;
    return PGTVisualFocus; // GIF deliberately shares the cyan focus trail.
}
static inline CGFloat PGTVisualClamp(CGFloat x) { return (CGFloat)PGTVisualUnit(x); }
static inline UIColor *PGTVisualMix(UIColor *a, UIColor *b, CGFloat amount) {
    CGFloat ar=0,ag=0,ab=0,aa=1,br=0,bg=0,bb=0,ba=1;
    [a getRed:&ar green:&ag blue:&ab alpha:&aa];
    [b getRed:&br green:&bg blue:&bb alpha:&ba];
    return [UIColor colorWithRed:ar+(br-ar)*amount green:ag+(bg-ag)*amount blue:ab+(bb-ab)*amount alpha:1];
}
static inline UIColor *PGTVisualColor(NSString *name, NSUInteger slot, BOOL multicolor, PGTVisualStyle style) {
    if (multicolor) name = @[@"purple",@"blue",@"orange",@"teal",@"pink",@"slate"][slot % 6];
    uint32_t rgb = 0;
    if (PGTHexColorRGB(name.UTF8String, &rgb)) return [UIColor colorWithRed:((rgb>>16)&255)/255.0 green:((rgb>>8)&255)/255.0 blue:(rgb&255)/255.0 alpha:1];
    if (!name || [name isEqualToString:@"theme"]) {
        if (style == PGTVisualTiger) return [UIColor colorWithRed:1 green:.55 blue:.19 alpha:1];
        if (style == PGTVisualJellyfish) return [UIColor colorWithRed:.51 green:.47 blue:.90 alpha:1];
        return [UIColor colorWithRed:.12 green:.64 blue:.83 alpha:1];
    }
    NSDictionary *palette = @{@"purple":@[@.60,@.36,@.96],@"blue":@[@.20,@.56,@1],@"orange":@[@1,@.57,@.21],@"teal":@[@.16,@.78,@.73],@"pink":@[@1,@.38,@.66],@"slate":@[@.49,@.56,@.66]};
    NSArray *c = palette[name] ?: palette[@"blue"];
    return [UIColor colorWithRed:[c[0] doubleValue] green:[c[1] doubleValue] blue:[c[2] doubleValue] alpha:1];
}
static inline UIColor *PGTVisualSecondary(UIColor *base, PGTVisualStyle style, BOOL theme) {
    if (theme && style == PGTVisualJellyfish) return [UIColor colorWithRed:.20 green:.76 blue:.88 alpha:1];
    return PGTVisualMix(base, UIColor.whiteColor, .52);
}
static inline CGPoint PGTVisualMid(CGPoint a, CGPoint b) { return CGPointMake((a.x+b.x)*.5,(a.y+b.y)*.5); }
static inline CGPoint PGTVisualOffset(CGPoint p, CGPoint a, CGPoint b, CGFloat offset) {
    CGFloat dx=b.x-a.x,dy=b.y-a.y,length=hypot(dx,dy);
    return length > .001 ? CGPointMake(p.x-dy/length*offset,p.y+dx/length*offset) : p;
}
static inline void PGTVisualSparkle(CGContextRef c, CGPoint p, CGFloat r) {
    CGContextMoveToPoint(c,p.x,p.y-r);
    CGContextAddQuadCurveToPoint(c,p.x+r*.17,p.y-r*.17,p.x+r,p.y);
    CGContextAddQuadCurveToPoint(c,p.x+r*.17,p.y+r*.17,p.x,p.y+r);
    CGContextAddQuadCurveToPoint(c,p.x-r*.17,p.y+r*.17,p.x-r,p.y);
    CGContextAddQuadCurveToPoint(c,p.x-r*.17,p.y-r*.17,p.x,p.y-r);
    CGContextClosePath(c); CGContextFillPath(c);
}
static inline void PGTVisualPaw(CGContextRef c, CGPoint p, CGFloat angle, CGFloat r) {
    CGContextSaveGState(c); CGContextTranslateCTM(c,p.x,p.y); CGContextRotateCTM(c,angle);
    CGContextFillEllipseInRect(c,CGRectMake(-r*.55,0,r*1.1,r*.82));
    for (int k=0;k<4;k++) {
        CGFloat x=(k-1.5)*r*.48,y=-r*(k==0||k==3 ? .18 : .50);
        CGContextFillEllipseInRect(c,CGRectMake(x-r*.19,y-r*.23,r*.38,r*.46));
    }
    CGContextRestoreGState(c);
}
// No unbounded path, blur, random emitter, timer, or color allocation per sample.
// Age is per sample (not per contact): duration changes fade length directly.
static inline void PGTDrawVisualTrail(CGContextRef c, const CGPoint *points, const CFTimeInterval *times, NSUInteger count, CFTimeInterval now, NSTimeInterval duration, CGFloat lineWidth, CGFloat opacity, UIColor *base, PGTVisualStyle style, BOOL theme) {
    opacity=PGTVisualClamp(opacity);
    if (!c || !points || !times || count<2 || !isfinite(now) || !isfinite(duration) || duration<=0 || !PGTVisualTailVisible(opacity)) return;
    count=MIN(count,(NSUInteger)PGTVisualMaximumSamples);
    CGFloat width=MAX(.35,MIN(12,lineWidth)*.44);
    UIColor *secondary=PGTVisualSecondary(base,style,theme);
    UIColor *lightBase=PGTVisualMix(base,UIColor.whiteColor,.72);
    UIColor *lightSecondary=PGTVisualMix(secondary,UIColor.whiteColor,.72);
    CGContextSaveGState(c);
    CGContextSetLineCap(c,kCGLineCapRound); CGContextSetLineJoin(c,kCGLineJoinRound);
    NSUInteger ribbons=style==PGTVisualJellyfish ? 3 : 1;
    for (NSUInteger i=1;i<count;i++) {
        CGFloat age=PGTVisualAge((times[i-1]+times[i])*.5,now,duration);
        if (age<=0 || !isfinite(points[i].x) || !isfinite(points[i].y) || !isfinite(points[i-1].x) || !isfinite(points[i-1].y)) continue;
        CGPoint a=points[i-1],b=points[i];
        CGPoint start=i>1 ? PGTVisualMid(points[i-2],a) : a;
        CGPoint end=PGTVisualMid(a,b);
        CGFloat fade=opacity*age*age;
        CGFloat taper=.14+.86*sqrt(age);
        for (NSUInteger ribbon=0;ribbon<ribbons;ribbon++) {
            CGFloat offset=0;
            if (ribbons>1) offset=((CGFloat)ribbon-1)*(2.4+1.5*sin(times[i-1]*8+ribbon))*(.4+.6*age);
            CGPoint s=PGTVisualOffset(start,a,b,offset),control=PGTVisualOffset(a,a,b,offset),e=PGTVisualOffset(end,a,b,offset);
            UIColor *ink=ribbon==1 ? secondary : base;
            CGContextSetStrokeColorWithColor(c,ink.CGColor);
            CGContextSetAlpha(c,fade*(ribbon==0 ? 1 : .68));
            CGContextSetLineWidth(c,width*taper*(ribbons>1 ? .68 : 1));
            CGContextMoveToPoint(c,s.x,s.y); CGContextAddQuadCurveToPoint(c,control.x,control.y,e.x,e.y); CGContextStrokePath(c);
            // Thin light core, never changes the selected hue to a fixed theme.
            UIColor *light=ribbon==1 ? lightSecondary : lightBase;
            CGContextSetStrokeColorWithColor(c,light.CGColor); CGContextSetAlpha(c,fade*.72);
            CGContextSetLineWidth(c,MAX(.20,width*.27*taper));
            CGContextMoveToPoint(c,s.x,s.y); CGContextAddQuadCurveToPoint(c,control.x,control.y,e.x,e.y); CGContextStrokePath(c);
        }
        if (i==count-1) { // Smooth path reaches the touch rather than stopping at its last midpoint.
            CGContextSetStrokeColorWithColor(c,base.CGColor); CGContextSetAlpha(c,fade);
            CGContextSetLineWidth(c,width*taper); CGContextMoveToPoint(c,end.x,end.y); CGContextAddLineToPoint(c,b.x,b.y); CGContextStrokePath(c);
        }
    }
    // Arc-length spacing, rather than one particle for every touch event.
    CGFloat traveled=0,next=style==PGTVisualTiger ? 22 : 29;
    NSUInteger particles=0;
    for (NSUInteger i=1;i<count && particles<PGTVisualMaximumParticles;i++) {
        CGPoint a=points[i-1],b=points[i]; CGFloat segment=hypot(b.x-a.x,b.y-a.y);
        if (!isfinite(segment) || segment<=.001) continue;
        CGFloat previous=traveled; traveled+=segment;
        if (traveled<next) continue;
        CGFloat fraction=MIN(1,MAX(0,(next-previous)/segment));
        CFTimeInterval t=times[i-1]+(times[i]-times[i-1])*fraction;
        CGFloat age=PGTVisualAge(t,now,duration);
        next=traveled+(style==PGTVisualTiger ? 24 : 32);
        if (style==PGTVisualFocus || age<=0) continue;
        CGPoint p=CGPointMake(a.x+(b.x-a.x)*fraction,a.y+(b.y-a.y)*fraction);
        CGFloat side=(particles%2 ? -1 : 1);
        p=PGTVisualOffset(p,a,b,side*(style==PGTVisualJellyfish ? 6 : 5));
        CGContextSetAlpha(c,opacity*age*age*.78);
        CGContextSetFillColorWithColor(c,secondary.CGColor);
        CGContextSetStrokeColorWithColor(c,base.CGColor);
        if (style==PGTVisualTiger) {
            CGContextSetFillColorWithColor(c,base.CGColor);
            PGTVisualPaw(c,p,atan2(b.y-a.y,b.x-a.x)+M_PI_2,2.1);
        } else if (style==PGTVisualJellyfish) {
            CGFloat r=1.2+(particles%3)*.35;
            CGContextSetLineWidth(c,.55); CGContextStrokeEllipseInRect(c,CGRectMake(p.x-r,p.y-r,r*2,r*2));
        } else PGTVisualSparkle(c,p,1.5+(particles%2)*.5);
        particles++;
    }
    CGContextRestoreGState(c);
}
// Ring is an EXTRA indicator at the finger. Its color is the exact computed
// trail color (including multicolor/custom/theme resolution). Built-in focus
// rings are pixels in the artwork and are intentionally never conditional on
// HideTouchCircle; that key gates only this extra ring's visibility.
static inline void PGTDrawExtraTouchRing(CGContextRef c, CGPoint touch, CGFloat size, CGFloat width, CGFloat alpha, UIColor *color, BOOL hideTouchCircle) {
    if (!c || !PGTVisualExtraRingVisible(hideTouchCircle,alpha)) return;
    CGFloat radius=MAX(7,size*.24);
    CGContextSaveGState(c); CGContextSetStrokeColorWithColor(c,[color colorWithAlphaComponent:PGTVisualClamp(alpha)].CGColor);
    CGContextSetLineWidth(c,MAX(.65,MIN(2,width*.35)));
    CGContextStrokeEllipseInRect(c,CGRectMake(touch.x-radius,touch.y-radius,radius*2,radius*2));
    CGContextRestoreGState(c);
}
static inline UIImage *PGTEmbeddedArtwork(NSString *style) {
    const unsigned char *bytes = NULL; NSUInteger length = 0;
    if ([style isEqualToString:@"focus"]) { bytes=PGTBuiltin_focus; length=sizeof(PGTBuiltin_focus); }
    else if ([style isEqualToString:@"jellyfish"]) { bytes=PGTBuiltin_jellyfish; length=sizeof(PGTBuiltin_jellyfish); }
    else if ([style isEqualToString:@"tiger"]) { bytes=PGTBuiltin_tiger; length=sizeof(PGTBuiltin_tiger); }
    else if ([style isEqualToString:@"starlight"]) { bytes=PGTBuiltin_starlight; length=sizeof(PGTBuiltin_starlight); }
    if (!bytes || !length) return nil;
    return PGTArtworkImageFromData([NSData dataWithBytes:bytes length:length]);
}
static inline UIImage *PGTVisualArtwork(NSBundle *bundle, NSString *style) {
    if (![@[@"focus",@"jellyfish",@"tiger",@"starlight"] containsObject:style]) return nil;
    static NSCache<NSString *, UIImage *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; cache.countLimit = 16; });
    NSString *bundlePath = bundle.bundlePath ?: @"<embedded>";
    NSString *key = [NSString stringWithFormat:@"%@/%@", bundlePath, style];
    UIImage *cached = [cache objectForKey:key];
    if (cached) return cached;
    for (NSString *directory in @[@"styles",@"assets/styles"]) {
        NSString *path=[bundle pathForResource:style ofType:@"png" inDirectory:directory];
        NSData *data = path ? [NSData dataWithContentsOfFile:path] : nil;
        UIImage *image = PGTArtworkImageFromData(data);
        if (image) { [cache setObject:image forKey:key]; return image; }
    }
    // Same original PNG, not a substitute theme. Works without a filesystem
    // bundle when an injector relocates the dylib; privacy checks are unchanged.
    UIImage *embedded = PGTEmbeddedArtwork(style);
    if (embedded) [cache setObject:embedded forKey:key];
    return embedded;
}
static inline void PGTDrawVisualArtwork(UIImage *image, CGPoint touch, CGFloat size, BOOL above, CGFloat alpha) {
    if (!image || image.size.width<=0 || image.size.height<=0 || alpha<=0) return;
    CGPoint center=touch;
    if (above) center.y-=size*.5+14;
    CGFloat scale=size/MAX(image.size.width,image.size.height);
    CGSize fitted=CGSizeMake(image.size.width*scale,image.size.height*scale);
    [image drawInRect:CGRectMake(center.x-fitted.width*.5,center.y-fitted.height*.5,fitted.width,fitted.height) blendMode:kCGBlendModeNormal alpha:PGTVisualClamp(alpha)];
}
#endif
