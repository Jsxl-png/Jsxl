#!/usr/bin/env python3
"""Source-level guards for native import-menu and picker lifecycle ordering."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
UI = (ROOT / "prefs/PGTPrefsController.m").read_text()


def method(start, end):
    a = UI.index(start)
    b = UI.index(end, a)
    return UI[a:b]


class ImportPresentationTests(unittest.TestCase):
    def test_add_button_uses_native_menu_and_remains_tappable(self):
        build = method("- (void)build {", "- (void)refresh {")
        self.assertIn("self.addGIFButton.menu = [UIMenu menuWithTitle:", build)
        self.assertIn("self.addGIFButton.showsMenuAsPrimaryAction = YES", build)
        self.assertIn("[weak beginImportFromPhotos]", build)
        self.assertIn("[weak beginImportFromFiles]", build)
        self.assertIn("constraintGreaterThanOrEqualToConstant:44", build)
        self.assertNotIn("UIAlertController", build)
        self.assertNotIn("UIAlertControllerStyleActionSheet", UI)
        self.assertNotIn("choosingImportSource", UI)

    def test_source_actions_validate_then_defer_picker_presentation(self):
        methods = method("- (BOOL)prepareImport {", "- (void)presentPhotoPickerForGeneration:")
        for source, presenter in (("Photos", "presentPhotoPickerForGeneration"), ("Files", "presentDocumentPickerForGeneration")):
            body = method(f"- (void)beginImportFrom{source} {{", f"- (void)beginImportFrom{'Files' if source == 'Photos' else 'Photos'} {{") if source == "Photos" else method("- (void)beginImportFromFiles {", "- (void)presentPhotoPickerForGeneration:")
            self.assertIn("[self prepareImport]", body)
            self.assertIn("dispatch_async(dispatch_get_main_queue()", body)
            self.assertIn(f"[self {presenter}:", body)
            self.assertNotIn("dismissViewControllerAnimated", body)
        self.assertIn("self.importGeneration++", methods)
        self.assertIn("[self setImportBusy:YES]", methods)
        self.assertIn("generation == self.importGeneration", methods)

    def test_photos_temp_url_is_imported_inside_provider_callback(self):
        body = method("- (void)picker:(PHPickerViewController *)picker didFinishPicking:", "- (void)chooseTrailColor {")
        load = body.index("loadFileRepresentationForTypeIdentifier:")
        import_call = body.index("[PGTGIFStore importURL:url error:&error]", load)
        publish = body.index("dispatch_async(dispatch_get_main_queue()", import_call)
        self.assertLess(load, import_call)
        self.assertLess(import_call, publish)
        self.assertIn("[self dismissImportPicker:picker completion:", body)
        self.assertIn("[self completeImportPickerDismissal:generation]", body)
        self.assertIn("!self.importResultReady || !self.importPickerDismissalCompleted", UI)
        self.assertNotIn("loadObjectOfClass:UIImage", body)

    def test_fast_and_unsupported_photo_results_wait_for_dismissal(self):
        body = method("- (void)picker:(PHPickerViewController *)picker didFinishPicking:", "- (void)chooseTrailColor {")
        self.assertIn("if (!type)", body)
        no_type = body[body.index("if (!type)"):body.index("[provider loadFileRepresentationForTypeIdentifier:")]
        self.assertIn("recordImportResult:nil", no_type)
        self.assertIn("dismissImportPicker:picker completion:", no_type)
        gate = method("- (void)finishImportWhenReady:", "- (void)recordImportResult:")
        self.assertIn("!self.importResultReady || !self.importPickerDismissalCompleted", gate)
        self.assertIn("[self finishImport:item error:error generation:generation]", gate)

    def test_files_scope_covers_background_import_and_is_balanced(self):
        body = method("- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:", "- (void)picker:(PHPickerViewController *)picker didFinishPicking:")
        start = body.index("startAccessingSecurityScopedResource")
        dispatch = body.index("dispatch_async(dispatch_get_global_queue", start)
        import_call = body.index("[PGTGIFStore importURL:url error:&error]", dispatch)
        stop = body.index("stopAccessingSecurityScopedResource", import_call)
        publish = body.index("recordImportResult:item error:error generation:generation", stop)
        self.assertLess(start, dispatch)
        self.assertLess(dispatch, import_call)
        self.assertLess(import_call, stop)
        self.assertLess(stop, publish)
        self.assertIn("dismissImportPicker:controller completion:", body)

    def test_cancel_exit_and_stale_results_invalidate_generation(self):
        invalidation = method("- (void)invalidateImport {", "- (void)viewDidDisappear:")
        self.assertIn("self.importGeneration++", invalidation)
        self.assertIn("[self discardPendingImportResult]", invalidation)
        self.assertIn("[self setImportBusy:NO]", invalidation)
        cancel = method("- (void)documentPickerWasCancelled:", "- (void)documentPicker:")
        self.assertIn("[self invalidateImport]", cancel)
        disappeared = method("- (void)viewDidDisappear:", "- (void)finishImport:")
        self.assertIn("isMovingFromParentViewController", disappeared)
        self.assertIn("navigationController.isBeingDismissed", disappeared)
        self.assertIn("[self invalidateImport]", disappeared)
        result = method("- (void)recordImportResult:", "- (void)completeImportPickerDismissal:")
        self.assertIn("generation != self.importGeneration", result)
        self.assertIn("deleteID:item[@\"id\"]", result)

    def test_import_filename_validation_is_off_main(self):
        finish = method("- (void)finishImport:(NSDictionary *)item", "- (void)finishImportWhenReady:")
        self.assertIn("dispatch_async(PGTMediaWorkQueue()", finish)
        self.assertIn("filenameForID:identifier", finish)
        self.assertIn("publishImportedItem:item filename:filename", finish)
        self.assertNotIn("filenameForID:item[@\"id\"]", finish)
        publish = method("- (void)publishImportedItem:", "- (void)finishImport:(NSDictionary *)item")
        self.assertIn("[PGTPreferences patch:", publish)
        self.assertIn("[self setImportBusy:NO]", publish)

        wait = method("- (void)waitForPickerDismissal:", "- (void)dismissImportPicker:")
        self.assertIn("if (!picker.isBeingDismissed) { completion(); return; }", wait)
        self.assertIn("20 * NSEC_PER_MSEC", wait)
        self.assertIn("attempts >= 100", wait)
        dismiss = method("- (void)dismissImportPicker:", "- (BOOL)prepareImport")
        self.assertIn("animateAlongsideTransition", dismiss)
        self.assertIn("waitForPickerDismissal:picker completion:completion attempts:0", dismiss)
        self.assertNotIn("dispatch_async(dispatch_get_main_queue(), completion)", dismiss)
    def test_obsolete_alert_sheet_transition_path_is_absent(self):
        self.assertNotIn("UIAlertControllerStyleActionSheet", UI)
        self.assertNotIn("choosingImportSource", UI)
        self.assertNotIn("presentationControllerDidDismiss:", UI)
        self.assertNotIn("- (void)addGIF {", UI)


if __name__ == "__main__":
    unittest.main(verbosity=2)
