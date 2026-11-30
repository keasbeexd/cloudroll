#!/usr/bin/env python3
"""Lists the strings in an exported .xcloc/.xliff that have no translation.

Usage: check-localizations.py <export folder> [--strict]
Prints every source string (one per line) without a target, per language, so a
translator (or the next commit) knows what to add to src/Localizable.xcstrings.
With --strict it exits 1 when anything is missing.
"""
import pathlib
import sys
import xml.etree.ElementTree as ET

NS = {"x": "urn:oasis:names:tc:xliff:document:1.2"}


def main() -> int:
    root = pathlib.Path(sys.argv[1])
    strict = "--strict" in sys.argv
    missing_total = 0
    for xliff in sorted(root.rglob("*.xliff")):
        tree = ET.parse(xliff)
        missing, total = [], 0
        for file in tree.getroot().findall("x:file", NS):
            language = file.get("target-language", "?")
            for unit in file.iter(f"{{{NS['x']}}}trans-unit"):
                if unit.get("translate") == "no":
                    continue
                source = unit.find("x:source", NS)
                # Empty strings (e.g. a blank title) need no translation.
                if source is None or not (source.text or "").strip():
                    continue
                total += 1
                target = unit.find("x:target", NS)
                if target is None or not (target.text or "").strip():
                    missing.append(f"{file.get('original')}: {source.text}")
        print(f"== {xliff.name} ({language}): {total} strings, {len(missing)} without a translation")
        for line in missing:
            print("   " + line)
        missing_total += len(missing)
    return 1 if strict and missing_total else 0


if __name__ == "__main__":
    sys.exit(main())
