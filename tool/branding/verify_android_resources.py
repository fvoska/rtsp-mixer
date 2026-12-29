#!/usr/bin/env python3
"""Verify the Android launcher aliases, icon layers and splash styles.

What it catches would not show before the app is on a phone: no launcher icon
at all, two of them, or a resource that exists only for night or for one
Android version.

Checks:
  - the main manifest has exactly one enabled launcher component, and the
    names home-screen shortcuts and LookSwitch rely on exist
  - each alias points at the real activity and carries its NormalTheme
  - the class behind that activity exists, and LookSwitch uses the same names
  - every @mipmap/@drawable/@style/@color that is mentioned exists in a folder
    that applies to every device the mention applies to

Run:  python3 tool/branding/verify_android_resources.py
"""

from __future__ import annotations

import pathlib
import re
import sys
import xml.etree.ElementTree as ET

REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]
SRC = REPO_ROOT / "android" / "app" / "src"
RES = SRC / "main" / "res"
KOTLIN = SRC / "main" / "kotlin" / "tech" / "voska" / "rtsp_mixer"
PACKAGE = "tech.voska.rtsp_mixer"

A = "{http://schemas.android.com/apk/res/android}"
TOOLS = "{http://schemas.android.com/tools}"
ACTIVITY = ".RoomtoneActivity"
ENABLED_ALIAS = ".MainActivity"
DISABLED_ALIAS = ".PlainLauncher"
NORMAL_THEME = "io.flutter.embedding.android.NormalTheme"

DENSITIES = {"mdpi", "hdpi", "xhdpi", "xxhdpi", "xxxhdpi", "anydpi"}
REFERENCE = re.compile(r"^@(mipmap|drawable|style|color)/([\w.]+)$")


def is_launcher(component: ET.Element) -> bool:
    for f in component.findall("intent-filter"):
        actions = {e.get(A + "name") for e in f.findall("action")}
        categories = {e.get(A + "name") for e in f.findall("category")}
        if (
            "android.intent.action.MAIN" in actions
            and "android.intent.category.LAUNCHER" in categories
        ):
            return True
    return False


def check_manifest(failures: list[str]) -> None:
    app = ET.parse(SRC / "main" / "AndroidManifest.xml").getroot().find("application")
    if app is None:
        failures.append("main manifest: no <application>")
        return
    # Elements tagged for removal never reach the app.
    parts = [
        e
        for e in app
        if e.tag in ("activity", "activity-alias") and e.get(TOOLS + "node") != "remove"
    ]
    names = [e.get(A + "name") for e in parts]
    enabled = [
        e.get(A + "name")
        for e in parts
        if is_launcher(e) and e.get(A + "enabled", "true") == "true"
    ]
    if enabled != [ENABLED_ALIAS]:
        failures.append(f"enabled launchers are {enabled}, want [{ENABLED_ALIAS!r}]")

    for alias in (ENABLED_ALIAS, DISABLED_ALIAS):
        if names.count(alias) != 1:
            failures.append(f"alias {alias} is declared {names.count(alias)} times")
            continue
        e = parts[names.index(alias)]
        if e.tag != "activity-alias" or not is_launcher(e):
            failures.append(f"{alias} is not an alias with a launcher filter")
        if e.get(A + "targetActivity") != ACTIVITY:
            failures.append(f"{alias} does not target {ACTIVITY}")
        if ACTIVITY in names and names.index(ACTIVITY) > names.index(alias):
            failures.append(f"{ACTIVITY} must be declared before {alias}")
        if e.get(A + "exported") != "true":
            failures.append(f"{alias} is not exported")
        if NORMAL_THEME not in {m.get(A + "name") for m in e.findall("meta-data")}:
            failures.append(f"{alias} lacks the {NORMAL_THEME} meta-data")
    if names.count(ACTIVITY) != 1:
        failures.append(f"{ACTIVITY} is declared {names.count(ACTIVITY)} times")

    source = KOTLIN / f"{ACTIVITY[1:]}.kt"
    if not source.is_file() or f"class {ACTIVITY[1:]}" not in source.read_text("utf-8"):
        failures.append(f"no class {ACTIVITY[1:]} in {source.name}")
    switch = (KOTLIN / "LookSwitch.kt").read_text("utf-8")
    for alias in (ENABLED_ALIAS, DISABLED_ALIAS):
        if f'"{PACKAGE}{alias}"' not in switch:
            failures.append(f"LookSwitch.kt does not know {alias}")
    if not failures:
        print(f"ok   one enabled launcher ({ENABLED_ALIAS}), both aliases -> {ACTIVITY}")


def qualifiers(folder: str) -> frozenset[str]:
    """What restricts a folder. Density does not: the system scales."""
    return frozenset(q for q in folder.split("-")[1:] if q not in DENSITIES)


def resources() -> dict[tuple[str, str], set[frozenset[str]]]:
    """(type, name) -> the qualifier sets it is defined for."""
    found: dict[tuple[str, str], set[frozenset[str]]] = {}
    for path in sorted(RES.rglob("*")):
        if not path.is_file():
            continue
        folder = path.parent.name
        where = qualifiers(folder)
        if folder.split("-")[0] == "values":
            for e in ET.parse(path).getroot():
                kind = e.get("type") if e.tag == "item" else e.tag
                found.setdefault((str(kind), str(e.get("name"))), set()).add(where)
        else:
            found.setdefault((folder.split("-")[0], path.stem), set()).add(where)
    return found


def mentions() -> list[tuple[pathlib.Path, frozenset[str], str, str]]:
    """(file, the qualifiers it applies for, type, name) of each reference."""
    out = []
    files = [(p, frozenset()) for p in sorted(SRC.glob("*/AndroidManifest.xml"))]
    files += [(p, qualifiers(p.parent.name)) for p in sorted(RES.rglob("*.xml"))]
    for path, where in files:
        for e in ET.parse(path).getroot().iter():
            values = [*e.attrib.values(), (e.text or "").strip()]
            if e.tag == "style" and re.match(r"^\w", e.get("parent", "")):
                values.append(f"@style/{e.get('parent')}")
            for value in values:
                m = REFERENCE.match(value)
                if m:
                    out.append((path, where, m[1], m[2]))
    for path in sorted(KOTLIN.glob("*.kt")):
        for kind, name in re.findall(
            r"\bR\.(mipmap|drawable|style|color)\.(\w+)", path.read_text("utf-8")
        ):
            out.append((path, frozenset(), kind, name))
    return out


def check_references(failures: list[str]) -> None:
    defined = resources()
    seen = mentions()
    for path, where, kind, name in seen:
        folders = defined.get((kind, name), set())
        # A definition serves the mention if nothing restricts it further.
        if not any(f <= where for f in folders):
            rel = path.relative_to(REPO_ROOT)
            state = "only for " + str([sorted(f) for f in folders]) if folders else "missing"
            failures.append(f"{rel}: @{kind}/{name} is {state}")
    print(f"ok   looked up {len(seen)} references to {len({s[2:] for s in seen})} resources")


def main() -> int:
    failures: list[str] = []
    try:
        check_manifest(failures)
        check_references(failures)
    except (ET.ParseError, OSError) as e:
        failures.append(str(e))

    for f in failures:
        print(f"FAIL: {f}")
    if failures:
        return 1
    print("\nAndroid launcher, icon and splash resources verified.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
