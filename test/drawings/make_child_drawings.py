"""Generates child-style test drawings for the scan detector.

Unlike make_drawings.py (clean marker drawings), these imitate a real
phone photo of a quick ballpoint sketch: thin wobbly lines, small oval
coins, and symbols that touch the platform lines (coins, triangle, spikes,
box and X drawn sitting on the line, a coin touching the top of a box),
some slanted platforms, grey shaded paper and JPEG noise.

Writes child_<n>.jpg and child_expected.json (the true symbol counts).
Run from the project root: python3 test/drawings/make_child_drawings.py
"""

import json
import math
import random

import cv2
import numpy as np

W, H = 1400, 1000
OUT = 'test/drawings'


class Sketch:
    def __init__(self, seed):
        self.rng = random.Random(seed)
        self.ink = []  # list of polylines (list of points), thickness
        self.counts = dict(line=0, circle=0, triangle=0, cross=0, zigzag=0,
                           square=0)
        self.thick = 3
        self.ink_bgr = (62, 60, 58)
        self.ink_strength = 1.0
        self.paper = (182, 22)  # base brightness, left-to-right lift

    def jitter(self, a=1.2):
        return self.rng.uniform(-a, a)

    def stroke(self, pts, t=3):
        t = self.thick if t == 3 else t
        self.ink.append(([(x + self.jitter(0.6), y + self.jitter(0.6))
                          for x, y in pts], t))

    def wobbly(self, p, q, t=3):
        """A hand-drawn straight stroke from p to q."""
        n = max(2, int(math.dist(p, q) / 6))
        nx, ny = -(q[1] - p[1]), q[0] - p[0]
        ln = math.hypot(nx, ny) or 1
        nx, ny = nx / ln, ny / ln
        phase = self.rng.uniform(0, 6.3)
        amp = self.rng.uniform(0.5, 2.0)
        pts = []
        for i in range(n + 1):
            s = i / n
            off = amp * math.sin(phase + s * 5) + self.jitter(0.5)
            pts.append((p[0] + (q[0] - p[0]) * s + nx * off,
                        p[1] + (q[1] - p[1]) * s + ny * off))
        self.stroke(pts, t)

    # Symbols. (x, y) is where the symbol's bottom touches; y_at(x) gives
    # the line's top at x so symbols sit exactly on it.

    def platform(self, x0, y0, x1, y1):
        self.wobbly((x0, y0), (x1, y1), 3)
        self.counts['line'] += 1
        return lambda x: y0 + (y1 - y0) * (x - x0) / (x1 - x0) - 1.5

    def coin(self, cx, bottom, touch=True):
        k = 1.5 if self.thick > 3 else 1
        rx = self.rng.uniform(9, 13) * k
        ry = self.rng.uniform(8, 12) * k
        cy = bottom - ry - (0 if touch else self.rng.uniform(6, 14))
        rot = self.rng.uniform(-0.4, 0.4)
        gap = self.rng.choice([0, 0, 0.25])  # sometimes not quite closed
        start = self.rng.uniform(0, 6.3)
        pts = []
        for i in range(29):
            a = start + (2 * math.pi - gap) * i / 28
            x, y = rx * math.cos(a), ry * math.sin(a)
            pts.append((cx + x * math.cos(rot) - y * math.sin(rot),
                        cy + x * math.sin(rot) + y * math.cos(rot)))
        self.stroke(pts, 3)
        self.counts['circle'] += 1

    def triangle(self, x, bottom, right_angle=False):
        s = self.rng.uniform(24, 32) * (1.5 if self.thick > 3 else 1)
        h = s * self.rng.uniform(0.8, 1.0)
        apex = (x - s / 2 + 3, bottom - h) if right_angle else (x, bottom - h)
        pts = [(x - s / 2, bottom), apex, (x + s / 2, bottom),
               (x - s / 2, bottom)]
        self.stroke(pts, 3)
        self.counts['triangle'] += 1

    def cross(self, x, bottom):
        s = self.rng.uniform(20, 28) * (1.6 if self.thick > 3 else 1)
        self.wobbly((x - s / 2, bottom - s), (x + s / 2, bottom), 3)
        self.wobbly((x + s / 2, bottom - s), (x - s / 2, bottom), 3)
        self.counts['cross'] += 1

    def spikes(self, x, y_at, teeth=None):
        teeth = teeth or self.rng.randint(4, 6)
        k = 1.6 if self.thick > 3 else 1
        tw = self.rng.uniform(9, 12) * k
        th = self.rng.uniform(8, 12) * k
        pts = []
        for i in range(teeth * 2 + 1):
            px = x + i * tw / 2
            pts.append((px, y_at(px) - (th if i % 2 else 0)))
        self.stroke(pts, 3)
        self.counts['zigzag'] += 1
        return x + teeth * tw

    def box(self, x, bottom):
        s = self.rng.uniform(20, 26) * (1.5 if self.thick > 3 else 1)
        pts = [(x, bottom), (x, bottom - s), (x + s, bottom - s), (x + s, bottom),
               (x, bottom)]
        self.stroke(pts, 3)
        self.counts['square'] += 1
        return s

    def render(self, path):
        rng = np.random.default_rng(self.rng.randint(0, 1 << 30))
        # Grey paper with a soft shadow and grain.
        yy, xx = np.mgrid[0:H, 0:W]
        b0, lift = self.paper
        base = b0 + lift * (xx / W) - 18 * ((yy - H * 0.3) / H) ** 2
        paper = base + rng.normal(0, 2.5, (H, W))
        img = np.stack([paper - 4, paper - 1, paper + 2], axis=-1)
        layer = np.zeros((H, W), np.uint8)
        for pts, t in self.ink:
            arr = np.array([[int(round(x * 4)), int(round(y * 4))]
                            for x, y in pts], np.int32)
            cv2.polylines(layer, [arr], False, 255, t, cv2.LINE_AA, shift=2)
        layer = cv2.GaussianBlur(layer, (3, 3), 0.8).astype(float) / 255
        layer *= self.ink_strength
        ink = np.array(self.ink_bgr, float)
        img = img * (1 - layer[..., None]) + ink * layer[..., None]
        img = np.clip(img + rng.normal(0, 2, img.shape), 0, 255).astype(np.uint8)
        cv2.imwrite(path, img, [cv2.IMWRITE_JPEG_QUALITY, 85])


def level(seed, slant):
    """Four platforms like the real photo, symbols sitting on the lines."""
    k = Sketch(seed)
    r = k.rng
    s = math.tan(math.radians(slant))

    # 1: a line with three coins on it, start triangle at the left.
    y = r.uniform(600, 680)
    on = k.platform(140, y, 400, y - 260 * s * 0.3)
    k.triangle(170, on(170))
    for cx in (240, 290, 345):
        k.coin(cx, on(cx), touch=r.random() < 0.8)

    # 2: a slanted line, a coin touching it, a floating coin.
    y2 = y - r.uniform(30, 60)
    on2 = k.platform(470, y2, 700, y2 - 230 * s)
    k.coin(510, on2(510))
    k.coin(640, on2(640) - 25, touch=False)

    # 3: coin, spikes, coin.
    y3 = y2 - r.uniform(0, 30)
    on3 = k.platform(780, y3, 1010, y3 + r.uniform(-6, 6))
    k.coin(805, on3(805))
    end = k.spikes(840, on3)
    k.coin(min(end + 30, 990), on3(min(end + 30, 990)))

    # 4: a box with a coin touching its top, and the goal X.
    y4 = y3 - r.uniform(10, 40)
    on4 = k.platform(1070, y4, 1300, y4 - 8)
    size = k.box(1110, on4(1110))
    k.coin(1110 + size / 2, on4(1110) - size, touch=True)
    k.cross(1250, on4(1250))
    return k


def level_b(seed, slant):
    """A different layout and pen: felt tip, bigger symbols, spikes on two
    platforms, some symbols touching the line and some floating."""
    k = Sketch(seed)
    r = k.rng
    k.thick = 5
    s = math.tan(math.radians(slant))

    y = r.uniform(560, 640)
    on = k.platform(120, y, 430, y - 300 * s)
    k.coin(200, on(200), touch=False)
    k.triangle(150, on(150), right_angle=r.random() < 0.5)
    end = k.spikes(260, on, teeth=r.randint(3, 4))
    k.coin(end + 40, on(end + 40))

    y2 = y - r.uniform(40, 90)
    on2 = k.platform(510, y2, 820, y2 + r.uniform(-10, 10))
    k.box(560, on2(560))
    k.coin(660, on2(660))
    k.coin(720, on2(720) - 30, touch=False)
    k.spikes(745, on2, teeth=3)

    y3 = y2 - r.uniform(20, 60)
    on3 = k.platform(900, y3, 1280, y3 - 380 * s * 0.5)
    k.coin(960, on3(960))
    k.coin(1030, on3(1030), touch=False)
    k.cross(1200, on3(1200))
    return k


def level_c(seed, start, slant):
    """Like a real photo of one quick line with an X: faint red pen, the
    line retraced at both ends (double strokes, one of them a separate
    stroke), and an X sitting on the line with one tip much higher."""
    k = Sketch(seed)
    r = k.rng
    k.thick = 2
    k.ink_bgr = (125, 100, 200)  # reddish pen (BGR)
    k.ink_strength = 0.75  # faint
    k.paper = (196, 14)
    s = math.tan(math.radians(slant))
    y = r.uniform(420, 520)
    x0, x1 = 260, 900
    on = k.platform(x0, y, x1, y - (x1 - x0) * s)
    # Retraced ends: one stroke touching the line, one just above it.
    k.wobbly((x0 + 8, on(x0 + 8) + 2.5), (x0 + 170, on(x0 + 170) + 1.5), 3)
    k.wobbly((x1 - 190, on(x1 - 190) - 5), (x1 - 10, on(x1 - 10) - 4), 3)
    # The X: right stroke reaching well above the left one.
    cx = r.uniform(520, 600)
    sz = r.uniform(30, 40)
    bottom = on(cx)
    k.wobbly((cx - sz / 2, bottom - sz * 0.8), (cx + sz / 2, bottom), 3)
    k.wobbly((cx + sz / 2 + 4, bottom - sz * 1.25), (cx - sz / 2, bottom), 3)
    k.counts['cross'] += 1
    if start:
        k.triangle(x0 + 230, on(x0 + 230))
    return k


def level_d(seed, on_line, slant):
    """Like a real photo: thin black pen; a start triangle with a stroke
    overshooting its top; coins drawn like a theta (a bar across);
    sawtooth spikes (straight back edge, sloped front); a box drawn as a
    crate with a diagonal and an overhanging top edge; and the X."""
    k = Sketch(seed)
    r = k.rng
    s = math.tan(math.radians(slant))
    y = r.uniform(520, 600)

    on = k.platform(120, y, 420, y - 300 * s * 0.3)
    # Start triangle, its left side overshooting the apex.
    tx, tb, ts = 160, on(160), r.uniform(26, 32)
    k.stroke([(tx - ts / 2, tb), (tx - ts / 2 + 4, tb - ts - 5)], 3)
    k.stroke([(tx - ts / 2 + 3, tb - ts), (tx + ts / 2, tb),
              (tx - ts / 2, tb)], 3)
    k.counts['triangle'] += 1
    for cx in (290, 360):
        bottom = on(cx) - (0 if on_line else r.uniform(8, 14))
        rx, ry = r.uniform(9, 12), r.uniform(10, 13)
        pts = [(cx + rx * math.cos(a), bottom - ry + ry * math.sin(a))
               for a in [i * 2 * math.pi / 28 for i in range(29)]]
        k.stroke(pts, 3)
        k.stroke([(cx - rx + 2, bottom - ry), (cx + rx - 2, bottom - ry)], 3)
        k.counts['circle'] += 1

    y2 = y - r.uniform(30, 60)
    on2 = k.platform(480, y2, 820, y2 + r.uniform(-6, 6))
    # Sawtooth: up the straight back, down the slope.
    x, tw, th = 580, r.uniform(16, 22), r.uniform(14, 20)
    pts = [(x, on2(x))]
    for i in range(3):
        bx = x + i * tw
        pts += [(bx, on2(bx) - th), (bx + tw, on2(bx + tw))]
    k.stroke(pts, 3)
    k.counts['zigzag'] += 1

    y3 = y2 - r.uniform(20, 50)
    on3 = k.platform(870, y3, 1280, y3 - 15)
    # Crate: overhanging top edge, slanted sides, a diagonal.
    bx, bs = 930, r.uniform(26, 32)
    bb = on3(bx) - (0 if on_line else r.uniform(8, 14))
    tl, tr = (bx + 2, bb - bs), (bx + bs + 2, bb - bs - 2)
    bl, br = (bx, bb), (bx + bs, bb)
    k.stroke([(tl[0] - 7, tl[1] + 1), tr], 3)
    k.stroke([tl, bl, br, tr], 3)
    k.stroke([tl, br], 3)
    k.counts['square'] += 1
    k.cross(1150, on3(1150))
    return k


def main():
    expected = {}
    for n, (seed, slant) in enumerate([(1, 0), (2, 6), (3, 12), (4, 3),
                                       (5, 9), (6, 0)], start=1):
        k = level(seed, slant)
        name = f'child_{n}.jpg'
        k.render(f'{OUT}/{name}')
        expected[name] = k.counts
    for n, (seed, slant) in enumerate([(11, 0), (12, 8), (13, 4), (14, 14),
                                       (15, 2), (16, 10)], start=1):
        k = level_b(seed, slant)
        name = f'child_b{n}.jpg'
        k.render(f'{OUT}/{name}')
        expected[name] = k.counts
    for n, (seed, start, slant) in enumerate([(21, False, 0), (22, True, 3),
                                              (23, True, 0), (24, False, 5)],
                                             start=1):
        k = level_c(seed, start, slant)
        name = f'child_c{n}.jpg'
        k.render(f'{OUT}/{name}')
        expected[name] = k.counts
    for n, (seed, on_line, slant) in enumerate([(31, True, 0), (32, True, 4),
                                                (33, False, 0), (34, True, 8)],
                                               start=1):
        k = level_d(seed, on_line, slant)
        name = f'child_d{n}.jpg'
        k.render(f'{OUT}/{name}')
        expected[name] = k.counts
    with open(f'{OUT}/child_expected.json', 'w') as f:
        json.dump(expected, f, indent=2)
    print(json.dumps(expected['child_1.jpg']))


if __name__ == '__main__':
    main()
