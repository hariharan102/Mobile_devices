"""Test drawings for the level rules (several rows, at most 5 platforms,
short strokes, one start and one goal). Marker strokes on white paper.

Run with a Python that has OpenCV:
  python3 test/drawings/make_rule_drawings.py
"""

from pathlib import Path

import cv2
import numpy as np

HERE = Path(__file__).parent
W, H = 1400, 1000
INK = (40, 40, 40)
T = 7  # marker thickness


def sheet():
    return np.full((H, W, 3), 250, np.uint8)


def line(img, x1, x2, y, wobble=3, seed=0):
    rng = np.random.default_rng(seed)
    xs = np.linspace(x1, x2, 40)
    ys = y + rng.normal(0, wobble / 2, len(xs)).cumsum() * 0.15
    pts = np.stack([xs, ys], 1).astype(np.int32)
    cv2.polylines(img, [pts], False, INK, T, cv2.LINE_AA)


def triangle(img, cx, base_y, s=46):
    pts = np.array([[cx - s // 2, base_y], [cx + s // 2, base_y], [cx, base_y - s]])
    cv2.polylines(img, [pts.astype(np.int32)], True, INK, T, cv2.LINE_AA)


def cross(img, cx, cy, s=26):
    cv2.line(img, (cx - s, cy - s), (cx + s, cy + s), INK, T, cv2.LINE_AA)
    cv2.line(img, (cx + s, cy - s), (cx - s, cy + s), INK, T, cv2.LINE_AA)


def coin(img, cx, cy, r=18):
    cv2.circle(img, (cx, cy), r, INK, T, cv2.LINE_AA)


def three_rows():
    """Start on the bottom row, goal on the top row, and a long middle
    line over the whole width: the player must jump up through it."""
    img = sheet()
    line(img, 150, 650, 760, seed=1)          # bottom row
    line(img, 120, 1000, 640, seed=2)         # middle, long (not a divider)
    line(img, 700, 1250, 520, seed=3)         # top row, right
    triangle(img, 220, 735)
    coin(img, 420, 600)
    cross(img, 1150, 470)
    return img


def six_platforms():
    img = sheet()
    for i in range(6):
        x = 120 + i * 200
        line(img, x, x + 150, 700 - i * 30, seed=10 + i)
    triangle(img, 170, 675)
    cross(img, 1190, 500)
    return img


def short_dash():
    """Two real platforms and a short dash between them, drawn as if it
    were a platform. The dash is not one."""
    img = sheet()
    line(img, 150, 600, 700, seed=20)
    line(img, 880, 1300, 700, seed=21)
    line(img, 700, 760, 640, wobble=1, seed=22)  # 60 px dash
    triangle(img, 220, 675)
    coin(img, 400, 640)
    cross(img, 1200, 650)
    return img


def continued():
    """A level drawn in two parts: a line across the whole page means the
    part below continues after the right end of the part above."""
    img = sheet()
    line(img, 150, 650, 330, seed=40)          # part 1, left
    line(img, 780, 1250, 290, seed=41)         # part 1, right, a step up
    triangle(img, 220, 305)
    coin(img, 420, 290)
    coin(img, 1000, 250)
    line(img, 60, 1340, 500, wobble=2, seed=42)  # divider across the page
    line(img, 150, 700, 760, seed=43)          # part 2
    line(img, 820, 1250, 720, seed=44)
    coin(img, 400, 720)
    cross(img, 1150, 670)
    return img


def two_goals():
    img = sheet()
    line(img, 150, 1250, 700, seed=30)
    triangle(img, 220, 675)
    cross(img, 700, 650)
    cross(img, 1150, 650)
    return img


if __name__ == "__main__":
    for name, make in [
        ("rule_three_rows", three_rows),
        ("rule_six_platforms", six_platforms),
        ("rule_short_dash", short_dash),
        ("rule_two_goals", two_goals),
        ("rule_continued", continued),
    ]:
        cv2.imwrite(str(HERE / f"{name}.jpg"), make(), [cv2.IMWRITE_JPEG_QUALITY, 90])
        print("wrote", name)
