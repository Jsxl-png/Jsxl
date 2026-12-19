#!/usr/bin/env python3
"""Compile real iOS MH_OBJECTs; never claim this is a linked/installed package."""
import argparse,hashlib,json,os,pathlib,shutil,struct,subprocess,sys,time
p=argparse.ArgumentParser();p.add_argument('--sdk',default='/root/ic011-sdk');p.add_argument('--out',default=None);a=p.parse_args()
r=pathlib.Path(__file__).resolve().parents[1]
out=pathlib.Path(a.out) if a.out else r.parent/('compile-'+time.strftime('%Y%m%d-%H%M%S'))
out.mkdir(parents=True,exist_ok=False)
clang=shutil.which('clang-16') or shutil.which('clang')
if not clang or not (pathlib.Path(a.sdk)/'System/Library/Frameworks/UIKit.framework/Headers/UIKit.h').is_file():sys.exit('Missing clang/iOS SDK; no compilation performed')
sources=sorted(x for d in ('shared','runtime','prefs','cc') for x in (r/d).glob('*.m'))
if not sources:sys.exit('No sources')
inputs=sorted(sources+[x for d in ('shared','runtime','prefs','cc') for x in (r/d).glob('*.h')])
before={str(x.relative_to(r)):hashlib.sha256(x.read_bytes()).hexdigest() for x in inputs}
results=[]
for arch in ('arm64','arm64e'):
    for src in sources:
        rel=str(src.relative_to(r));stem=rel.replace('/','_')[:-2]+'-'+arch
        obj=out/(stem+'.o');log=out/(stem+'.log')
        cmd=[clang,'-target',arch+'-apple-ios15.0','-isysroot',a.sdk,'-fobjc-arc','-fblocks','-Wall','-Wextra','-Werror','-Wstrict-prototypes','-Werror=unguarded-availability','-O2','-Wno-deprecated-declarations','-I'+str(r/'shared'),'-I'+str(r/'runtime'),'-c',str(src),'-o',str(obj)]
        t=time.monotonic()
        try:
            proc=subprocess.run(cmd,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=240)
            output=proc.stdout;rc=proc.returncode
        except subprocess.TimeoutExpired as exc:
            output=(exc.stdout or b'')+b'\nCOMPILE TIMEOUT\n';rc=124
        log.write_bytes(output)
        header=None
        if rc==0:
            data=obj.read_bytes();magic,cpu,subtype,filetype=struct.unpack_from('<IIII',data)
            header={'magic':hex(magic),'cpu':cpu,'subtype':subtype,'filetype':filetype}
            expected=0 if arch=='arm64' else 2
            if magic!=0xfeedfacf or cpu!=0x100000c or subtype&0xffffff!=expected or filetype!=1:rc=125
        results.append({'source':rel,'arch':arch,'returncode':rc,'seconds':round(time.monotonic()-t,3),'object':obj.name if obj.exists() else None,'macho':header,'log':log.name,'log_sha256':hashlib.sha256(output).hexdigest(),'object_sha256':hashlib.sha256(obj.read_bytes()).hexdigest() if obj.exists() else None})
        print(arch,rel,'PASS' if rc==0 else 'FAIL',flush=True)
after={str(x.relative_to(r)):hashlib.sha256(x.read_bytes()).hexdigest() for x in inputs}
passed=all(x['returncode']==0 for x in results) and before==after
report={'status':'passed' if passed else 'failed','level':'strict iOS dual-architecture object compilation only; no link/sign/install/device result','sdk':a.sdk,'compiler':clang,'source_hashes':before,'source_stable':before==after,'results':results}
(out/'summary.json').write_text(json.dumps(report,indent=2)+'\n')
print(out/'summary.json');sys.exit(0 if passed else 1)
