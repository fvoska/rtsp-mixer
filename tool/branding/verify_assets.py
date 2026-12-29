#!/usr/bin/env python3
"""Verify the generated branding images are valid, correctly sized, not blank.

A silently blank or mis-sized icon looks like a successful build and then ships
a white square to the launcher. This gate makes that a build failure.

Android's vector layers and resource names are checked by the sibling script
verify_android_resources.py.

Run:  python3 tool/branding/verify_assets.py
"""

from __future__ import annotations

import pathlib
import sys

try:
    from PIL import Image, ImageStat
except ImportError:  # pragma: no cover
    print("FAIL: Pillow is required. Install with: python3 -m pip install pillow")
    sys.exit(1)

REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]
BRANDING_DIR = REPO_ROOT / "assets" / "branding"
ANDROID_RES = REPO_ROOT / "android" / "app" / "src" / "main" / "res"

MACOS_ICONS = "macos/Runner/Assets.xcassets/AppIcon.appiconset"
WINDOWS_ICON = "windows/runner/resources/app_icon.ico"
WINDOWS_SIZES = {(16, 16), (32, 32), (48, 48), (256, 256)}

# path (relative to repo root) -> expected (width, height)
EXPECTED: dict[str, tuple[int, int]] = {
    "assets/branding/mark-playful-1024.png": (1024, 1024),
    "assets/branding/mark-plain-1024.png": (1024, 1024),
    "linux/packaging/roomtone.png": (512, 512),
    WINDOWS_ICON: (256, 256),  # Pillow opens the largest entry
}
for _size in (16, 32, 64, 128, 256, 512, 1024):
    EXPECTED[f"{MACOS_ICONS}/app_icon_{_size}.png"] = (_size, _size)
for _density, _factor in (
    ("mdpi", 2),
    ("hdpi", 3),
    ("xhdpi", 4),
    ("xxhdpi", 6),
    ("xxxhdpi", 8),
):
    _res = "android/app/src/main/res"
    for _name in ("ic_launcher", "ic_launcher_plain"):
        EXPECTED[f"{_res}/mipmap-{_density}/{_name}.png"] = (24 * _factor,) * 2
    EXPECTED[f"{_res}/drawable-{_density}/ic_stat_monitor.png"] = (12 * _factor,) * 2

# The five stock Flutter ic_launcher.png md5 sums recorded before this task,
# smallest density first. None of them may survive under mipmap-*.
STOCK_LAUNCHER_MD5 = {
    "6270344430679711b81476e29878caa7",
    "13e9c72ec37fac220397aa819fa1ef2d",
    "a0a8db5985280b3679d99a820ae2db79",
    "afe1b655b9f32da22f9a4301bb8e6ba8",
    "57838d52c318faff743130c3fcfae0c6",
}


def check_image(rel: str, expected: tuple[int, int], failures: list[str]) -> None:
    path = REPO_ROOT / rel
    if not path.is_file():
        failures.append(f"{rel}: missing")
        return

    try:
        with Image.open(path) as img:
            img.load()
            size = img.size
            rgba = img.convert("RGBA")
    except Exception as e:  # noqa: BLE001 — any decode failure is a failure
        failures.append(f"{rel}: not a readable image ({e})")
        return

    if size != expected:
        failures.append(f"{rel}: expected {expected}, got {size}")
        return

    colours = rgba.getcolors(maxcolors=1 << 24)
    if colours is not None and len(colours) < 2:
        failures.append(f"{rel}: blank — only one distinct colour")
        return

    stddev = ImageStat.Stat(rgba).stddev
    if not any(s > 0 for s in stddev):
        failures.append(f"{rel}: blank — zero standard deviation on every channel")
        return

    n_colours = "many" if colours is None else len(colours)
    print(f"ok   {rel}  ({size[0]}x{size[1]}, {n_colours} colours)")


def check_windows_sizes(failures: list[str]) -> None:
    try:
        with Image.open(REPO_ROOT / WINDOWS_ICON) as ico:
            sizes = set(ico.info["sizes"])
    except Exception as e:  # noqa: BLE001
        failures.append(f"{WINDOWS_ICON}: not a readable icon ({e})")
        return
    if sizes != WINDOWS_SIZES:
        failures.append(f"{WINDOWS_ICON}: sizes {sorted(sizes)}")


def check_stock_icon_gone(failures: list[str]) -> None:
    import hashlib

    survivors = []
    checked = 0
    for path in sorted(ANDROID_RES.glob("mipmap-*/*.png")):
        checked += 1
        digest = hashlib.md5(path.read_bytes()).hexdigest()  # noqa: S324
        if digest in STOCK_LAUNCHER_MD5:
            survivors.append(f"{path.relative_to(REPO_ROOT)} ({digest})")

    if checked == 0:
        failures.append("no launcher PNGs found under android/.../res/mipmap-*")
        return

    if survivors:
        failures.append(
            "stock Flutter launcher icon still present in: " + ", ".join(survivors)
        )
        return

    print(f"ok   {checked} mipmap PNGs, none matching a stock Flutter icon md5")


def main() -> int:
    failures: list[str] = []

    if not BRANDING_DIR.is_dir():
        print(f"FAIL: branding directory missing: {BRANDING_DIR}")
        return 1

    for rel, expected in EXPECTED.items():
        check_image(rel, expected, failures)

    # Any extra PNG dropped into assets/branding/ still has to be a real image.
    for path in sorted(BRANDING_DIR.glob("*.png")):
        rel = str(path.relative_to(REPO_ROOT))
        if rel not in EXPECTED:
            failures.append(f"{rel}: unexpected PNG — add it to EXPECTED or remove it")

    check_windows_sizes(failures)
    check_stock_icon_gone(failures)

    if failures:
        print()
        for f in failures:
            print(f"FAIL: {f}")
        return 1

    print("\nAll branding assets verified.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
