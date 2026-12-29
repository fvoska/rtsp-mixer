#!/usr/bin/env python3
"""Generate the Roomtone app icons and splash images, one set per look.

Playful: two toy volume faders on a tomato and a sunflower half.
Plain:   nine level bars around a dot, teal on petrol.

This script is the ONLY source of these files. The packages
flutter_launcher_icons and flutter_native_splash are not used and must not get
a configuration in pubspec.yaml again: they know one icon, one splash and a
flat-colour or bitmap background, and running either would overwrite the
Playful layers and drop the Plain ones.

It writes:
  assets/branding/            a vector master and a 1024 px PNG per look
  android/app/src/main/res/   everything named *_playful*, *_plain*,
                              ic_launcher.png, ic_stat_monitor.png and
                              branding_colors.xml
  windows/, macos/, linux/    the desktop icons, always Playful
Hand-written and left alone: mipmap-anydpi-v26/*.xml (which layer goes where),
drawable/launch_background.xml and the styles.

The geometry below is drawn two ways from the same numbers: as vector XML/SVG,
and as PNGs with Pillow, because no SVG rasterizer can be assumed here.
Pure arithmetic: no randomness, no timestamps, no fonts. Running it twice gives
byte-identical files.

Run:  python3 tool/branding/generate_mark.py
Then: python3 tool/branding/verify_assets.py
      python3 tool/branding/verify_android_resources.py
"""

from __future__ import annotations

import math
import pathlib
import sys
from typing import NamedTuple, Union

try:
    from PIL import Image, ImageDraw
except ImportError:  # pragma: no cover
    print("FAIL: Pillow is required. Install with: python3 -m pip install pillow")
    sys.exit(1)

REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]
BRANDING_DIR = REPO_ROOT / "assets" / "branding"
ANDROID_RES = REPO_ROOT / "android" / "app" / "src" / "main" / "res"
MACOS_ICONS = REPO_ROOT / "macos/Runner/Assets.xcassets/AppIcon.appiconset"
WINDOWS_ICON = REPO_ROOT / "windows/runner/resources/app_icon.ico"
LINUX_ICON = REPO_ROOT / "linux/packaging/roomtone.png"

# ---------------------------------------------------------------------------
# GEOMETRY. One unit is one dp of Android's adaptive icon: a 108x108 canvas of
# which launchers show at most the middle 72, and never cut into a circle of
# radius 33 around the centre.
# ---------------------------------------------------------------------------
CANVAS = 108.0
CENTER = 54.0
SAFE_RADIUS = 33.0
VISIBLE = (18.0, 18.0, 72.0)  # x, y, side of what an unmasked icon shows
VISIBLE_CORNER = 72.0 * 0.26  # our own corner where nothing masks the icon


class Rect(NamedTuple):
    x: float
    y: float
    w: float
    h: float
    r: float
    color: str
    alpha: float = 1.0


class Line(NamedTuple):
    x0: float
    y0: float
    x1: float
    y1: float
    width: float
    color: str


class Dot(NamedTuple):
    x: float
    y: float
    r: float
    color: str


Shape = Union[Rect, Line, Dot]

# ---------------------------------------------------------------------------
# PALETTE
# ---------------------------------------------------------------------------
TOMATO, SUNFLOWER = "#CF3F2B", "#F2B632"
CREAM, CREAM_EDGE, SLOT = "#FFF4E0", "#B9A584", "#1A1210"
TEAL, PETROL = "#3FBFAD", "#0B1618"
WHITE = "#FFFFFF"
MONO = "#1D3B2E"  # launchers keep only the alpha of a themed layer
MONO_SLOT_ALPHA = 0.42

# Android colour resources: name -> (day, night). Day and night follow the
# system, because the splash is drawn before the app can say anything.
ANDROID_COLORS = {
    "ic_launcher_plain_background": (PETROL, None),
    "splash_playful_ground": ("#9FDAD2", "#0C393D"),
    "splash_plain_ground": ("#EBF0EF", PETROL),
    "splash_plain_ink": ("#0B8578", TEAL),
}
PLAIN_SPLASH_INK = "@color/splash_plain_ink"


def faders(cap: str, edge: str, slot: str, slot_alpha: float = 1.0) -> list[Shape]:
    """Two slots, the left cap high and the right cap low."""
    shapes: list[Shape] = [
        Rect(x, 28, 7, 52, 3.5, slot, slot_alpha) for x in (34, 67)
    ]
    for x, y in ((26, 35.5), (59, 57.5)):
        shapes.append(Rect(x, y + 2, 23, 15, 4.5, edge))
        shapes.append(Rect(x, y, 23, 14, 4.5, cap))
    return shapes


def crescent(ink: str) -> list[Shape]:
    """Nine bars fanned over a dot, shorter towards the ends."""
    dot_y = 58.0
    shapes: list[Shape] = []
    for i in range(9):
        t = (i - 4) / 4
        angle = math.radians(t * 112 - 90)
        inner, outer = 17 + 1.5 * t * t, 33 - 7 * t * t
        cos_a, sin_a = math.cos(angle), math.sin(angle)
        shapes.append(
            Line(
                CENTER + cos_a * inner,
                dot_y + sin_a * inner,
                CENTER + cos_a * outer,
                dot_y + sin_a * outer,
                4.8,
                ink,
            )
        )
    shapes.append(Dot(CENTER, dot_y, 6.5, ink))
    return shapes


PLAYFUL_GROUND: list[Shape] = [
    # The tomato runs under the sunflower, so no seam shows between them.
    Rect(0, 0, CANVAS, CANVAS, 0, TOMATO),
    Rect(CENTER, 0, CENTER, CANVAS, 0, SUNFLOWER),
]
PLAYFUL_MARK = faders(CREAM, CREAM_EDGE, SLOT)
PLAYFUL_MONO = faders(MONO, MONO, MONO, MONO_SLOT_ALPHA)
# Without the ground behind it each fader brings its own panel.
PLAYFUL_SPLASH: list[Shape] = [
    Rect(23, 20, 29, 68, 8, TOMATO),
    Rect(56, 20, 29, 68, 8, SUNFLOWER),
    *PLAYFUL_MARK,
]
PLAIN_GROUND: list[Shape] = [Rect(0, 0, CANVAS, CANVAS, 0, PETROL)]
PLAIN_MARK = crescent(TEAL)
PLAIN_MONO = crescent(MONO)

# Android 12+ gives the splash icon 288 dp and cuts it to the circle that fills
# its middle two thirds. The splash canvas is this many units wide, so more
# units means a smaller mark.
SPLASH_DP = 288
PLAYFUL_SPLASH_UNITS = 132.0
PLAIN_SPLASH_UNITS = 108.0


def reach(shapes: list[Shape]) -> float:
    """Distance from the centre to the outermost ink."""
    far = 0.0
    for s in shapes:
        if isinstance(s, Rect):
            dx = max(abs(s.x + s.r - CENTER), abs(s.x + s.w - s.r - CENTER))
            dy = max(abs(s.y + s.r - CENTER), abs(s.y + s.h - s.r - CENTER))
            far = max(far, math.hypot(dx, dy) + s.r)
        elif isinstance(s, Line):
            for x, y in ((s.x0, s.y0), (s.x1, s.y1)):
                far = max(far, math.hypot(x - CENTER, y - CENTER) + s.width / 2)
        else:
            far = max(far, math.hypot(s.x - CENTER, s.y - CENTER) + s.r)
    return far


def check_reach() -> None:
    limits = (
        ("playful icon", PLAYFUL_MARK, SAFE_RADIUS),
        ("plain icon", PLAIN_MARK, SAFE_RADIUS),
        ("playful splash", PLAYFUL_SPLASH, PLAYFUL_SPLASH_UNITS / 3),
        ("plain splash", PLAIN_MARK, PLAIN_SPLASH_UNITS / 3),
    )
    for name, shapes, limit in limits:
        far = reach(shapes)
        if far > limit:
            raise SystemExit(f"FAIL: {name} reaches {far:.2f}, limit {limit:.2f}")
        print(f"ok   {name} reaches {far:.2f} of {limit:.2f} units")


# ---------------------------------------------------------------------------
# PNG
# ---------------------------------------------------------------------------
def rgba(color: str, alpha: float = 1.0) -> tuple[int, int, int, int]:
    r, g, b = (int(color[i : i + 2], 16) for i in (1, 3, 5))
    return r, g, b, round(alpha * 255)


def render(
    size: int,
    shapes: list[Shape],
    box: tuple[float, float, float] = (0.0, 0.0, CANVAS),
    corner: float = 0.0,
) -> Image.Image:
    """Draw the square `box` (x, y, side in units) at `size` px.

    `corner` rounds the result, in units; outside is transparent.
    """
    # Pillow draws without antialiasing: draw big, then average each block.
    scale = max(4, 1024 // size)
    hi = size * scale
    unit = hi / box[2]
    image = Image.new("RGBA", (hi, hi), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)

    def px(x: float) -> float:
        return (x - box[0]) * unit

    def py(y: float) -> float:
        return (y - box[1]) * unit

    def disc(x: float, y: float, r: float, fill: tuple[int, int, int, int]) -> None:
        draw.ellipse(
            [px(x) - r * unit, py(y) - r * unit, px(x) + r * unit, py(y) + r * unit],
            fill=fill,
        )

    for s in shapes:
        if isinstance(s, Rect):
            # Pillow includes the far edge, hence the -1.
            draw.rounded_rectangle(
                [px(s.x), py(s.y), px(s.x + s.w) - 1, py(s.y + s.h) - 1],
                radius=s.r * unit,
                fill=rgba(s.color, s.alpha),
            )
        elif isinstance(s, Line):
            fill = rgba(s.color)
            draw.line(
                [(px(s.x0), py(s.y0)), (px(s.x1), py(s.y1))],
                fill=fill,
                width=max(1, round(s.width * unit)),
            )
            disc(s.x0, s.y0, s.width / 2, fill)
            disc(s.x1, s.y1, s.width / 2, fill)
        else:
            disc(s.x, s.y, s.r, rgba(s.color))

    if corner:
        mask = Image.new("L", (hi, hi), 0)
        ImageDraw.Draw(mask).rounded_rectangle(
            [0, 0, hi - 1, hi - 1], radius=corner * unit, fill=255
        )
        image.putalpha(mask)
    return image.resize((size, size), Image.BOX)


def app_icon(size: int, ground: list[Shape], mark: list[Shape]) -> Image.Image:
    """The icon as it looks where the system does not mask it."""
    return render(size, ground + mark, VISIBLE, corner=VISIBLE_CORNER)


def macos_icon(size: int) -> Image.Image:
    """Apple's icon grid: a body of 824 in 1024 with a corner of 185."""
    body = render(
        824, PLAYFUL_GROUND + PLAYFUL_MARK, VISIBLE, corner=VISIBLE[2] * 185 / 824
    )
    canvas = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    canvas.paste(body, (100, 100))
    return canvas.resize((size, size), Image.BOX)


def notification_icon(size: int) -> Image.Image:
    """White on transparent (Android tints it), the ink over 90% of the width."""
    shapes = crescent(WHITE)
    lines = [s for s in shapes if isinstance(s, Line)]
    cap = lines[0].width / 2
    left = min(min(s.x0, s.x1) for s in lines) - cap
    top = min(min(s.y0, s.y1) for s in lines) - cap
    bottom = max(max(s.y0, s.y1) for s in lines) + cap
    width = 2 * (CENTER - left)
    side = width / 0.9
    return render(
        size, shapes, (CENTER - side / 2, (top + bottom - side) / 2, side)
    )


# ---------------------------------------------------------------------------
# VECTORS
# ---------------------------------------------------------------------------
def num(v: float) -> str:
    text = f"{v:.3f}".rstrip("0").rstrip(".")
    return "0" if text in ("", "-0") else text


def rect_path(s: Rect) -> str:
    if s.r == 0:
        return f"M{num(s.x)},{num(s.y)}h{num(s.w)}v{num(s.h)}h{num(-s.w)}z"
    r, w, h = num(s.r), num(s.w - 2 * s.r), num(s.h - 2 * s.r)
    neg = num(-s.r)
    return (
        f"M{num(s.x + s.r)},{num(s.y)}h{w}a{r},{r} 0 0 1 {r},{r}v{h}"
        f"a{r},{r} 0 0 1 {neg},{r}h-{w}a{r},{r} 0 0 1 {neg},{neg}v-{h}"
        f"a{r},{r} 0 0 1 {r},{neg}z"
    )


def dot_path(s: Dot) -> str:
    r, d = num(s.r), num(2 * s.r)
    return (
        f"M{num(s.x - s.r)},{num(s.y)}a{r},{r} 0 1 1 {d},0"
        f"a{r},{r} 0 1 1 -{d},0z"
    )


def line_path(s: Line) -> str:
    return f"M{num(s.x0)},{num(s.y0)}L{num(s.x1)},{num(s.y1)}"


def svg(shapes: list[Shape]) -> str:
    x, y, side = VISIBLE
    out = [
        '<?xml version="1.0" encoding="UTF-8"?>',
        "<!-- GENERATED by tool/branding/generate_mark.py. Edit the script. -->",
        f'<svg xmlns="http://www.w3.org/2000/svg" '
        f'viewBox="{num(x)} {num(y)} {num(side)} {num(side)}">',
    ]
    for s in shapes:
        if isinstance(s, Line):
            out.append(
                f'  <path d="{line_path(s)}" stroke="{s.color}" '
                f'stroke-width="{num(s.width)}" stroke-linecap="round" fill="none"/>'
            )
        else:
            path = rect_path(s) if isinstance(s, Rect) else dot_path(s)
            out.append(f'  <path d="{path}" fill="{s.color}"/>')
    out.append("</svg>")
    return "\n".join(out) + "\n"


def android_vector(
    shapes: list[Shape], *, dp: int = 108, units: float = CANVAS, ink: str | None = None
) -> str:
    """`units` is the side of the canvas, the geometry stays centred in it.

    `ink` replaces every colour, for a mark whose colour is a resource.
    """
    out = [
        '<?xml version="1.0" encoding="utf-8"?>',
        "<!-- GENERATED by tool/branding/generate_mark.py. Edit the script. -->",
        '<vector xmlns:android="http://schemas.android.com/apk/res/android"',
        f'    android:width="{dp}dp"',
        f'    android:height="{dp}dp"',
        f'    android:viewportWidth="{num(units)}"',
        f'    android:viewportHeight="{num(units)}">',
    ]
    shift = (units - CANVAS) / 2
    pad = "    "
    if shift:
        out.append(
            f'{pad}<group android:translateX="{num(shift)}" '
            f'android:translateY="{num(shift)}">'
        )
        pad *= 2
    for s in shapes:
        out.append(f"{pad}<path")
        color = ink or s.color
        if isinstance(s, Line):
            out.append(f'{pad}    android:pathData="{line_path(s)}"')
            out.append(f'{pad}    android:strokeColor="{color}"')
            out.append(f'{pad}    android:strokeWidth="{num(s.width)}"')
            out.append(f'{pad}    android:strokeLineCap="round" />')
            continue
        path = rect_path(s) if isinstance(s, Rect) else dot_path(s)
        out.append(f'{pad}    android:pathData="{path}"')
        if isinstance(s, Rect) and s.alpha != 1.0:
            out.append(f'{pad}    android:fillAlpha="{num(s.alpha)}"')
        out.append(f'{pad}    android:fillColor="{color}" />')
    if shift:
        out.append("    </group>")
    out.append("</vector>")
    return "\n".join(out) + "\n"


def android_colors(night: bool) -> str:
    out = [
        '<?xml version="1.0" encoding="utf-8"?>',
        "<!-- GENERATED by tool/branding/generate_mark.py. Edit the script. -->",
        "<resources>",
    ]
    for name, values in ANDROID_COLORS.items():
        color = values[1 if night else 0]
        if color:
            out.append(f'    <color name="{name}">{color}</color>')
    out.append("</resources>")
    return "\n".join(out) + "\n"


# ---------------------------------------------------------------------------
# OUTPUT
# ---------------------------------------------------------------------------
def write(path: pathlib.Path, image: Image.Image) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    # optimize=True is deterministic; Pillow writes no tIME chunk by default.
    image.save(path, "PNG", optimize=True)
    print(f"wrote {path.relative_to(REPO_ROOT)}  ({image.width}x{image.height})")


def write_text(path: pathlib.Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")
    print(f"wrote {path.relative_to(REPO_ROOT)}")


def write_ico(path: pathlib.Path, images: list[Image.Image]) -> None:
    largest, *rest = sorted(images, key=lambda i: -i.width)
    # append_images keeps our own small renders instead of scaling the big one.
    largest.save(
        path, "ICO", sizes=[i.size for i in images], append_images=rest
    )
    print(f"wrote {path.relative_to(REPO_ROOT)}  ({[i.width for i in images]})")


def main() -> int:
    check_reach()
    looks = (
        ("playful", "ic_launcher", PLAYFUL_GROUND, PLAYFUL_MARK),
        ("plain", "ic_launcher_plain", PLAIN_GROUND, PLAIN_MARK),
    )

    for look, _, ground, mark in looks:
        write_text(BRANDING_DIR / f"mark-{look}.svg", svg(ground + mark))
        write(BRANDING_DIR / f"mark-{look}-1024.png", render(1024, ground + mark, VISIBLE))

    # --- Android ---
    for density, factor in (
        ("mdpi", 1.0),
        ("hdpi", 1.5),
        ("xhdpi", 2.0),
        ("xxhdpi", 3.0),
        ("xxxhdpi", 4.0),
    ):
        # Android 7 only; from 8 on the adaptive layers below are used.
        for _, name, ground, mark in looks:
            write(
                ANDROID_RES / f"mipmap-{density}" / f"{name}.png",
                app_icon(round(48 * factor), ground, mark),
            )
        write(
            ANDROID_RES / f"drawable-{density}" / "ic_stat_monitor.png",
            notification_icon(round(24 * factor)),
        )

    for name, text in (
        ("ic_launcher_playful_background", android_vector(PLAYFUL_GROUND)),
        ("ic_launcher_playful_foreground", android_vector(PLAYFUL_MARK)),
        ("ic_launcher_playful_monochrome", android_vector(PLAYFUL_MONO)),
        ("ic_launcher_plain_foreground", android_vector(PLAIN_MARK)),
        ("ic_launcher_plain_monochrome", android_vector(PLAIN_MONO)),
        (
            "splash_playful",
            android_vector(PLAYFUL_SPLASH, dp=SPLASH_DP, units=PLAYFUL_SPLASH_UNITS),
        ),
        (
            "splash_plain",
            android_vector(
                PLAIN_MARK,
                dp=SPLASH_DP,
                units=PLAIN_SPLASH_UNITS,
                ink=PLAIN_SPLASH_INK,
            ),
        ),
    ):
        write_text(ANDROID_RES / "drawable" / f"{name}.xml", text)
    write_text(ANDROID_RES / "values" / "branding_colors.xml", android_colors(False))
    write_text(
        ANDROID_RES / "values-night" / "branding_colors.xml", android_colors(True)
    )

    # --- Desktop, always Playful ---
    for size in (16, 32, 64, 128, 256, 512, 1024):
        write(MACOS_ICONS / f"app_icon_{size}.png", macos_icon(size))
    write_ico(
        WINDOWS_ICON,
        [app_icon(s, PLAYFUL_GROUND, PLAYFUL_MARK) for s in (16, 32, 48, 256)],
    )
    write(LINUX_ICON, app_icon(512, PLAYFUL_GROUND, PLAYFUL_MARK))

    print("\nDone. Now run verify_assets.py and verify_android_resources.py.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
