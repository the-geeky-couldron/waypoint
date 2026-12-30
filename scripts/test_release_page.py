"""Tests for semantic release-page and offline-safe navigation contracts."""

from pathlib import Path
import tempfile
import unittest

from check_release_page import validate_document, validate_journey_page, validate_release_site


REPO = Path(__file__).resolve().parents[1]


class ReleasePageTests(unittest.TestCase):
    def test_current_release_site_is_complete(self):
        errors = validate_release_site(REPO / "docs")
        self.assertEqual([], errors)

    def test_document_rejects_missing_local_media_and_bad_heading_order(self):
        with tempfile.TemporaryDirectory() as temporary:
            docs = Path(temporary) / "docs"
            page_dir = docs / "releases"
            page_dir.mkdir(parents=True)
            page = page_dir / "test.html"
            page.write_text(
                "<!doctype html><html lang='en'><head><title>Test</title>"
                "<meta name='viewport' content='width=device-width'></head><body>"
                "<a href='#main-content'>Skip</a><main id='main-content'>"
                "<h1>Release</h1><h3>Skipped level</h3><img src='../missing.webp'>"
                "</main></body></html>",
                encoding="utf-8",
            )
            errors = validate_document(page, docs)
            self.assertTrue(any("skips a heading level" in error for error in errors))
            self.assertTrue(any("missing local target" in error for error in errors))

    def test_journey_page_must_give_the_latest_release_one_name_and_one_date(self):
        def page(name, opening, entry):
            return (f'<strong data-current-release>{name}</strong><time data-current-date datetime="{opening}">{opening}</time>'
                    f'<li data-release-tag="v1.2.3" data-published="{entry}"><time datetime="{entry}">{entry}</time></li>')

        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / "milestones.html"
            for text, mistakes in ((page("v1.2.3", "2026-12-30", "2026-12-30"), 0), (page("v1.2.3", "2026-12-25", "2026-12-30"), 1),
                                   (page("v1.2.2", "2026-12-30", "2026-12-30"), 1), ("<p>No release</p>", 1)):
                path.write_text(text, encoding="utf-8")
                self.assertEqual(mistakes, len(validate_journey_page(path, "1.2.3")), text)


if __name__ == "__main__":
    unittest.main()
