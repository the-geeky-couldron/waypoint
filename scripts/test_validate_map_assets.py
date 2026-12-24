"""Regression checks for POI crop drift and severed badges."""
from __future__ import annotations

import unittest

from PIL import Image, ImageDraw

from generate_night_icon_variants import NIGHT_HUE_LIMIT, night_atlas_variant, night_hue_shift
from import_imagegen_poi_atlases import transparent_cell
from map_theme_catalog import THEMES
from validate_map_assets import OUTLINE_LIMIT, distant_fragment, horizontal_split, outline_differences


class PoiAtlasRegressionTests(unittest.TestCase):
    def test_horizontal_cut_through_badge_is_rejected(self) -> None:
        sprite = Image.new("RGBA", (128, 128))
        drawer = ImageDraw.Draw(sprite)
        drawer.rounded_rectangle((20, 15, 108, 113), radius=22, fill="#f1cf8a")
        drawer.rectangle((20, 59, 108, 66), fill=(0, 0, 0, 0))
        self.assertTrue(horizontal_split(sprite))

    def test_hollow_badge_is_not_a_horizontal_cut(self) -> None:
        sprite = Image.new("RGBA", (128, 128))
        drawer = ImageDraw.Draw(sprite)
        drawer.rounded_rectangle((20, 15, 108, 113), radius=22, fill="#f1cf8a")
        drawer.ellipse((44, 40, 84, 80), fill=(0, 0, 0, 0))
        self.assertFalse(horizontal_split(sprite))

    def test_detached_neighbor_fragment_is_rejected(self) -> None:
        sprite = Image.new("RGBA", (128, 128))
        drawer = ImageDraw.Draw(sprite)
        drawer.rounded_rectangle((20, 15, 100, 113), radius=18, fill="#f1cf8a")
        drawer.rectangle((115, 60, 120, 70), fill="#f1cf8a")
        self.assertTrue(distant_fragment(sprite))
        drawer.rectangle((115, 60, 120, 70), fill=(0, 0, 0, 0))
        self.assertFalse(distant_fragment(sprite))

    def test_reviewed_bounds_keep_drifted_source_icon_whole(self) -> None:
        sheet = Image.new("RGB", (1280, 2560), "#ff00ff")
        drawer = ImageDraw.Draw(sheet)
        # This source icon crosses the nominal 256 px row and column lines.
        drawer.rounded_rectangle((210, 245, 350, 380), radius=20, fill="#fff0cb")
        columns = [0, 200, 450, 700, 950, 1280]
        rows = [0, 240, 500, 760, 1020, 1280, 1540, 1800, 2060, 2320, 2560]
        reviewed = transparent_cell(sheet, 6, columns, rows).getchannel("A").getbbox()
        nominal = transparent_cell(sheet, 6, [i * 256 for i in range(6)], [i * 256 for i in range(11)]).getchannel("A").getbbox()
        self.assertIsNotNone(reviewed)
        self.assertIsNotNone(nominal)
        reviewed_ratio = (reviewed[2] - reviewed[0]) / (reviewed[3] - reviewed[1])
        nominal_ratio = (nominal[2] - nominal[0]) / (nominal[3] - nominal[1])
        self.assertGreater(reviewed_ratio, 0.95)
        self.assertLess(nominal_ratio, 0.85)

    def test_icons_that_do_not_match_their_sheet_are_found(self) -> None:
        def badge(radius: int, bottom: int = 128) -> Image.Image:
            sprite = Image.new("RGBA", (128, 128))
            ImageDraw.Draw(sprite).ellipse((64 - radius, 64 - radius, 64 + radius, 64 + radius), fill="#f1cf8a")
            sprite.paste((0, 0, 0, 0), (0, bottom, 128, 128))
            return sprite

        bare = Image.new("RGBA", (128, 128))
        ImageDraw.Draw(bare).rectangle((58, 12, 70, 116), fill="#f1cf8a")
        usual, small, cut, unframed = 0, 1, 2, 3
        found = outline_differences([badge(52), badge(44), badge(52, bottom=98), bare] + [badge(52)] * 9)
        self.assertEqual(found[usual], 0)
        for index in (small, cut, unframed):
            self.assertGreaterEqual(found[index], OUTLINE_LIMIT)

    def test_every_icon_of_a_world_gets_the_same_night_frame(self) -> None:
        atlas = Image.new("RGBA", (256, 128))
        for left, symbol in ((0, "#d02020"), (128, "#2040d0")):
            drawer = ImageDraw.Draw(atlas)
            drawer.ellipse((left + 12, 12, left + 116, 116), fill="#d8a838")
            drawer.ellipse((left + 24, 24, left + 104, 104), fill=symbol)
        night = night_atlas_variant(atlas, THEMES["kingdom"])
        self.assertEqual(night.getpixel((64, 15)), night.getpixel((192, 15)))

    def test_night_art_keeps_its_own_colors(self) -> None:
        atlas = Image.new("RGBA", (256, 128), "#2050d0")
        for theme in THEMES.values():
            self.assertLessEqual(abs(night_hue_shift(atlas, theme)), NIGHT_HUE_LIMIT)


if __name__ == "__main__":
    unittest.main()
