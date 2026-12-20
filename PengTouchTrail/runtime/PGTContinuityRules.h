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
// A system gesture handoff can expose a real contact as Ended without its Began.
// It is still safe to render that one accepted sample; privacy is checked by the
// caller before this value-only continuity decision.
static inline bool PGTMayStartTouch(bool alreadyTracked, bool began, bool moved, bool ended, bool mayResumeMoved) {
    return alreadyTracked || began || ended || (moved && mayResumeMoved);
}
// The legacy dispatch-mode hook is an optional Home-button compatibility aid.
// Unknown device capability must disable only this extra hook, never the core
// system-window event hook.
static inline bool PGTLegacyDispatchHookRequired(bool homeButtonTypeKnown, long homeButtonType) {
    return homeButtonTypeKnown && homeButtonType == 1;
}

#endif
