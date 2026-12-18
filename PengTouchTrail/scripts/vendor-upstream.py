#!/usr/bin/env python3
"""Copy only reviewed upstream text; record immutable Git blob provenance."""
import hashlib,json,pathlib,shutil
base=pathlib.Path(__file__).resolve().parents[2]
repo=base/'repo'
tree=json.loads((base/'UPSTREAM-TREE.json').read_text())['tree']
entries={x['path']:x for x in tree if x['type']=='blob'}
paths=['LICENSE','TouchViz.xm','LNTouchVisualizer/Private/LNTouchVisualizerWindow.m','LNTouchVisualizer/Private/LNOverlayVisualizerWindow.m']
manifest=[]
for name in paths:
    src=base/'upstream'/name
    data=src.read_bytes()
    blob=hashlib.sha1(b'blob '+str(len(data)).encode()+b'\0'+data).hexdigest()
    if blob!=entries[name]['sha']: raise SystemExit('upstream blob mismatch: '+name)
    dest=repo/'vendor'/'Touch-Viz'/name
    dest.parent.mkdir(parents=True,exist_ok=True)
    shutil.copyfile(src,dest)
    manifest.append({'path':name,'git_blob_sha1':blob,'sha256':hashlib.sha256(data).hexdigest(),'size':len(data)})
(repo/'licenses').mkdir(exist_ok=True)
shutil.copyfile(base/'upstream'/'LICENSE',repo/'licenses'/'Touch-Viz-MIT.txt')
(repo/'vendor'/'Touch-Viz'/'PROVENANCE.json').write_text(json.dumps({'repository':'https://github.com/owngoal-dev/Touch-Viz','commit':'1b536314d4b10fbb7949f0a532671c6c0c98a29e','note':'Selected reference text only, not a full checkout; original file headers preserved. These files are not compiled.','files':manifest},indent=2)+'\n')
print('Verified and vendored',len(manifest),'official blobs')
