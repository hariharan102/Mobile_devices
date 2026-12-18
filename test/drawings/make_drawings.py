"""Draws test "photos" of marker drawings for the SketchQuest scanner.

Each image is a sheet of slightly yellow paper on a wooden table, drawn on
with a wobbly black marker, then tilted, unevenly lit and noised like a
phone photo. Run: python3 test/drawings/make_drawings.py
"""
import math
import os
import random

from PIL import Image, ImageDraw, ImageFilter

W, H = 1600, 1200          # paper size in pixels
OUT = os.path.dirname(os.path.abspath(__file__))


def wobble_points(a, b, rng, amp=3.0, step=18):
    (x1, y1), (x2, y2) = a, b
    n = max(2, int(math.hypot(x2 - x1, y2 - y1) / step))
    nx, ny = -(y2 - y1), (x2 - x1)
    ln = math.hypot(nx, ny) or 1
    nx, ny = nx / ln, ny / ln
    pts = []
    off = 0.0
    for i in range(n + 1):
        t = i / n
        off = off * 0.6 + rng.uniform(-amp, amp) * 0.4
        e = off if 0 < i < n else 0
        pts.append((x1 + (x2 - x1) * t + nx * e, y1 + (y2 - y1) * t + ny * e))
    return pts


def stroke(d, pts, width, rng):
    ink = (rng.randint(18, 34),) * 3
    for p, q in zip(pts, pts[1:]):
        w = width + rng.uniform(-1.2, 1.2)
        d.line([p, q], fill=ink, width=int(round(w)))
        r = w / 2
        d.ellipse([q[0] - r, q[1] - r, q[0] + r, q[1] + r], fill=ink)
    r = width / 2
    d.ellipse([pts[0][0] - r, pts[0][1] - r, pts[0][0] + r, pts[0][1] + r], fill=ink)


def line(d, a, b, rng, width=13):
    stroke(d, wobble_points(a, b, rng), width, rng)


def circle(d, c, r, rng, width=10):
    start = rng.uniform(0, math.tau)
    pts = []
    for i in range(41):
        t = start + math.tau * i / 40 * 1.04          # overlap a little
        rr = r * (1 + rng.uniform(-0.04, 0.04))
        pts.append((c[0] + rr * math.cos(t), c[1] + rr * 1.05 * math.sin(t)))
    stroke(d, pts, width, rng)


def triangle(d, c, s, rng, width=11):
    h = s * 0.9
    a = (c[0], c[1] - h / 2)
    b = (c[0] + s / 2, c[1] + h / 2)
    e = (c[0] - s / 2, c[1] + h / 2)
    pts = wobble_points(a, b, rng, 2) + wobble_points(b, e, rng, 2) + wobble_points(e, a, rng, 2)
    stroke(d, pts, width, rng)


def cross(d, c, s, rng, width=12):
    h = s / 2
    line(d, (c[0] - h, c[1] - h), (c[0] + h, c[1] + h), rng, width)
    line(d, (c[0] + h, c[1] - h), (c[0] - h, c[1] + h), rng, width)


def zigzag(d, left, base_y, width_px, height, teeth, rng, width=10):
    pts = []
    tw = width_px / teeth
    for i in range(teeth):
        x = left + i * tw
        pts += wobble_points((x, base_y), (x + tw / 2, base_y - height), rng, 1.5, 10)
        pts += wobble_points((x + tw / 2, base_y - height), (x + tw, base_y), rng, 1.5, 10)
    stroke(d, pts, width, rng)


def square(d, c, s, rng, width=11):
    h = s / 2
    a, b, e, f = (c[0] - h, c[1] - h), (c[0] + h, c[1] - h), (c[0] + h, c[1] + h), (c[0] - h, c[1] + h)
    pts = wobble_points(a, b, rng, 2) + wobble_points(b, e, rng, 2) + wobble_points(e, f, rng, 2) + wobble_points(f, a, rng, 2)
    stroke(d, pts, width, rng)


def photo(paper, seed, name, tilt=1.6):
    rng = random.Random(seed)
    # Paper on a table, slightly rotated, inside a bigger photo.
    pw, ph = paper.size
    big = Image.new("RGB", (int(pw * 1.12), int(ph * 1.14)), (124, 88, 58))
    td = ImageDraw.Draw(big)
    for y in range(0, big.size[1], 7):                       # wood grain
        c = 112 + int(18 * math.sin(y / 23.0)) + rng.randint(-6, 6)
        td.line([(0, y), (big.size[0], y + rng.randint(-4, 4))], fill=(c, int(c * 0.72), int(c * 0.48)), width=4)
    rot = paper.rotate(tilt, resample=Image.BICUBIC, expand=True, fillcolor=(0, 0, 0))
    mask = Image.new("L", paper.size, 255).rotate(tilt, resample=Image.BICUBIC, expand=True)
    big.paste(rot, ((big.size[0] - rot.size[0]) // 2, (big.size[1] - rot.size[1]) // 2), mask)
    # Uneven light: brighter top left, a soft shadow bottom right.
    light = Image.new("L", big.size)
    ld = light.load()
    for y in range(0, big.size[1], 4):
        for x in range(0, big.size[0], 4):
            v = 255 - int(70 * ((x / big.size[0]) * 0.6 + (y / big.size[1]) * 0.4))
            for yy in range(y, min(y + 4, big.size[1])):
                for xx in range(x, min(x + 4, big.size[0])):
                    ld[xx, yy] = v
    big = Image.composite(big, Image.new("RGB", big.size, (0, 0, 0)), light.filter(ImageFilter.GaussianBlur(40)))
    big = big.filter(ImageFilter.GaussianBlur(1.1))
    noise = Image.effect_noise(big.size, 14).convert("RGB")
    big = Image.blend(big, noise, 0.06)
    path = os.path.join(OUT, name)
    big.save(path, quality=88)
    print("wrote", path)


def new_paper():
    p = Image.new("RGB", (W, H), (246, 241, 228))
    return p, ImageDraw.Draw(p)


def playable(seed=3):
    rng = random.Random(seed)
    p, d = new_paper()
    # Ground on the left with the start.
    line(d, (120, 900), (520, 905), rng)
    triangle(d, (200, 780), 80, rng)
    circle(d, (360, 820), 24, rng)
    # Small gap, then a platform with spikes on it.
    line(d, (650, 900), (1000, 895), rng)
    zigzag(d, 760, 868, 110, 34, 4, rng)
    circle(d, (815, 760), 24, rng)
    # A box to hop over, then a step up to the goal.
    square(d, (1080, 832), 80, rng)
    line(d, (1040, 900), (1200, 898), rng)
    circle(d, (1080, 720), 24, rng)
    line(d, (1290, 790), (1520, 788), rng)
    cross(d, (1440, 720), 70, rng)
    return p


def broken(seed=11):
    rng = random.Random(seed)
    p, d = new_paper()
    line(d, (120, 880), (520, 884), rng)
    triangle(d, (220, 770), 80, rng)
    circle(d, (420, 800), 24, rng)
    # Gap far wider than a jump.
    line(d, (1050, 880), (1500, 876), rng)
    circle(d, (1200, 800), 24, rng)
    cross(d, (1400, 800), 70, rng)
    return p


def legend(seed=5):
    """One of each symbol, spread out, to check classification."""
    rng = random.Random(seed)
    p, d = new_paper()
    line(d, (150, 300), (550, 290), rng)
    circle(d, (800, 300), 50, rng)
    triangle(d, (1150, 300), 120, rng)
    cross(d, (300, 750), 120, rng)
    zigzag(d, 650, 800, 300, 80, 4, rng)
    square(d, (1250, 750), 130, rng)
    return p


if __name__ == "__main__":
    photo(playable(), 1, "drawing_playable.jpg")
    photo(broken(), 2, "drawing_broken.jpg", tilt=-1.2)
    photo(legend(), 3, "drawing_legend.jpg", tilt=2.4)
