#!/usr/bin/env python3
"""Print failed device tests, so the CI log names them without downloading the report."""
import sys
from pathlib import Path
from xml.etree import ElementTree

MAX_LINES = 25


def failures(root: Path):
    for report in sorted(root.rglob("*.xml")):
        try:
            cases = ElementTree.parse(report).getroot().iter("testcase")
        except ElementTree.ParseError:
            continue
        for case in cases:
            for problem in [*case.findall("failure"), *case.findall("error")]:
                yield f"{case.get('classname')}.{case.get('name')}", (problem.text or problem.get("message") or "").strip()


def main() -> int:
    found = list(failures(Path(sys.argv[1])))
    for name, detail in found:
        print(f"FAILED {name}")
        for line in detail.splitlines()[:MAX_LINES]:
            print(f"    {line}")
    print(f"{len(found)} failed device test(s) reported")
    return 0


if __name__ == "__main__":
    sys.exit(main())
