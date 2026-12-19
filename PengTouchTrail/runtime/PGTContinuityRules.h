// Pgg — value-only continuity decisions. Does not authorize a privacy gate.
#ifndef PGT_CONTINUITY_RULES_H
#define PGT_CONTINUITY_RULES_H
#include <stdbool.h>
static inline bool PGTKeepAppearanceTouches(bool wasPermitted, bool nowPermitted, bool samePrivacy) {
    return wasPermitted && nowPermitted && samePrivacy;
}
static inline bool PGTDuplicateTouch(double previousTimestamp, long previousPhase, double timestamp, long phase) {
    return previousTimestamp == timestamp && previousPhase == phase;
}
static inline bool PGTMayStartTouch(bool alreadyTracked, bool began, bool moved, bool mayResumeMoved) {
    return alreadyTracked || began || (moved && mayResumeMoved);
}
// The legacy dispatch-mode hook is an optional Home-button compatibility aid.
// Unknown device capability must disable only this extra hook, never the core
// system-window event hook.
static inline bool PGTLegacyDispatchHookRequired(bool homeButtonTypeKnown, long homeButtonType) {
    return homeButtonTypeKnown && homeButtonType == 1;
}

#endif
