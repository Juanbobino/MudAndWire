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
from multiprocessing import Pool
import numpy as np
from PIL import Image
import pixel_models as models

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
    "straw": ["#372e20", "#54462f", "#6a5a3d", "#7d6c4a", "#917f5a"],
    "bark": ["#231d16", "#2f2920", "#433a2e", "#544839", "#6b5c47", "#857355"],
    "split": ["#5d4c36", "#7d6c50", "#a6946f", "#bfae87"],
    "leaf": ["#272d1a", "#363f24", "#465130", "#57643a", "#6b7647", "#7f8855"],
    "sack": ["#33291d", "#4d402d", "#65563b", "#7a6947", "#8d7a54", "#9c8963"],
    "olive": ["#211f16", "#343223", "#4a4830", "#605d3f", "#777351", "#8e8966"],
    "gunmetal": ["#15150f", "#1f211c", "#2b2e27", "#3a3e35", "#4c5147", "#646a5f"],
    "iron": ["#1c1a15", "#28251f", "#363129", "#474036", "#5a5144", "#6d6353"],
    "brass": ["#3f321c", "#594626", "#735b32", "#8b7040", "#a08450", "#b39761"],
    "canvas": ["#3a3223", "#554b36", "#6d6148", "#857857", "#9a8c69", "#aea07b"],
    "shade": ["#14110c", "#1a1610", "#221d15", "#2a241a", "#322b1f", "#3a3224"],
    "brick": ["#38251f", "#4c3229", "#604135", "#745142", "#876250", "#9a7661"],
    "plaster": ["#474035", "#615848", "#7a705d", "#918670", "#a59a82", "#b8ae97"],
    "stone": ["#3d3a33", "#535046", "#69655a", "#7f7b6e", "#949082", "#a8a496"],
    "chalk": ["#3f3a30", "#575144", "#6e6756", "#857d69", "#9a917b", "#aea58d"],
    "wheat": ["#372f20", "#52482f", "#695d3e", "#7e714c", "#92855e"],
    "cobble": ["#2b2722", "#3f3a33", "#524c43", "#645d52", "#787063"],
    "spoil": ["#352b23", "#443729", "#554535", "#675441", "#79644e", "#8a745b"],
    "rope": ["#3f3525", "#5a4c35", "#75654a", "#8e7c5c", "#a08d6b", "#b09d79"],
    "cloth": ["#7a705a", "#938870", "#aca085", "#c0b496", "#cec3a5", "#d8ceb2"],
    "red": ["#4a1c18", "#63251f", "#7c2f27", "#8f3a30", "#9c453a", "#a85146"],
    "smoke": ["#5b5852", "#77736b", "#938f85", "#aeaa9e", "#c6c2b5", "#dad6c9"],
    "gas": ["#4b5032", "#636a3f", "#7d844f", "#979d61", "#b0b476", "#c6c88e"],
    "ash": ["#17130f", "#1f1a15", "#29221c", "#332a22"],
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


def spoil():
    """Earth thrown up and blown in: lumps on lumps."""
    return earth("bank", 128, 31, 190, 1.0)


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


def sheet_of(frames):
    return np.concatenate(frames, axis=1)


def grass():
    """Eight tufts side by side, 14 x 12 each: four green, then four dead."""
    out = []
    for f in range(8):
        rng = np.random.default_rng(300 + f)
        name = "grass" if f < 4 else "straw"
        a = np.zeros((12, 14, 4), np.uint8)
        for b in range(6):
            x0 = 7 + int(rng.integers(-4, 5))
            tall, lean = int(rng.integers(4, 10)), rng.uniform(-0.45, 0.45)
            k = int(rng.integers(1, 4))
            for y in range(tall):
                put(a, x0 + round(lean * y), 10 - y, rgb(name, min(4, k + (1 if y > tall * 0.6 else 0))), False)
        for x in range(3, 12):
            if a[10, x, 3] or rng.random() < 0.4:
                put(a, x, 11, rgb("dirt", 0), False)
        out.append(a)
    return sheet_of(out)


# ---------- the battlefields' own ----------

def chalk():
    """The bare face of a limestone scarp: beds of rock lying level, cracked
    across. Across the picture runs along the scarp, down it runs down."""
    w, h = 160, 96
    rng = np.random.default_rng(61)
    n, f = noise(w, h, 15, rng), noise(w, h, 5, rng)
    lv = np.zeros((h, w), int)
    y = 0
    beds = []
    while y < h:
        thick = int(rng.integers(5, 14))
        beds.append((y, min(h, y + thick), int(rng.integers(2, 5))))
        y += thick
    for top, foot, k in beds:
        for x in range(w):
            sag = int(round(n[top, x] * 5)) - 2
            for row in range(top, foot):
                d = row - top
                v = k + (1 if d == 0 else 0) - (1 if row > foot - 3 else 0) - (3 if row == foot - 1 and f[row, x] > 0.3 else 0)
                v += (1 if f[row, x] > 0.68 else 0) - (1 if f[row, x] < 0.3 else 0)
                lv[(row + sag) % h, x] = v
    for _ in range(46):
        x, y = int(rng.integers(w)), int(rng.integers(h))
        for i in range(int(rng.integers(3, 11))):
            lv[(y + i) % h, (x + (i // 3)) % w] = 1
    return paint(np.clip(lv, 0, 5), "chalk")


def cobbles():
    """A patch of street paving, its edge broken up, stones missing."""
    w, h = 78, 78
    rng = np.random.default_rng(62)
    a = np.zeros((h, w, 4), np.uint8)
    r = ragged(w, h, 63, 0.9, 0.3)
    gone = noise(w, h, 9, rng)
    for row, y in enumerate(range(0, h, 4)):
        for x in range(-(row % 2) * 3, w, 6):
            cx, cy = min(w - 1, max(0, x + 2)), min(h - 1, y + 1)
            if r[cy, cx] > 1 or gone[cy, cx] > 0.7:
                continue
            k = int(rng.choice([1, 2, 2, 2, 3]))
            for dy in range(4):
                for dx in range(6):
                    px, py = x + dx, y + dy
                    if 0 <= px < w and 0 <= py < h:
                        joint = dy == 3 or dx == 5
                        put(a, px, py, rgb("cobble", 0 if joint else min(4, k + (1 if dy == 0 and dx < 4 else 0))), False)
    return a


def wheat():
    """Six clumps of ripe wheat, 22 x 24 each, some beaten down."""
    out = []
    for f in range(6):
        rng = np.random.default_rng(640 + f)
        a = np.zeros((24, 22, 4), np.uint8)
        blown = 0.1 if f < 4 else 0.42
        for b in range(15):
            x0 = int(rng.integers(3, 18))
            tall = int(rng.integers(13, 20)) - (5 if f > 3 else 0)
            lean = blown + rng.uniform(-0.1, 0.12)
            k = int(rng.integers(1, 3))
            for y in range(tall):
                x = x0 + round(lean * y * y / 16)
                put(a, x, 23 - y, rgb("wheat", 0 if y < 4 else k), False)
            # The ear, and the light on it.
            for y in range(tall, tall + 4):
                x = x0 + round(lean * y * y / 16)
                put(a, x, 23 - y, rgb("wheat", min(4, k + 2)), False)
                if y > tall:
                    put(a, x + 1, 23 - y, rgb("wheat", k + 1), False)
        out.append(a)
    return sheet_of(out)


def rock():
    """Four boulders, lowest first, 56 x 40 each."""
    out = []
    for f, high in enumerate((12, 17, 23, 29)):
        rng = np.random.default_rng(660 + f)
        a = np.zeros((40, 56, 4), np.uint8)
        y, x = np.mgrid[0:40, 0:56]
        n = noise(56, 40, 7, rng)
        wide = high * 0.72 + 6
        cy = 38 - high * 0.45
        u, v = (x - 28) / wide, (y - cy) / (high * 0.55)
        inside = (np.abs(u) ** 2.6 + np.abs(v) ** 2.4 + (n - 0.5) * 0.35 < 1) & (y < 38)
        # Flat faces: one to the sky, one to the light, one away from it.
        cut = 0.22 + 0.25 * np.sin(x * 0.35 + f)
        lv = np.where(v < -0.25 + 0.3 * u, 4, np.where(u < cut, 3, 1)) + np.where(n > 0.66, 1, 0) - np.where(n < 0.3, 1, 0) - np.where(v > 0.62, 1, 0)
        ramp = np.array([rgb("stone", k) for k in range(6)], np.uint8)
        a[inside, :3] = ramp[np.clip(lv - 1, 0, 5)][inside]
        a[inside, 3] = 255
        # Moss at its foot.
        for px, py in zip(rng.integers(8, 48, 40), rng.integers(38 - high // 3, 38, 40)):
            if inside[py, px]:
                put(a, int(px), int(py), rgb("leaf", 1 if py > 35 else 2), False)
        out.append(edge(a, "shade"))
    return sheet_of(out)


def cave():
    """Two mouths of a cave in the limestone, 76 x 58 each, shored with timber."""
    out = []
    for f in range(2):
        rng = np.random.default_rng(680 + f)
        w, h = 76, 58
        a = np.zeros((h, w, 4), np.uint8)
        y, x = np.mgrid[0:h, 0:w]
        n = noise(w, h, 8, rng)
        u = (x - 38) / 36.0
        rise = 54 * np.sqrt(np.clip(1 - np.abs(u) ** 2.6, 0, 1)) + (n - 0.5) * 9
        rockface = (57 - y < rise)
        bed = ((y + (n * 5).astype(int)) % 9)
        lv = np.where(bed == 0, 1, np.where(bed == 1, 4, 3)) + np.where(n > 0.64, 1, 0) - np.where(u > 0.35, 1, 0) - 1
        ramp = np.array([rgb("chalk", k) for k in range(6)], np.uint8)
        a[rockface, :3] = ramp[np.clip(lv, 0, 5)][rockface]
        a[rockface, 3] = 255
        wide, tall = (17, 31) if f == 0 else (22, 27)
        mouth = (np.abs(x - 38) < wide) & (57 - y < tall * np.sqrt(np.clip(1 - ((x - 38) / (wide + 4.0)) ** 2, 0, 1)) + 2) & (y < 57)
        deep = np.clip(((57 - y) / tall * 1.2 + np.abs(x - 38) / wide * 0.6), 0, 2)
        dark = np.array([rgb("shade", k) for k in range(6)], np.uint8)
        a[mouth, :3] = dark[np.clip(3 - (deep * 2.2).astype(int), 0, 5)][mouth]
        # Two props and a lintel.
        for px in (38 - wide, 38 + wide - 3):
            for py in range(57 - tall + 7, 57):
                for i in range(3):
                    put(a, px + i, py, rgb("wood", (4, 3, 1)[i]), False)
        for px in range(38 - wide - 3, 38 + wide + 3):
            for i in range(4):
                put(a, px, 57 - tall + 4 + i, rgb("wood", (5, 4, 3, 1)[i]), False)
        out.append(edge(a, "shade"))
    return sheet_of(out)


# ---------- the camp and the works ----------

def ragged(w, h, seed, fill=0.86, rough=0.16, square=2.6):
    """How far out from the middle each pixel is, 1 at a ragged edge."""
    rng = np.random.default_rng(seed)
    y, x = np.mgrid[0:h, 0:w]
    dx, dy = np.abs((x + 0.5) / w * 2 - 1), np.abs((y + 0.5) / h * 2 - 1)
    r = (dx ** square + dy ** square) ** (1 / square) / fill
    return r + (noise(w, h, 9, rng) - 0.5) * rough * 2 + (noise(w, h, 3, rng) - 0.5) * rough


def yard():
    """Ground trodden bare round a tent or the guns."""
    w, h = 264, 190
    a = np.tile(earth("bank", 160, 32, 60, 0.8), (2, 2, 1))[:h, :w].copy()
    r = ragged(w, h, 33)
    dark = paint(np.full((h, w), 1), "bank")
    a[(r > 0.9)] = dark[(r > 0.9)]
    a[r > 1] = 0
    return a


def pad():
    """The trodden pad under a machine gun."""
    w, h = 76, 56
    a = earth("bank", 80, 34, 20, 0.8)[:h, :w].copy()
    a[ragged(w, h, 35, 0.84, 0.18, 2.0) > 1] = 0
    return a


def scorch():
    """Earth burnt black where a gun was blown up."""
    w, h = 88, 60
    rng = np.random.default_rng(36)
    r = ragged(w, h, 37, 0.84, 0.3, 2.0)
    f = noise(w, h, 5, rng)
    a = paint(np.where(r < 0.5 + (f - 0.5) * 0.4, 0, np.where(f > 0.5, 2, 1)), "ash")
    a[..., 3] = np.where(r < 0.72, 215, 120)
    a[(r > 1) | ((r > 0.8) & (f > 0.6))] = 0
    return a


def pit():
    """A small hole in the works: a grenade's."""
    n = 40
    r = ragged(n, n, 38, 0.72, 0.18, 2.0)
    a = paint(np.where(r < 0.55, 0, np.where(r < 0.9, 1, 3)), "bank")
    a[r > 1.1] = 0
    return a


def puddle():
    w, h = 26, 30
    r = ragged(w, h, 39, 0.88, 0.2, 2.2)
    a = paint(np.where(r < 0.62, 1, 0), "water")
    for x, y, n in ((8, 11, 5), (13, 17, 6), (9, 21, 3)):
        a[y, x:x + n] = rgb("water", 3) + (255,)
    a[r > 1] = 0
    return a


def duckwalk():
    """The camp's paths: a trodden band with a duckboard down it."""
    w, h = 36, 64
    a = np.tile(earth("bank", 64, 40, 14, 0.8), (1, 1, 1))[:h, :w].copy()
    rng = np.random.default_rng(41)
    side = noise(8, h, 4, rng)
    for y in range(h):
        a[y, :1 + round(side[y, 1] * 5)] = 0
        a[y, w - 1 - round(side[y, 5] * 5):] = 0
    b = boards()
    mid = a[:, 8:28]
    mid[b[..., 3] > 0] = b[b[..., 3] > 0]
    # Between the slats it is trodden earth, not the dark of a trench floor.
    gap = (mid[..., :3] == np.array(rgb("floor", 0))).all(2)
    mid[gap] = rgb("bank", 0) + (255,)
    return a


def stairs():
    """Four earth steps held by boards, up out of the supply trench. Down the
    picture is the way up."""
    w, h = 46, 32
    a = np.zeros((h, w, 4), np.uint8)
    for k in range(4):
        y = k * 8
        a[y, :] = rgb("floor", 0) + (255,)
        a[y + 1:y + 3, :] = rgb("wood", 1 + (k > 1)) + (255,)
        a[y + 3, :] = rgb("wood", 3) + (255,)
        a[y + 4:y + 8, :] = rgb("floor" if k < 2 else "bank", 3 if k < 2 else k - 1) + (255,)
        for x in (3, 22, 42):
            a[y:y + 4, x] = rgb("wood", 0) + (255,)
    return a


def edge(a, name="bark"):
    """A dark line round everything drawn, as round the men."""
    solid = a[..., 3] > 0
    near = np.zeros_like(solid)
    for ax, by in ((0, 1), (0, -1), (1, 1), (1, -1)):
        m = np.roll(solid, by, ax)
        if by == 1:
            m[(0,) if ax == 0 else (slice(None), 0)] = False
        else:
            m[(-1,) if ax == 0 else (slice(None), -1)] = False
        near |= m
    a[near & ~solid] = rgb(name, 0) + (255,)
    return a


def bags():
    """Filled sandbags thrown in a pile: three of them, 20 x 16 each."""
    out = []
    for f in range(3):
        a = np.zeros((16, 20, 4), np.uint8)
        for x0, y0 in (((2, 9), (9, 9), (5, 4)), ((3, 9), (8, 10), (4, 4)), ((1, 10), (8, 9), (7, 4)))[f]:
            for y in range(6):
                l, r = (1, 9) if y in (0, 5) else (0, 10)
                for x in range(l, r):
                    put(a, x0 + x, y0 + y, rgb("sack", 4 if y == 1 else (1 if y == 5 else (2 if x > 7 or y == 4 else 3))), False)
            put(a, x0, y0 + 2, rgb("sack", 1), False)
            put(a, x0 + 8, y0 + 1, rgb("sack", 1), False)
            for x in range(1, 9):
                if a[min(15, y0 + 6), min(19, x0 + x), 3] == 0:
                    put(a, x0 + x, y0 + 6, rgb("sack", 0), False)
        out.append(a)
    return sheet_of(out)


def litter():
    """What lies about, 24 x 14 each: a shovel, an ammunition tin, a coil of
    wire, a splintered plank, a torn root."""
    out = [np.zeros((14, 24, 4), np.uint8) for _ in range(5)]
    a = out[0]
    line(a, 3, 11, 15, 6, 0, rgb("wood", 3), rgb("wood", 1))
    for y in range(3, 8):
        for x in range(15, 21):
            if abs(x - 17.5) + abs(y - 5) < 4:
                put(a, x, y, rgb("steel", 3 if y < 5 else 2), False)
    a = out[1]
    for y in range(5, 12):
        for x in range(6, 18):
            put(a, x, y, rgb("grass", 3 if y == 5 else (2 if y < 9 else 1)), False)
    for x in range(7, 17):
        put(a, x, 7, rgb("grass", 4), False)
    a = out[2]
    for rx, ry, cx in ((7, 4, 11), (5, 3, 12), (6, 4, 13)):
        for k in range(48):
            t = k / 48 * 6.283
            put(a, round(cx + np.cos(t) * rx), round(8 + np.sin(t) * ry), rgb("steel", 2 if np.sin(t) < 0 else 1), False)
    a = out[3]
    for y in range(7, 11):
        for x in range(2 + (y % 2) * 2, 21 - (y * 3) % 4):
            put(a, x, y - x // 9, rgb("wood", 4 if y == 7 else (3 if y < 10 else 1)), False)
    a = out[4]
    for x0, y0, x1, y1 in ((11, 11, 9, 1), (11, 11, 14, 3), (10, 11, 4, 6), (12, 11, 19, 7), (12, 12, 21, 12), (9, 12, 2, 12)):
        line(a, x0, y0, x1, y1, 0, rgb("bark", 3), rgb("bark", 1))
    return sheet_of([edge(a) for a in out])


# ---------- trees ----------

def limb(a, x0, y0, x1, y1, w0, w1, name="bark"):
    """A tapering round of wood, lit from the left."""
    n = int(max(abs(x1 - x0), abs(y1 - y0), 1)) * 2
    flat = abs(x1 - x0) > abs(y1 - y0)
    for i in range(n + 1):
        t = i / n
        x, y, w = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, w0 + (w1 - w0) * t
        half = max(0.5, w / 2)
        for o in range(-int(np.ceil(half)), int(np.ceil(half)) + 1):
            if abs(o) > half:
                continue
            u = (o + half) / (2 * half + 0.01)
            k = 4 if u < 0.28 else (3 if u < 0.55 else (2 if u < 0.82 else 1))
            put(a, round(x) if flat else round(x) + o, round(y) + o if flat else round(y), rgb(name, k), False)


def trunk(a, foot, high, wide, lean, top_share, rng):
    """The trunk from its foot (x, y) up; returns the middle of its top."""
    x, y = foot
    tx, ty = x + lean * high, y - high
    limb(a, x, y, tx, ty, wide, wide * top_share)
    for i in range(3 + high // 14):
        t = rng.uniform(0.06, 0.9)
        cx, cy = x + (tx - x) * t + rng.uniform(-0.25, 0.3) * wide, y + (ty - y) * t
        for k in range(int(rng.integers(3, 8))):
            put(a, round(cx), round(cy) - k, rgb("bark", 1 if rng.random() < 0.75 else 5), False)
    return tx, ty


def splinters(a, x, y, wide, rng):
    """Where the trunk broke: pale teeth."""
    l = round(x - wide / 2)
    tall = 0
    for i in range(round(wide) + 1):
        if i % 3 == 0:
            tall = int(rng.integers(3, 10))
        h = max(1, tall - (i % 3) * 2)
        for k in range(h):
            put(a, l + i, round(y) - k, rgb("split", 2 if i < wide * 0.6 else 1), False)
        put(a, l + i, round(y) - h, rgb("split", 3 if i < wide * 0.6 else 2), False)
        put(a, l + i, round(y) + 1, rgb("split", 0), False)


def snag():
    """Six trunks blown off high, shortest first, 56 x 116 each, standing on
    the middle of the bottom edge."""
    out = []
    for f, high in enumerate((44, 54, 64, 74, 86, 98)):
        rng = np.random.default_rng(400 + f)
        a = np.zeros((116, 56, 4), np.uint8)
        wide = rng.uniform(14, 17.5)
        lean = rng.uniform(-0.1, 0.1)
        for i in range(2 + f % 3):
            t = rng.uniform(0.42, 0.86)
            way = -1 if (i + f) % 2 else 1
            x, y = 28 + lean * high * t, 113 - high * t
            tx, ty = x + way * rng.uniform(12, 20), y - rng.uniform(6, 16)
            limb(a, x, y, tx, ty, 4.5, 2.2)
            put(a, round(tx), round(ty) - 1, rgb("split", 3), False)
            put(a, round(tx), round(ty), rgb("split", 2), False)
        x, y = trunk(a, (28, 113), high, wide, lean, 0.66, rng)
        splinters(a, x, y, wide * 0.66, rng)
        for way in (-1, 1):
            limb(a, 28 + way * wide * 0.3, 111, 28 + way * (wide * 0.5 + 6), 114, 4, 1.5)
        out.append(edge(a))
    return sheet_of(out)


def stump():
    """Four shattered stumps, lowest first, 52 x 40 each."""
    out = []
    for f, high in enumerate((8, 12, 16, 21)):
        rng = np.random.default_rng(420 + f)
        a = np.zeros((40, 52, 4), np.uint8)
        wide = rng.uniform(16, 20)
        for way in (-1, 1):
            limb(a, 26 + way * wide * 0.3, 35, 26 + way * (wide * 0.5 + 8), 38, 5, 1.5)
        x, y = trunk(a, (26, 37), high, wide, rng.uniform(-0.08, 0.08), 0.88, rng)
        splinters(a, x, y, wide * 0.88, rng)
        out.append(edge(a))
    return sheet_of(out)


def leaves(a, blobs, rng):
    """Clumps of leaves, each lit from the upper left, in broken tones."""
    h, w = a.shape[:2]
    y, x = np.mgrid[0:h, 0:w]
    f, g = noise(w, h, 5, rng), noise(w, h, 2.4, rng)
    tone = np.full((h, w), -1.0)
    for cx, cy, r in sorted(blobs, key=lambda b: b[1]):
        d = np.hypot(x - cx, (y - cy) * 1.12) / r + (f - 0.5) * 0.42 + (g - 0.5) * 0.2
        lit = 2.7 - ((x - cx) * 0.55 + (y - cy) * 1.0) / r * 1.75 + (g - 0.5) * 2.4 - (d > 0.82) * 1.1
        inside = d < 1
        tone[inside] = lit[inside]
    k = np.clip(np.round(tone), 0, 5).astype(int)
    ramp = np.array([rgb("leaf", i) for i in range(6)], np.uint8)
    on = tone > -1
    a[on, :3] = ramp[k][on]
    a[on, 3] = 255


def tree():
    """Five whole trees, shortest first, 144 x 180 each."""
    out = []
    for f, high in enumerate((106, 120, 134, 148, 164)):
        rng = np.random.default_rng(440 + f)
        a = np.zeros((180, 144, 4), np.uint8)
        x, y = trunk(a, (72, 177), int(high * 0.62), rng.uniform(11, 14), rng.uniform(-0.05, 0.05), 0.55, rng)
        crown = high * 0.36
        for way in (-1, 1):
            limb(a, 72, y + 12, x + way * crown * 0.5, y - crown * 0.2, 4, 2)
            limb(a, 72 + way * 4, 175, 72 + way * 14, 178, 4, 1.5)
        cy = 177 - high + crown * 0.92
        blobs = [(x, cy, crown * 0.6)]
        for i in range(7):
            t = i / 7 * 6.283 + rng.uniform(-0.3, 0.3)
            blobs.append((x + np.cos(t) * crown * 0.62, cy + np.sin(t) * crown * 0.42, crown * rng.uniform(0.34, 0.46)))
        leaves(a, blobs, rng)
        out.append(edge(a, "leaf"))
    return sheet_of(out)


def bush():
    """Four bushes, lowest first, 80 x 40 each."""
    out = []
    for f, high in enumerate((18, 23, 28, 33)):
        rng = np.random.default_rng(460 + f)
        a = np.zeros((40, 80, 4), np.uint8)
        blobs = [(40 + (i - 1.5) * high * 0.42 + rng.uniform(-2, 2), 39 - high * rng.uniform(0.38, 0.56), high * rng.uniform(0.36, 0.46)) for i in range(4)]
        leaves(a, blobs, rng)
        out.append(edge(a, "leaf"))
    return sheet_of(out)


def log():
    """Four fallen trunks, 84 x 48 each, lying about the middle."""
    out = []
    for f, (dx, dy) in enumerate(((31, 4), (28, -11), (22, 15), (29, 8))):
        rng = np.random.default_rng(480 + f)
        a = np.zeros((48, 84, 4), np.uint8)
        half = 5
        n = 200
        for i in range(n + 1):
            t = i / n * 2 - 1
            x, y = 42 + dx * t, 24 + dy * t
            for o in range(-half, half + 1):
                put(a, round(x), round(y) + o, rgb("bark", 5 if o == -half + 1 else (4 if o < -1 else (3 if o < 2 else (2 if o < 4 else 1)))), False)
        for i in range(14):
            t = rng.uniform(-0.9, 0.8)
            x, y = 42 + dx * t, 24 + dy * t + int(rng.integers(-3, 4))
            for k in range(int(rng.integers(3, 8))):
                put(a, round(x + k), round(y + k * dy / dx), rgb("bark", 1 if i % 3 else 5), False)
        # The sawn end.
        for y in range(-5, 6):
            for x in range(-3, 4):
                d = np.hypot(x / 3.2, y / 5.3)
                if d <= 1:
                    put(a, 42 + dx + x, 24 + dy + y, rgb("split", 3 if d < 0.3 else (1 if 0.45 < d < 0.65 else 2)), False)
        out.append(edge(a))
    return sheet_of(out)


def model(shape, size, below, yaw=0.0):
    return models.render(shape, PALETTE, size, below, yaw)


def howitzer():
    """The battery's gun, pointing along the map toward the enemy."""
    return model(models.howitzer, (156, 92), 28, np.radians(10))


def shells():
    """Shells stood ready by the boxes."""
    return model(models.shells, (40, 24), 6)


def bell_tent(hospital):
    """A bell tent, and where its doorway is seen through."""
    a = model(lambda p: models.bell(p, hospital), (150, 128), 52)
    dark = [rgb("shade", k) for k in range(6)]
    return a, np.array([[c[3] == 255 and tuple(int(v) for v in c[:3]) in dark for c in row] for row in a])


def tent():
    """The officers' bell tent, its doorway cut out: tent_inside is seen
    through it, and the men who go in pass between the two."""
    a, door = bell_tent(False)
    a[door] = 0
    return a


def tent_hospital():
    """The hospital's, with the red cross."""
    a, door = bell_tent(True)
    a[door] = 0
    return a


def tent_inside():
    """The dark seen through the doorway of either tent, a pixel wider than it."""
    a, door = bell_tent(False)
    out = np.zeros_like(a)
    for y, x in np.argwhere(door):
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            if not door[y + dy, x + dx]:
                out[y + dy, x + dx] = rgb("shade", 0) + (255,)
    out[door] = a[door]
    return out


# ---------- ruined houses ----------

HOUSE_KINDS, HOUSE_STATES = 3, 3


def houses(front):
    """The three houses side by side, each standing, broken down and as a heap."""
    with Pool(4) as pool:
        return sheet_of(pool.starmap(one_house, [(kind, state, front) for kind in range(HOUSE_KINDS) for state in range(HOUSE_STATES)]))


def one_house(kind, state, front):
    return model(models.house(kind, state, front), (256, 200), 52, np.radians(10))


def house_back():
    """The far wall, the two ends and the floor: behind the men inside."""
    return houses(False)


def house_front():
    """The near wall, broken low: in front of them."""
    return houses(True)


# ---------- the flags ----------

FLAG_FRAMES, FLAG_WINDS = 8, 3


def flag():
    """A flag's cloth in greys, coloured in the game with its side's colour:
    eight frames of a wave running out from the pole, each 52 x 36, in three
    rows for a light air, a wind and a gust. The pole is at the left edge."""
    uneven = np.repeat(np.random.default_rng(78).uniform(-0.035, 0.035, (9, 45)), 2, 0)[:17]
    rows = []
    for w in range(FLAG_WINDS):
        gust = w / (FLAG_WINDS - 1)
        row = []
        for f in range(FLAG_FRAMES):
            a = np.zeros((36, 52, 4), np.uint8)
            for x in range(45):
                u = x / 44
                turn = u * 7 - f / FLAG_FRAMES * 2 * np.pi
                drop = -np.sin(turn) * u * (3.4 + 3.4 * gust) + u * u * 2 * (1 - 0.75 * gust)
                top = 9 + round(drop)
                for y in range(17):
                    # Lit on the rising side of each fold, a little darker at the hem.
                    lit = 0.68 + 0.2 * np.cos(turn) - (0.06 if y > 13 else 0) + (0.05 if y < 2 else 0)
                    # The bands of light meet in an uneven line, as painted by hand.
                    lit += uneven[y, x]
                    k = int(round(255 * np.clip(round(lit / 0.13) * 0.13, 0.45, 0.92)))
                    a[top + y, x + 1] = (k, k, k, 255)
            solid = a[..., 3] > 0
            a = edge(a)
            a[(a[..., 3] > 0) & ~solid] = (52, 50, 46, 255)
            row.append(a)
        rows.append(np.concatenate(row, 1))
    return np.concatenate(rows, 0)


def flag_pole():
    """Its pole: rough wood, a brass knob, and the earth heaped at its foot."""
    a = np.zeros((58, 16, 4), np.uint8)
    rng = np.random.default_rng(77)
    for y in range(6, 53):
        for x, k in ((7, 4), (8, 3), (9, 2)):
            put(a, x, y, rgb("wood", max(0, k - int(rng.random() < 0.16))), False)
    for x, y, k in ((7, 3, 4), (8, 3, 3), (7, 4, 5), (8, 4, 3), (9, 4, 2), (7, 5, 3), (8, 5, 2), (9, 5, 1)):
        put(a, x, y, rgb("brass", k), False)
    edge(a)
    for y, half in ((51, 2), (52, 4), (53, 5), (54, 6), (55, 5)):
        for x in range(8 - half, 9 + half):
            if y > 52 or abs(x - 8) > 1:
                put(a, x, y, rgb("dirt", int(np.clip(4 - (y - 51) * 0.6 - (x - 8) * 0.2 + rng.uniform(-0.6, 0.6), 0, 5))), False)
    return a


# ---------- smoke and gas ----------

def smoke_tones():
    """The tones smoke is painted in, dark to light, and those of gas under
    them. The game draws the rolling bank itself (smoke_banks.gd)."""
    return np.array([[rgb(name, k) + (255,) for k in range(6)] for name in ("smoke", "gas")], np.uint8)


ALL = [dirt, mud, bank, floor, spoil, wall, wall_side, boards, crater, crater_wet, shadow, wire, grass,
       yard, pad, scorch, pit, puddle, duckwalk, stairs, bags, litter, snag, stump, tree, bush, log,
       chalk, cobbles, wheat, rock, cave, howitzer, shells, tent, tent_hospital, tent_inside, house_back, house_front, flag, flag_pole, smoke_tones]

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    wanted = sys.argv[1:]
    for f in ALL:
        if not wanted or f.__name__ in wanted:
            Image.fromarray(f(), "RGBA").save(os.path.join(OUT, f.__name__ + ".png"))
            print("assets/ground/%s.png" % f.__name__)
