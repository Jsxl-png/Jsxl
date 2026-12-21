#!/usr/bin/env python3
"""Beta3 portable production-policy execution and renderer source-wiring checks.
Not UIKit raster output, image decoder execution, or on-device equivalence tests.
"""
from pathlib import Path
import hashlib,json,re,shutil,subprocess,tempfile,unittest
R=Path(__file__).resolve().parents[1]
def source(path): return (R/path).read_text()
def function(text,name):
    start=text.index(name+'('); start=text.index('{',start); depth=1; end=start+1
    while depth:
        depth += (text[end]=='{')-(text[end]=='}'); end+=1
    return text[start+1:end-1]
class Beta3Rendering(unittest.TestCase):
    def test_production_boundaries_and_zero_O0_O2(self):
        compiler=shutil.which('cc'); self.assertIsNotNone(compiler)
        code=r'''
#include "shared/PGTMediaRules.h"
#include "shared/PGTVisualRules.h"
#include <stdio.h>
#define CHECK(x) do { if (!(x)) { printf("failed line %d\n",__LINE__); return 1; } } while(0)
int main(void) {
 CHECK(PGTMediaByteLimit==31457280ULL);
 CHECK(!PGTMediaByteCountValid(0)); CHECK(PGTMediaByteCountValid(1));
 CHECK(PGTMediaByteCountValid(8ULL*1024*1024+1));
 CHECK(PGTMediaByteCountValid(PGTMediaByteLimit-1)); CHECK(PGTMediaByteCountValid(PGTMediaByteLimit));
 CHECK(!PGTMediaByteCountValid(PGTMediaByteLimit+1)); CHECK(!PGTMediaByteCountValid(UINT64_MAX));
 CHECK(PGTMaterialExtentValid(512,512,1,false)); CHECK(!PGTMaterialExtentValid(513,10,1,false));
 CHECK(PGTMaterialExtentValid(100,100,120,true)); CHECK(!PGTMaterialExtentValid(100,100,121,true));
 CHECK(PGTMaterialExtentValid(500,200,120,true)); CHECK(!PGTMaterialExtentValid(501,200,120,true));
 CHECK(!PGTMaterialExtentValid(UINT64_MAX,UINT64_MAX,UINT64_MAX,true));
 CHECK(PGTVisualMaximumSamples==128); CHECK(PGTVisualMaximumParticles==12);
 CHECK(!PGTVisualTailVisible(0)); CHECK(!PGTVisualTailVisible(NAN)); CHECK(PGTVisualTailVisible(.00001));
 CHECK(!PGTVisualExtraRingVisible(true,1)); CHECK(PGTVisualExtraRingVisible(false,1));
 CHECK(!PGTVisualExtraRingVisible(false,0)); CHECK(!PGTVisualExtraRingVisible(false,NAN));
 CHECK(PGTVisualAge(10,10,.35)==1); CHECK(PGTVisualAge(10,11,.35)==0);
 CHECK(PGTVisualAge(10,10.25,.5)==.5); CHECK(PGTVisualAge(10,10.25,1)==.75);
 CHECK(PGTVisualAge(10,10.25,0)==0); CHECK(PGTVisualAge(NAN,10,.35)==0);
 puts("production byte/fade/ring/extent boundary checks passed"); return 0;
}'''
        with tempfile.TemporaryDirectory() as d:
            src=Path(d)/'p.c';src.write_text(code)
            for opt in ('-O0','-O2'):
                out=Path(d)/('policy'+opt)
                subprocess.run([compiler,opt,'-Wall','-Wextra','-Werror','-I'+str(R),str(src),'-lm','-o',str(out)],check=True,capture_output=True)
                self.assertIn('checks passed',subprocess.check_output([str(out)],text=True))
    def test_hide_flag_bool_default_and_snapshot(self):
        for path in ('shared/PGTConfig.m','prefs/PGTPrefsSupport.m'):
            s=source(path)
            self.assertRegex(s,r'@"HideTouchCircle":@NO')
            self.assertRegex(s,r'@\[.*@"HideTouchCircle".*\] containsObject:key')
        keys=re.findall(r'@"([A-Za-z]+)"',function(source('prefs/PGTPrefsSupport.m'),'PGTStyleKeys'))
        self.assertEqual(len(keys),13);self.assertIn('HideTouchCircle',keys)
        core=set(keys)-{'MaterialOpacity','HideTouchCircle'}
        def compatible(k):return core<=k and k<=set(keys)
        for missing in (set(),{'MaterialOpacity'},{'HideTouchCircle'},{'MaterialOpacity','HideTouchCircle'}):
            self.assertTrue(compatible(set(keys)-missing))
        for missing in core:self.assertFalse(compatible(set(keys)-{missing}))
        self.assertFalse(compatible(set(keys)|{'Enabled'}));self.assertFalse(compatible(set()))
        s=source('prefs/PGTPrefsSupport.m')
        self.assertIn('if (!snapshot[key] && !optional) return NO;',s)
        self.assertIn('![self valid:snapshot[k] key:k]',s)
        self.assertIn('for (NSString *key in PGTStyleKeys()) result[key] = [self value:key]',s)
    def test_hide_only_reaches_extra_ring(self):
        h=source('shared/PGTVisualRenderer.h')
        ring=function(h,'PGTDrawExtraTouchRing');self.assertIn('PGTVisualExtraRingVisible(hideTouchCircle,alpha)',ring)
        for name in ('PGTDrawVisualTrail','PGTDrawVisualArtwork','PGTVisualArtwork','PGTVisualColor'):
            self.assertNotIn('hideTouchCircle',function(h,name));self.assertNotIn('HideTouchCircle',function(h,name))
        for path in ('runtime/PGTOverlay.m','prefs/PGTPrefsSupport.m'):
            s=source(path);draw=s[s.index('- (void)drawRect:'):]
            flagged=[line for line in draw.splitlines() if 'HideTouchCircle' in line]
            self.assertEqual(len(flagged),1);self.assertIn('PGTDrawExtraTouchRing(',flagged[0])
    def test_shared_renderer_zero_and_bounded_wiring(self):
        h=source('shared/PGTVisualRenderer.h');trail=function(h,'PGTDrawVisualTrail')
        self.assertIn('!PGTVisualTailVisible(opacity)',trail)
        self.assertLess(trail.index('!PGTVisualTailVisible(opacity)'),trail.index('CGContextSaveGState'))
        self.assertIn('count=MIN(count,(NSUInteger)PGTVisualMaximumSamples)',trail)
        self.assertIn('particles<PGTVisualMaximumParticles',trail)
        self.assertIn('PGTVisualAge(',trail);self.assertIn('CGContextAddQuadCurveToPoint',trail)
        self.assertNotIn('MaterialOpacity',trail);self.assertIn('alpha<=0',function(h,'PGTDrawVisualArtwork'))
        self.assertIn('size*.5+14',function(h,'PGTDrawVisualArtwork'))
        self.assertIn('MAX(image.size.width,image.size.height)',function(h,'PGTDrawVisualArtwork'))
        for path in ('runtime/PGTOverlay.m','prefs/PGTPrefsSupport.m'):
            s=source(path)
            for call in ('PGTDrawVisualTrail(','PGTDrawExtraTouchRing(','PGTDrawVisualArtwork(','PGTVisualArtwork(','PGTVisualColor('):self.assertIn(call,s)
        overlay=source('runtime/PGTOverlay.m');draw=overlay[overlay.index('- (void)drawRect:'):]
        self.assertLess(draw.index('!self.permissionCheck()'),draw.index('PGTDrawVisualTrail'))
        self.assertNotIn('Vector focus fallback',draw)
        preview=source('prefs/PGTPrefsSupport.m');preview=preview[preview.index('@implementation PGTPreviewView'):]
        self.assertNotIn(' : 42',preview);self.assertNotIn('last.x-13',preview)
        self.assertIn('points.count > PGTVisualMaximumSamples',preview)
    def test_import_runtime_share_actual_byte_cap_and_safety(self):
        for path in ('prefs/PGTPrefsSupport.m','runtime/PGTGIF.m'):
            s=source(path);self.assertIn('PGTMediaByteCountValid',s);self.assertIn('> PGTMediaByteLimit',s)
            self.assertNotIn('8 MiB',s);self.assertNotIn('8 * 1024 * 1024',s)
            for guard in ('O_NOFOLLOW','O_NONBLOCK','O_CLOEXEC','S_ISREG','fstat','st_mtimespec','st_ctimespec','PGTMaterialExtentValid'):self.assertIn(guard,s)
        still=source('prefs/PGTPrefsSupport.m')
        self.assertNotIn('Recover unlisted media',still)
        self.assertIn('扫描已有素材',still);self.assertIn('Scan existing media',still)
        self.assertIn('Unlisted files are not deleted directly.',still)
        self.assertIn('width * height <= 12000000',still);self.assertIn('kCGImageSourceThumbnailMaxPixelSize:@512',still)
    def test_embedded_original_artwork_bytes_and_mapping(self):
        import sys
        subprocess.run([sys.executable,str(R/'scripts/generate-builtin-artwork.py'),'--check'],check=True,capture_output=True)
        names=('focus','jellyfish','tiger','starlight')
        expected=b''.join((R/f'assets/styles/{s}@3x.png').read_bytes() for s in names)
        h=source('shared/PGTVisualRenderer.h')
        mapping=function(h,'PGTEmbeddedArtwork')
        for s in names:
            self.assertIn(f'isEqualToString:@"{s}"]',mapping)
            self.assertIn(f'bytes=PGTBuiltin_{s}; length=sizeof(PGTBuiltin_{s});',mapping)
        self.assertIn('PGTArtworkImageFromData',mapping)
        self.assertIn('PGTArtworkImageFromCGImage(image, 3.0)',source('shared/PGTArtworkImage.h'))
        artwork=function(h,'PGTVisualArtwork')
        self.assertIn('[cache objectForKey:key]',artwork)
        self.assertIn('[cache setObject:embedded forKey:key]',artwork)
        self.assertLess(artwork.index('if (image) {'),artwork.index('UIImage *embedded = PGTEmbeddedArtwork(style)'))
        code='#include <stdio.h>\n#include "shared/PGTBuiltinArtworkData.h"\nint main(void){\n'
        for s in names: code+=f'if(fwrite(PGTBuiltin_{s},1,sizeof(PGTBuiltin_{s}),stdout)!=sizeof(PGTBuiltin_{s}))return 1;\n'
        code+='return 0;}\n'
        with tempfile.TemporaryDirectory() as d:
            src=Path(d)/'embedded.c';src.write_text(code)
            for opt in ('-O0','-O2'):
                exe=Path(d)/('embedded'+opt)
                subprocess.run([shutil.which('cc'),opt,'-Wall','-Wextra','-Werror','-I'+str(R),str(src),'-o',str(exe)],check=True,capture_output=True)
                self.assertEqual(subprocess.check_output([str(exe)]),expected)

    def test_assets_dimensions_manifest_and_brand_untouched(self):
        import struct
        m=json.loads(source('assets/manifest.json'))
        self.assertIn('broad appearance only',m['visualReference'])
        self.assertFalse(m['defaults']['hideTouchCircle'])
        for entry in m['assets']:
            self.assertEqual(hashlib.sha256((R/entry['path']).read_bytes()).hexdigest(),entry['sha256'],entry['path'])
        for style in ('focus','jellyfish','tiger','starlight'):
            for suffix,size in (('',33),('@2x',66),('@3x',99),('-preview',256)):
                data=(R/f'assets/styles/{style}{suffix}.png').read_bytes()
                self.assertEqual(data[:8],bytes((137,80,78,71,13,10,26,10)))
                self.assertEqual(struct.unpack_from('>II',data,16),(size,size))
                self.assertEqual(data[24],8);self.assertEqual(data[25],6)
            svg=source(f'assets/source/{style}.svg');self.assertNotIn('<image',svg)
        self.assertFalse(m['defaults']['hideTouchCircle'])
        protected=['assets/source/brand-icon.svg','assets/store/marketplace-icon-1024.png']+[str(p.relative_to(R)) for p in (R/'assets/icons').glob('*')]
        for path in protected:
            self.assertFalse(subprocess.check_output(['git','diff','--',path],cwd=R),path)
if __name__=='__main__':unittest.main(verbosity=2)
