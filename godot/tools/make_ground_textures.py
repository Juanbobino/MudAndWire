#!/usr/bin/env python3
"""Draws the ground's pixel art, one file for each material or mark, into
assets/ground. Every picture takes its colours from PALETTE and its own seed,
so one can be redrawn without touching the rest:

    python3 tools/make_ground_textures.py            all of them
    python3 tools/make_ground_textures.py wall wire  only these

One pixel is GroundStyle.PIXEL map units. Light falls from the upper left. No
picture carries the light of a slope: the ground's shape does that in the game.
"""
import os
import sys
import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "ground")

# Dark to light. The soldiers' outline is near #1d1e0c: the ground stays
# lighter and duller than it, so the men stand out.
PALETTE = {
    "dirt": ["#352b23", "#40342b", "#493c32", "#524438", "#5e4e3f", "#6d5a47"],
    "mud": ["#2c2620", "#352e27", "#3d352c", "#453c32", "#50463a", "#5d5244"],
    "bank": ["#42352a", "#504132", "#5e4c39", "#695640", "#776249", "#877054"],
    "floor": ["#241d18", "#2c241d", "#342a22", "#3b3027", "#45392e", "#504336"],
    "wall": ["#1e1713", "#29201a", "#352a21", "#423428", "#503f30", "#604c39"],
    "wood": ["#2a2018", "#46362a", "#5f4a36", "#785f43", "#8f7352", "#a58964"],
    "steel": ["#1f211c", "#363a35", "#565d59", "#7b8480", "#a3aba6"],
    "water": ["#2b302e", "#363d3a", "#424b48", "#566260", "#74807c"],
    "grass": ["#33341f", "#4a4a2b", "#63623a", "#7d7a4a", "#94905c"],
}


def rgb(name, k):
    c = PALETTE[name][k]
    return tuple(int(c[i:i + 2], 16) for i in (1, 3, 5))


def noise(w, h, cells, rng):
    """Smooth noise 0-1 that repeats at the edges."""
    cx, cy = max(1, round(w / cells)), max(1, round(h / cells))
    g = rng.random((cy, cx))
    y, x = np.mgrid[0:h, 0:w]
    fx, fy = x / w * cx, y / h * cy
    i, j = fx.astype(int), fy.astype(int)
    tx, ty = fx - i, fy - j
    tx, ty = tx * tx * (3 - 2 * tx), ty * ty * (3 - 2 * ty)
    a = g[j % cy, i % cx] * (1 - tx) + g[j % cy, (i + 1) % cx] * tx
    b = g[(j + 1) % cy, i % cx] * (1 - tx) + g[(j + 1) % cy, (i + 1) % cx] * tx
    return a * (1 - ty) + b * ty


def paint(levels, name):
    ramp = np.array([rgb(name, k) for k in range(len(PALETTE[name]))], np.uint8)
    out = np.zeros(levels.shape + (4,), np.uint8)
    out[..., :3] = ramp[np.clip(levels, 0, len(ramp) - 1)]
    out[..., 3] = 255
    return out


def put(a, x, y, colour, wrap=True):
    h, w = a.shape[:2]
    if wrap:
        x, y = x % w, y % h
    if 0 <= x < w and 0 <= y < h:
        a[y, x] = colour + (255,)


def clods(a, name, count, rng, big=0.3):
    """Lumps of earth: lit on top and to the left, dark beneath."""
    h, w = a.shape[:2]
    for _ in range(count):
        x, y = int(rng.integers(w)), int(rng.integers(h))
        n = 3 if rng.random() < big else 2
        for i in range(n):
            put(a, x + i, y, rgb(name, 4))
            put(a, x + i, y + 1, rgb(name, 3))
            put(a, x + i + (1 if n == 2 else 0), y + 2, rgb(name, 1 if n == 3 else 1))
        if n == 3:
            put(a, x, y, rgb(name, 5))


def earth(name, size, seed, clod_count, rough=1.0):
    rng = np.random.default_rng(seed)
    broad = noise(size, size, 26, rng)
    small = noise(size, size, 7, rng)
    v = broad * 0.55 + small * 0.45 * rough + (1 - rough) * 0.22
    lv = np.full((size, size), 2)
    lv[v < 0.40] = 1
    lv[v > 0.60] = 3
    a = paint(lv, name)
    # Short scratches, so it reads as turned earth and not as camouflage.
    for _ in range(size * size // 260):
        x, y, n = int(rng.integers(size)), int(rng.integers(size)), int(rng.integers(2, 5))
        k = 1 if rng.random() < 0.6 else 3
        for i in range(n):
            put(a, x + i, y + (1 if i > n // 2 else 0), rgb(name, k))
    clods(a, name, clod_count, rng)
    return a


def dirt():
    return earth("dirt", 192, 11, 90)


def mud():
    return earth("mud", 160, 12, 40, 0.9)


def bank():
    a = earth("bank", 160, 13, 150)
    return a


def floor():
    return earth("floor", 96, 14, 26, 0.8)


def wall():
    """The earth face of a trench, top row at the lip: hurdles of woven
    branches held by stakes. As tall as the trench is deep."""
    w, h = 144, 27
    rng = np.random.default_rng(15)
    n = noise(w, h * 4, 6, rng)[:h]
    lv = np.full((h, w), 2)
    lv[n < 0.42] = 1
    lv[n > 0.62] = 3
    lv[:3] += 1
    lv[18:] -= 1
    a = paint(np.clip(lv, 0, 5), "wall")
    for row in range(7, 24, 5):
        for x in range(w):
            over = ((x // 24) + row // 5) % 2 == 0
            if n[row, (x * 2) % w] > 0.66:
                continue
            put(a, x, row, rgb("wood", 2 if over else 1))
            put(a, x, row + 1, rgb("wood", 1 if over else 0))
    for x in range(9, w, 48):
        for y in range(3, h):
            put(a, x, y, rgb("wood", 4 if y < 12 else 3))
            put(a, x + 1, y, rgb("wood", 2))
            put(a, x + 2, y, rgb("wall", 0))
        put(a, x, 2, rgb("wood", 5))
        put(a, x + 1, 2, rgb("wood", 5))
    return a


def wall_side():
    """The walls seen nearly edge on: bare cut earth, for woven work there
    would only show as slanting lines."""
    w, h = 144, 27
    rng = np.random.default_rng(21)
    n = noise(w, h * 4, 7, rng)[:h]
    lv = np.where(n < 0.40, 1, np.where(n > 0.64, 3, 2))
    lv[:4] += 1
    lv[16:] -= 1
    return paint(np.clip(lv, 0, 5), "wall")


def boards():
    """A duckboard: slats across two runners. Down the picture is along it."""
    w, h = 20, 64
    rng = np.random.default_rng(17)
    a = np.zeros((h, w, 4), np.uint8)
    for x in (4, 5, 14, 15):
        a[:, x] = rgb("wood", 1 if x in (4, 14) else 0) + (255,)
    for i, y in enumerate(range(0, h, 8)):
        k = 3 + int(rng.integers(0, 2))
        l, r = int(rng.integers(0, 2)), w - int(rng.integers(0, 2))
        if i == 5:
            r = 13
        a[y, l:r] = rgb("wood", min(5, k + 1)) + (255,)
        a[y + 1, l:r] = rgb("wood", k) + (255,)
        a[y + 2:y + 4, l:r] = rgb("wood", k) + (255,)
        a[y + 4, l:r] = rgb("wood", k - 2) + (255,)
        a[y + 5, l:r] = rgb("floor", 0) + (255,)
        if l < 5 and r > 15:
            a[y + 1, 5] = rgb("wood", 1) + (255,)
            a[y + 1, 14] = rgb("wood", 1) + (255,)
    return a


def _crater(wet, seed):
    """A shell hole seen from above, its edge at 0.72 of the picture: thrown
    earth round it, turned mud inside. The game's own bowl gives it depth."""
    n = 96
    rng = np.random.default_rng(seed)
    y, x = np.mgrid[0:n, 0:n]
    dx, dy = (x + 0.5) / n * 2 - 1, (y + 0.5) / n * 2 - 1
    ang = np.arctan2(dy, dx)
    wob = sum(np.sin(ang * k + rng.random() * 7) * (0.05 / (k ** 0.5)) for k in (2, 3, 5, 9))
    r = np.hypot(dx, dy) / 0.72 * (1 + wob)
    f = noise(n, n, 6, rng)
    a = np.zeros((n, n, 4), np.uint8)
    lv = np.where(f > 0.62, 3, np.where(f < 0.38, 1, 2))
    inner = paint(lv, "mud")
    deep = paint(np.clip(lv - 1, 0, 5), "mud")
    rim = paint(np.clip(lv + 1, 0, 5), "bank")
    a[r < 1.0] = inner[r < 1.0]
    a[r < 0.62 + (f - 0.5) * 0.3] = deep[r < 0.62 + (f - 0.5) * 0.3]
    ring = (r >= 0.94) & (r < 1.10 + (f - 0.5) * 0.34)
    a[ring] = rim[ring]
    if wet:
        pool = r < 0.58 + (f - 0.5) * 0.12
        a[pool] = rgb("water", 2) + (255,)
        a[(r < 0.42) & (f < 0.5)] = rgb("water", 1) + (255,)
        edge = pool & ~np.roll(pool, 1, 0)
        a[edge] = rgb("water", 0) + (255,)
        for gx, gy, gl in ((36, 44, 9), (48, 50, 6), (40, 55, 5)):
            a[gy, gx:gx + gl] = rgb("water", 4) + (255,)
    # Clods flung clear.
    for _ in range(34):
        t, d = rng.random() * 6.283, 1.12 + rng.random() * 0.2
        cx, cy = int((np.cos(t) * d * 0.72 + 1) * n / 2), int((np.sin(t) * d * 0.72 + 1) * n / 2)
        for i in range(int(rng.integers(1, 4))):
            put(a, cx + i, cy, rgb("bank", 4), False)
            put(a, cx + i, cy + 1, rgb("dirt", 0), False)
    return a


def crater():
    return _crater(False, 18)


def crater_wet():
    return _crater(True, 19)


def shadow():
    """The shade under a tree: laid over the ground half through."""
    w, h = 64, 40
    y, x = np.mgrid[0:h, 0:w]
    r = np.hypot((x + 0.5) / w * 2 - 1, (y + 0.5) / h * 2 - 1)
    a = np.zeros((h, w, 4), np.uint8)
    a[r < 0.95] = (24, 19, 15, 105)
    return a


def line(a, x0, y0, x1, y1, sag, colour, under=None, barbs=0):
    n = int(max(abs(x1 - x0), abs(y1 - y0), 1)) * 2
    for i in range(n + 1):
        t = i / n
        x, y = round(x0 + (x1 - x0) * t), round(y0 + (y1 - y0) * t + sag * 4 * t * (1 - t))
        if under and 0 <= y + 1 < a.shape[0] and 0 <= x < a.shape[1] and a[y + 1, x, 3] == 0:
            put(a, x, y + 1, under, False)
        put(a, x, y, colour, False)
    for b in range(barbs):
        t = (b + 0.6) / barbs
        x, y = round(x0 + (x1 - x0) * t), round(y0 + (y1 - y0) * t + sag * 4 * t * (1 - t))
        for ox, oy in ((-1, -1), (1, -1), (1, 1)):
            put(a, x + ox, y + oy, rgb("steel", 4), False)


def post(a, x, top, foot, lean):
    ink = rgb("wood", 0)
    for y in range(top, foot + 1):
        cx = x + round(lean * (foot - y))
        for ox, c in ((-1, ink), (0, rgb("wood", 3)), (1, rgb("wood", 2)), (2, ink)):
            put(a, cx + ox, y, c, False)
    cx = x + round(lean * (foot - top))
    for ox in (0, 1):
        put(a, cx + ox, top - 1, ink, False)
        put(a, cx + ox, top, rgb("wood", 5), False)
    for ox in range(-3, 5):
        put(a, x + ox, foot + 1, rgb("dirt", 0), False)


WIRE_W, WIRE_H, WIRE_WHOLE, WIRE_CUT = 76, 36, 4, 2


def wire():
    """A row of the wire belt, standing: stakes, slack strands and coils. Four
    whole rows, then two cut ones, side by side."""
    sheet = np.zeros((WIRE_H, WIRE_W * (WIRE_WHOLE + WIRE_CUT), 4), np.uint8)
    for f in range(WIRE_WHOLE + WIRE_CUT):
        rng = np.random.default_rng(200 + f)
        a = np.zeros((WIRE_H, WIRE_W, 4), np.uint8)
        cut = f >= WIRE_WHOLE
        foot = WIRE_H - 3
        xs = [int(9 + rng.integers(-2, 4)), int(38 + rng.integers(-7, 8)), int(66 + rng.integers(-3, 3))]
        tops = [int(foot - rng.integers(14, 25)) for _ in xs]
        leans = [rng.uniform(-0.3, 0.3) for _ in xs]
        dark, mid, lit = rgb("steel", 1), rgb("steel", 2), rgb("steel", 3)
        # The coil that runs through the row, loop over loop.
        for i in range(0 if not cut else 1, 6 if not cut else 3):
            cx, r = 11 + i * 11.2 + rng.uniform(-2, 2), rng.uniform(6, 8.5)
            cy = foot - r + 1 + rng.uniform(-1, 1)
            for k in range(64):
                t = k / 64 * 6.283
                x, y = round(cx + np.cos(t) * r * 0.8), round(cy + np.sin(t) * r)
                put(a, x, min(y, foot), mid if np.sin(t) < 0.1 else dark, False)
        for i, x in enumerate(xs):
            if cut and i == 1:
                post(a, x, foot - int(rng.integers(4, 9)), foot, leans[i] * 3)
            else:
                post(a, x, tops[i], foot, leans[i])
        head = lambda i, d: (xs[i] + round(leans[i] * (foot - tops[i] - d)), tops[i] + d)
        for i in range(2):
            if cut:
                x, y = head(0 if i == 0 else 2, 3 + 6 * (i % 2))
                way = 1 if i == 0 else -1
                line(a, x, y, x + way * int(rng.integers(8, 15)), foot - 1, -2, lit, dark, 2)
                continue
            for d in (3,):
                x0, y0 = head(i, d)
                x1, y1 = head(i + 1, d)
                line(a, x0, y0, x1, y1, rng.uniform(1, 4), lit, dark, 2)
            x0, y0 = head(i, 3 if i % 2 else 14)
            x1, y1 = head(i + 1, 14 if i % 2 else 3)
            line(a, x0, y0, x1, y1, 1, mid, None, 1)
        sheet[:, f * WIRE_W:(f + 1) * WIRE_W] = a
    return sheet


def grass():
    """Four tufts side by side, 14 x 12 each."""
    sheet = np.zeros((12, 56, 4), np.uint8)
    for f in range(4):
        rng = np.random.default_rng(300 + f)
        a = np.zeros((12, 14, 4), np.uint8)
        for b in range(6):
            x0 = 7 + int(rng.integers(-4, 5))
            tall, lean = int(rng.integers(4, 10)), rng.uniform(-0.45, 0.45)
            k = int(rng.integers(1, 4))
            for y in range(tall):
                put(a, x0 + round(lean * y), 10 - y, rgb("grass", min(4, k + (1 if y > tall * 0.6 else 0))), False)
        for x in range(3, 12):
            if a[10, x, 3] or rng.random() < 0.4:
                put(a, x, 11, rgb("dirt", 0), False)
        sheet[:, f * 14:(f + 1) * 14] = a
    return sheet


ALL = [dirt, mud, bank, floor, wall, wall_side, boards, crater, crater_wet, shadow, wire, grass]

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    wanted = sys.argv[1:]
    for f in ALL:
        if not wanted or f.__name__ in wanted:
            Image.fromarray(f(), "RGBA").save(os.path.join(OUT, f.__name__ + ".png"))
            print("assets/ground/%s.png" % f.__name__)
