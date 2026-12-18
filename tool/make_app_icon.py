"""Draws the SketchQuest app icon and writes every iOS size into the
Runner's AppIcon set. The design matches the home screen art: the blue hero
standing on a hand-drawn marker platform, with a coin, on paper.

Run with a Python that has Pillow:
  python3 tool/make_app_icon.py
"""

import json
import math
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
ICONSET = ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
MASTER = ROOT / "assets/icon/app_icon_1024.png"

# App colours (lib/core/theme/app_colors.dart).
PAPER = (251, 246, 236)
INK = (28, 27, 26)
PRIMARY = (47, 111, 237)
COIN = (242, 169, 59)
WHITE = (255, 255, 255)

SS = 4  # supersampling for smooth edges
N = 1024 * SS


def s(v):
    return int(round(v * SS))


def marker_line(d, a, b, width, wobble, waves):
    """A slightly wobbly marker stroke with round ends, like the game's."""
    (x1, y1), (x2, y2) = a, b
    pts = []
    for i in range(61):
        t = i / 60
        x = x1 + (x2 - x1) * t
        y = y1 + (y2 - y1) * t + wobble * math.sin(t * math.pi * waves + 0.6)
        pts.append((s(x), s(y)))
    d.line(pts, fill=INK, width=s(width), joint="curve")
    r = s(width) / 2
    for (px, py) in (pts[0], pts[-1]):
        d.ellipse((px - r, py - r, px + r, py + r), fill=INK)


def draw():
    img = Image.new("RGB", (N, N), PAPER)
    d = ImageDraw.Draw(img)

    # Platform.
    marker_line(d, (150, 770), (874, 752), width=58, wobble=7, waves=3)

    # Hero: a rounded blue square standing on the platform, looking right.
    left, right = 230, 560
    bottom = 740
    top = bottom - (right - left)
    d.rounded_rectangle(
        (s(left), s(top), s(right), s(bottom)),
        radius=s(0.28 * (right - left)),
        fill=PRIMARY,
    )
    eye = 0.085 * (right - left)
    for ex in (left + 0.52 * (right - left), left + 0.78 * (right - left)):
        ey = top + 0.36 * (right - left)
        d.ellipse((s(ex - eye), s(ey - eye), s(ex + eye), s(ey + eye)), fill=WHITE)

    # Coin, floating up and to the right.
    cx, cy, r = 735, 330, 92
    d.ellipse((s(cx - r), s(cy - r), s(cx + r), s(cy + r)), fill=INK)
    inner = r - 24
    d.ellipse(
        (s(cx - inner), s(cy - inner), s(cx + inner), s(cy + inner)), fill=COIN
    )

    return img.resize((1024, 1024), Image.LANCZOS)


def main():
    master = draw()
    MASTER.parent.mkdir(parents=True, exist_ok=True)
    master.save(MASTER)
    contents = json.loads((ICONSET / "Contents.json").read_text())
    for entry in contents["images"]:
        points = float(entry["size"].split("x")[0])
        scale = int(entry["scale"].rstrip("x"))
        px = round(points * scale)
        # iOS app icons must be opaque (no alpha channel).
        master.resize((px, px), Image.LANCZOS).convert("RGB").save(
            ICONSET / entry["filename"]
        )
        print(f"{entry['filename']}: {px}x{px}")


if __name__ == "__main__":
    main()
