import re
import tempfile
import unittest
from pathlib import Path
from ios_catalogue import (contrast, kotlin, load_worlds, palettes, readable_ink, read_worlds, treatments, validate_worlds)

ROOT = Path(__file__).resolve().parents[1]


class CatalogueTests(unittest.TestCase):
    root = ROOT

    @classmethod
    def setUpClass(cls):
        cls.worlds = load_worlds(ROOT)

    def test_current_catalogue_has_assets_and_explicit_native_huds(self):
        worlds = self.worlds
        self.assertTrue(all(w.get("titleTypeface") and w.get("readingTypeface") for w in worlds))
        self.assertTrue(all(re.fullmatch("[0-9A-F]{6}", w[palette][key]) for w in worlds for palette in ("hudPalette", "nightPalette")
                            for key in ("panelHex", "foregroundHex", "accentHex", "mutedHex")))
        self.assertTrue({"division", "nier", "stalker"}.issubset({w["id"] for w in worlds}))

    def test_every_world_has_a_map_vehicle_and_three_of_each_voice_line(self):
        for world in self.worlds:
            for key in ("openings", "cues", "arrivals"): self.assertEqual(3, len(set(world["voice"][key])), world["id"])
            self.assertEqual(14, len(world["voice"]["effect"]), world["id"])
            self.assertRegex(world["voice"]["locale"], r"^[a-z]{2}-[A-Z]{2}$")
            self.assertTrue(0.5 <= world["voice"]["pitch"] <= 2 and 0.5 <= world["voice"]["rate"] <= 2, world["id"])
            self.assertIn(len(world["routeDash"]), (2, 4))
        self.assertGreater(len({tuple(world["routeDash"]) for world in self.worlds}), 3)

    def test_every_world_has_its_own_map_key(self):
        keys = [world["mapKey"] for world in self.worlds]
        for key in keys: self.assertEqual(7, len({group["id"] for group in key["groups"]}))
        self.assertEqual(len(keys), len({tuple(sorted(group["title"] for group in key["groups"])) for key in keys}))
        self.assertEqual(len(keys), len({(key["route"], key["position"], key["destination"]) for key in keys}))
        self.assertEqual({"grid", "ledger", "radar", "table"}, {key["layout"] for key in keys})
        santos, west = (next(world["mapKey"] for world in self.worlds if world["id"] == name) for name in ("los_santos", "old_west"))
        self.assertEqual(("STREET DIRECTORY", "Grill / eatery", "PLAYER BLIP"), (santos["title"], santos["aliases"]["restaurant"], santos["position"]))
        self.assertEqual("TOWNS / RAIL", next(group["title"] for group in west["groups"] if group["id"] == "community"))

    def test_hud_text_is_readable_by_day_and_night(self):
        for world in self.worlds:
            for palette in (world["hudPalette"], world["nightPalette"]):
                for key in ("foregroundHex", "accentHex"):
                    self.assertGreaterEqual(contrast(palette[key], palette["panelHex"]), 4.5, f"{world['id']} {key}")

    def test_machine_atlas_keeps_its_paper_palette_at_night(self):
        world = next(world for world in self.worlds if world["id"] == "nier")
        self.assertEqual(world["hudPalette"], world["nightPalette"])

    def test_ink_moves_only_when_it_is_hard_to_read(self):
        self.assertEqual("D5F16C", readable_ink("D5F16C", "101711"))
        self.assertGreaterEqual(contrast(readable_ink("D5F16C", "FFFFFF"), "FFFFFF"), 4.5)

    def test_new_world_is_parsed_without_changing_a_count(self):
        source = 'EXAMPLE("Example","Example world",R.string.example,"example",Color(0xFFAABBCC),"#DDEEFF",Color(0xFF112233)),\n'
        self.assertEqual(["example"], [w["id"] for w in read_worlds(source)])
        self.assertEqual(2, len(read_worlds(source + source.replace("EXAMPLE", "ANOTHER").replace('"example"', '"another"'))))

    def test_unknown_enum_format_and_duplicate_ids_fail(self):
        source = 'EXAMPLE("Example","Example world",R.string.example,"example",Color(0xFFAABBCC),"#DDEEFF",Color(0xFF112233)),\n'
        with self.assertRaises(ValueError): read_worlds(source + 'ANOTHER("different constructor")\n')
        with self.assertRaises(ValueError): read_worlds(source + source.replace("EXAMPLE", "ANOTHER"))
        with self.assertRaises(ValueError): read_worlds(source.replace('"example"', '"../example"'))

    def test_missing_assets_and_missing_native_layout_fail(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            chrome = root / "ios/Waypoint/AtlasChrome.swift"
            chrome.parent.mkdir(parents=True)
            chrome.write_text('private var composition: some View { switch id { default: compact } }')
            for problem in ("missing map style example\n", "missing map style example_night", "missing night map icons", "missing native phone HUD"):
                with self.assertRaisesRegex(ValueError, problem): validate_worlds(root, [{"id": "example"}])

    def test_changed_android_sources_stop_staging_with_a_clear_reason(self):
        def root_with(directory, **changed):
            package = Path(directory) / "app/src/main/java/com/waypoint/app/anywhere"
            package.mkdir(parents=True)
            for name in ("GameHud", "WaypointColors", "Cartography", "VehicleMarkers", "WorldVoice", "WorldVoiceLines", "VoiceFx"):
                (package / f"{name}.kt").write_text(changed.get(name, kotlin(ROOT, f"{name}.kt")))
            return directory
        world = [{"enum": "LOS_SANTOS", "id": "los_santos"}]
        with tempfile.TemporaryDirectory() as directory:
            with self.assertRaisesRegex(ValueError, "night HUD rules"):
                palettes(root_with(directory, GameHud=kotlin(ROOT, "GameHud.kt").replace(",.72f)", ",.5f)")), world)
        with tempfile.TemporaryDirectory() as directory:
            with self.assertRaisesRegex(ValueError, "voice treatment for LOS_SANTOS"):
                treatments(root_with(directory, WorldVoice="", WorldVoiceLines=""), world)
        with tempfile.TemporaryDirectory() as directory:
            with self.assertRaisesRegex(ValueError, "voice effect treatment for LOS_SANTOS"):
                treatments(root_with(directory, VoiceFx=kotlin(ROOT, "VoiceFx.kt").replace("World.LOS_SANTOS, ", "")), world)
        with tempfile.TemporaryDirectory() as directory:
            with self.assertRaisesRegex(ValueError, "found 0"): kotlin(directory, "World.kt")


if __name__ == "__main__": unittest.main()
