import unittest

import numpy as np
from PIL import Image, ImageDraw, ImageFont

from subtitles import subtitle_mask


class SubtitleMasks(unittest.TestCase):
    def test_thick_chinese_strokes(self):
        font = ImageFont.truetype("msyhbd.ttc", 46)
        image = Image.new("RGB", (373, 100), "#a05d69")
        clean = np.array(image)
        ImageDraw.Draw(image).text((186, 53), "好多人好多人～", font=font, anchor="mm",
                                   fill="white", stroke_width=3, stroke_fill="#ed64c2")
        mask, count = subtitle_mask(image, [(0, 12, 373, 95)])
        self.assertEqual(count, 1)
        keep = np.array(mask) == 0
        np.testing.assert_array_equal(np.asarray(image)[keep], clean[keep])

    def test_outlined_text(self):
        font = ImageFont.load_default(size=36)
        for stroke in ("#ed64c2", "black", "#2c74ea"):
            with self.subTest(stroke=stroke):
                image = Image.new("RGB", (440, 100), "#524244")
                clean = np.array(image)
                ImageDraw.Draw(image).text((220, 50), "See you tomorrow!", font=font,
                                           fill="white", anchor="mm", stroke_width=3,
                                           stroke_fill=stroke)
                mask, count = subtitle_mask(image, [(20, 12, 420, 88)])
                self.assertEqual(count, 1)
                covered = np.array(mask) > 0
                self.assertTrue(covered.sum() < 400 * 76 * 0.8)
                np.testing.assert_array_equal(np.asarray(image)[~covered], clean[~covered])

    def test_unrecognized_area_and_overlap(self):
        image = Image.new("RGBA", (400, 100), "#52424480")
        ImageDraw.Draw(image).text((200, 50), "Outlined text", anchor="mm",
                                   font=ImageFont.load_default(size=34), fill="white",
                                   stroke_width=3, stroke_fill="black")
        boxes = [(0, 0, 100, 20), (70, 10, 330, 90)]
        mask, count = subtitle_mask(image, boxes)
        self.assertEqual(count, 1)
        self.assertEqual(mask.crop(boxes[0]).getextrema(), (255, 255))
        self.assertEqual(mask.crop((330, 0, 400, 100)).getbbox(), None)
        reverse, _ = subtitle_mask(image, reversed(boxes))
        np.testing.assert_array_equal(np.asarray(mask), np.asarray(reverse))


if __name__ == "__main__":
    unittest.main()
