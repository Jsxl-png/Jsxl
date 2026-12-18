// Pgg — geometry identity should tolerate scene translation during full-screen
// gestures while still detecting rotations, scale, and orientation transforms.
#ifndef PGT_GEOMETRY_RULES_H
#define PGT_GEOMETRY_RULES_H
#include <stdbool.h>
#include <math.h>
static inline bool PGTGeometryRelativeBasisEqual(
    double ax0, double ay0, double ax1, double ay1, double ax2, double ay2,
    double bx0, double by0, double bx1, double by1, double bx2, double by2,
    double tolerance) {
    return fabs((ax1-ax0)-(bx1-bx0)) <= tolerance &&
           fabs((ay1-ay0)-(by1-by0)) <= tolerance &&
           fabs((ax2-ax0)-(bx2-bx0)) <= tolerance &&
           fabs((ay2-ay0)-(by2-by0)) <= tolerance;
}
#endif
