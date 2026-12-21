#!/usr/bin/env python3
"""Read a DEB without executing scripts or extracting untrusted paths."""
import argparse,gzip,hashlib,io,json,lzma,pathlib,plistlib,struct,tarfile

def require(ok,why):
    if not ok: raise ValueError(why)

def ar_members(data):
    require(data[:8]==b'!<arch>\n','not ar/DEB')
    offset=8; result={}
    while offset<len(data):
        head=data[offset:offset+60];require(len(head)==60 and head[58:60]==b'`\n','bad ar header')
        name=head[:16].decode().strip().rstrip('/');size=int(head[48:58]);start=offset+60
        require(name not in result and start+size<=len(data),'duplicate/truncated ar member')
        result[name]=data[start:start+size];offset=start+size+(size%2)
    return result

def tar_members(blob):
    with tarfile.open(fileobj=io.BytesIO(blob),mode='r:*') as archive:
        result={}
        for m in archive:
            name=m.name
            while name.startswith('./'):name=name[2:]
            if name in ('','.'):continue
            require(not name.startswith('/') and '..' not in pathlib.PurePosixPath(name).parts,'unsafe tar path')
            require(not m.issym() and not m.islnk() and not m.isdev(),'unexpected link/device')
            require(m.uid==0 and m.gid==0,'wrong file ownership')
            require(not (m.mode&0o022),'group/world writable file')
            if m.isdir():continue
            require(m.isfile() and name not in result,'invalid/duplicate tar entry')
            require(m.size<=20_000_000,'unexpected oversized file')
            result[name]=archive.extractfile(m).read()
        return result

def machos(data):
    magic=data[:4]
    if magic in (b'\xca\xfe\xba\xbe',b'\xca\xfe\xba\xbf'):
        count=struct.unpack_from('>I',data,4)[0];require(0<count<=4,'bad fat count')
        wide=magic[-1]==0xbf;stride=32 if wide else 20;result=[];ranges=[]
        for n in range(count):
            off=8+n*stride;cpu,sub=struct.unpack_from('>II',data,off)
            start,size=struct.unpack_from('>QQ' if wide else '>II',data,off+8)
            require(start>=8+count*stride and size>32 and start+size<=len(data),'bad fat slice bounds')
            require(all(start+size<=x or start>=y for x,y in ranges),'overlapping slices');ranges.append((start,start+size))
            info=thin(data[start:start+size]);require(info['cpu']==cpu and info['subtype']==sub,'fat/thin architecture mismatch');result.append(info)
        return result
    return [thin(data)]

def thin(data):
    require(data[:4]==b'\xcf\xfa\xed\xfe','not 64-bit little-endian Mach-O')
    _,cpu,sub,kind,ncmd,sizecmd,_,_=struct.unpack_from('<8I',data)
    require(kind in (6,8),'not dylib/bundle')
    require(32+sizecmd<=len(data) and ncmd<=1000,'bad command region')
    off=32;versions=[];signature=False;loads=[]
    for _ in range(ncmd):
        require(off+8<=32+sizecmd,'bad load command offset');cmd,size=struct.unpack_from('<II',data,off)
        require(size>=8 and off+size<=32+sizecmd,'bad load command size')
        if cmd==0x32:
            platform,version=struct.unpack_from('<II',data,off+8);require(platform==2,'not iOS device');versions.append(version)
        if cmd==0x25:versions.append(struct.unpack_from('<I',data,off+8)[0])
        if cmd==0x1d:
            start,length=struct.unpack_from('<II',data,off+8);require(length>0 and start+length<=len(data),'invalid code signature blob');signature=True
        if cmd in (0xc,0x80000018,0x8000001f):
            loc=struct.unpack_from('<I',data,off+8)[0];require(loc<size,'bad dylib name offset')
            name=data[off+loc:off+size].split(b'\0',1)[0].decode();require(not any(x in name for x in ('/Users/','/opt/','/tmp/','/root/')),'build-machine dependency');loads.append(name)
        off+=size
    require(off==32+sizecmd and versions and max(versions)<=0x0f0000,'minimum iOS exceeds 15.0 or missing')
    require(signature,'missing code signature (does not verify trust)')
    return {'cpu':cpu,'subtype':sub,'filetype':kind,'minimum_versions':versions,'signed_blob_present':signature,'dependencies':loads}

def check(path,scheme):
    data=path.read_bytes();ar=ar_members(data);require(ar.get('debian-binary')==b'2.0\n','bad Debian version')
    controlnames=[x for x in ar if x.startswith('control.tar')];datanames=[x for x in ar if x.startswith('data.tar')]
    require(len(controlnames)==1 and len(datanames)==1,'missing control/data tar')
    ctl=tar_members(ar[controlnames[0]]);files=tar_members(ar[datanames[0]])
    fields={line.split(':',1)[0]:line.split(':',1)[1].strip() for line in ctl['control'].decode().splitlines() if ':' in line and not line.startswith(' ')}
    require(fields.get('Package')=='com.pgg.touchtrail' and fields.get('Version')=='0.1.0~beta4','wrong package/version')
    require(fields.get('Architecture')=={'rootless':'iphoneos-arm64','roothide':'iphoneos-arm64e'}[scheme],'wrong scheme architecture')
    require(fields.get('Author')=='Pgg' and fields.get('Name')=='鹏の触摸轨迹','wrong branding')
    prefix='var/jb/' if scheme=='rootless' else ''
    binaries=['Library/MobileSubstrate/DynamicLibraries/PggTouchTrail.dylib','Library/PreferenceBundles/PggTouchTrailPrefs.bundle/PggTouchTrailPrefs','Library/ControlCenter/Bundles/PggTouchTrailCC.bundle/PggTouchTrailCC']
    results={}
    for name in binaries:
        name=prefix+name;require(name in files,'missing binary: '+name);slices=machos(files[name])
        require({(x['cpu'],x['subtype']&0xffffff) for x in slices}=={(0x100000c,0),(0x100000c,2)} and len(slices)==2,'missing/duplicate arm64/e slice')
        results[name]=slices
    entry=plistlib.loads(files[prefix+'Library/PreferenceLoader/Preferences/PggTouchTrail.plist'])['entry']
    require(entry.get('detail')=='PGTPrefsController' and entry.get('label')=='鹏の触摸轨迹','bad settings route')
    filtr=plistlib.loads(files[prefix+'Library/MobileSubstrate/DynamicLibraries/PggTouchTrail.plist'])
    require(filtr=={'Filter':{'Bundles':['com.apple.springboard']}},'scope wider than SpringBoard')
    require(entry.get('bundle')=='PggTouchTrailPrefs','bad settings bundle')
    root=pathlib.Path(__file__).resolve().parents[1]
    prefsbase=prefix+'Library/PreferenceBundles/PggTouchTrailPrefs.bundle/'
    ccbase=prefix+'Library/ControlCenter/Bundles/PggTouchTrailCC.bundle/'
    assetbase=prefix+'Library/Application Support/PggTouchTrail.bundle/'
    for base,principal,executable in ((prefsbase,'PGTPrefsController','PggTouchTrailPrefs'),(ccbase,'PGTModule','PggTouchTrailCC')):
        require(base+'Info.plist' in files,'missing bundle Info.plist')
        info=plistlib.loads(files[base+'Info.plist'])
        require(info.get('NSPrincipalClass')==principal and info.get('CFBundleExecutable')==executable,'wrong bundle principal/executable')
        require(info.get('MinimumOSVersion')=='15.0' and info.get('CFBundleVersion')=='4' and info.get('CFBundleShortVersionString')=='0.1.0-beta.4','wrong bundle version/minimum')
    cc=plistlib.loads(files[ccbase+'Info.plist'])
    require(cc.get('CCSModuleSize')=={'Portrait':{'Width':1,'Height':1},'Landscape':{'Width':1,'Height':1}},'missing CC one-cell size')
    require(cc.get('CFBundleIconFile')=='settings-icon.png' and cc.get('CFBundleIconFiles')==['settings-icon'],'wrong Control Center Settings-list icon route')
    require(assetbase+'Info.plist' in files,'missing runtime assets bundle identity')
    asset_info=plistlib.loads(files[assetbase+'Info.plist'])
    require(asset_info.get('CFBundleIdentifier')=='com.pgg.touchtrail.assets' and asset_info.get('CFBundleShortVersionString')=='0.1.0-beta.4' and asset_info.get('CFBundleVersion')=='4','wrong runtime assets version')
    for scale,extent in (('',29),('@2x',58),('@3x',87)):
        name='settings-icon'+scale+'.png'; raw=files.get(ccbase+name,b'')
        require(raw==(root/'assets/icons'/name).read_bytes(),'missing or altered Control Center brand icon '+name)
        require(raw[:8]==b'\x89PNG\r\n\x1a\n' and struct.unpack_from('>II',raw,16)==(extent,extent),'wrong Control Center icon dimensions '+name)
    verified_resources=[]
    for folder in ('styles','icons','gif'):
        for src in sorted((root/'assets'/folder).iterdir()):
            if not src.is_file():continue
            rel=folder+'/'+src.name
            for base in (assetbase,prefsbase):
                require(files.get(base+rel)==src.read_bytes(),'missing or altered resource '+base+rel)
                verified_resources.append(base+rel)
    require(entry.get('icon')=='settings-icon.png','oversized or wrong PreferenceLoader icon route')
    for scale,extent in (('',29),('@2x',58),('@3x',87)):
        name='settings-icon'+scale+'.png'; raw=files.get(prefsbase+name,b'')
        require(raw==(root/'assets/icons'/name).read_bytes(),'standard Settings icon missing/altered '+name)
        require(raw[:8]==b'\x89PNG\r\n\x1a\n' and struct.unpack_from('>II',raw,16)==(extent,extent),'wrong Settings icon dimensions '+name)
    licensepath=prefix+'usr/share/doc/com.pgg.touchtrail/Touch-Viz-MIT.txt'
    require(files.get(licensepath)==(root/'licenses/Touch-Viz-MIT.txt').read_bytes(),'missing or altered upstream license')
    require(all(x.startswith(prefix) for x in files),'unprefixed rootless payload')
    require(not any('var/jb/var/jb/' in x or 'PggTouchTrail.bundle/assets/styles/' in x for x in files),'duplicate prefix or stale style layout')
    return {'status':'passed','scheme':scheme,'sha256':hashlib.sha256(data).hexdigest(),'size':len(data),'files':len(files),'resources_verified':len(verified_resources),'binaries':results,'level':'static archive/Mach-O/resource checks; not device compatibility or signature-trust validation'}

if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('deb',type=pathlib.Path);p.add_argument('--scheme',required=True,choices=['rootless','roothide']);p.add_argument('--output',type=pathlib.Path);a=p.parse_args()
    result=check(a.deb,a.scheme);text=json.dumps(result,indent=2,ensure_ascii=False)+'\n'
    if a.output:a.output.write_text(text)
    print(text)
