#!/bin/sh
# Object compilation only: no linking, signing, installation or remote operations.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
SDK=${SDKROOT:-/root/ic011-sdk}
CC=${CC:-clang-16}
mkdir -p "$ROOT/build/tmp" "$ROOT/build/arm64" "$ROOT/build/arm64e"
export TMPDIR="$ROOT/build/tmp"
compile() {
    "$CC" --version || return $?
    printf 'SDK=%s\nDeployment target=iOS 15.0\nARC=YES; -Wall -Wextra -Werror -Wstrict-prototypes -Werror=unguarded-availability\n' "$SDK"
    for arch in arm64 arm64e; do
        for unit in PGTPrefsController PGTPrefsSupport; do
            printf '\n$ %s -target %s-apple-ios15.0 -isysroot %s -fobjc-arc -fblocks -O2 -fno-common -Wall -Wextra -Werror -Wstrict-prototypes -Werror=unguarded-availability -c %s.m -o build/%s/%s.o\n' "$CC" "$arch" "$SDK" "$unit" "$arch" "$unit"
            "$CC" -target "$arch-apple-ios15.0" -isysroot "$SDK" -fobjc-arc -fblocks -O2 -fno-common -Wall -Wextra -Werror -Wstrict-prototypes -Werror=unguarded-availability -c "$ROOT/$unit.m" -o "$ROOT/build/$arch/$unit.o" || return $?
            printf 'PASS: %s/%s.o (0 warnings, 0 errors)\n' "$arch" "$unit"
            llvm-readobj --file-headers "$ROOT/build/$arch/$unit.o" || return $?
        done
    done
    printf '\nALL FOUR STRICT OBJECT COMPILES PASSED. No link/device tests claimed.\n'
}
status=0
compile > "$ROOT/build/compile.log" 2>&1 || status=$?
cat "$ROOT/build/compile.log"
exit "$status"
