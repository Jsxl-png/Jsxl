"""Original artwork renderer for 鹏の触摸轨迹, by Pgg.
Only emits brand artwork (not native source or a package build script).
SVG paths are authored here; no reference-image pixels or third-party art are used.
"""
from pathlib import Path
import subprocess, math
from PIL import Image, ImageDraw
ROOT = Path(__file__).resolve().parents[1]
for sub in ('source', 'icons', 'styles', 'store', 'gif'):
    (ROOT/sub).mkdir(parents=True, exist_ok=True)

def svg(body, size=256, defs=''):
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" viewBox="0 0 {size} {size}"><defs>{defs}</defs>{body}</svg>'
def emit(name, text):
    p=ROOT/'source'/name
    p.write_text(text, encoding='utf-8')
    return p

def raster(src, dst, size):
    subprocess.run(['rsvg-convert','-w',str(size),'-h',str(size),str(src),'-o',str(dst)],check=True)

icon=svg('''<g clip-path="url(#icon-clip)"><rect width="1024" height="1024" rx="224" fill="url(#bg)"/>
<circle cx="824" cy="155" r="310" fill="#b7a2ff" opacity=".12"/>
<circle cx="128" cy="896" r="300" fill="#2c176c" opacity=".17"/>
<path d="M184 772C348 892 686 878 837 649" fill="none" stroke="#c0b1ff" stroke-width="4" opacity=".22"/>
<path d="M244 663C154 525 336 392 456 505S464 732 625 689C744 656 786 479 693 378" fill="none" stroke="#fff" stroke-width="72" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M249 743Q303 793 369 777M290 806Q319 824 352 825" fill="none" stroke="#d8cfff" stroke-width="23" stroke-linecap="round"/>
<circle cx="693" cy="378" r="132" fill="#a7f5df" opacity=".14"/>
<circle cx="693" cy="378" r="105" fill="none" stroke="#b4ffe8" stroke-width="8" opacity=".6"/>
<circle cx="693" cy="378" r="76" fill="#a7f5df"/>
<circle cx="674" cy="359" r="15" fill="#fff" opacity=".9"/>
<circle cx="278" cy="283" r="11" fill="#cfc0ff"/>
<path d="M408 218v26m-13-13h26" stroke="#d1c4ff" stroke-width="7" stroke-linecap="round"/>
</g>''',1024,'<clipPath id="icon-clip"><rect width="1024" height="1024" rx="224"/></clipPath><linearGradient id="bg" x2="1" y2="1"><stop stop-color="#8f70ef"/><stop offset=".52" stop-color="#7152d5"/><stop offset="1" stop-color="#4b329b"/></linearGradient>')
source=emit('brand-icon.svg',icon)
for name,size in [('icon.png',60),('icon@2x.png',120),('icon@3x.png',180),('settings-icon.png',29),('settings-icon@2x.png',58),('settings-icon@3x.png',87)]:
    raster(source,ROOT/'icons'/name,size)
raster(source,ROOT/'store'/'marketplace-icon-1024.png',1024)

art={
'focus':svg('''<circle cx="128" cy="128" r="92" fill="#8a65e6" opacity=".08"/>
<circle cx="128" cy="128" r="84" stroke="#7354ce" stroke-width="8" fill="none" stroke-dasharray="350 36 80 62" transform="rotate(-65 128 128)"/>
<circle cx="128" cy="128" r="57" fill="#e9e0ff" stroke="#a69ae2" stroke-width="4"/>
<circle cx="128" cy="128" r="33" fill="#7bd9c2" stroke="#fff" stroke-width="7"/>
<circle cx="119" cy="117" r="8" fill="#fff" opacity=".8"/>
<path d="M128 24v15M128 217v15M24 128h15M217 128h15" stroke="#7354ce" stroke-width="7" stroke-linecap="round"/>
<circle cx="199" cy="69" r="9" fill="#7bd9c2"/>'''),
'jellyfish':svg('''<path d="M63 145C59 185 88 176 77 213M100 151C86 185 122 184 106 223M138 151C119 192 157 183 145 217M175 145C171 175 198 181 180 205" fill="none" stroke="#6dbfae" stroke-width="12" stroke-linecap="round"/>
<path d="M78 143C73 178 101 178 91 205M123 151C108 188 139 185 125 218M159 145C151 177 181 180 164 212" fill="none" stroke="#a58bdf" stroke-width="10" stroke-linecap="round"/>
<path d="M43 130C43 73 78 32 128 32S213 73 213 130C213 153 194 158 177 145C161 162 145 161 128 147C111 161 95 162 79 145C61 158 43 153 43 130Z" fill="url(#j)" stroke="#6f55b3" stroke-width="7"/>
<path d="M63 107C68 74 94 52 121 52" fill="none" stroke="#fff" stroke-width="10" opacity=".75" stroke-linecap="round"/>
<ellipse cx="99" cy="121" rx="5" ry="8" fill="#44356b"/><ellipse cx="157" cy="121" rx="5" ry="8" fill="#44356b"/>
<path d="M119 132Q128 141 137 132" fill="none" stroke="#44356b" stroke-width="5" stroke-linecap="round"/>
<ellipse cx="80" cy="134" rx="10" ry="5" fill="#e6a4cb"/><ellipse cx="176" cy="134" rx="10" ry="5" fill="#e6a4cb"/>
<circle cx="184" cy="69" r="9" fill="#b9fae8"/>''',defs='<linearGradient id="j" x2=".6" y2="1"><stop stop-color="#bfabea"/><stop offset="1" stop-color="#b1e6e1"/></linearGradient>'),
'tiger':svg('''<circle cx="65" cy="66" r="34" fill="#efad60" stroke="#785054" stroke-width="7"/><circle cx="191" cy="66" r="34" fill="#efad60" stroke="#785054" stroke-width="7"/>
<circle cx="65" cy="66" r="18" fill="#e8a29d"/><circle cx="191" cy="66" r="18" fill="#e8a29d"/>
<path d="M38 122C38 64 73 43 128 43S218 64 218 122V145C218 192 179 218 128 218S38 192 38 145Z" fill="#f3ba75" stroke="#785054" stroke-width="7"/>
<path d="M107 46l7 36M149 46l-7 36M128 45v47M41 101l28 11M39 134l28 3M215 101l-28 11M217 134l-28 3" fill="none" stroke="#785054" stroke-width="10" stroke-linecap="round"/>
<ellipse cx="97" cy="157" rx="37" ry="30" fill="#fff3db"/><ellipse cx="159" cy="157" rx="37" ry="30" fill="#fff3db"/>
<path d="M117 147Q128 140 139 147L128 158Z" fill="#80515e"/>
<path d="M128 158v10m0 0q-12 11-22 1m22-1q12 11 22 1" stroke="#80515e" stroke-width="5" fill="none" stroke-linecap="round"/>
<path d="M83 126q9-10 18 0M155 126q9-10 18 0" fill="none" stroke="#633e4b" stroke-width="7" stroke-linecap="round"/>
<path d="M66 174l13-2M177 172l13 2" stroke="#e5a0a0" stroke-width="8" stroke-linecap="round"/>
<path d="M103 199q25 12 50 0" fill="none" stroke="#fff3db" stroke-width="9" stroke-linecap="round"/>'''),
'starlight':svg('''<circle cx="128" cy="128" r="79" fill="#8b6ed4" opacity=".07"/>
<path d="M128 22C136 83 154 106 222 128C158 140 142 161 128 234C114 165 92 143 34 128C96 109 114 85 128 22Z" fill="#c5b2f3" stroke="#7960b8" stroke-width="6" stroke-linejoin="round"/>
<path d="M128 57L143 114L194 128L143 142L128 200L113 142L62 128L113 114Z" fill="#a1e9d4"/>
<circle cx="128" cy="128" r="24" fill="#7354ce" stroke="#fff" stroke-width="6"/>
<path d="M208 39l4 13 13 4-13 5-4 13-5-13-13-5 13-4Z" fill="#e5ba69"/>
<circle cx="42" cy="201" r="8" fill="#a1e9d4"/><circle cx="199" cy="202" r="5" fill="#aa91dc"/>''')}
for name,text in art.items():
    source=emit(name+'.svg',text)
    for suffix,size in [('',33),('@2x',66),('@3x',99),('-preview',256)]:
        raster(source,ROOT/'styles'/(name+suffix+'.png'),size)

# Original 16-frame orbit-star GIF. RGBA PNG sprite sheet preserves full alpha.
# GIF palette index zero is reserved for transparent pixels.
size=99
frames=[]
for n in range(16):
    scale=4
    frame=Image.new('RGBA',(size*scale,size*scale),(0,0,0,0))
    d=ImageDraw.Draw(frame)
    t=2*math.pi*n/16
    cx=cy=49.5*scale
    r=(20+2*math.sin(t))*scale
    points=[]
    for k in range(8):
        a=-math.pi/2+k*math.pi/4
        rr=r if k%2==0 else r*.35
        points.append((cx+math.cos(a)*rr,cy+math.sin(a)*rr))
    d.polygon(points,fill='#b8a1f2')
    d.ellipse((cx-7*scale,cy-7*scale,cx+7*scale,cy+7*scale),fill='#96e9ce')
    ox=cx+math.cos(t)*34*scale; oy=cy+math.sin(t)*34*scale
    d.ellipse((ox-4*scale,oy-4*scale,ox+4*scale,oy+4*scale),fill='#7050ca')
    frames.append(frame.resize((size,size),Image.Resampling.LANCZOS))
sheet=Image.new('RGBA',(99*16,99))
for i,frame in enumerate(frames):sheet.paste(frame,(i*99,0))
sheet.save(ROOT/'gif'/'orbit-star-spritesheet.png')
pal=[]
for frame in frames:
    p=frame.convert('RGB').quantize(colors=254)
    # shift opaque palette entries by one; reserve 0 for transparency
    old=p.getpalette()
    q=Image.new('P',p.size,0);q.putpalette([0,0,0]+old[:762]+[0]*(768-765))
    rgba=frame.load();pp=p.load();qq=q.load()
    for y in range(size):
        for x in range(size):
            qq[x,y]=pp[x,y]+1 if rgba[x,y][3]>100 else 0
    q.info['transparency']=0
    pal.append(q)
pal[0].save(ROOT/'gif'/'orbit-star.gif',save_all=True,append_images=pal[1:],duration=80,loop=0,transparency=0,disposal=2,optimize=False)
print('Rendered original icon, 4 runtime styles, and 16-frame orbit-star GIF.')
