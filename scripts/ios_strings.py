"""Turn Android's translations into iOS string tables.

iOS looks a text up by its English wording, so any iPhone text worded exactly like Android's
is translated already. Wording that only the iPhone app uses lives in ios/Translations.
"""

import json
from pathlib import Path
import re
import xml.etree.ElementTree as ElementTree


LANGUAGES = {"en-GB": "values-en-rGB", "fr": "values-fr", "it": "values-it", "es": "values-es", "de": "values-de",
             "pt": "values-pt", "hi": "values-hi", "pl": "values-pl", "zh-Hans": "values-zh-rCN"}
# Where Android translates one English text in several ways, the wording that suits the phone screens.
PREFERRED = {"map_mode_walk", "onboarding_continue", "place_explore", "update_check_again", "search_places",
             "settings_group_voice", "settings_voice", "settings_side_left", "settings_side_right"}
PLACEHOLDER = re.compile(r"%(?:(\d+)\$)?([sd])")
# Must match ios/project.yml.
LOCATION_REASON = "Waypoint uses your location to show your position, preview routes and guide you to a destination."
ESCAPES = {"n": "\n", "t": "\t", "'": "'", '"': '"', "\\": "\\", "@": "@", "?": "?"}


def unescape(text):
    text = re.sub(r"\s+", " ", text).strip()
    if len(text) > 1 and text[0] == text[-1] == '"': text = text[1:-1]
    return re.sub(r"\\(?:u([0-9a-fA-F]{4})|(.))", lambda m: chr(int(m[1], 16)) if m[1] else ESCAPES[m[2]], text)


def read(folder):
    """Android's texts and plural forms in one language, by resource name."""
    texts, plurals = {}, {}
    for path in sorted(Path(folder).glob("*.xml")):
        for node in ElementTree.parse(path).getroot():
            if node.tag == "string": texts[node.get("name")] = unescape("".join(node.itertext()))
            elif node.tag == "plurals":
                plurals[node.get("name")] = {item.get("quantity"): unescape("".join(item.itertext())) for item in node}
    return texts, plurals


def key(text):
    """The key SwiftUI builds for an English text: its placeholders in order, without numbers."""
    return PLACEHOLDER.sub(lambda m: "%@" if m[2] == "s" else "%lld", text)


def value(text):
    return PLACEHOLDER.sub(lambda m: (f"%{m[1]}$" if m[1] else "%") + ("@" if m[2] == "s" else "lld"), text)


def tables(root):
    """{language: {English key: translation}}, including both forms of every counted text."""
    root = Path(root)
    english, english_plurals = read(root / "app/src/main/res/values")
    result = {}
    for language, folder in LANGUAGES.items():
        translated, plurals = read(root / "app/src/main/res" / folder)
        table = {}
        for name in sorted(english, key=lambda name: (name not in PREFERRED, name.startswith("car_"), name)):
            table.setdefault(key(english[name]), value(translated[name]))
        for name, forms in english_plurals.items():
            # The app chooses between the two English wordings itself, so each needs its own entry.
            for quantity, text in forms.items():
                translation = plurals[name].get(quantity, plurals[name]["other"])
                # "Quest complete" passes no number, so a language that states it needs the 1 written out.
                if quantity == "one" and not PLACEHOLDER.search(text): translation = PLACEHOLDER.sub("1", translation)
                table.setdefault(key(text), value(translation))
        own = json.loads((root / f"ios/Translations/{language}.json").read_text()) if (root / f"ios/Translations/{language}.json").exists() else {}
        for text, translation in own.items(): table[key(text)] = value(translation)
        # A number may reach a text already formatted, which changes the key.
        for text in [text for text in table if "%lld" in text]:
            table.setdefault(text.replace("%lld", "%@"), re.sub(r"%(\d+\$)?lld", r"%\1@", table[text]))
        result[language] = table
    return result


def quoted(text):
    return '"' + text.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'


def stage_strings(root, destination):
    """Writes one .lproj folder per language; `destination` must already be empty."""
    everything = tables(root)
    english = {text: text for table in everything.values() for text in table}
    for language, table in {"en": english, **everything}.items():
        folder = Path(destination) / f"{language}.lproj"
        folder.mkdir(parents=True)
        (folder / "Localizable.strings").write_text("".join(f"{quoted(text)} = {quoted(table[text])};\n" for text in sorted(table)))
        # iOS reads the permission question from its own table.
        (folder / "InfoPlist.strings").write_text(f"NSLocationWhenInUseUsageDescription = {quoted(table[LOCATION_REASON])};\n")
    return sorted(everything)


# Calls whose first argument is shown to people, and values that reach the screen later through `tr`.
SHOWN = re.compile(r"\b(?:Text|Button|Label|Toggle|Picker|Section|LabeledContent|TextField|DatePicker|PhotosPicker|Link|ShareLink|Stepper|NavigationLink|Menu|DisclosureGroup|ProgressView|ContentUnavailableView|navigationTitle|"
                   r"accessibilityLabel|accessibilityHint|alert|confirmationDialog|tr|tool|action|find|nearby|pixelSlot|control|bar)\(|"
                   r"\b(?:prompt|localized): |LabeledContent\(\"[^\"]*\", value: |\bbecause: |\b(?:message|[pP]roblem|placesProblem|error|city|notice) = |\bLocalized\w+\W+(?:switch self )?")
CORE = re.compile(r'(?:return |note = |\? |: )(?=")')
CORE_FILES = ("Models.swift", "MapAppearance.swift", "PlaceSearch.swift", "NavigationImport.swift", "MapControls.swift")


def literal(source, index):
    """The literal opening at `index`, with every interpolation written as `%`, and where it ends."""
    text, index = "", index + 1
    while source[index] != '"':
        if source.startswith("\\(", index):
            depth, index = 1, index + 2
            while depth:
                depth += {"(": 1, ")": -1}.get(source[index], 0)
                index += 1
            text += "%"
        elif source[index] == "\\":
            text += {"n": "\n"}.get(source[index + 1], source[index + 1])
            index += 2
        else:
            text += source[index]
            index += 1
    return text, index + 1


def literals(source, core=False):
    """English texts in Swift source, including both sides of an either/or."""
    for match in (CORE if core else SHOWN).finditer(source):
        index, depth, compared = match.end(), 0, False
        while index < len(source):
            letter = source[index]
            if letter == '"':
                text, index = literal(source, index)
                # `title == "Search"` is a comparison, not something to read.
                if not compared and re.search(r"[^\W\d_]{2}", text): yield text
                compared = False
                if core: break
                continue
            if letter in "([": depth += 1
            elif letter in ")]":
                depth -= 1
                if depth < 0: break
            elif depth == 0 and letter in ",{}\n;": break
            elif source.startswith("==", index): compared = True
            elif letter in "?|&": compared = False
            elif source.startswith("systemImage:", index) or source.startswith("systemName:", index) or source.startswith("verbatim:", index): break
            index += 1


def plain(text):
    return re.sub(r"%(\d+\$)?(lld|@|[sd])", "%", text)


# Names, units and artwork wording that stay the same in every language, as on Android.
UNTRANSLATED = {"MapLibre", "MapLibre Native", "OpenFreeMap", "© OpenStreetMap", "XP", "mph", "km/h", "Core Location"}


def missing(root):
    """{language: texts shown by the app that have no translation}."""
    root, shown = Path(root), set()
    for path in sorted((root / "ios/Waypoint").glob("*.swift")):
        if path.name not in ("TripFixture.swift", "ReleaseNotesView.swift"): shown |= set(literals(path.read_text()))
    for name in CORE_FILES:
        shown |= {text for text in literals((root / "ios/WaypointKit/Sources/WaypointKit" / name).read_text(), core=True) if text[0].isupper()}
    # Themed HUD titles are drawn in capitals as artwork, and a lone % is a value.
    shown = {text for text in shown - UNTRANSLATED if re.search(r"[a-z]", text)}
    return {language: sorted(shown - {plain(text) for text in table}) for language, table in tables(root).items()}
