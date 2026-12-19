#!/usr/bin/env python3
"""Full archive parser regressions with synthetic Mach-O headers, NOT real DEBs."""
import importlib.util,io,pathlib,plistlib,struct,tarfile,tempfile,unittest
r=pathlib.Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location('checker',r/'scripts/check-package.py');c=importlib.util.module_from_spec(spec);spec.loader.exec_module(c)

def thin(sub):
    cmd=struct.pack('<6I',0x32,24,2,0xf0000,0x100000,0)+struct.pack('<4I',0x1d,16,72,4)
    return struct.pack('<8I',0xfeedfacf,0x100000c,sub,6,2,len(cmd),0,0)+cmd+b'fake'
def fat():
    a,b=thin(0),thin(2);return b'\xca\xfe\xba\xbe'+struct.pack('>I',2)+struct.pack('>5I',0x100000c,0,48,len(a),0)+struct.pack('>5I',0x100000c,2,48+len(a),len(b),0)+a+b

def archive(files):
    b=io.BytesIO()
    with tarfile.open(fileobj=b,mode='w:gz') as t:
        for name,data in sorted(files.items()):
            m=tarfile.TarInfo(name);m.size=len(data);m.mode=0o644;m.uid=m.gid=0;t.addfile(m,io.BytesIO(data))
    return b.getvalue()
def ar(files):
    out=b'!<arch>\n'
    for name,data in files.items():
        h=(name+'/').ljust(16)+'0'.ljust(12)+'0'.ljust(6)+'0'.ljust(6)+'100644'.ljust(8)+str(len(data)).ljust(10)+'`\n'
        out+=h.encode()+data+(b'\n' if len(data)%2 else b'')
    return out

def fixture(scheme='rootless'):
    prefix='var/jb/' if scheme=='rootless' else '';p={};payload=fat()
    for name in ('Library/MobileSubstrate/DynamicLibraries/PggTouchTrail.dylib','Library/PreferenceBundles/PggTouchTrailPrefs.bundle/PggTouchTrailPrefs','Library/ControlCenter/Bundles/PggTouchTrailCC.bundle/PggTouchTrailCC'):p[prefix+name]=payload
    mapping={'PggTouchTrail.plist':'Library/MobileSubstrate/DynamicLibraries/PggTouchTrail.plist','layout/Library/PreferenceLoader/Preferences/PggTouchTrail.plist':'Library/PreferenceLoader/Preferences/PggTouchTrail.plist','prefs/Info.plist':'Library/PreferenceBundles/PggTouchTrailPrefs.bundle/Info.plist','cc/Info.plist':'Library/ControlCenter/Bundles/PggTouchTrailCC.bundle/Info.plist','resources/RuntimeBundle-Info.plist':'Library/Application Support/PggTouchTrail.bundle/Info.plist','licenses/Touch-Viz-MIT.txt':'usr/share/doc/com.pgg.touchtrail/Touch-Viz-MIT.txt'}
    for src,dest in mapping.items():p[prefix+dest]=(r/src).read_bytes()
    for scale in ('','@2x','@3x'):
        name='settings-icon'+scale+'.png';source=(r/'assets/icons'/name).read_bytes()
        p[prefix+'Library/PreferenceBundles/PggTouchTrailPrefs.bundle/'+name]=source
        p[prefix+'Library/ControlCenter/Bundles/PggTouchTrailCC.bundle/'+name]=source
    for folder in ('styles','icons','gif'):
        for src in (r/'assets'/folder).iterdir():
            if src.is_file():
                for base in ('Library/Application Support/PggTouchTrail.bundle/','Library/PreferenceBundles/PggTouchTrailPrefs.bundle/'):p[prefix+base+folder+'/'+src.name]=src.read_bytes()
    control=(r/'control').read_bytes().replace(b'Architecture: iphoneos-arm64\n',('Architecture: '+('iphoneos-arm64' if scheme=='rootless' else 'iphoneos-arm64e')+'\n').encode())
    return p,control

class ResourceArchiveChecks(unittest.TestCase):
    def runfixture(self,payload,control,scheme='rootless'):
        data=ar({'debian-binary':b'2.0\n','control.tar.gz':archive({'control':control}),'data.tar.gz':archive(payload)})
        with tempfile.TemporaryDirectory() as d:
            path=pathlib.Path(d)/'synthetic.deb';path.write_bytes(data);return c.check(path,scheme)
    def test_oversized_settings_icon_route(self):
        p,ctl=fixture();key='var/jb/Library/PreferenceLoader/Preferences/PggTouchTrail.plist';info=plistlib.loads(p[key]);info['entry']['icon']='icon.png';p[key]=plistlib.dumps(info)
        with self.assertRaises(ValueError):self.runfixture(p,ctl)
    def test_missing_retina_settings_icon(self):
        p,ctl=fixture();p.pop('var/jb/Library/PreferenceBundles/PggTouchTrailPrefs.bundle/settings-icon@3x.png')
        with self.assertRaises(ValueError):self.runfixture(p,ctl)
    def test_missing_control_center_brand_icon(self):
        p,ctl=fixture();p.pop('var/jb/Library/ControlCenter/Bundles/PggTouchTrailCC.bundle/settings-icon@3x.png')
        with self.assertRaises(ValueError):self.runfixture(p,ctl)
    def test_altered_control_center_brand_icon(self):
        p,ctl=fixture();p['var/jb/Library/ControlCenter/Bundles/PggTouchTrailCC.bundle/settings-icon.png']=b'wrong icon'
        with self.assertRaises(ValueError):self.runfixture(p,ctl)
    def test_wrong_control_center_list_icon_route(self):
        p,ctl=fixture();key='var/jb/Library/ControlCenter/Bundles/PggTouchTrailCC.bundle/Info.plist';info=plistlib.loads(p[key]);info['CFBundleIconFile']='other.png';p[key]=plistlib.dumps(info)
        with self.assertRaises(ValueError):self.runfixture(p,ctl)
    def test_missing_runtime_bundle_identity(self):
        p,ctl=fixture();p.pop('var/jb/Library/Application Support/PggTouchTrail.bundle/Info.plist')
        with self.assertRaises(ValueError):self.runfixture(p,ctl)
    def test_oversized_flattened_settings_icon(self):
        p,ctl=fixture();p['var/jb/Library/PreferenceBundles/PggTouchTrailPrefs.bundle/settings-icon.png']=(r/'assets/icons/icon.png').read_bytes()
        with self.assertRaises(ValueError):self.runfixture(p,ctl)
    def test_rootless_fixture_structure(self):self.assertEqual(self.runfixture(*fixture())['status'],'passed')
    def test_roothide_fixture_structure(self):self.assertEqual(self.runfixture(*fixture('roothide'),scheme='roothide')['status'],'passed')
    def test_missing_style(self):
        p,ctl=fixture();p.pop('var/jb/Library/Application Support/PggTouchTrail.bundle/styles/tiger.png')
        with self.assertRaises(ValueError):self.runfixture(p,ctl)
    def test_altered_style(self):
        p,ctl=fixture();p['var/jb/Library/Application Support/PggTouchTrail.bundle/styles/tiger.png']=b'bad'
        with self.assertRaises(ValueError):self.runfixture(p,ctl)
    def test_missing_prefs_info(self):
        p,ctl=fixture();p.pop('var/jb/Library/PreferenceBundles/PggTouchTrailPrefs.bundle/Info.plist')
        with self.assertRaises(ValueError):self.runfixture(p,ctl)
    def test_wrong_class(self):
        p,ctl=fixture();key='var/jb/Library/ControlCenter/Bundles/PggTouchTrailCC.bundle/Info.plist';info=plistlib.loads(p[key]);info['NSPrincipalClass']='NoSuchClass';p[key]=plistlib.dumps(info)
        with self.assertRaises(ValueError):self.runfixture(p,ctl)
    def test_double_prefix(self):
        p,ctl=fixture();p['var/jb/var/jb/unexpected']=b'bad'
        with self.assertRaises(ValueError):self.runfixture(p,ctl)
    def test_wider_filter(self):
        p,ctl=fixture();p['var/jb/Library/MobileSubstrate/DynamicLibraries/PggTouchTrail.plist']=plistlib.dumps({'Filter':{'Bundles':['com.apple.UIKit']}})
        with self.assertRaises(ValueError):self.runfixture(p,ctl)
    def test_unsigned_wrong_scheme(self):
        with self.assertRaises(ValueError):self.runfixture(*fixture(),scheme='roothide')
if __name__=='__main__':unittest.main(verbosity=2)
