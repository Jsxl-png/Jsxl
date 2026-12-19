"""Inventory original artwork and validate assets and local preview references."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
import hashlib,json,re,subprocess
ROOT=Path(__file__).resolve().parents[2]
A=ROOT/'assets'
subprocess.run(['python3',str(A/'source/draw_artwork.py')],check=True)
sheet=Image.new('RGB',(1200,420),'#f3f1f8');draw=ImageDraw.Draw(sheet);font=ImageFont.truetype('/usr/share/fonts/dejavu/DejaVuSans.ttf',20)
logo=Image.open(A/'store/marketplace-icon-1024.png').resize((260,260));sheet.paste(logo,(40,70),logo)
for i,name in enumerate(('focus','jellyfish','tiger','starlight')):
 x=340+i*210;draw.rounded_rectangle((x,70,x+185,330),radius=24,fill='white');im=Image.open(A/'styles'/f'{name}-preview.png').resize((150,150));sheet.paste(im,(x+17,95),im);draw.text((x+20,270),name,font=font,fill='#7b6990')
draw.text((40,365),'Original artwork / Pgg / 60pt icon + 33pt runtime touch styles',font=font,fill='#8e7aa6');sheet.save(A/'store/original-artwork-sheet.png')
entries=[]
for path in sorted(A.rglob('*')):
 if not path.is_file() or path.name=='manifest.json':continue
 rel=path.relative_to(ROOT).as_posix();ext=path.suffix.lower();e={'path':rel,'bytes':path.stat().st_size,'sha256':hashlib.sha256(path.read_bytes()).hexdigest(),'origin':'Original project artwork or original authoring source; no third-party screenshot pixels','authorCredit':'Pgg'}
 if ext in ('.png','.gif'):
  with Image.open(path) as im:
   im.verify()
  with Image.open(path) as im:
   e.update(width=im.width,height=im.height,mode=im.mode)
   if ext=='.gif':e.update(frames=im.n_frames,frameDurationMs=im.info.get('duration'),loop=im.info.get('loop'),transparency='indexed')
   else:e['alphaExtrema']=list(im.getchannel('A').getextrema()) if im.mode=='RGBA' else None
 if '/styles/' in rel:e.update(runtime=not '-preview' in path.name,pointSize=33,scale=3 if '@3x' in path.name else 2 if '@2x' in path.name else 1 if '-preview' not in path.name else None,anchor=[0.5,0.5],tint='preserve original colors; per-pointer color belongs to outline and trail')
 if '/icons/' in rel:e.update(pointSize=29 if 'settings-' in path.name else 60,scale=3 if '@3x' in path.name else 2 if '@2x' in path.name else 1)
 entries.append(e)
manifest={'schemaVersion':1,'displayName':'鹏の触摸轨迹','author':'Pgg','target':{'minimumIOS':'15.0','maximumIOS':'17.3.1','devices':['iPhone','iPad'],'architectures':['arm64','arm64e'],'verification':'Target only; not a claim that all devices or jailbreaks have been tested'},'license':'docs/LICENSE-assets.md','visualReference':'User-provided video guides broad appearance only; all bundled styles and trails are original drawings, not pixel copies or included third-party GIFs.','defaults':{'style':'focus','sizePt':33,'gifSpeed':0.8,'position':'center','trailSeconds':0.35,'lineWidthPt':3.5,'opacity':0.35,'color':'theme','multiColor':False,'materialOpacity':1,'hideTouchCircle':False},'runtimeStyles':{n:f'assets/styles/{n}.png' for n in ('focus','jellyfish','tiger','starlight')},'gifSprite':{'path':'assets/gif/orbit-star-spritesheet.png','frameWidth':99,'frameHeight':99,'frameCount':16,'frameDurationMs':80,'layout':'horizontal-left-to-right'},'assets':entries}
(A/'manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n')
missing=[];references=[]
for p in (ROOT/'preview').glob('*.html'):
 for ref in re.findall(r'(?:src|href)="([^"]+)"',p.read_text()):
  if ref.startswith(('#','http:','https:','data:')):continue
  target=(p.parent/ref.split('#')[0]).resolve();references.append(ref)
  if not target.exists():missing.append({'html':p.name,'reference':ref})
assert not missing,missing
for p in (ROOT/'preview').glob('*.js'):subprocess.run(['node','--check',str(p)],check=True)
print(json.dumps({'assetEntries':len(entries),'localReferencesChecked':len(references),'missingReferences':missing,'jsSyntax':'PASS','pngGifIntegrity':'PASS','manifest':'assets/manifest.json'},ensure_ascii=False))
