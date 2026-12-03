#!/usr/bin/env python3
"""Fail CI on startup regressions, old arm64e ABI or hook backend dependencies."""
import pathlib, plistlib, struct, sys
root = pathlib.Path(__file__).parent
source = (root / 'Tweak.xm').read_text()
for forbidden in ('%hook', '%orig', '%ctor', 'objc_msgSend', 'MSHookMessageEx'):
    # Comments can mention the APIs; executable source cannot use them.
    code = '\n'.join(line.split('//')[0] for line in source.splitlines())
    assert forbidden not in code, forbidden
assert 'UIApplicationDidFinishLaunchingNotification' in source
ctor = source.split('static void PLWInitialize(void)')[1]
assert 'PLWCoordinator' not in ctor and 'new]' not in ctor
assert 'PLWEnabled(prefs)' in source
prefs = (root / 'PLWCommon.h').read_text()
assert 'safetyRevision' in prefs and '== 101' in prefs
assert plistlib.loads((root / 'PengLiveWallpaper.plist').read_bytes())['Filter']['Bundles'] == ['com.apple.springboard']
print('PASS: no hooks/backend calls; launch gating; explicit upgrade consent; SpringBoard-only filter')
if len(sys.argv) == 1:
    sys.exit(0)
base = pathlib.Path(sys.argv[1]) / 'var/jb/Library'
paths = [base / 'MobileSubstrate/DynamicLibraries/PengLiveWallpaper.dylib',
         base / 'PreferenceBundles/PengLiveWallpaperPrefs.bundle/PengLiveWallpaperPrefs']
for path in paths:
    data = path.read_bytes()
    assert struct.unpack_from('>I', data)[0] == 0xcafebabe, 'expected universal binary'
    count = struct.unpack_from('>I', data, 4)[0]
    architectures = set()
    for i in range(count):
        cpu, subtype, offset, size, align = struct.unpack_from('>IIIII', data, 8 + i * 20)
        assert cpu == 0x100000c
        architectures.add(subtype & 0xffffff)
        if subtype & 0xffffff == 2:
            assert subtype & 0x80000000, 'OLD arm64e ABI: must use Apple clang modern ABI'
        magic, cpu2, sub2, filetype, ncmds, cmdsize, flags, reserved = struct.unpack_from('<8I', data, offset)
        assert magic == 0xfeedfacf and sub2 == subtype
        pos = offset + 32
        signed = False
        for j in range(ncmds):
            cmd, length = struct.unpack_from('<II', data, pos)
            assert length >= 8
            if cmd == 0x1d:
                signed = True
            if cmd in (0xc, 0x80000018, 0x8000001f, 0x20, 0x80000023):
                nameoffset = struct.unpack_from('<I', data, pos+8)[0]
                dependency = data[pos+nameoffset:pos+length].split(b'\0')[0].decode()
                assert dependency.startswith(('/usr/lib/', '/System/Library/')), dependency
                assert not any(x in dependency for x in ('CydiaSubstrate', 'AVKit', 'ElleKit')), dependency
            pos += length
        assert signed, 'missing code signature'
    assert architectures == {0, 2}, architectures
    print('PASS:', path.name, 'arm64 + modern arm64e ABI, signature load command, system-only dependencies')
assert (base / 'MobileSubstrate/DynamicLibraries/PengLiveWallpaper.plist').is_file()
assert (base / 'PreferenceBundles/PengLiveWallpaperPrefs.bundle/Info.plist').is_file()
print('PASS: rootless injection filter and preference bundle')
