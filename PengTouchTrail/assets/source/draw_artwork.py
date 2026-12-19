"""Original artwork renderer for 鹏の触摸轨迹, by Pgg.
Only emits brand artwork (not native source or a package build script).
SVG paths are authored here; no reference-image pixels or third-party art are used.
"""
from pathlib import Path
import subprocess, math, sys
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
if '--styles-only' not in sys.argv:
    source=emit('brand-icon.svg',icon)
    for name,size in [('icon.png',60),('icon@2x.png',120),('icon@3x.png',180),('settings-icon.png',29),('settings-icon@2x.png',58),('settings-icon@3x.png',87)]:
        raster(source,ROOT/'icons'/name,size)
    raster(source,ROOT/'store'/'marketplace-icon-1024.png',1024)

art={
# Original vectors redrawn from described traits; never reference-video pixels.
'focus':svg('''<circle cx="128" cy="128" r="86" fill="#d9f7ff" opacity=".20"/>
<circle cx="128" cy="128" r="83" fill="none" stroke="#2584aa" stroke-width="13"/>
<circle cx="128" cy="128" r="65" fill="none" stroke="#ffffff" stroke-width="10"/>
<circle cx="128" cy="128" r="48" fill="#dcf7ff" stroke="#339bca" stroke-width="11"/>
<circle cx="128" cy="128" r="22" fill="#1683bc"/>
<circle cx="121" cy="119" r="7" fill="#fff" opacity=".9"/>'''),
'jellyfish':svg('''<g fill="none" stroke-linecap="round">
<path d="M62 137C47 166 81 181 65 209M105 148C83 174 119 195 102 225M151 147C134 179 163 184 148 222M191 135C178 165 205 182 187 206" stroke="#6873c5" stroke-width="13"/>
<path d="M62 137C47 166 81 181 65 209M151 147C134 179 163 184 148 222" stroke="#85e0f4" stroke-width="6"/>
<path d="M84 146C66 177 101 184 84 220M128 151C111 182 139 196 125 230M173 144C158 173 187 189 170 218" stroke="#b4a2ef" stroke-width="11"/>
</g>
<path d="M36 127C36 68 75 29 128 29S220 68 220 127C220 150 204 158 185 143C169 160 147 162 128 147C109 162 87 160 71 143C51 158 36 150 36 127Z" fill="url(#j)" stroke="#6c66b3" stroke-width="7"/>
<path d="M57 98C67 67 89 49 116 47" fill="none" stroke="#edfbff" stroke-width="11" opacity=".86" stroke-linecap="round"/>
<ellipse cx="94" cy="118" rx="6" ry="9" fill="#414574"/><ellipse cx="162" cy="118" rx="6" ry="9" fill="#414574"/>
<path d="M118 128Q128 139 138 128" fill="none" stroke="#54517d" stroke-width="5" stroke-linecap="round"/>
<ellipse cx="76" cy="132" rx="13" ry="7" fill="#f39fc8"/><ellipse cx="180" cy="132" rx="13" ry="7" fill="#f39fc8"/>''',defs='<linearGradient id="j" x2=".35" y2="1"><stop stop-color="#aee8ff"/><stop offset=".62" stop-color="#c5b9f4"/><stop offset="1" stop-color="#bbb2ef"/></linearGradient>'),
'tiger':svg('''<circle cx="62" cy="65" r="34" fill="#f7a33e" stroke="#80482d" stroke-width="7"/><circle cx="194" cy="65" r="34" fill="#f7a33e" stroke="#80482d" stroke-width="7"/>
<circle cx="62" cy="65" r="19" fill="#ffd4aa"/><circle cx="194" cy="65" r="19" fill="#ffd4aa"/>
<path d="M36 118C36 69 75 41 128 41S220 69 220 118V144C220 191 179 220 128 220S36 191 36 144Z" fill="#ffb34f" stroke="#80482d" stroke-width="7"/>
<path d="M111 45l5 35M145 45l-5 35M128 43v49M104 63h48M39 101l28 11M37 133l29 3M217 101l-28 11M219 133l-29 3" fill="none" stroke="#6f402a" stroke-width="10" stroke-linecap="round"/>
<path d="M77 123Q87 112 98 123M158 123Q169 112 180 123" fill="none" stroke="#543929" stroke-width="8" stroke-linecap="round"/>
<ellipse cx="96" cy="163" rx="37" ry="30" fill="#fff2d8"/><ellipse cx="160" cy="163" rx="37" ry="30" fill="#fff2d8"/>
<path d="M116 149Q128 141 140 149L128 160Z" fill="#774238"/><path d="M128 160v10m0 0q-12 11-23 0m23 0q12 11 23 0" fill="none" stroke="#774238" stroke-width="5" stroke-linecap="round"/>
<ellipse cx="65" cy="157" rx="10" ry="6" fill="#ee9575"/><ellipse cx="191" cy="157" rx="10" ry="6" fill="#ee9575"/>
<path d="M104 204Q128 213 152 204" fill="none" stroke="#fff2d8" stroke-width="10" stroke-linecap="round"/>'''),
'starlight':svg('''<path d="M128 15C139 88 166 111 241 128C166 143 140 168 128 241C115 168 89 142 15 128C89 112 114 88 128 15Z" fill="#effbff" stroke="#517898" stroke-width="6"/>
<path d="M128 36C139 96 158 115 219 128C158 141 139 160 128 220C116 160 97 141 36 128C97 115 116 96 128 36Z" fill="#82d5f7"/>
<path d="M128 64L144 112L192 128L144 144L128 193L112 144L64 128L112 112Z" fill="#268dbc"/>
<circle cx="128" cy="128" r="29" fill="#f4fdff" stroke="#ffffff" stroke-width="4"/><circle cx="128" cy="128" r="17" fill="#208bc1"/><circle cx="122" cy="121" r="5" fill="#e4fbff"/>''')}
for name,text in art.items():
    source=emit(name+'.svg',text)
    for suffix,size in [('',33),('@2x',66),('@3x',99),('-preview',256)]:
        raster(source,ROOT/'styles'/(name+suffix+'.png'),size)

if '--styles-only' not in sys.argv:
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
