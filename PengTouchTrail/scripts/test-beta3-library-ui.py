#!/usr/bin/env python3
"""Beta 3 prefs UI source contracts; UIKit behavior still needs device validation."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
UI = (ROOT / "prefs/PGTPrefsController.m").read_text()
IMPL = UI[UI.index("@implementation PGTPrefsController"):]


def method(name, text=IMPL):
    hit = re.search(r"^- \([^\n]+\)" + re.escape(name) + r"(?=[: {])", text, re.M)
    if not hit:
        raise AssertionError(f"method not found: {name}")
    end = re.search(r"^- \(|^@end", text[hit.end():], re.M)
    return text[hit.start():hit.end() + end.start()] if end else text[hit.start():]


def body(prefix, text=IMPL):
    start = text.index(prefix)
    end = re.search(r"^- \(|^@end", text[start + len(prefix):], re.M)
    return text[start:start + len(prefix) + end.start()] if end else text[start:]


class Beta3LibraryUI(unittest.TestCase):
    def test_native_trailing_actions_and_bounded_embedded_table(self):
        self.assertIn("trailingSwipeActionsConfigurationForRowAtIndexPath:", UI)
        swipe = body("- (UISwipeActionsConfiguration *)tableView:")
        self.assertIn("UIContextualActionStyleDestructive", swipe)
        self.assertIn("renameGIFWithID:identifier", swipe)
        self.assertIn("confirmDeleteGIF:identifier", swipe)
        self.assertIn("performsFirstActionWithFullSwipe = NO", swipe)
        self.assertIn("self.gifList.scrollEnabled = YES", UI)
        self.assertIn("MIN(self.gifItems.count, PGTGIFLibraryVisibleRows) * 64.0", UI)
        cell = body("- (UITableViewCell *)tableView:")
        self.assertNotIn("filenameForID:", cell)
        self.assertNotIn("thumbnailForID:", cell)
        self.assertNotIn("containsID:", cell)
        self.assertIn("[self requestGIFThumbnailForID:identifier]", cell)
        self.assertIn("DISPATCH_QUEUE_SERIAL", UI)
        self.assertIn("PGTGIFThumbnailOutstandingLimit", UI)
        self.assertIn("totalCostLimit = 2 * 1024 * 1024", UI)

    def test_rename_changes_only_validated_metadata_and_keeps_selection(self):
        start = UI.index("static NSString *PGTTrimmedMediaName")
        validate = UI[start:UI.index("\n}", start) + 2]
        self.assertIn("stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet", validate)
        self.assertIn("trimmed.length > 120", validate)
        self.assertIn("NSCharacterSet.controlCharacterSet", validate)
        rename = method("renameGIFWithID")
        self.assertIn("liveGIFItemForID:identifier", rename)
        self.assertIn("PGTTrimmedMediaName(alert.textFields.firstObject.text)", rename)
        self.assertIn('patch:@{@"GIFItems":items}', rename)
        self.assertIn("UUID-backed filename are deliberately untouched", rename)
        self.assertNotIn("moveItemAtPath", rename)
        self.assertNotIn("deleteID:", rename)

    def test_delete_confirms_stable_id_and_commits_index_before_unlink(self):
        live = method("liveGIFItemForID")
        self.assertIn("validUUID:identifier", live)
        self.assertIn("matches != 1", live)
        delete = method("confirmDeleteGIF")
        self.assertIn("UIAlertControllerStyleAlert", delete)
        self.assertIn("liveGIFItemForID:stableID", delete)
        self.assertIn("removeObjectAtIndex:targetIndex", delete)
        self.assertLess(delete.index("removeObjectAtIndex:targetIndex"), delete.index("[PGTPreferences patch:patch"))
        self.assertLess(delete.index("[PGTPreferences patch:patch"), delete.index("deleteID:identifier"))
        self.assertIn("[PGTPreferences patch:before error:&restoreError]", delete)
        self.assertIn("confirmDeleteGIF:identifier", body("- (UISwipeActionsConfiguration *)tableView:"))
        self.assertIn("confirmDeleteGIF:identifier", method("confirmDeleteSelectedGIF"))
        self.assertNotIn("filenameForID:", delete)
        self.assertNotIn("containsID:", delete)
        self.assertIn('patch[@"GIFSelected"] = @""', delete)
        selection = method("startPendingGIFSelectionValidation")
        self.assertIn("PGTGIFLibraryWorkQueue()", selection)
        self.assertIn("filenameForID:identifier", selection)
        self.assertIn("generation == self.selectionGeneration", selection)
        self.assertIn("pendingGIFSelectionID", selection)

    def test_neutral_scan_button_and_system_appearance(self):
        build = method("build")
        self.assertNotIn("恢复未入库素材", UI)
        self.assertNotIn("Recover unlisted media", UI)
        self.assertIn('PGTText(@"扫描已有素材",@"Scan existing media")', build)
        self.assertIn("[weak recoverGIFs]", build)
        self.assertIn("recoverableItems:&scanError", method("recoverGIFs"))
        self.assertNotIn("UIAlertController", build)
        self.assertNotIn("UIUserInterfaceStyleLight", UI)
        self.assertIn("self.view.backgroundColor = UIColor.systemGroupedBackgroundColor", build)
        self.assertIn("UIColor.secondarySystemGroupedBackgroundColor", UI)
        blacklist = method("viewDidLoad", UI[UI.index("@implementation PGTBlacklistController"):UI.index("@end", UI.index("@implementation PGTBlacklistController"))])
        self.assertIn("UIColor.systemGroupedBackgroundColor", blacklist)

    def test_hide_touch_ring_is_independent_of_alpha_controls(self):
        self.assertIn('toggle:@"HideTouchCircle" title:PGTText(@"隐藏触摸圆圈",@"Hide touch ring")', UI)
        trail_options = method("build")
        self.assertIn('slider:@"Opacity"', trail_options)
        self.assertIn('slider:@"MaterialOpacity"', trail_options)
        self.assertIn('slider:@"TrailDuration"', trail_options)

    def test_legacy_style_slot_defaults_ring_visible(self):
        restore = method("slotsSaving")
        self.assertIn('if (!resolved[@"HideTouchCircle"]) resolved[@"HideTouchCircle"] = @NO', restore)
        self.assertIn('if (!resolved[@"MaterialOpacity"]) resolved[@"MaterialOpacity"] = saved[@"Opacity"]', restore)

        build = method("build")
        self.assertIn("30 MB", build)
        self.assertIn("30×1024×1024 字节", build)
        self.assertNotIn("≤8 MiB input", build)


if __name__ == "__main__":
    unittest.main(verbosity=2)
