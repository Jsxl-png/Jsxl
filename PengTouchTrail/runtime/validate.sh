#!/bin/sh
# Run from any directory; only compile objects, never installs or signs anything.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
SDK=${SDK:-/root/ic011-sdk}
CLANG=${CLANG:-clang-16}
mkdir -p "$ROOT/runtime/validation"
OBJECTS=$(mktemp -d "$ROOT/runtime/validation/.objects.XXXXXX")
trap 'rm -rf "$OBJECTS"' EXIT HUP INT TERM
LOG="$ROOT/runtime/validation/compile.log"
exec >"$LOG" 2>&1
printf 'ARC Objective-C compile validation; no device tests\n'
"$CLANG" --version
for ARCH in arm64 arm64e; do
    for SOURCE in "$ROOT"/runtime/*.m "$ROOT"/shared/PGTConfig.m; do
        NAME=$(basename "$SOURCE" .m)
        printf '\n[%s] %s\n' "$ARCH" "$NAME"
        "$CLANG" -target "$ARCH-apple-ios15.0" -isysroot "$SDK" -fobjc-arc -fblocks -fvisibility=hidden -Wall -Wextra -Werror -I"$ROOT/shared" -c "$SOURCE" -o "$OBJECTS/$ARCH-$NAME.o"
    done
done
printf '\nPASS: both architectures, all runtime/shared translation units; temporary objects removed on exit.\n'
