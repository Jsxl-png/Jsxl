#!/usr/bin/env python3
"""Compile/run production C helpers at O0/O2 + source wiring/negative checks.
No UIKit, ImageIO, photo provider, capture or device execution is claimed.
"""
from pathlib import Path
import subprocess,tempfile,unittest,shutil,importlib.util
R=Path(__file__).resolve().parents[1]
class MediaContinuityTests(unittest.TestCase):
    def test_production_helpers_O0_O2(self):
        compiler=shutil.which('cc') or shutil.which('clang')
        self.assertIsNotNone(compiler)
        code=r'''
#include "shared/PGTMediaRules.h"
#include "runtime/PGTContinuityRules.h"
#include "runtime/PGTGeometryRules.h"
#include <stdio.h>
#define CHECK(x) do {if (!(x)) {fprintf(stderr,"failed line %d\n",__LINE__);return 1;}} while(0)
int main(void) {
 uint32_t rgb=0;
 CHECK(PGTHexColorRGB("#aB09Ff",&rgb) && rgb==0xab09ff);
 CHECK(PGTHexColorRGB("#000000",&rgb) && rgb==0);
 CHECK(PGTHexColorRGB("#FFFFFF",&rgb) && rgb==0xffffff);
 const char *bad[]={"#FF00GG","#12345","#1234567","123456","#123456\n","#１２３","",NULL};
 for (unsigned i=0;i<sizeof bad/sizeof *bad;i++) CHECK(!PGTHexColorRGB(bad[i],&rgb));
 CHECK(PGTMediaNameValid("12345678-9abc-def0-1234-56789ABCdef0.gif"));
 CHECK(PGTMediaNameValid("12345678-9abc-def0-1234-56789ABCdef0.png"));
 const char *paths[]={"12345678-9abc-def0-1234-56789ABCdef0.jpg","12345678-9abc-def0-1234-56789ABCdef0.GIF","../12345678-9abc-def0-1234-56789ABCdef0.gif","12345678/9abc-def0-1234-56789ABCdef0.gif","12345678-9abc-def0-1234-56789ABCdefg.gif",NULL};
 for (unsigned i=0;i<sizeof paths/sizeof *paths;i++) CHECK(!PGTMediaNameValid(paths[i]));
 CHECK(PGTMaterialExtentValid(512,512,1,false));
 CHECK(!PGTMaterialExtentValid(512,512,2,false));
 CHECK(PGTMaterialExtentValid(100,100,120,true));
 CHECK(!PGTMaterialExtentValid(100,100,121,true));
 CHECK(!PGTMaterialExtentValid(512,512,120,true));
 CHECK(!PGTMaterialExtentValid(513,100,1,false));
 CHECK(!PGTMaterialExtentValid(UINT64_MAX,UINT64_MAX,UINT64_MAX,true));
 CHECK(!PGTMaterialExtentValid(0,20,1,false));
 for(int before=0;before<2;before++) for(int after=0;after<2;after++) for(int same=0;same<2;same++) CHECK(PGTKeepAppearanceTouches(before,after,same)==(before&&after&&same));
 CHECK(PGTDuplicateTouch(1,0,1,0));
 CHECK(!PGTDuplicateTouch(1,0,1,1));
 CHECK(!PGTDuplicateTouch(1,0,2,0));
 CHECK(PGTMayStartTouch(false,true,false,false,false));
 CHECK(PGTMayStartTouch(false,false,true,false,true));
 CHECK(PGTMayStartTouch(false,false,false,true,false));
 CHECK(!PGTMayStartTouch(false,false,true,false,false));
 CHECK(!PGTMayStartTouch(false,false,false,false,true));
 CHECK(PGTMayStartTouch(true,false,false,false,false));
 CHECK(PGTGeometryRelativeBasisEqual(0,0,128,0,0,128,400,300,528,300,400,428,.0001));
 CHECK(!PGTGeometryRelativeBasisEqual(0,0,128,0,0,128,400,300,400,428,272,300,.0001));
 CHECK(!PGTGeometryRelativeBasisEqual(0,0,128,0,0,128,0,0,256,0,0,256,.0001));
 puts("production media/color/continuity/geometry helper checks passed");return 0;
}
'''
        with tempfile.TemporaryDirectory() as d:
            src=Path(d)/'test.c';src.write_text(code)
            for opt in ('-O0','-O2'):
                out=Path(d)/('test'+opt)
                subprocess.run([compiler,opt,'-Wall','-Wextra','-Werror','-I'+str(R),str(src),'-o',str(out)],check=True,capture_output=True)
                p=subprocess.run([str(out)],check=True,capture_output=True,text=True)
                self.assertIn('helper checks passed',p.stdout)
    def test_nilless_source_scene_not_required(self):
        rt=(R/'runtime/PGTRuntime.m').read_text()
        self.assertNotIn('PGTGeometryCapture(_sourceWindow',rt)
        self.assertLess(rt.index('_sourceScreen = source.screen'),rt.index('if (![self prepareWindowForSource:source])'))
        geometry=(R/'runtime/PGTGeometry.h').read_text()
        self.assertIn('PGTGeometryRelativeBasisEqual',geometry)
        sync=rt[rt.index('- (BOOL)synchronizeSourceGeometry'):rt.index('- (BOOL)prepareWindowForSource:')]
        self.assertNotIn('_sourceGeometry',rt)
        self.assertIn('[_window.canvas synchronizeGeometry]',sync)
        self.assertNotIn('[_window.canvas reset];',sync)
        scene=rt[rt.index('- (UIWindowScene *)sceneForSource:'):rt.index('- (BOOL)synchronizeSourceGeometry {')]
        self.assertIn('ForegroundActive) score += 100',scene)
        self.assertIn('scene == source.windowScene) score += 80',scene)
    def test_privacy_gates_not_bypassed(self):
        rt=(R/'runtime/PGTRuntime.m').read_text()
        for text in ('!lockKnown || locked','OnlyCaptured','!foreground || [blacklist containsObject:foreground]','[self permitted]'):
            self.assertIn(text,rt)
        ov=(R/'runtime/PGTOverlay.m').read_text()
        self.assertIn('PGTMayStartTouch(NO, phase == UITouchPhaseBegan, phase == UITouchPhaseMoved, phase == UITouchPhaseEnded, _mayResumeMovedTouch)',ov)
        self.assertIn('[self resetForPrivacyLoss]',ov)
    def test_photos_original_file_and_no_full_library_permission(self):
        ui=(R/'prefs/PGTPrefsController.m').read_text()
        for text in ('PHPickerViewController','PHPickerConfigurationAssetRepresentationModeCurrent','UTTypeGIF.identifier','loadFileRepresentationForTypeIdentifier','[PGTGIFStore importURL:url error:&error]','generation != self.importGeneration'):
            self.assertIn(text,ui)
        self.assertNotIn('loadObjectOfClass:UIImage',ui)
        self.assertNotIn('PHPhotoLibrary requestAuthorization',ui)
    def test_photo_provider_temporary_url_is_consumed_before_callback_returns(self):
        ui=(R/'prefs/PGTPrefsController.m').read_text()
        start=ui.index('- (void)picker:(PHPickerViewController *)picker didFinishPicking:')
        end=ui.index(chr(10)+'- (void)chooseTrailColor',start)
        provider=ui[start:end]
        load=provider.index('loadFileRepresentationForTypeIdentifier:')
        consume=provider.index('[PGTGIFStore importURL:url error:&error]',load)
        publish=provider.index('dispatch_async(dispatch_get_main_queue()',consume)
        callback_end=provider.index('    }];',load)
        self.assertLess(load,consume);self.assertLess(consume,publish);self.assertLess(publish,callback_end)
    def test_media_work_is_serial_and_redraws_are_coalesced(self):
        support=(R/'prefs/PGTPrefsSupport.m').read_text(); controller=(R/'prefs/PGTPrefsController.m').read_text(); overlay=(R/'runtime/PGTOverlay.m').read_text()
        self.assertIn('PGTMediaWorkQueue(void)',support)
        self.assertIn('DISPATCH_QUEUE_SERIAL',support)
        refresh=support[support.index('- (void)refresh {'):support.index('- (void)didMoveToWindow',support.index('- (void)refresh {'))]
        self.assertIn('dispatch_async(PGTMediaWorkQueue()',refresh)
        self.assertIn('self.artworkGeneration != generation',refresh)
        self.assertIn('PGTMediaWorkQueue()',controller)
        timer=support[support.index('- (void)startTimer'):support.index('- (void)addPoint',support.index('- (void)startTimer'))]
        point=support[support.index('- (void)addPoint'):support.index('- (void)touchesBegan',support.index('- (void)addPoint'))]
        self.assertIn('1.0/60.0',timer)
        self.assertIn('[self setNeedsDisplay]',timer)
        self.assertNotIn('[self setNeedsDisplay]',point)
        self.assertIn('_displayLink.preferredFramesPerSecond = 120',overlay)
        consume=overlay[overlay.index('- (void)consumeEvent:'):overlay.index('- (void)updateGesturesAtTime:',overlay.index('- (void)consumeEvent:'))]
        self.assertNotIn('[self setNeedsDisplay]',consume)

        ov=(R/'runtime/PGTOverlay.m').read_text();draw=ov[ov.index('- (void)drawRect:'):]
        renderer=(R/'shared/PGTVisualRenderer.h').read_text()
        self.assertLess(draw.index('!self.permissionCheck()'),draw.index('PGTDrawVisualTrail('))
        self.assertIn('PGTDrawVisualTrail(',draw);self.assertIn('PGTDrawVisualArtwork(',draw)
        self.assertIn('PGTDrawExtraTouchRing(',draw)
        self.assertIn('!PGTVisualTailVisible(opacity)',renderer)
        rt=(R/'runtime/PGTRuntime.m').read_text();schedule=rt[rt.index('- (void)prepareSelectedArtworkIfAllowed'):rt.index('- (UIWindowScene *)sceneForSource:')]
        self.assertLess(schedule.index('if (![self permitted])'),schedule.index('publishAnimation:animation'))
    def test_managed_file_limits_and_no_extension_trust(self):
        s=(R/'prefs/PGTPrefsSupport.m').read_text()
        for text in ('PGTNormalizeImport','CGImageSourceGetType','width * height <= 12000000','kCGImageSourceCreateThumbnailWithTransform','kCGImageSourceThumbnailMaxPixelSize:@512','PGTResolveName','O_NOFOLLOW','physical.count >= 50'):
            self.assertIn(text,s)
        rt=(R/'runtime/PGTGIF.m').read_text()
        for text in ('PGTMaterialExtentValid(width, height, count, gif)','memcmp(bytes, pngMagic, 8)','CFSTR("public.png")','before.st_nlink != 1','CGImageGetWidth(image) != width || CGImageGetHeight(image) != height'):
            self.assertIn(text,rt)
        self.assertIn('iw == w && ih == h',s)
    def test_global_theme_artwork_survives_missing_bundle(self):
        renderer=(R/'shared/PGTVisualRenderer.h').read_text()
        self.assertIn('#import "PGTBuiltinArtworkData.h"',renderer)
        self.assertIn('UIImage *embedded = PGTEmbeddedArtwork(style)',renderer)
        self.assertIn('return embedded;',renderer)
        self.assertIn('if (image) { [cache setObject:image forKey:key]; return image; }',renderer)
        ov=(R/'runtime/PGTOverlay.m').read_text()
        self.assertIn('[configuration.values[@"Style"] isEqualToString:@"gif"] ? nil : PGTVisualArtwork(bundle, style)',ov)

    def test_still_media_and_builtin_theme_share_decode_scale(self):
        helper=(R/'shared/PGTArtworkImage.h').read_text()
        renderer=(R/'shared/PGTVisualRenderer.h').read_text()
        gif=(R/'runtime/PGTGIF.m').read_text()
        self.assertIn('PGTArtworkImageFromCGImage',helper)
        self.assertIn('CGContextDrawImage(context',helper)
        self.assertIn('CGBitmapContextCreateImage(context)',helper)
        self.assertIn('PGTArtworkImageFromCGImage(image, 3.0)',helper)
        self.assertIn('PGTArtworkImageFromData(data)',renderer)
        self.assertIn('PGTArtworkImageFromData([NSData dataWithBytes:bytes length:length])',renderer)
        self.assertIn('PGTArtworkImageFromCGImage(image, 3.0)',gif)
        support=(R/'prefs/PGTPrefsSupport.m').read_text();preview=support[support.index('+ (UIImage *)previewForID:'):support.index('@end',support.index('+ (UIImage *)previewForID:'))]
        self.assertIn('PGTArtworkImageFromCGImage(cg, 3.0)',preview)
        self.assertIn('total += PGTFrameDelay(properties)',gif)
        self.assertIn('animation->_ends = [ends copy]',gif)
        # Static and animated sources converge on the same display helper.
        ov=(R/'runtime/PGTOverlay.m').read_text();draw=ov[ov.index('- (void)drawRect:'):]
        self.assertIn('UIImage *image = _animation ? [_animation imageAtElapsedTime:',draw)
        self.assertIn('PGTDrawVisualArtwork(image, finger.location, size, above, alpha)',draw)
    def test_four_builtin_styles_and_explicit_bundle_lookup(self):
        ov=(R/'runtime/PGTOverlay.m').read_text()
        self.assertIn('PGTVisualArtwork(bundle, style)',ov)
        renderer=(R/'shared/PGTVisualRenderer.h').read_text()
        self.assertIn('for (NSString *directory in @[@"styles",@"assets/styles"])',renderer)
        self.assertIn('pathForResource:style ofType:@"png" inDirectory:directory',renderer)
        for name in ('focus','jellyfish','tiger','starlight'):
            self.assertTrue((R/'assets/styles'/f'{name}.png').is_file())
    def test_independent_opacity_zero_and_legacy_migration(self):
        ui=(R/'prefs/PGTPrefsController.m').read_text();prefs=(R/'prefs/PGTPrefsSupport.m').read_text();cfg=(R/'shared/PGTConfig.m').read_text();ov=(R/'runtime/PGTOverlay.m').read_text()
        self.assertIn('slider:@"Opacity" title:PGTText(@"轨迹不透明度"',ui)
        self.assertIn('slider:@"MaterialOpacity" title:PGTText(@"素材不透明度"',ui)
        self.assertIn('@"Opacity":@[@0.0,@1]',cfg);self.assertIn('@"MaterialOpacity":@[@0.0,@1]',cfg)
        self.assertIn('if (!values[@"MaterialOpacity"]',cfg)
        self.assertIn('BOOL optional = [key isEqualToString:@"MaterialOpacity"] || [key isEqualToString:@"HideTouchCircle"]',prefs)
        self.assertIn('if (!snapshot[key] && !optional) return NO',prefs)
        self.assertIn('!raw && [key isEqualToString:@"MaterialOpacity"]',prefs)
        ov=(R/'runtime/PGTOverlay.m').read_text();support=(R/'prefs/PGTPrefsSupport.m').read_text()
        draw=ov[ov.index('- (void)drawRect:'):]
        self.assertIn('PGTDrawVisualTrail(context, finger->points',draw)
        self.assertIn('PGTDrawExtraTouchRing(context, finger.location, size, width, alpha, color,',draw)
        self.assertIn('PGTDrawVisualArtwork(image, finger.location',draw)
        self.assertIn('CGFloat opacity = [settings[@"Opacity"] doubleValue]',draw)
        self.assertIn('CGFloat materialOpacity = [settings[@"MaterialOpacity"] doubleValue]',draw)
        self.assertIn('if (endFade <= 0 || materialOpacity <= 0) continue',draw)
        preview=support[support.index('- (void)drawRect:'):]
        self.assertIn('PGTDrawVisualTrail(context, points, times, count',preview)
        self.assertIn('PGTDrawExtraTouchRing(context, last, size, width, materialAlpha, color,',preview)
        self.assertIn('PGTVisualColor(settings[@"TrailColor"]',preview)
        self.assertIn('[settings[@"Opacity"] doubleValue]',preview)
        self.assertIn('[settings[@"MaterialOpacity"] doubleValue] * endFade',preview)
        self.assertIn('PGTDrawVisualArtwork(image, last, size',preview)
    def test_custom_color_picker_shared_validation(self):
        ui=(R/'prefs/PGTPrefsController.m').read_text();ov=(R/'runtime/PGTOverlay.m').read_text()
        self.assertIn('picker.supportsAlpha = NO',ui);self.assertIn('minimum:0 maximum:1',ui)
        self.assertIn('PGTHexColorRGB',(R/'shared/PGTConfig.m').read_text())
        self.assertIn('PGTHexColorRGB',(R/'prefs/PGTPrefsSupport.m').read_text())
        renderer=(R/'shared/PGTVisualRenderer.h').read_text()
        self.assertIn('PGTHexColorRGB(name.UTF8String, &rgb)',renderer)
        self.assertIn('PGTVisualColor(settings[@"TrailColor"]',ov)
        self.assertIn('@"Opacity":@[@0.0,@1]',(R/'shared/PGTConfig.m').read_text())
if __name__=='__main__':unittest.main(verbosity=2)
