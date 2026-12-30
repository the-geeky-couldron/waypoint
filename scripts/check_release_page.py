#!/usr/bin/env python3
"""Check the public release page's structure, accessibility hooks and local links."""

from html.parser import HTMLParser
from pathlib import Path
import re
from urllib.parse import urlsplit


class PageParser(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.tags = []
        self.ids = []
        self.headings = []
        self.images = []
        self.links = []
        self.metas = []
        self.title_text = ""
        self.in_title = False

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        self.tags.append((tag, attrs))
        if "id" in attrs:
            self.ids.append(attrs["id"])
        if tag in {"h1", "h2", "h3"}:
            self.headings.append((tag, attrs.get("id", "")))
        if tag == "img":
            self.images.append(attrs.get("src", ""))
        if tag in {"a", "link"}:
            self.links.append(attrs.get("href", ""))
        if tag == "meta":
            self.metas.append(attrs)
        if tag == "title":
            self.in_title = True

    def handle_endtag(self, tag):
        if tag == "title":
            self.in_title = False

    def handle_data(self, data):
        if self.in_title:
            self.title_text += data.strip()


def validate_document(path: Path, docs_root: Path) -> list[str]:
    errors = []
    if not path.is_file():
        return [f"Missing release page: {path.relative_to(docs_root)}"]
    source = path.read_text(encoding="utf-8")
    parser = PageParser()
    parser.feed(source)
    attributes = {(tag, key, value) for tag, attrs in parser.tags for key, value in attrs.items()}

    if not re.search(r"<html\b[^>]*\blang=['\"]en['\"]", source, re.IGNORECASE):
        errors.append(f"{path.name} must declare English as its document language")
    if not parser.title_text.strip():
        errors.append(f"{path.name} needs a page title")
    if not any(tag == "meta" and attrs.get("name", "").lower() == "viewport" for tag, attrs in parser.tags):
        errors.append(f"{path.name} needs a viewport meta tag")
    if parser.ids.count("main-content") != 1 or ("a", "href", "#main-content") not in attributes:
        errors.append(f"{path.name} needs a skip link to one main-content landmark")
    if len(parser.ids) != len(set(parser.ids)):
        errors.append(f"{path.name} has duplicate id attributes")

    previous_level = 0
    for tag, _ in parser.headings:
        level = int(tag[1])
        if level > previous_level + 1:
            errors.append(f"{path.name} skips a heading level before {tag}")
            break
        previous_level = level
    if parser.headings and parser.headings[0][0] != "h1":
        errors.append(f"{path.name} must start its heading outline with h1")

    for reference in parser.images + parser.links:
        if not reference or reference.startswith("#"):
            continue
        parsed = urlsplit(reference)
        if parsed.scheme or parsed.netloc or reference.startswith("//"):
            continue
        target = (path.parent / parsed.path).resolve()
        try:
            target.relative_to(docs_root.resolve())
        except ValueError:
            errors.append(f"{path.name} links outside docs/: {reference}")
            continue
        if parsed.path and not target.exists():
            errors.append(f"{path.name} has a missing local target: {reference}")

    return errors


def validate_journey_page(path: Path, version: str) -> list[str]:
    """The journey page names the latest release twice, in its opening and in its timeline. Both must agree."""
    source = path.read_text(encoding="utf-8")
    errors = [f"{path.name} names {shown} as the latest release, not v{version}"
              for shown in re.findall(r"<(?:strong|span) data-current-release(?:-inline)?>([^<]*)<", source) if shown != f"v{version}"]
    opening = re.search(r'<time data-current-date datetime="([^"]*)">([^<]*)</time>', source)
    entry = re.search(rf'data-release-tag="v{re.escape(version)}" data-published="([^"]*)">.*?<time datetime="([^"]*)">([^<]*)</time>', source, re.DOTALL)
    if not opening or not entry:
        errors.append(f"{path.name} needs the date of v{version} in its opening and in its timeline")
    elif len({opening[1], entry[1], entry[2]}) > 1 or opening[2] != entry[3]:
        errors.append(f"{path.name} dates v{version} {opening[2]} in its opening and {entry[3]} in its timeline")
    return errors


def validate_release_site(docs_root: Path, version: str | None = None) -> list[str]:
    if version is None:
        version_file = docs_root.parent / "version.properties"
        values = dict(line.split("=", 1) for line in version_file.read_text(encoding="utf-8").splitlines() if "=" in line)
        version = values["VERSION_NAME"]
    errors = []
    journey = docs_root / "milestones.html"
    if journey.is_file():
        errors.extend(validate_journey_page(journey, version))
    versioned = docs_root / "releases" / f"{version}.html"
    current = docs_root / "releases" / "current.html"
    for page in (versioned, current):
        errors.extend(validate_document(page, docs_root))
    if versioned.is_file():
        source = versioned.read_text(encoding="utf-8")
        required_by_version = {
            "2.7.0": ("Smoother motion on car displays", "Zoom where you choose", "Credits for the fixes"),
            "2.7.5": ("Three vehicle models for the phone map", "Keep 2D or 3D tilt in your control", "Credits for the feature"),
            "2.8.0": ("Trevor guides your drive through Los Santos", "A steady navigation camera", "A clearer 3D cursor preview"),
            "2.8.1": ("Choose English or French in Settings", "Adjust navigation voice volume separately", "Credits for the features"),
            "2.8.2": ("Festive Christmas and New Year 2027 theme", "Auto-disappears on 2 January 2027", "Faster GitHub Actions CI"),
            "2.8.3": ("Adaptive map name size", "Wider Android Auto routes and setup guide", "Credits for this release"),
            "2.9.0": ("Routing works again on Android 8 and 9", "Import your own cursor", "Credits for this release"),
            "3.0.0": ("Waypoint comes to iPhone", "Two faulty clips are gone", "Credits for this release"),
            "3.0.1": ("See the next turn sooner", "Repaired map icons", "The same view on iPhone"),
            "3.0.2": ("The street name is not the turn", "The map stays under your finger", "Credits for this release"),
            "3.0.3": ("Choose Polski in Settings", "Headings that fit", "Credits for this release"),
        }
        required_sections = required_by_version.get(version, (f"Waypoint {version}",))
        for required in required_sections:
            if required not in source:
                errors.append(f"{versioned.name} is missing the '{required}' release section")
    if current.is_file():
        source = current.read_text(encoding="utf-8")
        if not re.search(rf"url=['\"]?{re.escape(version)}\.html", source, re.IGNORECASE):
            errors.append(f"current.html must redirect to {version}.html")
        if not re.search(rf"href=['\"]{re.escape(version)}\.html['\"]", source, re.IGNORECASE):
            errors.append("current.html must include an accessible link to the versioned release page")
    return errors


def main() -> None:
    root = Path(__file__).resolve().parents[1] / "docs"
    errors = validate_release_site(root)
    if errors:
        raise SystemExit("\n".join(f"- {error}" for error in errors))
    version = dict(line.split("=", 1) for line in (root.parent / "version.properties").read_text(encoding="utf-8").splitlines() if "=" in line)["VERSION_NAME"]
    print(f"Waypoint {version} release page and local assets verified")


if __name__ == "__main__":
    main()
