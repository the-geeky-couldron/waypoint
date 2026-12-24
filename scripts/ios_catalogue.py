"""Read the Android world catalogue without fixing its size to a release."""
import json
import re
from pathlib import Path

PACKAGE = "app/src/main/java/com/waypoint/app"
STYLE_NAME = re.compile(r"[a-z][a-z0-9_]*")
WAYPOINT_ACCENT = "D5F16C"
NIGHT_BLEND = "071018"
NIGHT_FOREGROUND = "F2F5EF"


def kotlin(root, name):
    """Find an Android source by file name, so moving it between packages does not break staging."""
    found = sorted((Path(root) / PACKAGE).rglob(name))
    if len(found) != 1:
        raise ValueError(f"Expected one Android source named {name}, found {len(found)}")
    return found[0].read_text()


def read_worlds(source):
    entries = re.findall(r'^\s*([A-Z][A-Z0-9_]*)\(', source, re.M)
    pattern = re.compile(
        r'([A-Z][A-Z0-9_]*)\("([^"]+)","([^"]+)",R\.string\.\w+,"([^"]+)",'
        r'Color\(0xFF([0-9A-Fa-f]{6})\),"(#[0-9A-Fa-f]{6})",Color\(0xFF([0-9A-Fa-f]{6})\)'
    )
    worlds = [dict(enum=enum, title=title, subtitle=subtitle, id=name, accentHex="#" + accent,
                   routeHex=route, groundHex="#" + ground)
              for enum, title, subtitle, name, accent, route, ground in pattern.findall(source)]
    if not worlds or [w["enum"] for w in worlds] != entries or len({w["id"] for w in worlds}) != len(worlds) or any(not STYLE_NAME.fullmatch(w["id"]) for w in worlds):
        raise ValueError("The Android world catalogue format changed or contains duplicate IDs")
    return worlds


def style_names(world):
    """Every map style Android can select for a world: day and night, and the raised Dark Zone map."""
    names = [world["id"], world["id"] + "_night"]
    return names + ["division_holo", "division_holo_night"] if world["id"] == "division" else names


def pattern_images(root, world_id):
    """Map images a style may name, as {image name: source file}, in Android's lookup order."""
    root = Path(root)
    drawables = root / "app/src/main/res/drawable-nodpi"
    images = {name: drawables / (name.replace("-", "_") + ".png")
              for name in ("paper-fibre", "pixel-grass", "pixel-stone", "pixel-water")}
    kit = root / "app/src/main/assets/map-textures" / world_id
    images.update({path.stem: path for path in sorted(kit.glob("*.png"))} if kit.is_dir() else {})
    return {name: path for name, path in images.items() if path.is_file()}


def strings(value):
    if isinstance(value, str): yield value
    elif isinstance(value, list):
        for item in value: yield from strings(item)


def png_size(path):
    header = Path(path).read_bytes()[:24]
    if header[:8] != b"\x89PNG\r\n\x1a\n": raise ValueError(f"Not a PNG: {path}")
    return int.from_bytes(header[16:20], "big"), int.from_bytes(header[20:24], "big")


def poi_categories(root):
    categories = json.loads((Path(root) / "app/src/main/assets/poi_categories.json").read_text())
    ids = [category["id"] for category in categories]
    if not ids or ids[0] != "place" or len(set(ids)) != len(ids) or any(not STYLE_NAME.fullmatch(name) for name in ids):
        raise ValueError("The Android map icon registry changed format")
    return categories


def atlas_grid(root):
    source = kotlin(root, "MapPoiCategories.kt")
    return tuple(int(re.search(rf"const val {name} = (\d+)", source).group(1)) for name in ("COLUMN_COUNT", "CELL_SIZE"))


def liberty_icons(root):
    block = kotlin(root, "Cartography.kt").split("filesByCategory = mapOf(", 1)[1].split("\n    )", 1)[0]
    icons = dict(re.findall(r'"(\w+)" to "(\w+)"', block))
    if not icons: raise ValueError("The Liberty City icon list changed format")
    return icons


def validate_worlds(root, worlds):
    root = Path(root)
    assets = root / "app/src/main/assets"
    chrome = (root / "ios/Waypoint/AtlasChrome.swift").read_text().split("private var composition:", 1)[1].split("default:", 1)[0]
    treatments = set(re.findall(r'"([a-z_]+)"', chrome))
    missing = []
    for world in worlds:
        name = world["id"]
        for label, path in [
            ("globe texture", assets / f"globe/textures/{name}.png"),
            ("map icons", assets / f"poi/{name}.png"),
            ("night map icons", assets / f"poi/{name}_night.png"),
            ("destination marker", assets / f"map-markers/{name}.png"),
            ("night destination marker", assets / f"map-markers/{name}_night.png"),
        ]:
            if not path.is_file(): missing.append(f"{name}: missing {label}")
        emblems = [root / f"app/src/main/res/{folder}/world_emblem_{name}.{suffix}"
                   for folder, suffix in [("drawable-nodpi", "webp"), ("drawable-nodpi", "png"), ("drawable", "xml")]]
        if not any(path.is_file() for path in emblems): missing.append(f"{name}: missing emblem")
        if name not in treatments: missing.append(f"{name}: missing native phone HUD")
        patterns = pattern_images(root, name)
        for style in style_names(world):
            style_path = assets / f"styles/{style}.json"
            if not style_path.is_file():
                missing.append(f"{name}: missing map style {style}")
                continue
            for layer in json.loads(style_path.read_text()).get("layers", []):
                for font in layer.get("layout", {}).get("text-font", []):
                    if not isinstance(font, str) or not (assets / "glyphs" / font / "0-255.pbf").is_file():
                        missing.append(f"{style}: missing bundled glyphs for {font}")
                for key, value in {**layer.get("paint", {}), **layer.get("layout", {})}.items():
                    if key.endswith("-pattern"):
                        missing += [f"{style}: missing pattern {image}" for image in strings(value) if image not in patterns]
    if missing: raise ValueError("\n".join(missing))


def validate_atlases(root, worlds):
    columns, cell = atlas_grid(root)
    count = len(poi_categories(root))
    expected = (columns * cell, -(-count // columns) * cell)
    folder = Path(root) / "app/src/main/assets/poi"
    for world in worlds:
        for name in (world["id"], world["id"] + "_night"):
            if (size := png_size(folder / f"{name}.png")) != expected:
                raise ValueError(f"{name}: map icon atlas is {size}, expected {expected}")
    if world_ids := {w["id"] for w in worlds} & {"liberty"}:
        categories = {category["id"] for category in poi_categories(root)}
        for category, file in liberty_icons(root).items():
            if category not in categories or not (folder / f"liberty_blips/radar_{file}.png").is_file():
                raise ValueError(f"{world_ids}: missing icon {file} for {category}")


def by_world(body, value):
    """Read `World.A,World.B->value` branches of a Kotlin when, including names split over lines."""
    return {name: found for names, found in re.findall(rf'((?:World\.\w+\s*,?\s*)+)->\s*{value}', body)
            for name in re.findall(r'World\.(\w+)', names)}


def typefaces(root, worlds):
    root = Path(root)
    source = kotlin(root, "WorldTypography.kt")
    fonts = dict(re.findall(r'^\s*(\w+)\(R\.font\.(\w+)', source, re.M))
    for role in ("titleTypeface", "readingTypeface"):
        body = source.split(f'fun World.{role}()', 1)[1].split('}', 1)[0]
        mapping = by_world(body, r'WorldTypeface\.(\w+)')
        fallback = re.search(r'else\s*->\s*WorldTypeface\.(\w+)', body).group(1)
        for world in worlds:
            font = fonts[mapping.get(world["enum"], fallback)]
            if not any((root / f"app/src/main/res/font/{font}.{extension}").is_file() for extension in ("ttf", "otf")):
                raise ValueError(f"{world['id']}: missing {role} font {font}")
            world[role] = font


def rgb(value):
    return [int(value[index:index + 2], 16) / 255 for index in (0, 2, 4)]


def hex_color(channels):
    return "".join(f"{round(max(0, min(1, channel)) * 255):02X}" for channel in channels)


def linear(channel):
    return channel / 12.92 if channel <= 0.04045 else ((channel + 0.055) / 1.055) ** 2.4


def encoded(channel):
    channel = max(0, min(1, channel))
    return channel * 12.92 if channel <= 0.0031308 else 1.055 * channel ** (1 / 2.4) - 0.055


def contrast(first, second):
    lights = sorted(sum(weight * linear(channel) for weight, channel in zip((0.2126, 0.7152, 0.0722), rgb(color)))
                    for color in (first, second))
    return (lights[1] + 0.05) / (lights[0] + 0.05)


def oklab(color):
    r, g, b = (linear(channel) for channel in rgb(color))
    l, m, s = (max(0, value) ** (1 / 3) for value in (
        0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b,
        0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b,
        0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b))
    return (0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
            1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
            0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)


def from_oklab(lab):
    lightness, a, b = lab
    l, m, s = (value ** 3 for value in (
        lightness + 0.3963377774 * a + 0.2158037573 * b,
        lightness - 0.1055613458 * a - 0.0638541728 * b,
        lightness - 0.0894841775 * a - 1.2914855480 * b))
    return hex_color(encoded(value) for value in (
        4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
        -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
        -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s))


def readable_ink(color, surface, minimum=4.5):
    """Android's questInk: move towards black or white until the text is readable on its panel."""
    if contrast(color, surface) >= minimum: return color
    target = "000000" if contrast("000000", surface) > contrast("FFFFFF", surface) else "FFFFFF"
    start, end = oklab(color), oklab(target)
    for step in range(1, 21):
        adjusted = from_oklab(a + (b - a) * step / 20 for a, b in zip(start, end))
        if contrast(adjusted, surface) >= minimum: return adjusted
    return target


def blend(first, second, amount):
    return hex_color(a * (1 - amount) + b * amount for a, b in zip(rgb(first), rgb(second)))


def palettes(root, worlds):
    source = kotlin(root, "GameHud.kt")
    try:
        body = source.split("private fun buildHudPalette(world:World,isNight:Boolean):HudPalette {", 1)[1].split("\n}", 1)[0]
        table, rules = body.split("\n    }", 1)
    except (IndexError, ValueError):
        raise ValueError("Review changed Android HUD palette format") from None
    # These values are repeated below, so stop if Android changes how it builds the night HUD.
    for expected in ("if(world==World.NIER)return base", f"Color(0xFF{NIGHT_BLEND}),.72f).copy(alpha=.97f)",
                     f"Color(0xFF{NIGHT_FOREGROUND})", "blendHudColor(brandBase.muted,Color.White,.32f)"):
        if expected not in rules: raise ValueError("Review changed Android night HUD rules: " + expected)
    if f"val accent = Color(0xFF{WAYPOINT_ACCENT})" not in kotlin(root, "WaypointColors.kt"):
        raise ValueError("Review the changed Waypoint accent colour")
    mapping, fallback = {}, None
    for names, colors_source in re.findall(r'([^\n]+?)->HudPalette\(([^\n]+)\)', table):
        colors = re.findall(r'Color\(0x([0-9A-Fa-f]{8})\)', colors_source)
        if len(colors) != 4: raise ValueError("Review changed Android HUD palette format")
        value = dict(zip(("panelHex", "foregroundHex", "accentHex", "mutedHex"), (color[2:].upper() for color in colors)))
        value["panelOpacity"] = int(colors[0][:2], 16) / 255
        if names.strip() == "else": fallback = value
        for name in re.findall(r'World\.(\w+)', names): mapping[name] = value
    if fallback is None: raise ValueError("Missing Android HUD palette fallback")
    for world in worlds:
        base = mapping.get(world["enum"], fallback)
        if world["enum"] == "NIER":
            world["hudPalette"] = world["nightPalette"] = base
            continue
        world["hudPalette"] = {**base, "accentHex": readable_ink(WAYPOINT_ACCENT, base["panelHex"])}
        surface = blend(base["panelHex"], NIGHT_BLEND, 0.72)
        world["nightPalette"] = {
            "panelHex": surface, "panelOpacity": 0.97, "foregroundHex": NIGHT_FOREGROUND,
            "accentHex": readable_ink(WAYPOINT_ACCENT, surface),
            "mutedHex": readable_ink(blend(base["mutedHex"], "FFFFFF", 0.32), surface),
        }


def number(value):
    return float(value.rstrip("f"))


def voice_effects(root):
    """The effect preset of every world, with the values each preset leaves at their defaults."""
    source = kotlin(root, "VoiceFx.kt")
    fields = r'(\w+)(?:: \w+)? = ([0-9.]+)f?'
    defaults = dict(re.findall(r'val ' + fields, source.split("data class VoiceFxPreset(", 1)[1].split("\n)", 1)[0]))
    effects = {}
    for names, values in re.findall(r'((?:World\.\w+,?\s*)+)->\s*VoiceFxPreset\(([^)]*)\)', source):
        chosen = dict(re.findall(fields, values))
        if not chosen or set(chosen) - set(defaults): raise ValueError("Review the voice effects of " + names)
        for name in re.findall(r'World\.(\w+)', names):
            effects[name] = {key: number(chosen.get(key, value)) for key, value in defaults.items()}
            for key in ("bitDepth", "holdSamples", "echoMs"): effects[name][key] = int(effects[name][key])
    return effects


def treatments(root, worlds):
    """Map framing, route line, vehicle and voice for each world."""
    cartography = kotlin(root, "Cartography.kt")
    decimal = r'([0-9]*\.?[0-9]+)f?'
    art = {name: dict(tilt=number(tilt), zoom=number(zoom), routeWidth=number(width), poiScale=number(scale),
                      marker=marker, player=player, lightLabels=light == "true")
           for name, tilt, zoom, width, scale, marker, player, light in re.findall(
               rf'World\.(\w+)->MapArt\({decimal},{decimal},{decimal},{decimal},MarkerArt\.(\w+),PlayerArt\.(\w+),(true|false)\)', cartography)}
    grammar = by_world(cartography.split("fun World.routeGrammar(", 1)[1].split("\n}", 1)[0], r'RouteGrammar\.(\w+)')
    dash_source = cartography.split("fun World.routeLineDash(", 1)[1].split("\n}", 1)[0]
    dashes = {name: [number(value) for value in values.split(",")]
              for name, values in re.findall(r'RouteGrammar\.(\w+)->arrayOf\(([^)]*)\)', dash_source)}
    livery = {name: dict(car=car, bike=bike, body=body, trim=trim, pixel="pixel=true" in flags, wire="wire=true" in flags)
              for name, car, bike, body, trim, flags in re.findall(
                  r'World\.(\w+) -> VehicleLivery\(WorldTransport\.(\w+),WorldTransport\.(\w+),"(#[A-Fa-f0-9]+)","(#[A-Fa-f0-9]+)"([^)]*)\)',
                  kotlin(root, "VehicleMarkers.kt"))}
    voices = {name: dict(openings=[opening], cues=[cue], arrivals=[arrival], pitch=number(pitch), rate=number(rate),
                         locale=locale, variant=int(variant or 0))
              for name, opening, cue, arrival, pitch, rate, locale, variant in re.findall(
                  rf'World\.(\w+) -> WorldVoiceStyle\("([^"]*)","([^"]*)","([^"]*)",{decimal},{decimal},"([A-Za-z-]+)"(?:,(\d+))?\)',
                  kotlin(root, "WorldVoice.kt"))}
    for name, body in re.findall(r'World\.(\w+) -> style\.withLines\((.*?)\)', kotlin(root, "WorldVoiceLines.kt"), re.S):
        lines = re.findall(r'"([^"]*)"', body)
        if name not in voices or len(lines) != 6: raise ValueError("Review voice lines for " + name)
        for index, key in enumerate(("openings", "cues", "arrivals")): voices[name][key] += lines[index * 2:index * 2 + 2]
    effects = voice_effects(root)
    for world in worlds:
        name = world["enum"]
        for label, values in (("map", art), ("vehicle", livery), ("voice", voices), ("voice effect", effects)):
            if name not in values: raise ValueError(f"Missing {label} treatment for {name}")
        if any(len(voices[name][key]) != 3 for key in ("openings", "cues", "arrivals")):
            raise ValueError("Missing voice lines for " + name)
        voices[name]["effect"] = effects[name]
        world.update(mapArt=art[name], vehicle=livery[name], voice=voices[name], routeDash=dashes[grammar.get(name, "SOLID")])


def map_keys(root, worlds):
    """Each world's own names and order for the map key, which lists the shared place categories."""
    source = kotlin(root, "WorldLegendProfiles.kt")
    def texts(values): return re.findall(r'"([^"]*)"', values)
    profiles = {name: (title, dict(re.findall(r'"(\w+)" to "([^"]*)"', aliases)))
                for name, title, aliases in re.findall(r'World\.(\w+) to WorldLegendProfile\("([^"]*)", mapOf\(([^)]*)\)\)', source)}
    orders = {name: texts(groups) for name, groups in re.findall(r'World\.(\w+) to listOf\(([^)]*)\)', source)}
    layouts = {name: layout.lower() for names, layout in re.findall(r'setOf\(([^)]*)\)\.associateWith \{ WorldLegendLayout\.(\w+) \}', source)
               for name in re.findall(r'World\.(\w+)', names)}
    keys = texts(source.split("val groupKeys = listOf(", 1)[1].split(")", 1)[0])
    headings = {name: texts(titles) for name, titles in re.findall(r'World\.(\w+) to groupTitles\(([^)]*)\)', source)}
    marks = {name: texts(labels) for name, labels in re.findall(r'World\.(\w+) to MapLegendNavigationLabels\(([^)]*)\)', source)}
    categories = poi_categories(root)
    if {category["group"] for category in categories} != set(keys): raise ValueError("Review the groups of the Android map key")
    for world in worlds:
        name = world["enum"]
        if any(name not in found for found in (profiles, orders, layouts, headings, marks)): raise ValueError("Missing map key for " + name)
        title, aliases = profiles[name]
        if (sorted(orders[name]) != sorted(keys) or len(headings[name]) != len(keys) or len(marks[name]) != 3
                or not aliases or set(aliases) - {category["id"] for category in categories}):
            raise ValueError("Review the map key for " + name)
        titles = dict(zip(keys, headings[name]))
        world["mapKey"] = dict(title=title, aliases=aliases, layout=layouts[name], groups=[dict(id=key, title=titles[key]) for key in orders[name]],
                               **dict(zip(("route", "position", "destination"), marks[name])))


def inspirations(root, worlds):
    names = dict(re.findall(r'World\.(\w+)->"([^"]+)"', kotlin(root, "GameHud.kt").split("fun World.inspiration()", 1)[1].split("\n}", 1)[0]))
    for world in worlds:
        if world["enum"] not in names: raise ValueError("Missing game name for " + world["enum"])
        world["inspiration"] = names[world["enum"]]


def load_worlds(root):
    worlds = read_worlds(kotlin(root, "World.kt"))
    validate_worlds(root, worlds)
    validate_atlases(root, worlds)
    typefaces(root, worlds)
    palettes(root, worlds)
    treatments(root, worlds)
    inspirations(root, worlds)
    map_keys(root, worlds)
    return worlds
