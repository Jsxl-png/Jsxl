#!/usr/bin/env python3
"""Deterministic source/resource contracts, not a substitute for device tests."""
import hashlib,json,pathlib,plistlib,re,struct,subprocess,sys
r=pathlib.Path(__file__).resolve().parents[1]
checks=[]
def require(test,name):
    checks.append({'check':name,'passed':bool(test)})
    if not test:raise ValueError(name)
control=(r/'control').read_text()
for line in ('Package: com.pgg.touchtrail','Name: 鹏の触摸轨迹','Author: Pgg','Version: 0.1.0~beta4','firmware (>= 15.0)','firmware (<= 17.3.1)','Conflicts: com.82flex.touchvis'):require(line in control,'metadata '+line)
for path in sorted(r.rglob('*.plist')):
    if any(x in path.parts for x in ('.git','.theos','packages')):continue
    doc=plistlib.loads(path.read_bytes());require(isinstance(doc,dict),'plist '+str(path.relative_to(r)))
require(plistlib.loads((r/'PggTouchTrail.plist').read_bytes())=={'Filter':{'Bundles':['com.apple.springboard']}},'SpringBoard-only injection filter')
entry=plistlib.loads((r/'layout/Library/PreferenceLoader/Preferences/PggTouchTrail.plist').read_bytes())['entry']
require(entry['detail']=='PGTPrefsController','settings principal route')
example=plistlib.loads((r/'prefs/PreferenceLoader.example.plist').read_bytes())['entry']
require(example.get('icon')=='settings-icon.png','PreferenceLoader example standard icon route')
info=plistlib.loads((r/'prefs/Info.plist').read_bytes())
require(info['NSPrincipalClass']=='PGTPrefsController' and info['CFBundleExecutable']=='PggTouchTrailPrefs','settings class/executable')
for path in ('resources/RuntimeBundle-Info.plist','prefs/Info.plist','cc/Info.plist'):
    version_info=plistlib.loads((r/path).read_bytes())
    require(version_info.get('CFBundleShortVersionString')=='0.1.0-beta.4' and version_info.get('CFBundleVersion')=='4','bundle version '+path)
cc=plistlib.loads((r/'cc/Info.plist').read_bytes())
require(cc['NSPrincipalClass']=='PGTModule','control center principal')

cc_make=(r/'cc/Makefile').read_text();cc_source=(r/'cc/PGTModule.m').read_text()
require('UIGraphicsBeginImageContextWithOptions(CGSizeMake(24,24)' in cc_source and 'UIImageRenderingModeAlwaysTemplate' in cc_source,'Control Center uses first-version template icon')
for primitive in ('CGPointMake(3,17)', 'CGPointMake(10,16) controlPoint1:CGPointMake(7,22) controlPoint2:CGPointMake(8,22)', 'CGPointMake(19,6) controlPoint1:CGPointMake(12,7) controlPoint2:CGPointMake(12,5)', 'CGRectMake(15,2,8,8)'):
    require(primitive in cc_source,'first-version CC glyph primitive '+primitive)
require('settings-icon.png' in cc_make and 'settings-icon@2x.png' in cc_make and 'settings-icon@3x.png' in cc_make,'Control Center Settings-list brand icons staged')
require(cc.get('CFBundleIconFile')=='settings-icon.png' and cc.get('CFBundleIconFiles')==['settings-icon'],'Control Center Settings-list brand icon metadata')
for name in ('prefs','cc'):
    makefile=(r/name/'Makefile').read_text()
    require('TARGET_PRIVATE_FRAMEWORK_PATH = $(THEOS)/sdks/iPhoneOS16.5.sdk/System/Library/PrivateFrameworks' in makefile,'explicit private framework SDK path '+name)
    require('PRIVATE_FRAMEWORKS =' in makefile,'private framework link '+name)
workflow=(r.parent/'.github/workflows/build-touchtrail.yml').read_text()
require('brew install dpkg ldid xz' in workflow and 'make clean package' in workflow and 'normalize-deb-ownership.sh' in workflow,'normalized Debian package owner build')
require(entry.get('icon')=='settings-icon.png','PreferenceLoader standard icon route')
for scale,extent in (('',29),('@2x',58),('@3x',87)):
    name='settings-icon'+scale+'.png'; data=(r/'assets/icons'/name).read_bytes()
    require(data[:8]==b'\x89PNG\r\n\x1a\n' and struct.unpack_from('>II',data,16)==(extent,extent),'Settings icon dimensions '+name)
for source,needle in ((r/'prefs/PGTPrefsController.m','loadFileRepresentationForTypeIdentifier'),(r/'prefs/PGTPrefsController.m','UIColorPickerViewController'),(r/'prefs/PGTPrefsSupport.m','PGTNormalizeImport'),(r/'runtime/PGTOverlay.m','PGTVisualArtwork(bundle, style)'),(r/'runtime/PGTRuntime.m','[_window.canvas synchronizeGeometry]')):
    require(needle in source.read_text(),'feature wiring '+needle)
require('PGTMaterialExtentValid' in (r/'shared/PGTMediaRules.h').read_text(),'shared media bounds')
embedded=subprocess.run([sys.executable,str(r/'scripts/generate-builtin-artwork.py'),'--check'],capture_output=True,text=True)
require(embedded.returncode==0,'embedded original theme assets match source PNGs')
for p in ('assets/icons/icon.png','assets/store/marketplace-icon-1024.png','assets/styles/focus.png','assets/styles/jellyfish.png','assets/styles/tiger.png','assets/styles/starlight.png'):
    data=(r/p).read_bytes();require(data[:8]==b'\x89PNG\r\n\x1a\n','PNG signature '+p);w,h=struct.unpack_from('>II',data,16);require(0<w<=2048 and 0<h<=2048,'PNG limits '+p)
    if 'marketplace' in p:require((w,h)==(1024,1024),'marketplace exact 1024')
prov=json.loads((r/'vendor/Touch-Viz/PROVENANCE.json').read_text())
require(prov['commit']=='1b536314d4b10fbb7949f0a532671c6c0c98a29e','pinned upstream')
for record in prov['files']:
    b=(r/'vendor/Touch-Viz'/record['path']).read_bytes();require(hashlib.sha256(b).hexdigest()==record['sha256'],'upstream bytes '+record['path'])
license_text=(r/'licenses/Touch-Viz-MIT.txt').read_text();require('OwnGoal Studio' in license_text and 'Permission is hereby granted' in license_text,'retained upstream MIT')
for name in ('runtime','shared','prefs','cc'):
    sources=list((r/name).glob('*.m'));require(bool(sources),'native implementation '+name)
    text='\n'.join(x.read_text() for x in sources)
    require('com.pgg.touchtrail' in text or name=='runtime','preferences domain '+name)
    require(not re.search(r'https?://(?!github.com)',text),'no runtime network endpoints '+name)
require('RootHide' in (r/'README.md').read_text(),'compatibility boundary docs')
for path in sorted((r/'scripts').glob('*.py')):
    compile(path.read_text(),str(path),'exec');require(True,'Python syntax '+path.name)
normalizer=(r/'scripts/normalize-deb-ownership.sh').read_text()
require('dpkg-deb --extract' in normalizer and 'dpkg-deb --control' in normalizer and '--root-owner-group' in normalizer,'DEB ownership normalization script')
print(json.dumps({'status':'passed','level':'source/metadata/resource contracts only','checks':checks},indent=2,ensure_ascii=False))
