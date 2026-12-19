// Pure policies used by the shared renderer; portable executable tests need no UIKit.
#ifndef PGT_VISUAL_RULES_H
#define PGT_VISUAL_RULES_H
#include <stdbool.h>
#include <math.h>
enum { PGTVisualMaximumSamples = 128, PGTVisualMaximumParticles = 12 };
static inline double PGTVisualUnit(double x) { return isfinite(x) ? fmin(1, fmax(0,x)) : 0; }
static inline double PGTVisualAge(double sampleTime, double now, double duration) {
    if (!isfinite(sampleTime) || !isfinite(now) || !isfinite(duration) || duration<=0) return 0;
    return PGTVisualUnit(1-(now-sampleTime)/duration);
}
static inline bool PGTVisualTailVisible(double opacity) { return isfinite(opacity) && opacity>0; }
static inline bool PGTVisualExtraRingVisible(bool hidden, double alpha) { return !hidden && isfinite(alpha) && alpha>0; }
#endif
