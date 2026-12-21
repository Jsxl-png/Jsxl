#!/usr/bin/env python3
from pathlib import Path
import plistlib
r=Path(__file__).resolve().parents[1]
def plist(name,value):
    p=r/name;p.parent.mkdir(parents=True,exist_ok=True);p.write_bytes(plistlib.dumps(value,sort_keys=False))
plist('PggTouchTrail.plist',{'Filter':{'Bundles':['com.apple.springboard']}})
plist('resources/RuntimeBundle-Info.plist',{'CFBundleIdentifier':'com.pgg.touchtrail.assets','CFBundleName':'PggTouchTrailAssets','CFBundlePackageType':'BNDL','CFBundleVersion':'4','CFBundleShortVersionString':'0.1.0-beta.4'})
plist('cc/Info.plist',{'CFBundleInfoDictionaryVersion':'6.0','CFBundleSupportedPlatforms':['iPhoneOS'],'CCSGetModuleSizeAtRuntime':False,'CCSModuleSize':{'Portrait':{'Width':1,'Height':1},'Landscape':{'Width':1,'Height':1}},'CFBundleDevelopmentRegion':'zh_CN','CFBundleDisplayName':'鹏の触摸轨迹','CFBundleName':'鹏の触摸轨迹','CFBundleIdentifier':'com.pgg.touchtrail.cc','CFBundleExecutable':'PggTouchTrailCC','CFBundlePackageType':'BNDL','CFBundleShortVersionString':'0.1.0-beta.4','CFBundleVersion':'4','MinimumOSVersion':'15.0','UIDeviceFamily':[1,2],'NSPrincipalClass':'PGTModule','CCModulePrincipalClass':'PGTModule','CCSModuleIdentifier':'com.pgg.touchtrail.cc','CFBundleIconFile':'settings-icon.png','CFBundleIconFiles':['settings-icon'],'CFBundleIcons':{'CFBundlePrimaryIcon':{'CFBundleIconFiles':['settings-icon'],'UIPrerenderedIcon':True}},'CFBundleIcons~ipad':{'CFBundlePrimaryIcon':{'CFBundleIconFiles':['settings-icon'],'UIPrerenderedIcon':True}}})
plist('prefs/Info.plist',{'CFBundleDevelopmentRegion':'zh_CN','CFBundleDisplayName':'鹏の触摸轨迹','CFBundleName':'PggTouchTrailPrefs','CFBundleIdentifier':'com.pgg.touchtrail.preferences','CFBundleExecutable':'PggTouchTrailPrefs','CFBundlePackageType':'BNDL','CFBundleShortVersionString':'0.1.0-beta.4','CFBundleVersion':'4','MinimumOSVersion':'15.0','NSPrincipalClass':'PGTPrefsController','CFBundleLocalizations':['zh-Hans','en']})
plist('layout/Library/PreferenceLoader/Preferences/PggTouchTrail.plist',{'entry':{'bundle':'PggTouchTrailPrefs','cell':'PSLinkCell','detail':'PGTPrefsController','icon':'settings-icon.png','label':'鹏の触摸轨迹','isController':True}})
(r/'control').write_text('''Package: com.pgg.touchtrail
Name: 鹏の触摸轨迹
Version: 0.1.0~beta4
Architecture: iphoneos-arm64
Description: 原创触点样式、GIF 与触摸拖尾；仅用于已支持注入的越狱环境。
Maintainer: Pgg
Author: Pgg
Section: Tweaks
Depends: firmware (>= 15.0), firmware (<= 17.3.1), mobilesubstrate, preferenceloader
Conflicts: com.82flex.touchvis
''')
print('Generated package metadata')
