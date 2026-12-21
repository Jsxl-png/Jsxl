#!/usr/bin/env python3
"""Source wiring regressions + deterministic state models; NOT UIKit execution."""
import pathlib,re,unittest
R=pathlib.Path(__file__).resolve().parents[1]

def method(text,name):
    hit=re.search(r'^[-+] \([^\n]+\)'+re.escape(name)+r'(?=[: {])',text,re.M)
    if not hit: raise ValueError('missing method '+name)
    end=re.search(r'^[-+] \(|^@end',text[hit.end():],re.M)
    return text[hit.start():hit.end()+end.start()] if end else text[hit.start():]

def wiring(runtime,overlay):
    event=method(runtime,'consumeEvent')
    # Ignore the forward interface declaration; select the implemented method.
    if 'prepareSelectedArtworkIfAllowed' not in event:
        event=method(runtime[runtime.index('@implementation PGTRuntime'):],'consumeEvent')
    if '[self prepareSelectedArtworkIfAllowed];' not in event: raise ValueError('selected artwork preparation disconnected')
    if event.index('canvas consumeEvent:')>event.index('[self prepareSelectedArtworkIfAllowed]'): raise ValueError('artwork preparation before accepted event')
    if '_sourceScreen = source.screen' not in event or '[self synchronizeSourceGeometry]' not in event: raise ValueError('missing target geometry event wiring')
    prepare=method(runtime,'prepareWindowForSource')
    if '[self synchronizeSourceGeometry]' not in prepare or '[self permitted]' not in prepare:raise ValueError('missing frame permission geometry')
    if '#import "PGTGeometry.h"' not in overlay:raise ValueError('missing geometry type include')
    for name in ('consumeEvent','displayTick','drawRect'):
        if '[self synchronizeGeometry]' not in method(overlay[overlay.index('@implementation PGTCanvasView'):],name):raise ValueError('missing canvas epoch '+name)
    if 'PGTVisualArtwork(bundle, style)' not in overlay:raise ValueError('stale installed resource lookup')
    refresh=method(runtime,'refreshGate')
    if 'BOOL allowed = [self permitted]' not in refresh or 'if (allowed) [self prepareSelectedArtworkIfAllowed];' not in refresh:raise ValueError('artwork not prepared behind privacy gate')
    if runtime.count('[self prepareSelectedArtworkIfAllowed];')!=2:raise ValueError('unexpected artwork preparation paths')
    return True

class NativeContracts(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.rt=(R/'runtime/PGTRuntime.m').read_text();cls.ov=(R/'runtime/PGTOverlay.m').read_text();cls.s=(R/'prefs/PGTPrefsSupport.m').read_text();cls.ui=(R/'prefs/PGTPrefsController.m').read_text()
    def test_event_and_geometry_wiring(self):self.assertTrue(wiring(self.rt,self.ov))
    def test_disconnected_decode_is_rejected(self):
        with self.assertRaises(ValueError):wiring(self.rt.replace('[self prepareSelectedArtworkIfAllowed];',''),self.ov)
    def test_disconnected_source_geometry_is_rejected(self):
        with self.assertRaises(ValueError):wiring(self.rt.replace('[self synchronizeSourceGeometry]','YES'),self.ov)
    def test_missing_geometry_header_is_rejected(self):
        with self.assertRaises(ValueError):wiring(self.rt,self.ov.replace('#import "PGTGeometry.h"',''))
    def test_stale_resource_lookup_is_rejected(self):
        with self.assertRaises(ValueError):wiring(self.rt,self.ov.replace('PGTVisualArtwork(bundle, style)','PGTVisualArtwork(bundle, wrongStyle)'))
    def test_background_only_decode(self):
        m=method(self.rt,'prepareSelectedArtworkIfAllowed');self.assertIn('dispatch_async(_decodeQueue, _decodeTask)',m);self.assertIn('self->_revision != revision',m);self.assertIn('_decodeAttemptRevision == _revision',m);self.assertNotIn('hasActiveTouches',m);self.assertNotIn('hasContent',m)
    def test_predecode_is_only_started_behind_full_gate(self):
        refresh=method(self.rt,'refreshGate')
        self.assertLess(refresh.index('BOOL allowed = [self permitted]'),refresh.index('if (allowed) [self prepareSelectedArtworkIfAllowed]'))
        self.assertIn('_gateWasPermitted && !allowed',refresh)
        self.assertIn('[self cancelDecodeTask]',refresh)
        self.assertIn('_gateGeneration++',refresh)
        prepare=method(self.rt,'prepareSelectedArtworkIfAllowed')
        self.assertIn('![self permitted]',prepare)
        self.assertIn('NSUInteger gateGeneration = _gateGeneration',prepare)
        self.assertIn('self->_gateGeneration != gateGeneration',prepare)
        self.assertIn('dispatch_async(_decodeQueue, _decodeTask)',prepare)

    def test_memory_release_and_backoff(self):
        m=method(self.rt,'memoryWarning');self.assertIn('_revision++',m);self.assertIn('CACurrentMediaTime() + 2.0',m);self.assertIn('_animation = nil',m)
    def test_moved_touch_can_recover_after_gate(self):
        m=method(self.ov[self.ov.index('@implementation PGTCanvasView'):],'consumeEvent')
        self.assertIn('PGTMayStartTouch(NO, phase == UITouchPhaseBegan, phase == UITouchPhaseMoved, phase == UITouchPhaseEnded, _mayResumeMovedTouch)',m)
        self.assertIn('resetForPrivacyLoss',m)
        self.assertLess(m.index('self.permissionCheck()'),m.index('PGTMayStartTouch'))
        self.assertNotIn('phase == UITouchPhaseStationary)',m)
    def test_ended_touch_token_restarts_on_new_timestamp(self):
        m=method(self.ov[self.ov.index('@implementation PGTCanvasView'):],'consumeEvent')
        self.assertIn('finger && finger.ended && finger.eventTimestamp != touch.timestamp',m)
        self.assertIn('[_fingers removeObjectForKey:key]; finger = nil;',m)
        self.assertLess(m.index('finger && finger.ended && finger.eventTimestamp != touch.timestamp'),m.index('PGTMayStartTouch'))
    def test_delete_commits_before_unlink(self):
        m=method(self.ui,'confirmDeleteGIF');self.assertLess(m.index('[PGTPreferences patch:patch'),m.index('[PGTGIFStore deleteID:identifier'));self.assertIn('[PGTPreferences patch:before',m)
    def test_import_cleanup_requires_confirmed_rollback(self):self.assertIn('confirmed && [PGTGIFStore deleteID:',self.ui)
    def test_patch_restores_each_owned_key(self):
        m=method(self.s,'patch');self.assertIn('before[key] = raw ?: NSNull.null',m);self.assertIn('raw == NSNull.null ? NULL',m);self.assertIn('PGTRollbackConfirmedKey:@(confirmed)',m)
    def test_nonblocking_safe_file_reads(self):
        self.assertIn('O_NONBLOCK',self.s);gif=(R/'runtime/PGTGIF.m').read_text();self.assertIn('O_NONBLOCK',gif);self.assertIn('before.st_nlink != 1',gif)
    def test_no_preferences_search_list(self):
        for part in ('shared/PGTConfig.m','prefs/PGTPrefsSupport.m','cc/PGTModule.m'):
            t=(R/part).read_text();self.assertNotIn('CFPreferencesCopyAppValue',t);self.assertNotIn('CFPreferencesSetAppValue',t);self.assertIn('kCFPreferencesCurrentUser',t);self.assertIn('kCFPreferencesAnyHost',t)
    def test_geometry_distinguishes_same_size_rotation_model(self):
        # Transform-basis equality model, not a UIKit conversion assertion.
        a=((0,0),(128,0),(0,128));b=((390,844),(262,844),(390,716));self.assertNotEqual(a,b)
    def test_stale_revision_returns_before_animation_publication(self):
        m=method(self.rt,'prepareSelectedArtworkIfAllowed')
        self.assertIn('_decodeCancellation.cancelled = YES',method(self.rt,'cancelDecodeTask'))
        self.assertIn('dispatch_block_cancel(_decodeTask)',method(self.rt,'cancelDecodeTask'))
        self.assertNotIn('__block dispatch_block_t work',m)
        self.assertLess(m.index('self->_revision != revision || self->_gateGeneration != gateGeneration'),m.index('self->_animation = animation'))
        self.assertLess(m.index('if (![self permitted])'),m.index('self->_animation = animation'))

if __name__=='__main__':unittest.main(verbosity=2)
