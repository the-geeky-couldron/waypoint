import json
import re
import tempfile
import unittest
from pathlib import Path
from ios_cartography import ICON_STOPS, LABEL_STOPS, LAYERS, discovery_layers, prepare_style, raise_buildings
from ios_catalogue import kotlin, png_size, poi_categories, strings, style_names
from prepare_ios import stage_data

ROOT = Path(__file__).resolve().parents[1]


def numbers(source):
    return [float(value) for value in re.findall(r"-?\d*\.?\d+", source)]


class AndroidContractTests(unittest.TestCase):
    """The iOS layers repeat numbers from WorldMap.kt, so a change there has to fail here."""

    @classmethod
    def setUpClass(cls):
        cls.source = kotlin(ROOT, "WorldMap.kt")

    def test_layer_order_zoom_rank_and_scale(self):
        found = []
        for name, minimum, body in re.findall(
                r'addLayer\(poiLayer\("waypoint-(\w+)-places",([\d.]+)f?,\s*(.*?)\)\)\n', self.source, re.S):
            scale = float(re.search(r",([\d.]+)f$", body).group(1))
            steps = re.search(r"step\(zoom\(\),literal\((\d+)\)(.*)", body)
            stops = [(float(zoom), int(rank)) for zoom, rank in re.findall(r"stop\(([\d.]+)f?,literal\((\d+)\)\)", body)]
            found.append((name, float(minimum), int(steps.group(1)) if steps else None, stops, scale))
        expected = [(name, float(minimum), initial, [(float(zoom), rank) for zoom, rank in stops], float(scale))
                    for name, _, minimum, initial, stops, scale in LAYERS]
        self.assertEqual(expected, found)

    def test_icon_and_label_sizes(self):
        body = self.source.split("fun poiIconSize(scale:Float)=", 1)[1].split("\n            //", 1)[0]
        self.assertEqual([(float(zoom), value) for zoom, value in ICON_STOPS],
                         [(float(zoom), float(value)) for zoom, value in re.findall(r"stop\(([\d.]+)f,([\d.]+)f\*scale\)", body)])
        padding = discovery_layers(poi_categories(ROOT), ["Waypoint Classic"], True)[0]["layout"]["icon-padding"]
        self.assertIn(f"iconSize(poiIconSize(scale)),iconAllowOverlap(false),iconPadding({padding}f)", self.source)
        labels = re.search(r"POI_LABEL_SIZE_STOPS = listOf\((.*)\)", kotlin(ROOT, "AdaptiveMapLabels.kt")).group(1)
        self.assertEqual([value for stop in LABEL_STOPS for value in map(float, stop)], [
            float(value) for stop in re.findall(r"([\d.]+)f to ([\d.]+)f", labels) for value in stop])

    def test_route_shows_through_buildings_equally_in_both_apps(self):
        android = re.search(r"ROUTE_BEHIND_BUILDINGS_OPACITY = ([.\d]+)f", kotlin(ROOT, "MapLayerStack.kt")).group(1)
        iphone = re.search(r"behindBuildingsOpacity = ([.\d]+)", (ROOT / "ios/Waypoint/WorldMap.swift").read_text(encoding="utf-8")).group(1)
        self.assertEqual(float(android), float(iphone))

    def test_every_android_category_has_an_icon_and_a_layer(self):
        categories = poi_categories(ROOT)
        groups = {category["group"] for category in categories if category["classes"]}
        self.assertEqual(groups, {group for _, group, *_ in LAYERS if group})
        layers = discovery_layers(categories, ["Waypoint Classic"], True)
        named = {value for value in strings(layers[0]["layout"]["icon-image"]) if value.startswith("poi-")}
        self.assertEqual({"poi-" + category["id"] for category in categories}, named)


class StyleTests(unittest.TestCase):
    def test_buildings_move_above_roads_and_below_street_names(self):
        layers = [{"id": name, "type": kind} for name, kind in [
            ("ground", "background"), ("3d", "fill-extrusion"), ("road", "line"), ("waypoint-road-labels", "symbol")]]
        self.assertEqual(["ground", "road", "3d", "waypoint-road-labels"], [layer["id"] for layer in raise_buildings(layers)])
        self.assertEqual(layers[:3], raise_buildings(layers[:3]))

    def test_source_style_is_left_unchanged(self):
        style = {"version": 8, "layers": [{"id": "waypoint-road-labels", "type": "symbol", "layout": {"text-font": ["A"]}}]}
        before = json.dumps(style)
        world = {"mapArt": {"lightLabels": True}}
        self.assertEqual(1 + len(LAYERS), len(prepare_style(style, world, poi_categories(ROOT))["layers"]))
        self.assertEqual(before, json.dumps(style))


class StagingTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.folder = tempfile.TemporaryDirectory()
        cls.addClassCleanup(cls.folder.cleanup)
        cls.out = Path(cls.folder.name) / "Generated"
        cls.worlds = stage_data(ROOT, cls.out)

    def test_every_style_can_draw_each_pattern_it_names(self):
        for world in self.worlds:
            for name in style_names(world):
                style = json.loads((self.out / f"styles/{name}.json").read_text())
                ids = [layer["id"] for layer in style["layers"]]
                self.assertEqual(len(ids), len(set(ids)), name)
                self.assertEqual([f"waypoint-{layer[0]}-places" for layer in LAYERS], ids[-len(LAYERS):])
                for layer in style["layers"]:
                    for key, value in layer.get("paint", {}).items():
                        if key.endswith("-pattern"):
                            for pattern in strings(value):
                                self.assertIn(pattern, world["patterns"], name)
                                self.assertTrue((self.out / f"patterns/{pattern}.png").is_file(), pattern)

    def test_worlds_with_satellite_imagery_credit_it(self):
        for world in self.worlds:
            styles = "".join((self.out / f"styles/{name}.json").read_text() for name in (world["id"], world["id"] + "_night") if (self.out / f"styles/{name}.json").is_file())
            self.assertEqual("arcgisonline" in styles, world["imagery"], world["id"])
        self.assertIn("lands_between", {world["id"] for world in self.worlds if world["imagery"]})
        self.assertIn("skyrim", {world["id"] for world in self.worlds if world["terrain"]})

    def test_day_and_night_artwork_is_staged_for_every_world(self):
        grid = json.loads((self.out / "poi/categories.json").read_text())
        rows = -(-len(grid["categories"]) // grid["columns"])
        for world in self.worlds:
            for name in (world["id"], world["id"] + "_night"):
                self.assertEqual((grid["columns"] * grid["cell"], rows * grid["cell"]), png_size(self.out / f"poi/{name}.png"))
                self.assertTrue((self.out / f"markers/{name}.png").is_file(), name)
        for file in grid["liberty"].values(): self.assertTrue((self.out / f"poi/liberty_blips/{file}.png").is_file(), file)

    def test_staging_twice_leaves_no_removed_files(self):
        stale = self.out / "poi/removed_world.png"
        stale.write_bytes(b"old")
        stage_data(ROOT, self.out)
        self.assertFalse(stale.exists())


if __name__ == "__main__": unittest.main()
