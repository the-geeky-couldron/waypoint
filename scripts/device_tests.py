#!/usr/bin/env python3
"""Choose the Android device tests for each CI emulator, and refuse a test class nobody runs.

`list <group>` prints the classes of one group for the test runner. `check` fails when a class is in no group,
in two groups, or no longer exists. The groups are in app/src/androidTest/device-tests.txt.
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
GROUPS = "app/src/androidTest/device-tests.txt"
BY_HAND = "by hand"


def read_groups(text: str) -> dict[str, dict[str, str]]:
    """Each group's classes, with the note after the name."""
    groups: dict[str, dict[str, str]] = {}
    current = None
    for number, line in enumerate(text.splitlines(), 1):
        line = line.split("#", 1)[0].strip()
        if not line:
            continue
        if heading := re.fullmatch(r"\[(.+)\]", line):
            current = groups.setdefault(heading.group(1), {})
            continue
        name, _, note = line.partition(" ")
        if current is None or not re.fullmatch(r"[\w.]+", name):
            raise ValueError(f"Line {number} is not a test class in a group: {line}")
        if name in current:
            raise ValueError(f"{name} is listed twice")
        current[name] = note.strip()
    return groups


def test_classes(root: Path) -> set[str]:
    found = set()
    for path in sorted((root / "app/src/androidTest/java").rglob("*.kt")):
        text = path.read_text(encoding="utf-8")
        package = re.search(r"^package ([\w.]+)", text, re.M)
        if "@Test" in text and package:
            found |= {f"{package.group(1)}.{name}" for name in re.findall(r"^(?:internal )?class (\w+)", text, re.M)}
    return found


def problems(groups: dict[str, dict[str, str]], classes: set[str]) -> list[str]:
    listed = [name for members in groups.values() for name in members]
    errors = [f"{name} runs nowhere. Add it to a group in {GROUPS}." for name in sorted(classes - set(listed))]
    errors += [f"{name} is listed but does not exist." for name in sorted(set(listed) - classes)]
    errors += [f"{name} is in more than one group." for name in sorted({name for name in listed if listed.count(name) > 1})]
    errors += [f"{name} is left to be run by hand without a reason." for name, note in groups.get(BY_HAND, {}).items() if not note]
    return errors


def main(arguments: list[str]) -> int:
    groups = read_groups((ROOT / GROUPS).read_text(encoding="utf-8"))
    if arguments == ["check"]:
        errors = problems(groups, test_classes(ROOT))
        print("\n".join(errors) or f"Every device test class has a place: {', '.join(f'{len(v)} {k}' for k, v in groups.items())}.")
        return 1 if errors else 0
    if len(arguments) == 2 and arguments[0] == "list" and arguments[1] in groups and arguments[1] != BY_HAND:
        print(",".join(groups[arguments[1]]))
        return 0
    print("Usage: device_tests.py check | list <group>", file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
