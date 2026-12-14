import tempfile
import unittest
from pathlib import Path
from threading import Event
from unittest.mock import Mock, patch

import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageQt

from PySide6.QtCore import QUrl
from PySide6.QtGui import QGuiApplication

from desktop import Editor, GpuWorker, PreviewImages, pixel_boxes
from subtitles import batch_subtitle_mask


BOXES = [(0, 0.72, 1, 1)]


def captioned(height, lines, stroke):
    image = Image.new("RGB", (round(height * 16 / 9), height), "#524244")
    font = ImageFont.truetype("msyhbd.ttc", round(height / 22))
    for index, line in enumerate(lines):
        ImageDraw.Draw(image).text(
            (image.width // 2, round(height * (0.94 - 0.08 * index))), line,
            font=font, anchor="mm", fill="white", stroke_width=round(height / 320),
            stroke_fill=stroke)
    return image


class BatchMasks(unittest.TestCase):
    def test_scaled_lines(self):
        for height, lines, stroke in [
            (360, ["好多人好多人～"], "black"),
            (720, ["好的", "明天再见"], "#ed64c2"),
            (1080, ["See you tomorrow!", "好的"], "black"),
        ]:
            with self.subTest(height=height):
                image = captioned(height, lines, stroke)
                mask = batch_subtitle_mask(image, pixel_boxes(image.size, BOXES))
                text = (np.asarray(image) != [82, 66, 68]).any(axis=2)
                self.assertTrue(np.all(np.asarray(mask)[text]))
                self.assertLess(np.count_nonzero(mask), text.sum() * 3)

    def test_blank_box_never_filled(self):
        image = captioned(720, ["明天再见"], "black")
        blank = (0, 0, image.width, 400)
        full = (0, 0, image.width, image.height)
        mask = batch_subtitle_mask(image, [full, blank, full])
        self.assertIsNotNone(mask.getbbox())
        self.assertIsNone(mask.crop(blank).getbbox())
        self.assertIsNone(batch_subtitle_mask(image, [blank]).getbbox())

    def test_repeating_bars(self):
        image = Image.new("RGB", (640, 360))
        for x in range(50, 590, 12):
            ImageDraw.Draw(image).rectangle((x, 300, x + 4, 320), fill="white")
        self.assertIsNone(batch_subtitle_mask(image, pixel_boxes(image.size, BOXES)).getbbox())

    def test_search_boundary(self):
        image = captioned(720, ["明天再见"], "black")
        rect = (image.width // 2, 640, image.width, 720)
        mask = batch_subtitle_mask(image, [rect])
        self.assertIsNotNone(mask.getbbox())
        mask.paste(0, rect)
        self.assertIsNone(mask.getbbox())


class BatchFiles(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.blank = self.root / "空白.png"
        Image.new("RGB", (640, 360)).save(self.blank)
        self.text = self.root / "字幕.png"
        captioned(360, ["明天再见"], "black").save(self.text)
        self.worker = GpuWorker()
        self.worker.infer = Mock(side_effect=lambda image, mask: (image.copy(), {}))
        self.cancel = Event()
        self.events = []

    def process(self, files, subtitles=True):
        return self.worker.batch(files, BOXES, self.root, subtitles, self.cancel, self.events.append)

    def test_skip_error_and_continue(self):
        bad = self.root / "损坏.png"
        bad.write_bytes(b"invalid")
        original = self.text.read_bytes()
        folder, *counts, notes = self.process([self.blank, bad, self.text])
        self.assertEqual(counts, [1, 1, 1, 0])
        self.worker.infer.assert_called_once()
        self.assertEqual([e["done"] for e in self.events], [0, 1, 2])
        self.assertEqual(self.text.read_bytes(), original)
        self.assertEqual(sorted(p.name for p in folder.iterdir()),
                         ["001-空白.png", "003-字幕.png", "处理汇总.txt"])
        self.assertEqual((folder / "001-空白.png").read_bytes(), self.blank.read_bytes())
        report = (folder / notes).read_text(encoding="utf-8")
        self.assertIn(f"002 {bad}", report)
        self.assertIn("001-空白.png", report)
        self.assertIn("输出：2 张", report)

    def test_copy_without_reencoding(self):
        jpg = self.root / "原图.JPG"
        Image.new("RGB", (640, 360)).save(jpg, comment=b"preserve metadata")
        folder, *counts, note = self.process([jpg, jpg])
        self.assertEqual(counts, [0, 2, 0, 0])
        self.worker.infer.assert_not_called()
        for number in ("001", "002"):
            self.assertEqual((folder / f"{number}-原图.JPG").read_bytes(), jpg.read_bytes())
        self.assertEqual(len(list(folder.glob("*.txt"))), 1)

    def test_report_even_if_all_repaired(self):
        folder, *counts, note = self.process([self.text])
        self.assertEqual(counts, [1, 0, 0, 0])
        self.assertIn("已修复：1 张", (folder / note).read_text(encoding="utf-8"))

    def test_cancel_after_current_and_fixed_mask(self):
        def infer(image, mask):
            self.assertEqual(mask.getbbox(), (0, 259, 640, 360))
            self.cancel.set()
            return image.copy(), {}

        self.worker.infer.side_effect = infer
        folder, *counts, notes = self.process([self.blank, self.text], subtitles=False)
        self.assertEqual(counts, [1, 0, 0, 1])
        self.assertEqual(sorted(p.name for p in folder.iterdir()), ["001-空白.png", "处理汇总.txt"])
        self.assertIn(f"002 {self.text}", (folder / notes).read_text(encoding="utf-8"))
        self.assertEqual(len(self.events), 1)


class BatchSetupTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.app = QGuiApplication.instance() or QGuiApplication([])

    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.enterContext(patch("desktop.FOLDERS", self.root / "folders.ini"))
        self.editor = Editor(PreviewImages())
        self.addCleanup(self.editor.shutdown)
        self.setup = self.editor.setup
        self.editor.preset = []
        self.urls = []
        for name, lines in [("字幕.png", ["明天再见"]), ("空白.png", [])]:
            path = self.root / name
            captioned(360, lines, "black").save(path)
            self.urls.append(QUrl.fromLocalFile(str(path)))

    def test_crop_and_lossless_export(self):
        rgba = np.random.default_rng(1).integers(0, 256, (56, 80, 4), dtype=np.uint8)
        self.editor.set_source(Image.fromarray(rgba))
        self.editor.crop(3, 4, 61, 38)
        expected = rgba[4:38, 3:61]
        np.testing.assert_array_equal(self.editor.latest_repair, expected)
        path = self.root / "裁剪.png"
        self.editor.save(QUrl.fromLocalFile(str(path)))
        self.editor.future.result(timeout=10)
        self.editor.poll()
        with Image.open(path) as saved:
            np.testing.assert_array_equal(saved, expected)
        self.editor.undo()
        np.testing.assert_array_equal(self.editor.source, rgba)
        self.assertFalse(self.editor.state["cropped"])

    def test_crop_uses_result_and_restores_editor(self):
        self.editor.openFile(self.urls[0])
        self.editor.addBox(0, 0.7, 1, 1)
        result = Image.new("RGB", self.editor.source.size, "blue")
        self.editor.finished((result, dict(device="cpu", image_inference_seconds=0)))
        self.editor.crop(0, 0, 120, 100)
        self.editor.crop(5, 5, 55, 55)
        self.assertEqual(self.editor.source.size, (50, 50))
        self.assertEqual(self.editor.source.getpixel((0, 0)), (0, 0, 255))
        self.editor.restoreCrop()
        self.assertIs(self.editor.result, result)
        self.assertEqual(self.editor.view, "compare")
        self.assertEqual(self.editor.boxes, [[0, 0.7, 1, 1]])
        self.editor.crop(1, 2, 120, 100)
        self.editor.openFile(self.urls[1])
        self.assertFalse(self.editor.state["cropped"])

    def test_folder_memory(self):
        save = self.root / "单张导出"
        batch = self.root / "批量输出"
        save.mkdir()
        batch.mkdir()
        self.editor.openFile(self.urls[0])
        self.assertEqual(Path(self.editor.suggestedOutput().toLocalFile()).parent, self.root)
        self.editor.result = self.editor.source.copy()
        self.editor.save(QUrl.fromLocalFile(str(save / "结果.png")))
        self.editor.future.result(timeout=10)
        self.editor.poll()
        self.setup.begin(self.urls[1:], True)
        self.editor.startBatch(QUrl.fromLocalFile(str(batch)))
        self.editor.future.result(timeout=10)
        self.editor.poll()
        reopened = Editor(PreviewImages())
        self.addCleanup(reopened.shutdown)
        for key, expected in [("input", self.root), ("save", save), ("batch", batch)]:
            self.assertEqual(Path(reopened.dialogFolder(key).toLocalFile()), expected)
        self.assertEqual(Path(reopened.suggestedOutput().toLocalFile()).parent, save)
        batch.rename(self.root / "已改名")
        self.assertEqual(Path(reopened.dialogFolder("batch").toLocalFile()), self.root)

    def preview(self):
        self.setup.job.result(timeout=10)
        self.setup.poll()
        self.assertTrue(self.setup.url)

    def test_start_without_source_and_match_preview(self):
        self.setup.begin(self.urls, True)
        self.preview()
        self.assertIsNone(self.editor.source)
        self.assertEqual(self.setup.scope, "bottom")
        overlay = self.editor.previews.images["mask"]
        expected = np.asarray(ImageQt.fromqimage(overlay).getchannel("A"))
        self.assertTrue(expected.any())
        self.setup.select(1)
        self.preview()
        self.assertFalse(self.setup.overlay)
        self.editor.worker.infer = Mock(side_effect=lambda image, mask: (image.copy(), {}))
        self.editor.startBatch(QUrl.fromLocalFile(str(self.root)))
        self.setup.discard()
        summary = self.editor.future.result(timeout=10)
        self.assertEqual(summary[1:5], (1, 1, 0, 0))
        np.testing.assert_array_equal(self.editor.worker.infer.call_args.args[1], expected)
        self.editor.poll()

    def test_separate_boxes_and_mode_switch(self):
        self.editor.boxes = [[0.1, 0.2, 0.3, 0.4]]
        self.editor.preset = [[0, 0.8, 1, 1]]
        self.setup.begin(self.urls, True)
        self.setup.setScope("full")
        self.setup.setMode(False)
        self.setup.setScope("full")
        self.editor.startBatch(QUrl.fromLocalFile(str(self.root)))
        self.assertIsNone(self.editor.future)
        self.preview()
        self.setup.addBox(0.8, 0.9, 0.1, 0.6)
        self.setup.select(1)
        self.preview()
        self.assertEqual(self.setup.boxes(), [[0.1, 0.6, 0.8, 0.9]])
        self.setup.setScope("current")
        self.setup.removeBox(0)
        self.assertTrue(self.editor.boxes)
        self.setup.setScope("preset")
        self.assertEqual(self.setup.boxes(), self.editor.preset)
        self.setup.setMode(True)
        self.assertEqual(self.setup.scope, "full")
        self.setup.discard()
        self.assertFalse(self.setup.files)
        self.assertFalse(self.editor.previews.images)


if __name__ == "__main__":
    unittest.main()
