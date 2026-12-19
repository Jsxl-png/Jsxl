#!/usr/bin/env python3
"""Regression checks for optional legacy hook gating and primary event path.
Compiles the production capability predicate; source checks cover UIKit hook order.
"""
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class RuntimeHookGatingTests(unittest.TestCase):
    def test_production_legacy_capability_predicate_O0_O2(self):
        compiler = shutil.which("cc") or shutil.which("clang")
        self.assertIsNotNone(compiler)
        code = r'''
#include "runtime/PGTContinuityRules.h"
#include <stdio.h>
#define CHECK(x) do { if (!(x)) { fprintf(stderr, "failed line %d\n", __LINE__); return 1; } } while (0)
int main(void) {
    CHECK(!PGTLegacyDispatchHookRequired(false, 1));
    CHECK(!PGTLegacyDispatchHookRequired(false, 0));
    CHECK(!PGTLegacyDispatchHookRequired(true, 0));
    CHECK(PGTLegacyDispatchHookRequired(true, 1));
    CHECK(!PGTLegacyDispatchHookRequired(true, 2));
    puts("optional legacy hook predicate checks passed");
    return 0;
}
'''
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory) / "hook-gating.c"
            source.write_text(code)
            for optimization in ("-O0", "-O2"):
                binary = Path(directory) / ("test" + optimization)
                subprocess.run(
                    [compiler, optimization, "-Wall", "-Wextra", "-Werror",
                     "-I" + str(ROOT), str(source), "-o", str(binary)],
                    check=True, capture_output=True, text=True)
                result = subprocess.run([str(binary)], check=True, capture_output=True, text=True)
                self.assertIn("predicate checks passed", result.stdout)

    def test_primary_system_send_event_hook_does_not_require_optional_probe(self):
        runtime = (ROOT / "runtime/PGTRuntime.m").read_text()
        start = runtime.index("__attribute__((constructor)) static void PGTInitialize")
        init = runtime[start:]
        self.assertIn("BOOL homeButtonTypeKnown = PGTHomeButtonType(&homeButtonType);", init)
        self.assertIn("PGTLegacyDispatchHookRequired(homeButtonTypeKnown, homeButtonType)", init)
        self.assertIn("if (!hook) return;", init)
        self.assertNotIn("if (!hook || !PGTHomeButtonType", init)
        primary = init.index("hook(gestureWindow, send, (IMP)PGTSendEvent")
        controller = init.index("PGTController = [[PGTRuntime alloc] init];")
        legacy = init.index("if (installLegacyDispatch)")
        self.assertLess(primary, controller)
        self.assertLess(controller, legacy)
        self.assertIn("if (PGTMethodMatches(dispatchMethod, 'C', 2))", init)
        self.assertNotIn("if (!PGTMethodMatches(dispatchMethod, 'C', 2)) return", init)

    def test_event_forwarding_remains_original_first_and_read_only(self):
        runtime = (ROOT / "runtime/PGTRuntime.m").read_text()
        start = runtime.index("static void PGTSendEvent(")
        end = runtime.index("static unsigned char PGTDispatchMode", start)
        forwarding = runtime[start:end]
        self.assertLess(forwarding.index("PGTOriginalSendEvent(receiver, selector, event);"),
                        forwarding.index("consumeEvent:event sourceWindow:receiver"))
        self.assertNotRegex(forwarding, r"event\.type\s*=(?!=)")
        self.assertNotIn("touchesBegan:", runtime)
        self.assertNotIn("sendEvent:event", forwarding)


if __name__ == "__main__":
    unittest.main(verbosity=2)
