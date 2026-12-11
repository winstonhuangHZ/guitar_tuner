#!/usr/bin/env python3
"""Check source keys, Apple .strings resources and compatible printf arguments."""
import json
import plistlib
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LOCALES = ("en", "zh-Hans")
QUOTED = r'"(?:[^"\\]|\\.)*"'
PAIR = re.compile(rf"({QUOTED})\s*=\s*({QUOTED});")
FORMAT = re.compile(r"%(?:(\d+)\$)?[-+ #0]*(?:\d+)?(?:\.\d+)?(@|[fdi])")


def read_strings(path):
    entries = {}
    for number, row in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        if not row.strip() or row.lstrip().startswith("//"):
            continue
        match = PAIR.fullmatch(row.strip())
        assert match, f"{path}:{number}: invalid .strings row"
        key, value = map(json.loads, match.groups())
        assert key not in entries and value, f"{path}:{number}: duplicate key or empty value: {key}"
        entries[key] = value
    return entries


def arguments(value):
    return sorted(
        (int(position) if position else ordinal, kind)
        for ordinal, (position, kind) in enumerate(FORMAT.findall(value), 1)
    )


def main():
    resources = ROOT / "Sources/GuitarTunerUI/Resources"
    english, chinese = (
        read_strings(resources / f"{locale}.lproj/Localizable.strings") for locale in LOCALES
    )
    assert english.keys() == chinese.keys(), "shared localization sets differ"
    for key in english:
        assert english[key] == key, f"English key differs from its fallback: {key}"
        assert arguments(english[key]) == arguments(chinese[key]), f"format arguments differ: {key}"

    literal_usage = re.compile(
        rf'(?:ToolkitStrings\.(?:text|format)\(|\b(?:ToolkitPage|ToolkitSection|ToolkitMetric|ToolkitChoiceGroup)\(title:\s*)({QUOTED})'
    )
    checked = set()
    for folder in ("GuitarTunerUI", "GuitarTunerMac"):
        for path in (ROOT / "Sources" / folder).glob("*.swift"):
            source = path.read_text(encoding="utf-8")
            keys = [json.loads(token) for token in literal_usage.findall(source) if r"\(" not in token]
            for key in keys:
                if key not in english and "ToolkitStrings." not in source:
                    # Later-pass screens still use their original SwiftUI fallback.
                    continue
                assert key in english, f"{path.name}: missing key {key!r}"
                checked.add(key)

    for locale in LOCALES:
        with (resources / f"{locale}.lproj/Localizable.stringsdict").open("rb") as handle:
            plural = plistlib.load(handle)["Playable chord count"]
        assert plural["NSStringLocalizedFormatKey"] == "%#@chords@"
        rule = plural["chords"]
        assert rule["NSStringFormatSpecTypeKey"] == "NSStringPluralRuleType"
        assert rule["NSStringFormatValueTypeKey"] == "lld" and "%lld" in rule["other"]
        if locale == "en":
            assert "%lld" in rule["one"]

    for platform in ("iOS", "macOS"):
        app = ROOT / "Platforms" / platform
        with (app / "Info.plist").open("rb") as handle:
            info = plistlib.load(handle)
        assert info["CFBundleDevelopmentRegion"] == "en"
        assert set(info["CFBundleLocalizations"]) == set(LOCALES)
        for locale in LOCALES:
            strings = read_strings(app / "Resources" / f"{locale}.lproj/InfoPlist.strings")
            assert strings.keys() == {"CFBundleDisplayName", "NSMicrophoneUsageDescription"}

    print(f"{len(english)} shared keys per locale; {len(checked)} literal source keys checked; both app plists verified")


if __name__ == "__main__":
    main()
