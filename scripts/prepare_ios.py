#!/usr/bin/env python3
"""Stage shared Android cartography and licence notices for the native iOS target.

--data-only stages everything except the artwork that needs macOS image tools, so the
shared data can be checked on any computer.
"""

import json
import plistlib
from pathlib import Path
import re
import shutil
import subprocess
import sys
from ios_cartography import map_font, prepare_style
from ios_catalogue import atlas_grid, liberty_icons, load_worlds, pattern_images, poi_categories, strings, style_names
from ios_clips import stage_clips
from ios_fonts import normalize_stratum
from ios_strings import stage_strings


ROOT = Path(__file__).resolve().parents[1]
MOTION = ("onboarding_globe_motion.mp4",)


def fresh(folder):
    if folder.exists(): shutil.rmtree(folder)
    folder.mkdir(parents=True)
    return folder


def stage_data(root, destination):
    root, destination = Path(root), Path(destination)
    destination.mkdir(parents=True, exist_ok=True)
    assets = root / "app/src/main/assets"
    worlds = load_worlds(root)
    categories = poi_categories(root)

    styles, patterns = fresh(destination / "styles"), fresh(destination / "patterns")
    for world in worlds:
        available, used = pattern_images(root, world["id"]), set()
        world.update(imagery=False, terrain=False)
        for name in style_names(world):
            style = prepare_style(json.loads((assets / f"styles/{name}.json").read_text()), world, categories)
            world.setdefault("mapFont", map_font(style))
            credits = " ".join(source.get("attribution", "") for source in style["sources"].values())
            world["imagery"] |= "Esri" in credits
            world["terrain"] |= "Mapzen" in credits
            if any("arcgisonline" in json.dumps(source) and "Esri" not in source.get("attribution", "") for source in style["sources"].values()):
                raise ValueError(f"{name}: satellite imagery without its credit")
            (styles / f"{name}.json").write_text(json.dumps(style, separators=(",", ":"), ensure_ascii=False))
            for layer in style["layers"]:
                for key, value in {**layer.get("paint", {}), **layer.get("layout", {})}.items():
                    if key.endswith("-pattern"): used |= set(strings(value))
        # Texture kits are drawn at twice their size; the older shared patterns are not.
        world["patterns"] = {name: 2 if available[name].parent.name == world["id"] else 1 for name in sorted(used)}
        for name in used: shutil.copyfile(available[name], patterns / f"{name}.png")

    icons, markers = fresh(destination / "poi"), fresh(destination / "markers")
    (icons / "liberty_blips").mkdir()
    for world in worlds:
        for name in (world["id"], world["id"] + "_night"):
            shutil.copyfile(assets / f"poi/{name}.png", icons / f"{name}.png")
            shutil.copyfile(assets / f"map-markers/{name}.png", markers / f"{name}.png")
    shutil.copyfile(assets / "player-markers/night_city.png", markers / "player_night_city.png")
    liberty = liberty_icons(root)
    for file in set(liberty.values()):
        shutil.copyfile(assets / f"poi/liberty_blips/radar_{file}.png", icons / f"liberty_blips/{file}.png")
    columns, cell = atlas_grid(root)
    (icons / "categories.json").write_text(json.dumps(
        {"columns": columns, "cell": cell, "liberty": liberty,
         "categories": [{key: category[key] for key in ("id", "label", "group")} for category in categories]}, indent=2) + "\n")

    (destination / "worlds.json").write_text(json.dumps(worlds, indent=2, ensure_ascii=False) + "\n")
    shutil.copytree(assets / "glyphs", fresh(destination / "glyphs"), dirs_exist_ok=True)
    fonts = destination / "fonts"
    shutil.copytree(root / "app/src/main/res/font", fresh(fonts), dirs_exist_ok=True)
    for name in ("stratum2_regular.ttf", "stratum2_bold.ttf"): normalize_stratum(fonts / name)
    stage_strings(root, fresh(destination / "strings"))
    stage_clips(root, fresh(destination / "voice"))
    shutil.copytree(assets / "cursor-models", fresh(destination / "cursors"), dirs_exist_ok=True)
    shutil.copytree(assets / "quest-sounds", fresh(destination / "quest-sounds"), dirs_exist_ok=True)
    motion = fresh(destination / "motion")
    for name in MOTION: shutil.copyfile(root / "app/src/main/res/raw" / name, motion / name)
    return worlds


def stage_notices(root, destination):
    notices = ["Waypoint\n\n" + (root / "LICENSE").read_text(),
               "Map data © OpenStreetMap contributors (ODbL). https://www.openstreetmap.org/copyright\n"
               "Map tiles: OpenFreeMap. https://openfreemap.org\n"
               "Terrain: Mapzen / Tilezen. https://www.mapzen.com/rights/\n"
               "Satellite imagery: Esri, Maxar, Earthstar Geographics, and the GIS User Community. https://www.esri.com\n"
               "MapLibre Native: BSD 2-Clause. https://github.com/maplibre/maplibre-native\n"
               "Ferrostar: BSD 3-Clause. https://github.com/stadiamaps/ferrostar\n"]
    for path in sorted((root / "docs/licenses").iterdir()) + sorted((root / "ios/ThirdPartyLicenses").iterdir()):
        if path.is_file(): notices.append(path.name + "\n\n" + path.read_text())
    (destination / "notices.txt").write_text("\n\n---\n\n".join(notices))


def stage_artwork(root, destination):
    """Needs macOS: decodes WebP and vector emblems, reads font names and sizes the app icon."""
    subprocess.run(["swift", str(root / "scripts/prepare_ios_art.swift"), str(root)], check=True)
    catalog = destination / "Assets.xcassets"
    catalog.mkdir(exist_ok=True)
    (catalog / "Contents.json").write_text(json.dumps({"info": {"version": 1, "author": "xcode"}}))
    icon = root / "docs/images/waypoint-icon.png"
    shutil.copyfile(icon, destination / "WaypointMark.png")
    for name, metadata in (
        ("WaypointMark.imageset", {"images": [{"filename": "icon.png", "idiom": "universal"}]}),
        ("AppIcon.appiconset", {"images": [{"filename": "icon.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}]})
    ):
        folder = catalog / name
        folder.mkdir(exist_ok=True)
        shutil.copyfile(icon, folder / "icon.png")
        if name == "AppIcon.appiconset":
            subprocess.run(["sips", "-z", "1024", "1024", str(folder / "icon.png")], check=True, capture_output=True)
        metadata["info"] = {"version": 1, "author": "xcode"}
        (folder / "Contents.json").write_text(json.dumps(metadata, indent=2) + "\n")


def stage_xtool_plist(root, destination):
    project = (root / "ios/project.yml").read_text()
    version = re.search(r"MARKETING_VERSION:\s*([0-9.]+)", project).group(1)
    build = re.search(r"CURRENT_PROJECT_VERSION:\s*([0-9]+)", project).group(1)
    with (root / "ios/Waypoint/Info.plist").open("rb") as stream:
        info = plistlib.load(stream)
    info.update({
        "CFBundleDevelopmentRegion": "en", "CFBundleExecutable": "Waypoint",
        "CFBundleIdentifier": "org.waypoint.ios", "CFBundleName": "Waypoint",
        "CFBundleShortVersionString": version, "CFBundleVersion": build,
        "CFBundleSupportedPlatforms": ["iPhoneOS"], "MinimumOSVersion": "17.0",
        "UIDeviceFamily": [1, 2],
    })
    with (destination / "Info-xtool.plist").open("wb") as stream:
        plistlib.dump(info, stream)


def main(arguments):
    destination = ROOT / "ios/Generated"
    worlds = stage_data(ROOT, destination)
    stage_notices(ROOT, destination)
    stage_xtool_plist(ROOT, destination)
    if "--data-only" not in arguments: stage_artwork(ROOT, destination)
    print(f"Staged {len(worlds)} worlds, day and night maps, icons, glyphs, patterns and notices in ios/Generated")


if __name__ == "__main__": main(sys.argv[1:])
