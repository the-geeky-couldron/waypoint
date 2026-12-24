import json
from pathlib import Path
import re
import tempfile
import unittest

import ios_strings
from ios_strings import LANGUAGES, key, literals, stage_strings, tables, unescape, value

ROOT = Path(__file__).resolve().parents[1]


class IOSStringsTests(unittest.TestCase):
    def test_every_android_language_is_staged(self):
        folders = {path.name for path in (ROOT / "app/src/main/res").glob("values-*") if (path / "strings.xml").exists()}
        self.assertEqual(set(LANGUAGES.values()), folders)

    def test_placeholders_become_swiftui_keys(self):
        self.assertEqual(key("Walk %1$d min (%2$d m) to %3$s"), "Walk %lld min (%lld m) to %@")
        self.assertEqual(value("%3$s: %1$d Min."), "%3$@: %1$lld Min.")
        self.assertEqual(key("%1$d%%"), "%lld%%")
        self.assertEqual(unescape(r" Couldn\'t  open \u201cit\u201d\nTry again "), "Couldn't open “it”\nTry again")

    def test_translations_keep_every_placeholder(self):
        for language, table in tables(ROOT).items():
            self.assertGreater(len(table), 700, language)
            self.assertEqual(table["%lld min"].count("%"), 1, language)
            for text, translation in table.items():
                self.assertTrue(translation, (language, text))
                wanted = re.findall(r"%(?:\d+\$)?(lld|@)", text)
                found = re.findall(r"%(?:\d+\$)?(lld|@)", translation)
                # A singular may spell its number out, but nothing may ask for a value the app does not give.
                self.assertFalse([kind for kind in set(found) if found.count(kind) > wanted.count(kind)], (language, text, translation))
                if len(wanted) > 1 and found: self.assertTrue(re.search(r"%\d+\$", translation), (language, text, translation))

    def test_own_translations_cover_the_same_texts_in_every_language(self):
        texts = {language: set(json.loads((ROOT / f"ios/Translations/{language}.json").read_text())) for language in LANGUAGES}
        for language, own in texts.items(): self.assertEqual(own, texts["de"], language)

    def test_every_text_the_app_shows_is_translated(self):
        for language, texts in ios_strings.missing(ROOT).items(): self.assertEqual(texts, [], language)

    def test_reads_texts_from_swift(self):
        self.assertEqual(list(literals('Button(route == nil ? "Preview" : "Start") {}; tr(title == "Search" ? "Search places" : title)')),
                         ["Preview", "Start", "Search places"])
        source = 'Text("To \\(place.name(at: 1))"); Text(verbatim: "·"); Button("Done") { }; let a = String(localized: "An \\"icon\\""); Image("icon")'
        self.assertEqual(list(literals(source)), ["To %", "Done", 'An "icon"'])

    def test_tables_are_written_for_ios(self):
        with tempfile.TemporaryDirectory() as folder:
            self.assertEqual(len(stage_strings(ROOT, folder)), len(LANGUAGES))
            german = (Path(folder) / "de.lproj/Localizable.strings").read_text()
            self.assertRegex(german, r'(?m)^"Done" = "Fertig";$')
            permission = (Path(folder) / "de.lproj/InfoPlist.strings").read_text()
            self.assertRegex(permission, r'^NSLocationWhenInUseUsageDescription = "Waypoint [^"]+";\n$')
            self.assertNotIn(ios_strings.LOCATION_REASON, permission)
            self.assertIn(f"NSLocationWhenInUseUsageDescription: {ios_strings.LOCATION_REASON}\n", (ROOT / "ios/project.yml").read_text())
            for line in german.splitlines(): self.assertRegex(line, r'^"(?:[^"\\]|\\.)*" = "(?:[^"\\]|\\.)*";$')


if __name__ == "__main__": unittest.main()
