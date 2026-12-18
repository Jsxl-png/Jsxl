# Runtime integration contract

- Product: 鹏の触摸轨迹, author Pgg. Sources are ARC Objective-C, iOS 15.0–17.3.1 only, SpringBoard process only.
- Compile `runtime/*.m` and `shared/PGTConfig.m`; link UIKit, Foundation, CoreFoundation, CoreGraphics, QuartzCore, ImageIO, and the system notify/dl facilities. Do not link Substrate: `MSHookMessageEx` is resolved only from already-loaded images.
- Install artwork at `<installation-prefix>/Library/Application Support/PggTouchTrail.bundle/assets/styles/{focus,jellyfish,tiger,starlight}.png`. Keep the actual assets/styles subdirectory. Bundle prefix is derived with dladdr from this runtime's installed dylib path, never a hard-coded jailbreak prefix.
- Preferences domain `com.pgg.touchtrail`, CurrentUser/AnyHost; Darwin reload `com.pgg.touchtrail/changed`. Shared validation API is `shared/PGTConfig.h/.m` (does not replace any prefs UI implementation).
- GIFSelected is a canonical hyphenated UUID (upper/lowercase allowed, preserved as a case-sensitive filename) plus `.gif`, or empty. Runtime only reads `/var/mobile/Library/Application Support/PggTouchTrail/Media/<UUID>.gif`, never paths supplied by preferences.
- **Both importer and runtime must enforce 8 MiB, canvas/frame <=512 each axis, <=120 frames, <=12,000,000 canvas pixels across frames.** Any larger importer limits must be tightened. Runtime never writes media or preference files.
- Defaults: Enabled YES; OnlyCaptured YES; Paused NO; Style focus; GIFSize 33 (16–100); GIFSpeed .8 (.25–3); Position center (above/center); GestureCaptions NO; TrailColor theme (theme/blue/orange/purple/teal/pink/slate); Multicolor NO; TrailDuration .35 (.05–2); LineWidth 3.5 (.5–12); Opacity .35 (.1–1); Blacklist []; GIFSelected empty. Style also permits gif.
- No actual-device validation is claimed. Missing hook ABI, event source, lock state or usable scene fails closed. Unknown foreground with a nonempty/invalid blacklist fails closed.
